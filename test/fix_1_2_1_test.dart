import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/notifications.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/plan_page.dart';
import 'package:xushi/pages/study_page.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';

void _phone(WidgetTester tester, {Size size = const Size(600, 1200)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<Services> _services(List<StudyTask> tasks) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': jsonEncode(tasks.map((t) => t.toJson()).toList()),
    'seq.study.seeded': true,
  });
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  return services;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('appearance actually applies', () {
    test('every preset hue yields a distinct accent', () {
      final primaries = {
        for (final seed in xushiPresetColors)
          SchemeFactory.generate(
            seedArgb: seed,
            brightness: Brightness.light,
            style: XushiColorStyle.tinted,
            pureBlack: false,
          ).primary.toARGB32(),
      };
      expect(primaries.length, xushiPresetColors.length);
      expect(xushiPresetColorNames.length, xushiPresetColors.length);
    });

    test('dark accent is lighter than light accent for same seed', () {
      Color p(Brightness b) => SchemeFactory.generate(
        seedArgb: 0xFFAF52DE,
        brightness: b,
        style: XushiColorStyle.tinted,
        pureBlack: false,
      ).primary;
      expect(
        HSLColor.fromColor(p(Brightness.dark)).lightness,
        greaterThan(HSLColor.fromColor(p(Brightness.light)).lightness),
      );
    });
  });

  group('notifications', () {
    test('default off until user turns it on', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await NotificationService.instance.isEnabled(), isFalse);
      SharedPreferences.setMockInitialValues({
        NotificationService.enabledKey: true,
      });
      expect(await NotificationService.instance.isEnabled(), isTrue);
    });
  });

  group('study activity / heatmap data', () {
    test('completedAt stamps on done transition and clears on undo', () async {
      SharedPreferences.setMockInitialValues({
        'seq.study.v1': '[]',
        'seq.study.seeded': true,
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = StudyRepo(prefs)..load();
      addTearDown(repo.dispose);
      final task = StudyTask(title: '背单词');
      await repo.add(task);
      expect(repo.items.single.completedAt, isNull);
      final draft = StudyTask.fromJson(repo.items.single.toJson())..done = true;
      await repo.update(draft);
      expect(repo.items.single.completedAt, isNotNull);
      final today = ReviewPlan.dayOf(DateTime.now());
      expect(repo.activityByDay()[today], 1);
      final undo = StudyTask.fromJson(repo.items.single.toJson())..done = false;
      await repo.update(undo);
      expect(repo.items.single.completedAt, isNull);
      expect(repo.activityByDay()[today] ?? 0, 0);
    });

    test('old JSON without completedAt still decodes', () {
      final task = StudyTask.fromJson({
        'id': 'a',
        'title': '旧任务',
        'done': true,
      });
      expect(task.completedAt, isNull);
      expect(task.done, isTrue);
    });
  });

  testWidgets('study page guides: next step, entries, heatmap', (tester) async {
    _phone(tester);
    final services = await _services([StudyTask(title: '完成阅读练习')]);
    StudyKind? created;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServicesScope(
            services: services,
            child: StudyPage(
              onNewTask: () {},
              onNewEntry: (kind) => created = kind,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('今天先做这件'), findsOneWidget);
    expect(find.textContaining('完成「完成阅读练习」'), findsOneWidget);
    expect(find.text('词间小记'), findsWidgets);
    expect(find.text('今日手记'), findsOneWidget);
    expect(find.text('学习热力图'), findsOneWidget);
    await tester.tap(find.text('今日手记'));
    expect(created, StudyKind.journal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('due review wins the next-step card and section shows', (
    tester,
  ) async {
    _phone(tester);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final services = await _services([
      StudyTask(
        title: '核心词 20 个',
        kind: StudyKind.words,
        content: 'abandon - 放弃',
        review: ReviewPlan.start(yesterday),
        createdAt: yesterday,
      ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServicesScope(
            services: services,
            child: StudyPage(onNewTask: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('先复习'), findsOneWidget);
    expect(find.text('待复习'), findsOneWidget);
    expect(find.text('记住了'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plan segment switch: days header row is not clipped', (
    tester,
  ) async {
    _phone(tester, size: const Size(400, 800));
    final services = await _services([
      for (var i = 0; i < 12; i++) StudyTask(title: '任务 $i'),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ServicesScope(
            services: services,
            child: PlanPage(onNewTask: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Scroll the study list down, then switch to 重要日: the days
    // header row must start fully below the segmented control, not
    // inherit the study scroll offset half-clipped.
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重要日'));
    await tester.pumpAndSettle();
    final segmentedBottom = tester.getRect(find.text('重要日')).bottom;
    final header = find.text('添加生日、纪念日或节日。');
    expect(header, findsOneWidget);
    expect(tester.getRect(header).top, greaterThanOrEqualTo(segmentedBottom));
    expect(find.byTooltip('新建重要日'), findsOneWidget);
    final addRect = tester.getRect(find.byTooltip('新建重要日'));
    expect(addRect.top, greaterThanOrEqualTo(segmentedBottom));
    expect(tester.takeException(), isNull);
  });
}
