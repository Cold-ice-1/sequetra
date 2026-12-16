import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/days_page.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/pages/schedule_page.dart';
import 'package:xushi/pages/study_page.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

void _phone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
}

Future<void> _keyboard(WidgetTester tester, double height) async {
  tester.view.viewInsets = FakeViewPadding(bottom: height);
  tester.view.padding = FakeViewPadding(top: 24, bottom: height == 0 ? 24 : 0);
  await tester.pumpAndSettle();
}

Future<SharedPreferences> _showPage(
  WidgetTester tester,
  Widget page, {
  Map<String, Object> initialValues = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': '[]',
    'seq.study.seeded': true,
    ...initialValues,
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
      home: Scaffold(
        body: ServicesScope(services: services, child: page),
      ),
    ),
  );
  return SharedPreferences.getInstance();
}

Future<void> _saveAboveKeyboard(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  final save = find.ancestor(
    of: find.text('保存'),
    matching: find.byWidgetPredicate(
      (w) => w is ButtonStyleButton || w is LiquidGlassButton,
    ),
  );
  await tester.scrollUntilVisible(
    save,
    100,
    scrollable: find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  expect(tester.getRect(save).bottom, lessThanOrEqualTo(568 - 280));
  expect(save.hitTestable(), findsOneWidget);
  await tester.tap(save);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'important-day editor saves above the keyboard on a small phone',
    (tester) async {
      _phone(tester);
      final prefs = await _showPage(tester, const DaysPage());
      await tester.tap(find.byTooltip('新建重要日'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '测试纪念日');
      await _keyboard(tester, 280);
      await _saveAboveKeyboard(tester);
      await _keyboard(tester, 0);
      final reloaded = DaysRepo(prefs)..load();
      addTearDown(reloaded.dispose);
      expect(reloaded.items.single.title, '测试纪念日');
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'schedule editor saves title and note while the keyboard is open',
    (tester) async {
      _phone(tester);
      final prefs = await _showPage(tester, const SchedulePage());
      // Add lives in the shell's fixed header (1.3.0); standalone
      // page tests drive the same entry the header calls.
      tester.state<SchedulePageState>(find.byType(SchedulePage)).openNewEvent();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '复习课程');
      await tester.enterText(find.byType(TextField).last, '带上笔记');
      await _keyboard(tester, 280);
      await _saveAboveKeyboard(tester);
      await _keyboard(tester, 0);
      final reloaded = ScheduleRepo(prefs)..load();
      addTearDown(reloaded.dispose);
      expect(reloaded.items.single.title, '复习课程');
      expect(reloaded.items.single.note, '带上笔记');
      expect(reloaded.items.single.startMinutes, 9 * 60);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'task editing preserves cancellation, subtasks and existing identity',
    (tester) async {
      _phone(tester);
      final task = StudyTask(
        id: 'editor-fixture',
        title: '原任务',
        subtasks: [
          SubTask(title: '已经完成', done: true),
          SubTask(title: '继续学习'),
        ],
      );
      final prefs = await _showPage(
        tester,
        StudyPage(onNewTask: () {}),
        initialValues: {
          'seq.study.v1': jsonEncode([task.toJson()]),
        },
      );
      final edit = find.byTooltip('编辑');
      // Study page now leads with next-step/entries/heatmap, so the
      // task row starts below the fold.
      await tester.scrollUntilVisible(
        edit,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      final originalJson = prefs.getString('seq.study.v1');
      await tester.enterText(find.byType(TextField).first, '取消的修改');
      await _keyboard(tester, 280);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _keyboard(tester, 0);
      expect(prefs.getString('seq.study.v1'), originalJson);
      await tester.scrollUntilVisible(
        edit,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '原任务',
      );
      await tester.enterText(find.byType(TextField).first, '更新任务');
      await _keyboard(tester, 280);
      await _saveAboveKeyboard(tester);
      await _keyboard(tester, 0);
      final reloaded = StudyRepo(prefs)..load();
      addTearDown(reloaded.dispose);
      final saved = reloaded.items.single;
      expect(saved.id, task.id);
      expect(saved.title, '更新任务');
      expect(saved.subtasks.map((s) => s.title), ['已经完成', '继续学习']);
      expect(saved.subtasks.map((s) => s.done), [true, false]);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('large-text editor survives keyboard changes in $mode theme', (
      tester,
    ) async {
      _phone(tester);
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: SchemeFactory.themeData(scheme, 'serif'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () async {
                    result = await showEditorSheet<String>(
                      context,
                      Builder(
                        builder: (context) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('编辑说明与详细内容'),
                              const TextField(),
                              Text('可滚动的编辑说明。\n' * 10),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(context, 'saved'),
                                child: const Text('保存'),
                              ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  child: const Text('打开'),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '保留输入');
      await _keyboard(tester, 280);
      expect(tester.takeException(), isNull);
      await _keyboard(tester, 0);
      expect(tester.takeException(), isNull);
      expect(find.text('保留输入'), findsOneWidget);
      final fieldContext = tester.element(find.byType(TextField));
      expect(Theme.of(fieldContext).colorScheme, scheme);
      expect(Theme.of(fieldContext).textTheme.bodyMedium?.fontFamily, 'serif');
      expect(
        tester.getRect(find.byType(SingleChildScrollView)).top,
        greaterThanOrEqualTo(24),
      );
      await _keyboard(tester, 280);
      await _saveAboveKeyboard(tester);
      expect(result, 'saved');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('short editor respects landscape cutouts and cancellation', (
    tester,
  ) async {
    _phone(tester);
    tester.view.physicalSize = const Size(640, 360);
    tester.view.viewPadding = const FakeViewPadding(
      top: 24,
      bottom: 24,
      left: 32,
      right: 16,
    );
    tester.view.padding = const FakeViewPadding(
      top: 24,
      bottom: 24,
      left: 32,
      right: 16,
    );
    String? result = 'pending';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  result = await showEditorSheet<String>(
                    context,
                    Column(
                      key: const Key('short-editor'),
                      mainAxisSize: MainAxisSize.min,
                      children: const [Text('简短编辑内容'), TextField()],
                    ),
                  );
                },
                child: const Text('打开'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final content = tester.getRect(find.byKey(const Key('short-editor')));
    expect(content.left, greaterThanOrEqualTo(32));
    expect(content.right, lessThanOrEqualTo(640 - 16));
    expect(content.bottom, lessThanOrEqualTo(360 - 24));
    expect(
      content.top,
      lessThan(360 / 2),
      reason: 'All add windows open at the unified near-full height.',
    );
    await tester.tapAt(const Offset(320, 8));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
