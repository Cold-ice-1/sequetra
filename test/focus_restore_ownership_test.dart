import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

class _RestoringRepo extends FocusRepo {
  _RestoringRepo(super.prefs, {required this.delayHistory});

  final bool delayHistory;
  final release = Completer<void>();
  bool waiting = false;
  int clears = 0;

  @override
  Future<void> recordSession(int minutes) async {
    if (delayHistory) {
      waiting = true;
      await release.future;
    }
    await super.recordSession(minutes);
  }

  @override
  Future<void> saveSession(Map<String, dynamic>? next) async {
    final hold = !delayHistory && next == null && clears == 0;
    if (next == null) clears++;
    await super.saveSession(next);
    if (hold) {
      waiting = true;
      await release.future;
    }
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

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode({
        'phase': 0,
        'running': true,
        'endAtMs': DateTime.now()
            .subtract(const Duration(minutes: 1))
            .millisecondsSinceEpoch,
        'remainingMs': 0,
        'cycle': 2,
      }),
    });
  });

  for (final delayHistory in [true, false]) {
    final stage = delayHistory ? 'history' : 'clear';
    for (final action in ['restart', 'reset', 'switch phase']) {
      testWidgets('$action survives pending restore $stage', (tester) async {
        final prefs = await SharedPreferences.getInstance();
        final repo = _RestoringRepo(prefs, delayHistory: delayHistory)..load();
        Map<String, dynamic>? next;
        String? saved;
        String? cycle;
        try {
          await _showFocus(tester, repo);
          await tester.pump();
          expect(repo.waiting, isTrue);
          await tester.tap(
            find.text(action == 'switch phase' ? '长休 15' : '重置'),
          );
          await tester.pump();
          if (action == 'restart') {
            await tester.tap(find.text('开始'));
            await tester.pump();
          }
          next = repo.session;
          saved = prefs.getString('seq.focus.session');
          cycle = tester.widget<Text>(find.textContaining(' / ')).data;
        } finally {
          // Always release pending work, including on an assertion failure.
          repo.release.complete();
          await tester.pump();
        }

        expect(repo.today.sessions, 1);
        expect(repo.today.minutes, 25);
        expect(repo.session, same(next));
        expect(prefs.getString('seq.focus.session'), saved);
        expect(find.text(cycle!), findsOneWidget);
        if (action == 'restart') {
          expect(next?['running'], isTrue);
          expect(find.byIcon(CupertinoIcons.pause), findsOneWidget);
        } else {
          expect(repo.session, isNull);
          expect(
            find.text(action == 'reset' ? '25:00' : '15:00'),
            findsOneWidget,
          );
          expect(find.text('准备开始'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('disposed restore still finishes pending $stage once', (
      tester,
    ) async {
      final prefs = await SharedPreferences.getInstance();
      final repo = _RestoringRepo(prefs, delayHistory: delayHistory)..load();
      try {
        await _showFocus(tester, repo);
        await tester.pump();
        expect(repo.waiting, isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        repo.release.complete();
        await tester.pump();
      }

      final reloaded = FocusRepo(prefs)..load();
      expect(reloaded.today.sessions, 1);
      expect(reloaded.today.minutes, 25);
      expect(reloaded.session, isNull);
      expect(repo.clears, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
