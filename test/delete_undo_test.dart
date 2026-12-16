import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/days_page.dart';
import 'package:xushi/pages/focus_page.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/pages/schedule_page.dart';
import 'package:xushi/pages/study_page.dart';
import 'package:xushi/pages/today_page.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';

Future<Services> _mount(WidgetTester tester, Widget page) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 900);
  addTearDown(tester.view.reset);
  final now = DateTime.now();
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': jsonEncode([
      ImportantDay(
        id: 'day-1',
        title: '妈妈生日',
        date: DateTime(now.year + 1, 1, 1),
      ).toJson(),
      ImportantDay(
        id: 'day-2',
        title: '考试日',
        date: DateTime(now.year + 1, 2, 1),
      ).toJson(),
    ]),
    'seq.days.seeded': true,
    'seq.study.v1': jsonEncode([
      StudyTask(id: 'task-1', title: '任务一').toJson(),
      StudyTask(id: 'task-2', title: '任务二').toJson(),
      StudyTask(id: 'task-3', title: '任务三').toJson(),
    ]),
    'seq.study.seeded': true,
    'seq.schedule.v1': jsonEncode([
      ScheduleEvent(
        id: 'event-1',
        title: '高等数学课',
        date: now,
        startMinutes: 9 * 60,
      ).toJson(),
    ]),
  });
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: SchemeFactory.themeData(
        SchemeFactory.generate(
          seedArgb: xushiDefaultSeed,
          brightness: Brightness.light,
          style: XushiColorStyle.tinted,
          pureBlack: false,
        ),
        null,
      ),
      home: Scaffold(
        body: ServicesScope(services: services, child: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return services;
}

Future<void> _tapDelete(WidgetTester tester, Finder card) async {
  final delete = find.descendant(of: card, matching: find.byTooltip('删除'));
  await tester.scrollUntilVisible(
    delete,
    160,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(delete);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('study delete shows 5s undo and restores original position', (
    tester,
  ) async {
    final services = await _mount(tester, StudyPage(onNewTask: () {}));
    await _tapDelete(tester, find.byKey(const ValueKey('task-2')));
    expect(services.study.items.map((t) => t.id), ['task-1', 'task-3']);
    expect(find.text('已删除「任务二」'), findsOneWidget);
    expect(find.text('撤销'), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.duration, const Duration(seconds: 5));

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(services.study.items.map((t) => t.id), [
      'task-1',
      'task-2',
      'task-3',
    ]);
    expect(find.byKey(const ValueKey('task-2')), findsOneWidget);
  });

  testWidgets('days delete undo restores the day', (tester) async {
    final services = await _mount(tester, const DaysPage());
    await _tapDelete(tester, find.byKey(const ValueKey('day-1')));
    expect(services.days.items.map((d) => d.id), ['day-2']);
    expect(find.text('已删除「妈妈生日」'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(services.days.items.map((d) => d.id), ['day-1', 'day-2']);
  });

  testWidgets('schedule delete undo restores the event', (tester) async {
    final services = await _mount(tester, const SchedulePage());
    await _tapDelete(tester, find.byKey(const ValueKey('event-1')));
    expect(services.schedule.items, isEmpty);
    expect(find.text('已删除「高等数学课」'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(services.schedule.items.map((e) => e.id), ['event-1']);
  });

  testWidgets('undo window expires after 5 seconds', (tester) async {
    final services = await _mount(tester, StudyPage(onNewTask: () {}));
    await _tapDelete(tester, find.byKey(const ValueKey('task-1')));
    expect(find.text('撤销'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('撤销'), findsNothing);
    expect(services.study.items.map((t) => t.id), ['task-2', 'task-3']);
  });

  test('validateTitle rejects empty and over-long titles', () {
    expect(
      validateTitle('  ', emptyMessage: '请输入', tooLongMessage: '太长'),
      '请输入',
    );
    expect(
      validateTitle(
        '字' * (kTitleMaxLength + 1),
        emptyMessage: '请输入',
        tooLongMessage: '太长',
      ),
      '太长',
    );
    expect(
      validateTitle('正常标题', emptyMessage: '请输入', tooLongMessage: '太长'),
      isNull,
    );
  });

  testWidgets('seed task copy points at the circle', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final services = await Services.load();
    addTearDown(() {
      services.days.dispose();
      services.study.dispose();
      services.schedule.dispose();
      services.focus.dispose();
    });
    expect(services.study.items.single.title, '示例任务：点圆圈完成它');
  });

  testWidgets('primary focus actions use vivid system blue', (tester) async {
    await _mount(tester, TodayPage(onGoTab: (_) {}));
    final todayButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '开始专注 25:00'),
    );
    expect(
      todayButton.style?.backgroundColor?.resolve({}),
      const Color(0xFF007AFF),
    );

    await _mount(tester, const FocusPage());
    final startButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '开始'),
    );
    expect(
      startButton.style?.backgroundColor?.resolve({}),
      const Color(0xFF007AFF),
    );
    // Tick dial replaces the thick grey progress ring.
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
