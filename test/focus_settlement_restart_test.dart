import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/focus_settlement_journal.dart';
import 'package:xushi/data/repos.dart';

const _sessionKey = 'seq.focus.session';
const _historyKey = 'seq.focus.days';
const _journalKey = 'seq.focus.settlement.v1';

class _Prefs extends Fake implements SharedPreferences {
  _Prefs(Map<String, Object> initial,
      {this.failAt,
      this.failWrites,
      this.persistFailure = false,
      this.throwFailure = false})
      : disk = Map.of(initial),
        cache = Map.of(initial);
  final Map<String, Object> disk;
  final Map<String, Object> cache;
  final int? failAt;
  final Set<int>? failWrites;
  final bool persistFailure;
  final bool throwFailure;
  int writes = 0;
  Completer<void>? historyStarted;
  Future<void>? historyBarrier;
  String? replaceHistoryAfterClear;

  @override
  String? getString(String key) => cache[key] as String?;
  @override
  int? getInt(String key) => cache[key] as int?;
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> remove(String key) => _write(key, null);

  Future<bool> _write(String key, String? value) async {
    value == null ? cache.remove(key) : cache[key] = value;
    final index = writes++;
    final fail = index == failAt || (failWrites?.contains(index) ?? false);
    if (key == _historyKey && historyBarrier != null) {
      final barrier = historyBarrier!;
      historyBarrier = null;
      historyStarted?.complete();
      historyStarted = null;
      await barrier;
    }
    if (!fail || persistFailure) {
      value == null ? disk.remove(key) : disk[key] = value;
    }
    if (key == _sessionKey &&
        value == null &&
        !fail &&
        replaceHistoryAfterClear != null) {
      final replacement = replaceHistoryAfterClear!;
      replaceHistoryAfterClear = null;
      scheduleMicrotask(() {
        cache[_historyKey] = replacement;
        disk[_historyKey] = replacement;
      });
    }
    if (fail && throwFailure) throw StateError('fixture-private');
    return !fail;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final session = jsonEncode({
    'phase': 0,
    'running': true,
    'endAtMs': 1,
    'remainingMs': 0,
    'cycle': 2,
  });

  for (final failAt in [0, 1, 2, 3]) {
    for (final persisted in [false, true]) {
      for (final throws in [false, true]) {
        test('restart after write $failAt; persisted=$persisted throws=$throws',
            () async {
          final prefs = _Prefs({_sessionKey: session},
              failAt: failAt, persistFailure: persisted, throwFailure: throws);
          final repo = FocusRepo(prefs)..load();
          await expectLater(
              repo.settleSession(repo.session, minutes: 25),
              throwsA(isA<Object>().having((e) => e.toString(), 'safe error',
                  isNot(contains('fixture-private')))));
          final restartedPrefs = _Prefs(prefs.disk);
          final restarted = FocusRepo(restartedPrefs)..load();
          await restarted.recoverPendingSettlement();
          if (restarted.session != null) {
            expect(
                await restarted.settleSession(restarted.session, minutes: 25),
                isTrue);
          }
          expect(restarted.today.sessions, 1);
          expect(restarted.today.minutes, 25);
          expect(restartedPrefs.disk[_sessionKey], isNull);
          expect(restartedPrefs.disk[_journalKey], isNull);
          final again = FocusRepo(_Prefs(restartedPrefs.disk))..load();
          await again.recoverPendingSettlement();
          expect(again.today.sessions, 1);
        });
      }
    }
  }

  for (final persisted in [false, true]) {
    test(
        'same-process reload can safely retry failed history; persisted=$persisted',
        () async {
      final prefs =
          _Prefs({_sessionKey: session}, failAt: 1, persistFailure: persisted);
      final first = FocusRepo(prefs)..load();
      await expectLater(
          first.settleSession(first.session, minutes: 25), throwsStateError);
      final second = FocusRepo(prefs)..load();
      expect(second.today.sessions, 0);
      await second.recoverPendingSettlement();
      expect(second.today.sessions, 1);
      expect(await second.settleSession(second.session, minutes: 25), isTrue);
      expect(second.today.sessions, 1);
      expect(prefs.disk[_journalKey], isNull);
    });
  }

  for (final persisted in [false, true]) {
    test(
        'same-process recovery does not trust failed settlement clear; persisted=$persisted',
        () async {
      final prefs =
          _Prefs({_sessionKey: session}, failAt: 2, persistFailure: persisted);
      final repo = FocusRepo(prefs)..load();
      final snapshot = repo.session;
      await expectLater(
          repo.settleSession(snapshot, minutes: 25), throwsStateError);
      expect(prefs.disk[_journalKey], isNotNull);
      await expectLater(repo.recoverPendingSettlement(), throwsStateError);
      expect(prefs.disk[_journalKey], isNotNull);
      expect(repo.today.sessions, 1);
      expect(await repo.settleSession(snapshot, minutes: 25), isTrue);
      expect(prefs.disk[_sessionKey], isNull);
      expect(prefs.disk[_journalKey], isNull);
      expect(repo.today.sessions, 1);
    });
  }

  for (final persisted in [false, true]) {
    test(
        'failed history and failed checkpoint reconfirmation retry safely; persisted=$persisted',
        () async {
      final prefs = _Prefs({_sessionKey: session},
          failWrites: {1, 2}, persistFailure: persisted);
      final repo = FocusRepo(prefs)..load();
      final snapshot = repo.session;
      await expectLater(
          repo.settleSession(snapshot, minutes: 25), throwsStateError);
      await expectLater(
          repo.settleSession(snapshot, minutes: 25), throwsStateError);
      expect(await repo.settleSession(snapshot, minutes: 25), isTrue);
      expect(repo.today.sessions, 1);
      expect(repo.today.minutes, 25);
      expect(prefs.disk[_journalKey], isNull);
      expect(prefs.disk[_sessionKey], isNull);
    });
  }

  test('legacy history survives interrupted settlement and repeated recovery',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final history = jsonEncode({
      '2020-01-01': {'sessions': 4, 'minutes': 100},
      day: {'sessions': 2, 'minutes': 50},
    });
    final prefs =
        _Prefs({_sessionKey: session, _historyKey: history}, failAt: 2);
    final repo = FocusRepo(prefs)..load();
    await expectLater(
        repo.settleSession(repo.session, minutes: 25), throwsStateError);
    final resumedPrefs = _Prefs(prefs.disk);
    final resumed = FocusRepo(resumedPrefs)..load();
    await resumed.recoverPendingSettlement();
    await resumed.recoverPendingSettlement();
    expect(resumed.today.sessions, 3);
    expect(resumed.today.minutes, 75);
    expect(resumed.days['2020-01-01']!.sessions, 4);
    expect(await resumed.settleSession(resumed.session, minutes: 90), isTrue);
    expect(resumed.today.sessions, 3);
    expect(resumed.today.minutes, 75);
    expect(resumedPrefs.disk[_journalKey], isNull);
  });

  for (final direct in [false, true]) {
    test(
        '${direct ? 'direct recording' : 'settlement'} preserves unknown legacy history fields',
        () async {
      final day = FocusRepo.keyOf(DateTime.now());
      final history = jsonEncode({
        day: {
          'sessions': 2,
          'minutes': 50,
          'future': {'value': 7}
        },
        '2020-01-01': {'sessions': 1, 'minutes': 10, 'extra': 'kept'},
      });
      final prefs = _Prefs({_sessionKey: session, _historyKey: history});
      final repo = FocusRepo(prefs)..load();
      if (direct) {
        await repo.recordSession(25);
      } else {
        expect(await repo.settleSession(repo.session, minutes: 25), isTrue);
      }
      final stored = jsonDecode(prefs.disk[_historyKey]! as String)
          as Map<String, dynamic>;
      expect(stored[day], {
        'sessions': 3,
        'minutes': 75,
        'future': {'value': 7}
      });
      expect(stored['2020-01-01'],
          {'sessions': 1, 'minutes': 10, 'extra': 'kept'});
    });
  }

  for (final failAt in [0, 3]) {
    test(
        'failed journal write is confirmed before saving an identical new session; step=$failAt',
        () async {
      final prefs = _Prefs({_sessionKey: session}, failAt: failAt);
      final repo = FocusRepo(prefs)..load();
      await expectLater(
          repo.settleSession(repo.session, minutes: 25), throwsStateError);
      await repo.saveSession(jsonDecode(session) as Map<String, dynamic>);
      final restartedPrefs = _Prefs(prefs.disk);
      final restarted = FocusRepo(restartedPrefs)..load();
      await restarted.recoverPendingSettlement();
      expect(restartedPrefs.disk[_sessionKey], session);
      expect(restarted.today.sessions, 1);
      expect(await restarted.settleSession(restarted.session, minutes: 25),
          isTrue);
      expect(restarted.today.sessions, 2);
      expect(restarted.today.minutes, 50);
    });
  }

  test('confirmed replacement with identical content is kept and can finish',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final journal = FocusSettlementJournal.prepare(
            session: session, before: null, day: day, minutes: 25)
        .markSuperseded()
        .confirmReplacement(session);
    final prefs = _Prefs({
      _sessionKey: session,
      _historyKey: journal.after,
      _journalKey: journal.encode()
    });
    final repo = FocusRepo(prefs)..load();
    await repo.recoverPendingSettlement();
    expect(prefs.disk[_sessionKey], session);
    expect(prefs.disk[_journalKey], isNull);
    expect(repo.today.sessions, 1);
    expect(await repo.settleSession(repo.session, minutes: 25), isTrue);
    expect(repo.today.sessions, 2);
    expect(repo.today.minutes, 50);
  });

  test('two repositories settling the same session record it once', () async {
    final prefs = _Prefs({_sessionKey: session});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    final results = await Future.wait([
      first.settleSession(first.session, minutes: 25),
      second.settleSession(second.session, minutes: 25),
    ]);
    expect(results.where((value) => value), hasLength(1));
    expect(first.today.sessions, 1);
    expect(first.today.minutes, 25);
    expect(prefs.disk[_sessionKey], isNull);
    expect(prefs.disk[_journalKey], isNull);
  });

  for (final same in [false, true]) {
    test('restart while history is pending preserves replacement; same=$same',
        () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final prefs = _Prefs({_sessionKey: session})
        ..historyStarted = started
        ..historyBarrier = release.future;
      final repo = FocusRepo(prefs)..load();
      final old = repo.settleSession(repo.session, minutes: 25);
      await started.future;
      try {
        final replacement = same
            ? session
            : jsonEncode({'phase': 0, 'running': false, 'cycle': 4});
        await repo.saveSession(jsonDecode(replacement) as Map<String, dynamic>);
        final restartedPrefs = _Prefs(prefs.disk);
        final restarted = FocusRepo(restartedPrefs)..load();
        await restarted.recoverPendingSettlement();
        expect(restarted.today.sessions, 1);
        expect(restartedPrefs.disk[_sessionKey], replacement);
        expect(await restarted.settleSession(restarted.session, minutes: 25),
            isTrue);
        expect(restarted.today.sessions, 2);
      } finally {
        release.complete();
        expect(await old, isFalse);
      }
    });
  }

  test('replacement queued during startup recovery retains its session',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final journal = FocusSettlementJournal.prepare(
        session: session, before: null, day: day, minutes: 25);
    final started = Completer<void>();
    final release = Completer<void>();
    final prefs = _Prefs({_sessionKey: session, _journalKey: journal.encode()})
      ..historyStarted = started
      ..historyBarrier = release.future;
    final repo = FocusRepo(prefs)..load();
    final recovering = repo.recoverPendingSettlement();
    await started.future;
    final replacement = jsonEncode({'phase': 0, 'running': false, 'cycle': 4});
    final save =
        repo.saveSession(jsonDecode(replacement) as Map<String, dynamic>);
    release.complete();
    await recovering;
    await save;
    final restartedPrefs = _Prefs(prefs.disk);
    final restarted = FocusRepo(restartedPrefs)..load();
    await restarted.recoverPendingSettlement();
    expect(restarted.today.sessions, 1);
    expect(restartedPrefs.disk[_sessionKey], replacement);
    expect(restartedPrefs.disk[_journalKey], isNull);
  });

  for (final failAt in [0, 1, 2]) {
    for (final persisted in [false, true]) {
      test(
          'recovery interruption $failAt preserves replacement; persisted=$persisted',
          () async {
        final day = FocusRepo.keyOf(DateTime.now());
        final replacement =
            jsonEncode({'phase': 0, 'running': false, 'cycle': 4});
        final journal = FocusSettlementJournal.prepare(
                session: session, before: null, day: day, minutes: 25)
            .markSuperseded()
            .confirmReplacement(replacement);
        final prefs = _Prefs(
            {_sessionKey: replacement, _journalKey: journal.encode()},
            failAt: failAt, persistFailure: persisted);
        final repo = FocusRepo(prefs)..load();
        await expectLater(repo.recoverPendingSettlement(), throwsStateError);
        final resumedPrefs = _Prefs(prefs.disk);
        final resumed = FocusRepo(resumedPrefs)..load();
        await resumed.recoverPendingSettlement();
        expect(resumed.today.sessions, 1);
        expect(resumed.today.minutes, 25);
        expect(resumedPrefs.disk[_sessionKey], replacement);
        expect(resumedPrefs.disk[_journalKey], isNull);
        expect(
            await resumed.settleSession(resumed.session, minutes: 25), isTrue);
        expect(resumed.today.sessions, 2);
      });
    }
  }

  for (final clear in [false, true]) {
    test(
        'same-process recovery does not trust failed replacement cache; clear=$clear',
        () async {
      final day = FocusRepo.keyOf(DateTime.now());
      final journal = FocusSettlementJournal.prepare(
          session: session, before: null, day: day, minutes: 25);
      final prefs = _Prefs({
        _sessionKey: session,
        _historyKey: journal.after,
        _journalKey: journal.encode()
      }, failAt: 1);
      final repo = FocusRepo(prefs)..load();
      final replacement =
          clear ? null : {'phase': 0, 'running': false, 'cycle': 4};
      await expectLater(repo.saveSession(replacement), throwsStateError);
      expect(prefs.disk[_sessionKey], session);
      await expectLater(repo.recoverPendingSettlement(), throwsStateError);
      expect(prefs.disk[_sessionKey], session);
      expect(prefs.disk[_journalKey], isNotNull);

      await repo.saveSession(replacement);
      await repo.recoverPendingSettlement();
      expect(prefs.disk[_sessionKey], clear ? null : jsonEncode(replacement));
      expect(repo.today.sessions, 1);
      expect(prefs.disk[_journalKey], isNull);
    });
  }

  for (final same in [false, true]) {
    for (final failAt in [0, 1, 2]) {
      for (final persisted in [false, true]) {
        test(
            'replacement interruption $failAt; same=$same persisted=$persisted',
            () async {
          final day = FocusRepo.keyOf(DateTime.now());
          final journal = FocusSettlementJournal.prepare(
              session: session, before: null, day: day, minutes: 25);
          final replacement = same
              ? session
              : jsonEncode({'phase': 0, 'running': false, 'cycle': 4});
          final prefs = _Prefs({
            _sessionKey: session,
            _historyKey: journal.after,
            _journalKey: journal.encode()
          }, failAt: failAt, persistFailure: persisted);
          final repo = FocusRepo(prefs)..load();
          await expectLater(
              repo.saveSession(jsonDecode(replacement) as Map<String, dynamic>),
              throwsStateError);
          final resumedPrefs = _Prefs(prefs.disk);
          final resumed = FocusRepo(resumedPrefs)..load();
          final marker = FocusSettlementJournal.decode(
              resumedPrefs.disk[_journalKey]! as String);
          final ambiguous = marker.superseded &&
              !marker.replacementConfirmed &&
              resumedPrefs.disk[_sessionKey] == session;
          if (ambiguous) {
            await expectLater(
                resumed.recoverPendingSettlement(), throwsStateError);
            expect(resumedPrefs.disk[_sessionKey], session);
            expect(resumedPrefs.disk[_journalKey], isNotNull);
            expect(resumed.today.sessions, 1);
          } else {
            await resumed.recoverPendingSettlement();
            expect(resumed.today.sessions, 1);
            // A completed replacement is never removed during recovery.
            if (resumedPrefs.disk[_sessionKey] != session ||
                marker.replacementConfirmed) {
              expect(resumedPrefs.disk[_sessionKey], replacement);
            }
          }
        });
      }
    }
  }

  test('unconfirmed identical replacement is not cleared or counted twice',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final journal = FocusSettlementJournal.prepare(
            session: session, before: null, day: day, minutes: 25)
        .markSuperseded();
    final prefs = _Prefs({
      _sessionKey: session,
      _historyKey: journal.after,
      _journalKey: journal.encode()
    });
    final repo = FocusRepo(prefs)..load();
    for (var i = 0; i < 2; i++) {
      await expectLater(repo.recoverPendingSettlement(), throwsStateError);
      expect(prefs.disk[_sessionKey], session);
      expect(prefs.disk[_journalKey], journal.encode());
      expect(repo.today.sessions, 1);
    }
  });

  test('replacement confirmation that does not match old session is ambiguous',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final replacement = jsonEncode({'phase': 0, 'running': false, 'cycle': 4});
    final journal = FocusSettlementJournal.prepare(
            session: session, before: null, day: day, minutes: 25)
        .markSuperseded()
        .confirmReplacement(replacement);
    final prefs = _Prefs({
      _sessionKey: session,
      _historyKey: journal.after,
      _journalKey: journal.encode()
    });
    final repo = FocusRepo(prefs)..load();
    await expectLater(repo.recoverPendingSettlement(), throwsStateError);
    expect(prefs.disk[_sessionKey], session);
    expect(prefs.disk[_journalKey], journal.encode());
    expect(repo.today.sessions, 1);
  });

  test('corrupt journal and conflicting history never overwrite stored data',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final journal = FocusSettlementJournal.prepare(
        session: session, before: null, day: day, minutes: 25);
    for (final raw in ['fixture-private-broken', journal.encode()]) {
      final conflicting = jsonEncode({
        day: {'sessions': 7, 'minutes': 70}
      });
      final initial = <String, Object>{
        _sessionKey: session,
        _historyKey: conflicting,
        _journalKey: raw
      };
      final prefs = _Prefs(initial);
      final repo = FocusRepo(prefs)..load();
      await expectLater(
          repo.recoverPendingSettlement(),
          throwsA(isA<Object>().having((e) => e.toString(), 'safe error',
              isNot(contains('fixture-private')))));
      expect(prefs.disk, initial);
    }
  });

  test('history replaced just before cleanup keeps checkpoint for diagnosis',
      () async {
    final day = FocusRepo.keyOf(DateTime.now());
    final external = jsonEncode({
      day: {'sessions': 7, 'minutes': 70}
    });
    final prefs = _Prefs({_sessionKey: session})
      ..replaceHistoryAfterClear = external;
    final repo = FocusRepo(prefs)..load();
    await expectLater(
        repo.settleSession(repo.session, minutes: 25), throwsStateError);
    expect(prefs.disk[_historyKey], external);
    expect(prefs.disk[_journalKey], isNotNull);
  });

  test('failed cleanup cannot delete checkpoint after history changes',
      () async {
    final prefs = _Prefs({_sessionKey: session}, failAt: 3);
    final repo = FocusRepo(prefs)..load();
    await expectLater(
        repo.settleSession(repo.session, minutes: 25), throwsStateError);
    expect(prefs.disk[_journalKey], isNotNull);
    expect(prefs.cache[_journalKey], isNull);
    final day = FocusRepo.keyOf(DateTime.now());
    final external = jsonEncode({
      day: {'sessions': 9, 'minutes': 90}
    });
    prefs.cache[_historyKey] = external;
    prefs.disk[_historyKey] = external;
    await expectLater(
        repo.saveSession(jsonDecode(session) as Map<String, dynamic>),
        throwsStateError);
    expect(prefs.disk[_journalKey], isNotNull);
    expect(prefs.disk[_historyKey], external);
    expect(prefs.disk[_sessionKey], isNull);
  });
}
