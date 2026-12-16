import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/focus_settlement_journal.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('startup replays an interrupted settlement once and advances',
      (tester) async {
    final session = jsonEncode({
      'phase': 0,
      'running': true,
      'endAtMs': 1,
      'remainingMs': 0,
      'cycle': 0,
    });
    final journal = FocusSettlementJournal.prepare(
        session: session,
        before: null,
        day: FocusRepo.keyOf(DateTime.now()),
        minutes: 25);
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': session,
      'seq.focus.settlement.v1': journal.encode(),
    });
    final services = await Services.load();
    expect(services.focus.today.sessions, 1);
    // Startup now also settles the expired session itself (tab pages
    // build lazily), so it is already cleared — still counted once.
    expect(services.focus.session, isNull);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServicesScope(services: services, child: const FocusPage()),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(services.focus.today.sessions, 1);
    expect(services.focus.today.minutes, 25);
    expect(services.focus.session, isNull);
    expect(find.text('短休息'), findsWidgets);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seq.focus.settlement.v1'), isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('startup recovers completed history after the session was replaced',
      () async {
    final old = jsonEncode({'phase': 0, 'running': true, 'cycle': 0});
    final journal = FocusSettlementJournal.prepare(
            session: old,
            before: null,
            day: FocusRepo.keyOf(DateTime.now()),
            minutes: 25)
        .markSuperseded()
        .confirmReplacement(null);
    SharedPreferences.setMockInitialValues({
      'seq.focus.settlement.v1': journal.encode(),
    });
    final services = await Services.load();
    expect(services.focus.today.sessions, 1);
    expect(services.focus.today.minutes, 25);
    expect(services.focus.session, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seq.focus.settlement.v1'), isNull);
  });

  testWidgets('ambiguous focus recovery keeps the rest of the app available',
      (tester) async {
    final session = jsonEncode({
      'phase': 0,
      'running': true,
      'endAtMs': 1,
      'remainingMs': 0,
      'cycle': 0,
    });
    final journal = FocusSettlementJournal.prepare(
            session: session,
            before: null,
            day: FocusRepo.keyOf(DateTime.now()),
            minutes: 25)
        .markSuperseded();
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': session,
      'seq.focus.days': journal.after,
      'seq.focus.settlement.v1': journal.encode(),
    });
    final services = await Services.load();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServicesScope(services: services, child: const FocusPage()),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isStateError);
    expect(find.text('专注记录待恢复，原始数据已保留，请勿重置。'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seq.focus.session'), session);
    expect(prefs.getString('seq.focus.settlement.v1'), journal.encode());
    expect(services.focus.today.sessions, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('focus repo: session persists across instances; cycles guarded',
      () async {
    SharedPreferences.setMockInitialValues({
      'seq.focus.cycles': 0, // corrupt value must not divide by zero
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = FocusRepo(prefs)..load();
    expect(repo.effectiveCycles, 1);
    await repo.saveSession({
      'phase': 0,
      'running': true,
      'endAtMs': 123,
      'remainingMs': 60000,
      'cycle': 2,
    });
    final repo2 = FocusRepo(prefs)..load();
    expect(repo2.session?['cycle'], 2);
    expect(repo2.session?['running'], true);
    await repo2.saveSession(null);
    final repo3 = FocusRepo(prefs)..load();
    expect(repo3.session, isNull);
  });

  testWidgets('focus page settles a session that ended while away',
      (tester) async {
    final past = DateTime.now().subtract(const Duration(minutes: 3));
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode({
        'phase': 0,
        'running': true,
        'endAtMs': past.millisecondsSinceEpoch,
        'remainingMs': 0,
        'cycle': 0,
      }),
    });
    final services = await Services.load();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServicesScope(services: services, child: const FocusPage()),
      ),
    ));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    // The finished focus block was recorded and the page advanced
    // to the short-break phase instead of losing the session.
    expect(services.focus.today.sessions, 1);
    expect(services.focus.today.minutes, services.focus.focusMinutes);
    expect(find.text('短休息'), findsWidgets);
    expect(services.focus.session, isNull);
  });

  testWidgets('focus page resumes a paused session with its remaining time',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'seq.focus.session': jsonEncode({
        'phase': 0,
        'running': false,
        'endAtMs': null,
        'remainingMs': 10 * 60 * 1000,
        'cycle': 1,
      }),
    });
    final services = await Services.load();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ServicesScope(services: services, child: const FocusPage()),
      ),
    ));
    await tester.pump();
    expect(find.text('10:00'), findsOneWidget);
  });
}
