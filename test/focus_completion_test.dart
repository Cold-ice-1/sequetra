import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

class _DelayedFocusRepo extends FocusRepo {
  _DelayedFocusRepo(super.prefs, {this.delayHistory = true});

  final bool delayHistory;
  bool _holdClear = true;
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> recordSession(int minutes) async {
    if (delayHistory) {
      started.complete();
      await release.future;
    }
    await super.recordSession(minutes);
  }

  @override
  Future<void> saveSession(Map<String, dynamic>? next) async {
    final hold = !delayHistory && next == null && _holdClear;
    if (hold) _holdClear = false;
    await super.saveSession(next);
    if (hold) {
      started.complete();
      await release.future;
    }
  }
}

class _FocusServices extends Fake implements Services {
  _FocusServices(this.focus);

  @override
  final FocusRepo focus;
}

Future<void> _showFocus(WidgetTester tester, Services services) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServicesScope(services: services, child: const FocusPage()),
        ),
      ),
    );

Future<void> _completeFocus(WidgetTester tester) async {
  await tester.tap(find.text('继续'));
  // The timer uses wall-clock time, which tester.pump does not advance.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode({
        'phase': 0,
        'running': false,
        'endAtMs': null,
        'remainingMs': 1,
        'cycle': 0,
      }),
    });
  });

  testWidgets('normal completion is not recorded again after reopening', (
    tester,
  ) async {
    final services = await Services.load();
    await _showFocus(tester, services);
    await _completeFocus(tester);

    expect(services.focus.today.sessions, 1);
    expect(services.focus.today.minutes, 25);
    expect(services.focus.session, isNull);
    expect(find.text('短休息'), findsWidgets);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seq.focus.session'), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    final restored = await Services.load();
    await _showFocus(tester, restored);
    await tester.pump();
    expect(restored.focus.today.sessions, 1);
    expect(restored.focus.today.minutes, 25);
    expect(restored.focus.session, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completion clears its session even after the page is disposed', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final repo = _DelayedFocusRepo(prefs)..load();
    await _showFocus(tester, _FocusServices(repo));
    await _completeFocus(tester);
    expect(repo.started.isCompleted, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    repo.release.complete();
    await tester.pump();
    expect(repo.today.sessions, 1);
    expect(repo.today.minutes, 25);
    expect(repo.session, isNull);
    expect(prefs.getString('seq.focus.session'), isNull);
    expect(tester.takeException(), isNull);
  });

  for (final delayHistory in [true, false]) {
    testWidgets(
      'new session survives pending ${delayHistory ? 'history' : 'clear'}',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();
        final repo = _DelayedFocusRepo(prefs, delayHistory: delayHistory)
          ..load();
        await _showFocus(tester, _FocusServices(repo));
        await _completeFocus(tester);
        expect(repo.started.isCompleted, isTrue);

        await tester.tap(find.text('重置'));
        await tester.pump();
        await tester.tap(find.text('开始'));
        await tester.pump();
        final next = repo.session;
        expect(next?['running'], isTrue);
        expect(next?['remainingMs'], 25 * 60000);

        repo.release.complete();
        await tester.pump();
        expect(repo.today.sessions, 1);
        expect(repo.session, same(next));
        expect(jsonDecode(prefs.getString('seq.focus.session')!), next);
        expect(find.byIcon(CupertinoIcons.pause), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
