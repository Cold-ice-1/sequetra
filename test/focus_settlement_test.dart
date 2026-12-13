import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

Map<String, dynamic> _session({bool expired = true}) => {
  'phase': 0,
  'running': expired,
  'endAtMs': expired ? 1 : null,
  'remainingMs': 1,
  'cycle': 2,
};

class _DelayedRepo extends FocusRepo {
  _DelayedRepo(super.prefs);

  final release = Completer<void>();
  int records = 0;
  int clears = 0;
  bool failHistory = false;
  bool failClear = false;

  @override
  Future<void> recordSession(int minutes) async {
    records++;
    await release.future;
    if (failHistory) throw StateError('History write rejected');
    await super.recordSession(minutes);
  }

  @override
  Future<void> saveSession(Map<String, dynamic>? next) async {
    if (next == null) {
      clears++;
      if (failClear) throw StateError('Clear rejected');
    }
    await super.saveSession(next);
  }
}

/// A repository whose settlement never succeeds: settleSession always
/// returns false without recording anything, so the page must surface
/// the retry UI instead of silently dropping the finished session.
class _FalseSettlingRepo extends FocusRepo {
  _FalseSettlingRepo(super.prefs);

  @override
  Future<bool> settleSession(
    Map<String, dynamic>? completedSession, {
    int? minutes,
  }) => Future<bool>.value(false);
}

class _FocusServices extends Fake implements Services {
  _FocusServices(this.focus);
  @override
  final FocusRepo focus;
}

Future<void> _showFocus(WidgetTester tester, FocusRepo repo) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServicesScope(
            services: _FocusServices(repo),
            child: const FocusPage(),
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final expired in [true, false]) {
    testWidgets(
      '${expired ? 'restored' : 'running'} completion survives remount once',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'seq.focus.session': jsonEncode(_session(expired: expired)),
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _DelayedRepo(prefs)..load();
        try {
          await _showFocus(tester, repo);
          if (!expired) {
            await tester.tap(find.text('继续'));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 250));
          }
          expect(repo.records, 1);
          await tester.pumpWidget(const SizedBox.shrink());
          await _showFocus(tester, repo);
        } finally {
          repo.release.complete();
          await tester.pump();
        }

        expect(repo.records, 1);
        expect(repo.clears, 1);
        expect(repo.today.sessions, 1);
        expect(repo.today.minutes, 25);
        expect(repo.session, isNull);
        // Timer phase (the 短休息 stepper row may be off-screen).
        expect(
          find.byWidgetPredicate((widget) =>
              widget is Semantics &&
              (widget.properties.label ?? '').startsWith('短休息，剩余')),
          findsOneWidget,
        );
        expect(find.text('05:00'), findsOneWidget);
        expect(find.text('3 / 4'), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull,
        );
        final restored = FocusRepo(prefs)..load();
        expect(restored.today.sessions, 1);
        expect(restored.session, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('failed settlement shows retry UI and disables pause', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode({
        'phase': 0,
        'running': false,
        'endAtMs': null,
        'remainingMs': 1,
        'cycle': 0,
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = _FalseSettlingRepo(prefs)..load();
    await _showFocus(tester, repo);
    expect(find.text('继续'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(seconds: 1, milliseconds: 250));
    await tester.pump();
    expect(find.text('专注记录尚未完成保存，请重试。'), findsOneWidget);
    expect(find.text('重试保存专注记录'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  for (final failHistory in [true, false]) {
    test(
      '${failHistory ? 'history' : 'clear'} failure reaches both waiters',
      () async {
        SharedPreferences.setMockInitialValues({
          'seq.focus.session': jsonEncode(_session()),
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _DelayedRepo(prefs)
          ..load()
          ..failHistory = failHistory
          ..failClear = !failHistory;
        final snapshot = repo.session;
        final first = repo.settleSession(snapshot, minutes: 25);
        final second = repo.settleSession(snapshot, minutes: 25);
        final failures = Future.wait([
          expectLater(first, throwsStateError),
          expectLater(second, throwsStateError),
        ]);
        repo.release.complete();
        await failures;
        expect(repo.records, 1);
        expect(repo.clears, failHistory ? 0 : 1);

        // A failed attempt must not poison a different, explicitly started session.
        // Retrying the old record after a partial write is a separate concern.
        repo
          ..failHistory = false
          ..failClear = false;
        await repo.saveSession(_session());
        expect(await repo.settleSession(repo.session, minutes: 25), isTrue);
        expect(repo.records, 2);
        expect(repo.today.sessions, failHistory ? 1 : 2);
      },
    );
  }

  test(
    'replacement survives settlement and stale calls cannot record again',
    () async {
      SharedPreferences.setMockInitialValues({
        'seq.focus.session': jsonEncode(_session()),
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = _DelayedRepo(prefs)..load();
      final snapshot = repo.session;
      final pending = repo.settleSession(snapshot, minutes: 25);
      await repo.saveSession(_session(expired: false));
      final replacement = repo.session;
      repo.release.complete();
      expect(await pending, isFalse);
      expect(await repo.settleSession(snapshot, minutes: 25), isFalse);
      expect(repo.records, 1);
      expect(repo.clears, 0);
      expect(repo.session, same(replacement));
      expect(jsonDecode(prefs.getString('seq.focus.session')!), replacement);
    },
  );

  for (final replaceDuringHistory in [false, true]) {
    test(
      'another repository replacement ${replaceDuringHistory ? 'during' : 'before'} settlement is retained',
      () async {
        SharedPreferences.setMockInitialValues({
          'seq.focus.session': jsonEncode(_session()),
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _DelayedRepo(prefs)..load();
        final snapshot = repo.session;
        final pending = replaceDuringHistory
            ? repo.settleSession(snapshot, minutes: 25)
            : null;
        final replacement = _session(expired: false);
        await FocusRepo(prefs).saveSession(replacement);
        repo.release.complete();
        final settled =
            await (pending ?? repo.settleSession(snapshot, minutes: 25));

        expect(settled, isFalse);
        expect(repo.records, replaceDuringHistory ? 1 : 0);
        expect(repo.clears, 0);
        expect(jsonDecode(prefs.getString('seq.focus.session')!), replacement);
        expect(repo.today.sessions, replaceDuringHistory ? 1 : 0);
      },
    );
  }

  test('unreadable replacement is retained and error is sanitized', () async {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode(_session()),
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = _DelayedRepo(prefs)..load();
    final snapshot = repo.session;
    const corrupt = 'fixture-private-broken-json';
    await prefs.setString('seq.focus.session', corrupt);
    repo.release.complete();
    await expectLater(
      repo.settleSession(snapshot, minutes: 25),
      throwsA(
        isA<StateError>().having(
          (e) => e.toString(),
          'safe error',
          isNot(contains(corrupt)),
        ),
      ),
    );
    expect(prefs.getString('seq.focus.session'), corrupt);
    expect(repo.records, 0);
    await expectLater(repo.saveSession(null), throwsStateError);
  });

  for (final readDuringHistory in [false, true]) {
    test(
      'another repository reading the same session ${readDuringHistory ? 'during' : 'before'} settlement does not cancel it',
      () async {
        SharedPreferences.setMockInitialValues({
          'seq.focus.session': jsonEncode(_session()),
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _DelayedRepo(prefs)..load();
        final snapshot = repo.session;
        final pending = readDuringHistory
            ? repo.settleSession(snapshot, minutes: 25)
            : null;
        FocusRepo(prefs).loadSession();
        repo.release.complete();
        expect(
          await (pending ?? repo.settleSession(snapshot, minutes: 25)),
          isTrue,
        );
        expect(repo.records, 1);
        expect(repo.clears, 1);
        expect(repo.today.sessions, 1);
        expect(prefs.getString('seq.focus.session'), isNull);
      },
    );
  }

  for (final replaceDuringHistory in [false, true]) {
    test(
      'direct session replacement ${replaceDuringHistory ? 'during' : 'before'} settlement is retained',
      () async {
        SharedPreferences.setMockInitialValues({
          'seq.focus.session': jsonEncode(_session()),
        });
        final prefs = await SharedPreferences.getInstance();
        final repo = _DelayedRepo(prefs)..load();
        final snapshot = repo.session;
        final pending = replaceDuringHistory
            ? repo.settleSession(snapshot, minutes: 25)
            : null;
        if (replaceDuringHistory) {
          await Future<void>.delayed(Duration.zero);
          expect(repo.records, 1);
        }
        final replacement = _session(expired: false);
        await prefs.setString('seq.focus.session', jsonEncode(replacement));
        repo.release.complete();
        await expectLater(
          pending ?? repo.settleSession(snapshot, minutes: 25),
          throwsStateError,
        );
        expect(repo.records, replaceDuringHistory ? 1 : 0);
        expect(repo.clears, 0);
        expect(jsonDecode(prefs.getString('seq.focus.session')!), replacement);
        await expectLater(repo.saveSession(null), throwsStateError);
        repo.loadSession();
        expect(repo.session, replacement);
      },
    );
  }

  test('another repository reading an externally replaced session blocks stale settlement', () async {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode(_session()),
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = _DelayedRepo(prefs)..load();
    final snapshot = repo.session;
    final replacement = _session(expired: false);
    await prefs.setString('seq.focus.session', jsonEncode(replacement));
    FocusRepo(prefs).loadSession();
    repo.release.complete();
    expect(await repo.settleSession(snapshot, minutes: 25), isFalse);
    expect(repo.records, 0);
    expect(jsonDecode(prefs.getString('seq.focus.session')!), replacement);
  });

  test(
    'explicitly saving an identical session still supersedes old settlement',
    () async {
      SharedPreferences.setMockInitialValues({
        'seq.focus.session': jsonEncode(_session()),
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = _DelayedRepo(prefs)..load();
      final snapshot = repo.session;
      await FocusRepo(prefs).saveSession(_session());
      repo.release.complete();
      expect(await repo.settleSession(snapshot, minutes: 25), isFalse);
      expect(repo.records, 0);
      expect(repo.clears, 0);
      expect(jsonDecode(prefs.getString('seq.focus.session')!), _session());
    },
  );

  test(
    'stale break completion cannot clear another repository session',
    () async {
      final oldBreak = {..._session(), 'phase': 1};
      SharedPreferences.setMockInitialValues({
        'seq.focus.session': jsonEncode(oldBreak),
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = FocusRepo(prefs)..load();
      final snapshot = repo.session;
      final replacement = _session(expired: false);
      await FocusRepo(prefs).saveSession(replacement);
      expect(await repo.settleSession(snapshot), isFalse);
      expect(jsonDecode(prefs.getString('seq.focus.session')!), replacement);
      expect(repo.today.sessions, 0);
    },
  );

  test(
    'failed session reload blocks settlement before recording history',
    () async {
      SharedPreferences.setMockInitialValues({
        'seq.focus.session': jsonEncode(_session()),
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = _DelayedRepo(prefs)..load();
      await prefs.setString('seq.focus.session', '{');
      expect(repo.loadSession, throwsStateError);
      await expectLater(
        repo.settleSession(repo.session, minutes: 25),
        throwsStateError,
      );
      expect(repo.records, 0);
      expect(repo.clears, 0);
      expect(prefs.getString('seq.focus.session'), '{');
    },
  );
}
