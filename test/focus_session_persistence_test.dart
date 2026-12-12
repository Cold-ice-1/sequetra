import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

const _key = 'seq.focus.session';

Map<String, dynamic> _session(int cycle, {bool expired = false}) => {
      'phase': 0,
      'running': expired,
      'endAtMs': expired ? 1 : null,
      'remainingMs': 1,
      'cycle': cycle,
    };

// Model cache-first writes separately from acknowledged disk contents.
class _Prefs extends Fake implements SharedPreferences {
  _Prefs(Map<String, Object> initial)
      : cache = Map.of(initial),
        disk = Map.of(initial);
  final Map<String, Object> cache;
  final Map<String, Object> disk;
  bool failNextSessionWrite = false;
  bool throwOnFailure = false;
  bool persistOnFailure = false;
  Completer<void>? started;
  Future<void>? barrier;
  int active = 0;
  int maxActive = 0;
  String? replaceAfterHistory;
  bool replaceOnNextSessionRead = false;

  @override
  String? getString(String key) {
    final value = cache[key] as String?;
    if (key == _key && replaceOnNextSessionRead) {
      replaceOnNextSessionRead = false;
      final replacement = replaceAfterHistory!;
      scheduleMicrotask(() {
        cache[_key] = replacement;
        disk[_key] = replacement;
      });
    }
    return value;
  }

  @override
  int? getInt(String key) => cache[key] as int?;
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> remove(String key) => _write(key, null);

  Future<bool> _write(String key, Object? value) async {
    value == null ? cache.remove(key) : cache[key] = value;
    final fail = key == _key && failNextSessionWrite;
    if (fail) failNextSessionWrite = false;
    final wait = barrier;
    barrier = null;
    active++;
    if (active > maxActive) maxActive = active;
    started?.complete();
    started = null;
    try {
      if (wait != null) await wait;
      if (fail) {
        if (persistOnFailure) {
          value == null ? disk.remove(key) : disk[key] = value;
        }
        if (throwOnFailure) throw StateError('fixture private payload');
        return false;
      }
      value == null ? disk.remove(key) : disk[key] = value;
      if (key == 'seq.focus.days' && replaceAfterHistory != null) {
        replaceOnNextSessionRead = true;
      }
      return true;
    } finally {
      active--;
    }
  }
}

class _FocusServices extends Fake implements Services {
  _FocusServices(this.focus);
  @override
  final FocusRepo focus;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final throws in [false, true]) {
    for (final persisted in [false, true]) {
      test(
          'unconfirmed session blocks settlement and retries safely; throws=$throws persisted=$persisted',
          () async {
        final original = jsonEncode(_session(0));
        final prefs = _Prefs({_key: original})
          ..failNextSessionWrite = true
          ..throwOnFailure = throws
          ..persistOnFailure = persisted;
        final repo = FocusRepo(prefs)..load();
        final next = _session(1, expired: true);
        await expectLater(repo.saveSession(next), throwsStateError);
        final snapshot = repo.session;
        final stored = prefs.disk[_key];
        final interrupted = FocusRepo(_Prefs(Map.of(prefs.disk)))..load();
        expect(interrupted.session, persisted ? next : _session(0));
        expect(interrupted.days, isEmpty);
        await expectLater(
            repo.settleSession(snapshot, minutes: 25), throwsStateError);
        expect(prefs.disk[_key], stored);
        expect(prefs.disk['seq.focus.days'], isNull);
        expect(await repo.settleSession(snapshot, minutes: 25), isTrue);
        expect(repo.today.sessions, 1);
        expect(repo.today.minutes, 25);
        expect(prefs.disk[_key], isNull);
        final restarted = FocusRepo(_Prefs(Map.of(prefs.disk)))..load();
        expect(restarted.today.sessions, 1);
        expect(restarted.session, isNull);
      });
    }
  }

  test('unconfirmed cached session stays unconfirmed in another repository',
      () async {
    final initial = jsonEncode(_session(0));
    final prefs = _Prefs({_key: initial})..failNextSessionWrite = true;
    final first = FocusRepo(prefs)..load();
    await expectLater(
        first.saveSession(_session(1, expired: true)), throwsStateError);
    final second = FocusRepo(prefs)..load();
    final snapshot = second.session;
    await expectLater(
        second.settleSession(snapshot, minutes: 25), throwsStateError);
    expect(prefs.disk[_key], initial);
    expect(prefs.disk['seq.focus.days'], isNull);
    expect(await second.settleSession(snapshot, minutes: 25), isTrue);
    expect(second.today.sessions, 1);
  });

  test('repeated confirmation failure does not record or clear', () async {
    final initial = jsonEncode(_session(0));
    final prefs = _Prefs({_key: initial})..failNextSessionWrite = true;
    final repo = FocusRepo(prefs)..load();
    await expectLater(
        repo.saveSession(_session(1, expired: true)), throwsStateError);
    final snapshot = repo.session;
    await expectLater(
        repo.settleSession(snapshot, minutes: 25), throwsStateError);
    prefs.failNextSessionWrite = true;
    await expectLater(
        repo.settleSession(snapshot, minutes: 25), throwsStateError);
    expect(prefs.disk[_key], initial);
    expect(prefs.disk['seq.focus.days'], isNull);
    expect(await repo.settleSession(snapshot, minutes: 25), isTrue);
    expect(repo.today.sessions, 1);
  });

  test('replacement during confirmation remains saved and is not settled',
      () async {
    final prefs = _Prefs({_key: jsonEncode(_session(0))})
      ..failNextSessionWrite = true;
    final repo = FocusRepo(prefs)..load();
    await expectLater(
        repo.saveSession(_session(1, expired: true)), throwsStateError);
    final snapshot = repo.session;
    await expectLater(
        repo.settleSession(snapshot, minutes: 25), throwsStateError);
    final started = Completer<void>();
    final release = Completer<void>();
    prefs
      ..started = started
      ..barrier = release.future;
    final pending = repo.settleSession(snapshot, minutes: 25);
    await started.future;
    final replacement = _session(2);
    final newSave = FocusRepo(prefs).saveSession(replacement);
    release.complete();
    expect(await pending, isFalse);
    await newSave;
    expect(jsonDecode(prefs.disk[_key]! as String), replacement);
    expect(prefs.disk['seq.focus.days'], isNull);
  });

  testWidgets('live unconfirmed session can be explicitly retried',
      (tester) async {
    final prefs = _Prefs({_key: jsonEncode(_session(0))})
      ..failNextSessionWrite = true;
    final repo = FocusRepo(prefs)..load();
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    try {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ServicesScope(
                services: _FocusServices(repo), child: const FocusPage())),
      ));
      await tester.tap(find.text('继续'));
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      expect(errors, hasLength(2));
      expect(find.text('重试保存专注记录'), findsOneWidget);
      expect(prefs.disk['seq.focus.days'], isNull);
      await tester.tap(find.text('重试保存专注记录'));
      await tester.pump();
      await tester.pump();
      expect(repo.today.sessions, 1);
      expect(prefs.disk[_key], isNull);
      // Timer phase (the 短休息 stepper row may be off-screen).
      expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics &&
            (widget.properties.label ?? '').startsWith('短休息，剩余')),
        findsOneWidget,
      );
      expect(errors, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      FlutterError.onError = previous;
    }
  });

  test('settlement waits for its own pending session write', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    final prefs = _Prefs({_key: jsonEncode(_session(0))})
      ..started = started
      ..barrier = release.future;
    final repo = FocusRepo(prefs)..load();
    final write = repo.saveSession(_session(1, expired: true));
    await started.future;
    final pending = repo.settleSession(repo.session, minutes: 25);
    await Future<void>.delayed(Duration.zero);
    expect(prefs.disk['seq.focus.days'], isNull);
    release.complete();
    await write;
    expect(await pending, isTrue);
    expect(repo.today.sessions, 1);
    expect(prefs.disk[_key], isNull);
  });

  test('last-moment external session replacement cannot be cleared', () async {
    final replacement = jsonEncode(_session(3));
    final prefs = _Prefs({_key: jsonEncode(_session(0, expired: true))})
      ..replaceAfterHistory = replacement;
    final repo = FocusRepo(prefs)..load();
    await expectLater(
        repo.settleSession(repo.session, minutes: 25), throwsStateError);
    expect(prefs.disk[_key], replacement);
    expect(repo.today.sessions, 1);
  });

  for (final remove in [false, true]) {
    for (final throws in [false, true]) {
      test(
          '${remove ? 'clear' : 'save'} rejects ${throws ? 'exception' : 'false'} and can retry',
          () async {
        final original = jsonEncode(_session(0));
        final prefs = _Prefs({_key: original})
          ..failNextSessionWrite = true
          ..throwOnFailure = throws;
        final repo = FocusRepo(prefs)..loadSession();
        await expectLater(
            repo.saveSession(remove ? null : _session(1)),
            throwsA(isA<StateError>().having((e) => e.toString(),
                'safe message', isNot(contains('fixture private payload')))));
        expect(prefs.disk[_key], original);
        await repo.saveSession(_session(2));
        expect(jsonDecode(prefs.disk[_key]! as String), _session(2));
      });
    }
  }

  for (final firstFails in [false, true]) {
    test('ordered save/clear/save across instances; firstFails=$firstFails',
        () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final prefs = _Prefs({})
        ..started = started
        ..barrier = release.future
        ..failNextSessionWrite = firstFails;
      final firstRepo = FocusRepo(prefs);
      final secondRepo = FocusRepo(prefs);
      final first = firstRepo.saveSession(_session(1));
      final firstResult =
          firstFails ? expectLater(first, throwsStateError) : first;
      await started.future;
      final clear = secondRepo.saveSession(null);
      final input = _session(2);
      final last = firstRepo.saveSession(input);
      final latest = firstRepo.session;
      expect(latest, _session(2));
      input['cycle'] = 99;
      release.complete();
      await Future.wait([firstResult, clear, last]);
      expect(prefs.maxActive, 1);
      expect(jsonDecode(prefs.disk[_key]! as String), _session(2));
      expect(firstRepo.session, same(latest));
      expect(firstRepo.session, _session(2));
      final restored = FocusRepo(_Prefs(Map.of(prefs.disk)))..loadSession();
      expect(restored.session, _session(2));
    });
  }

  for (final path in ['start', 'finish', 'restore']) {
    testWidgets(
        '$path reports session write failure without an unhandled future',
        (tester) async {
      final initial = _session(0, expired: path == 'restore');
      if (path == 'start') initial['remainingMs'] = 60000;
      final prefs = _Prefs({_key: jsonEncode(initial)});
      final repo = FocusRepo(prefs)..load();
      final errors = <FlutterErrorDetails>[];
      final previous = FlutterError.onError;
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      FlutterError.onError = errors.add;
      try {
        if (path != 'finish') prefs.failNextSessionWrite = true;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: ServicesScope(
                services: _FocusServices(repo), child: const FocusPage()),
          ),
        ));
        if (path != 'restore') {
          await tester.tap(find.text('继续'));
          await tester.pump();
        }
        if (path == 'finish') {
          prefs.failNextSessionWrite = true;
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 250));
        }
        await tester.pump();
      } finally {
        FlutterError.onError = previous;
      }
      expect(errors, hasLength(1));
      expect(errors.single.library, 'sequetra.focus');
      expect(find.text('专注状态未能保存，退出后可能无法恢复。'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
