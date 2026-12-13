import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

const _historyKey = 'seq.focus.days';
const _sessionKey = 'seq.focus.session';
const _journalKey = 'seq.focus.settlement.v1';

Map<String, dynamic> _session() => {
  'phase': 0,
  'running': true,
  'endAtMs': 1,
  'remainingMs': 0,
  'cycle': 2,
};

// The plugin mutates its cache before a platform write is acknowledged.
class _Prefs extends Fake implements SharedPreferences {
  _Prefs()
    : cache = {_sessionKey: jsonEncode(_session())},
      disk = {_sessionKey: jsonEncode(_session())};

  final Map<String, Object> cache;
  final Map<String, Object> disk;
  final writes = <String>[];
  bool failClear = true;
  bool throwOnFailure = false;
  Completer<void>? clearStarted;
  Completer<void>? clearRelease;

  @override
  String? getString(String key) => cache[key] as String?;
  @override
  int? getInt(String key) => cache[key] as int?;
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> remove(String key) => _write(key, null);

  Future<bool> _write(String key, Object? value) async {
    value == null ? cache.remove(key) : cache[key] = value;
    writes.add(key);
    if (key == _sessionKey && value == null) {
      final fail = failClear;
      failClear = false;
      final release = clearRelease;
      clearRelease = null;
      clearStarted?.complete();
      clearStarted = null;
      if (release != null) await release.future;
      if (fail && throwOnFailure) throw StateError('Clear unavailable');
      if (fail) return false;
    }
    value == null ? disk.remove(key) : disk[key] = value;
    return true;
  }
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

  for (final throws in [false, true]) {
    test(
      'clear ${throws ? 'exception' : 'false'} retries without recording again',
      () async {
        final prefs = _Prefs()..throwOnFailure = throws;
        final repo = FocusRepo(prefs)..load();
        final snapshot = repo.session;
        await expectLater(
          repo.settleSession(snapshot, minutes: 25),
          throwsStateError,
        );
        expect(repo.session, isNull);
        expect(prefs.cache[_sessionKey], isNull);
        expect(prefs.disk[_sessionKey], isNotNull);
        expect(repo.today.sessions, 1);
        expect(repo.pendingSettlementSession, same(snapshot));

        expect(await repo.settleSession(snapshot, minutes: 25), isTrue);
        expect(await repo.settleSession(snapshot, minutes: 25), isFalse);
        expect(repo.today.sessions, 1);
        expect(repo.today.minutes, 25);
        expect(prefs.disk[_sessionKey], isNull);
        expect(repo.pendingSettlementSession, isNull);
        expect(prefs.writes.where((key) => key != _journalKey), [
          _historyKey,
          _sessionKey,
          _sessionKey,
        ]);
      },
    );
  }

  test('concurrent retries share one clear', () async {
    final prefs = _Prefs();
    final repo = FocusRepo(prefs)..load();
    final snapshot = repo.session;
    await expectLater(
      repo.settleSession(snapshot, minutes: 25),
      throwsStateError,
    );
    final started = Completer<void>();
    final release = Completer<void>();
    prefs
      ..clearStarted = started
      ..clearRelease = release;
    final first = repo.settleSession(snapshot, minutes: 25);
    final second = repo.settleSession(snapshot, minutes: 25);
    try {
      await started.future;
      expect(prefs.writes.where((key) => key != _journalKey), [
        _historyKey,
        _sessionKey,
        _sessionKey,
      ]);
    } finally {
      release.complete();
    }
    expect(await Future.wait([first, second]), [true, true]);
    expect(repo.today.sessions, 1);
    expect(repo.pendingSettlementSession, isNull);
  });

  for (final action in [
    'new session',
    'reset',
    'reload',
    'another repository',
  ]) {
    test('$action invalidates an old clear retry', () async {
      final prefs = _Prefs();
      final repo = FocusRepo(prefs)..load();
      final snapshot = repo.session;
      await expectLater(
        repo.settleSession(snapshot, minutes: 25),
        throwsStateError,
      );
      switch (action) {
        case 'new session':
          await repo.saveSession(_session());
        case 'reset':
          await repo.saveSession(null);
        case 'reload':
          repo.loadSession();
        case 'another repository':
          await (FocusRepo(prefs)..load()).saveSession(_session());
      }
      final saved = Map.of(prefs.disk);
      final writes = List.of(prefs.writes);
      expect(repo.pendingSettlementSession, isNull);
      expect(await repo.settleSession(snapshot, minutes: 25), isFalse);
      expect(prefs.disk, saved);
      expect(prefs.writes, writes);
      expect(repo.today.sessions, 1);
    });
  }

  for (final restart in [false, true]) {
    testWidgets('remount retries clear; restart=$restart', (tester) async {
      final prefs = _Prefs();
      final repo = FocusRepo(prefs)..load();
      await _showFocus(tester, repo);
      await tester.pump();
      expect(tester.takeException(), isStateError);
      expect(repo.session, isNull);
      expect(repo.pendingSettlementSession, isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());

      final release = Completer<void>();
      prefs.clearRelease = release;
      Map<String, dynamic>? next;
      try {
        await _showFocus(tester, repo);
        await tester.pump();
        expect(prefs.writes.where((key) => key != _journalKey), [
          _historyKey,
          _sessionKey,
          _sessionKey,
        ]);
        if (restart) {
          await tester.tap(find.text('重置'));
          await tester.pump();
          await tester.tap(find.text('开始'));
          await tester.pump();
          next = repo.session;
        }
      } finally {
        release.complete();
        await tester.pump();
        // The clear retry skips history notifications; render the frame queued
        // by the page's completion callback after storage has finished.
        await tester.pump();
      }

      expect(repo.today.sessions, 1);
      expect(prefs.writes.where((key) => key == _historyKey), hasLength(1));
      expect(repo.pendingSettlementSession, isNull);
      if (restart) {
        expect(next?['running'], isTrue);
        expect(repo.session, same(next));
        expect(jsonDecode(prefs.disk[_sessionKey]! as String), next);
        expect(find.byIcon(CupertinoIcons.pause), findsOneWidget);
      } else {
        expect(repo.session, isNull);
        expect(prefs.disk[_sessionKey], isNull);
        // Timer phase (the 短休息 stepper row may be off-screen).
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                (widget.properties.label ?? '').startsWith('短休息，剩余'),
          ),
          findsOneWidget,
        );
        expect(find.text('05:00'), findsOneWidget);
        expect(find.text('3 / 4'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
