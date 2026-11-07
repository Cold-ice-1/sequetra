import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

const _historyKey = 'seq.focus.days';
const _sessionKey = 'seq.focus.session';

class _Prefs extends Fake implements SharedPreferences {
  _Prefs(this.failedKey)
      : disk = {
          _sessionKey: jsonEncode({
            'phase': 0,
            'running': true,
            'endAtMs': 1,
            'remainingMs': 0,
            'cycle': 2,
          }),
        } {
    cache.addAll(disk);
  }

  final String failedKey;
  final Map<String, Object> disk;
  final Map<String, Object> cache = {};
  final List<String> writes = [];
  int failuresRemaining = 1;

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
    if (key == failedKey && failuresRemaining > 0) {
      failuresRemaining--;
      return false;
    }
    value == null ? disk.remove(key) : disk[key] = value;
    return true;
  }
}

class _Services extends Fake implements Services {
  _Services(this.focus);
  @override
  final FocusRepo focus;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final failedKey in [_historyKey, _sessionKey]) {
    testWidgets('restore $failedKey failure can be retried on the page',
        (tester) async {
      final prefs = _Prefs(failedKey);
      final repo = FocusRepo(prefs)..load();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ServicesScope(
              services: _Services(repo), child: const FocusPage()),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isStateError);
      expect(find.text('专注记录尚未完成保存，请重试。'), findsOneWidget);
      expect(find.text('重试保存专注记录'), findsOneWidget);

      final retryPoint = tester.getCenter(find.text('重试保存专注记录'));
      await tester.tapAt(retryPoint);
      await tester.tapAt(retryPoint);
      await tester.pump();
      await tester.pump();

      expect(find.text('重试保存专注记录'), findsNothing);
      expect(repo.today.sessions, 1);
      expect(repo.today.minutes, 25);
      expect(prefs.writes.where((key) => key == _historyKey),
          hasLength(failedKey == _historyKey ? 2 : 1));
      expect(prefs.disk[_sessionKey], isNull);
      expect(find.text('短休息'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('reset dismisses stale $failedKey retry', (tester) async {
      final prefs = _Prefs(failedKey);
      final repo = FocusRepo(prefs)..load();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ServicesScope(
              services: _Services(repo), child: const FocusPage()),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isStateError);
      expect(find.text('重试保存专注记录'), findsOneWidget);
      await tester.tap(find.text('重置'));
      await tester.pump();
      expect(find.text('重试保存专注记录'), findsNothing);
      expect(repo.session, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('repeated $failedKey failure keeps retry available',
        (tester) async {
      final prefs = _Prefs(failedKey)..failuresRemaining = 2;
      final repo = FocusRepo(prefs)..load();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ServicesScope(
              services: _Services(repo), child: const FocusPage()),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isStateError);
      await tester.tap(find.text('重试保存专注记录'));
      await tester.pump();
      expect(tester.takeException(), isStateError);
      expect(find.text('重试保存专注记录'), findsOneWidget);
      await tester.tap(find.text('重试保存专注记录'));
      await tester.pump();
      await tester.pump();
      expect(repo.today.sessions, 1);
      expect(repo.today.minutes, 25);
      expect(prefs.disk[_sessionKey], isNull);
      expect(find.text('重试保存专注记录'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('retry cannot overwrite another repository session',
        (tester) async {
      final prefs = _Prefs(failedKey);
      final repo = FocusRepo(prefs)..load();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ServicesScope(
              services: _Services(repo), child: const FocusPage()),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isStateError);
      final replacement = {
        'phase': 0,
        'running': false,
        'endAtMs': null,
        'remainingMs': 5000,
        'cycle': 3,
      };
      await FocusRepo(prefs).saveSession(replacement);
      final saved = prefs.disk[_sessionKey];
      final count = prefs.writes.length;
      await tester.tap(find.text('重试保存专注记录'));
      await tester.pump();
      expect(prefs.disk[_sessionKey], saved);
      expect(prefs.writes, hasLength(count));
      expect(find.text('重试保存专注记录'), findsNothing);
      expect(find.text('专注状态已更新，请重新打开页面。'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
