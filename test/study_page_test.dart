import 'dart:convert';
import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/pages/study_page.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

void _phone(WidgetTester tester, {Size size = const Size(600, 1200)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<void> _mountStudy(
  WidgetTester tester, {
  double textScale = 1,
  ThemeData? theme,
  VoidCallback? onNewTask,
}) async {
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: ServicesScope(
          services: services,
          child: StudyPage(onNewTask: onNewTask ?? () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<SharedPreferences> _showStudy(
  WidgetTester tester,
  List<StudyTask> tasks, {
  String goal = '本学期学习目标',
  double textScale = 1,
  ThemeData? theme,
  VoidCallback? onNewTask,
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': jsonEncode(tasks.map((task) => task.toJson()).toList()),
    'seq.study.seeded': true,
    'seq.study.goal': goal,
  });
  await _mountStudy(
    tester,
    textScale: textScale,
    theme: theme,
    onNewTask: onNewTask,
  );
  return SharedPreferences.getInstance();
}

StudyRepo _reload(SharedPreferences prefs) {
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

Finder _row(String id) => find.byKey(ValueKey(id));

Finder _rowText(String id, String text) =>
    find.descendant(of: _row(id), matching: find.text(text));

Finder _action(String id, String tooltip) =>
    find.descendant(of: _row(id), matching: find.byTooltip(tooltip));

Finder _control(String id, String title) => find.ancestor(
  of: _rowText(id, title),
  matching: find.byType(CheckboxListTile),
);

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.35);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

void _expectProgress(
  WidgetTester tester,
  double progress,
  int done,
  int total,
) {
  final indicator = tester.widget<LinearProgressIndicator>(
    find.byType(LinearProgressIndicator),
  );
  expect(indicator.value, progress);
  expect(indicator.semanticsLabel, '学习总进度');
  expect(find.text('已完成 $done / $total 个任务'), findsOneWidget);
}

void _expectChecked(
  WidgetTester tester,
  String id,
  String title,
  bool checked,
) {
  // CheckboxListTile merges its title and checkbox for the platform semantics.
  final data = tester.getSemantics(_control(id, title)).getSemanticsData();
  expect(data.label, title);
  expect(
    data.flagsCollection.isChecked,
    checked ? CheckedState.isTrue : CheckedState.isFalse,
  );
}

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

void main() {
  testWidgets(
    'small phone keeps long study cards reachable at twice text size',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      const goal = '本学期坚持每天学习并认真完成所有课程和阅读计划让每一次努力都有清晰的方向';
      final task = StudyTask(
        id: 'long-study-task',
        title: '完成本学期所有需要认真整理和反复复习的课程笔记并写下自己的学习收获',
        due: DateTime(2020, 1, 1),
        repeatLabel: '每周固定安排复习并逐步完成学习计划',
        subtasks: [
          SubTask(title: '阅读课本并整理这一章节所有重要概念和需要继续思考的问题'),
          SubTask(title: '复习已经整理完成的笔记并检查自己是否真正理解', done: true),
        ],
      );
      await _showStudy(tester, [task], goal: goal, textScale: 2);
      expect(tester.takeException(), isNull);
      await _reach(tester, find.byTooltip('编辑目标'));
      await _reach(tester, find.text(goal));
      await _reach(tester, find.byType(LinearProgressIndicator));
      await _reach(tester, _rowText(task.id, task.title));
      _expectChecked(tester, task.id, task.title, false);
      for (final text in [
        '已逾期',
        '截止 ${fmtDate(task.due!)}',
        task.repeatLabel!,
        ...task.subtasks.map((sub) => sub.title),
      ]) {
        await _reach(tester, _rowText(task.id, text));
      }
      await _reach(tester, _action(task.id, '编辑'));
      await _reach(tester, _action(task.id, '删除'));
    },
  );

  testWidgets(
    'completion stays independent, persists and restores overdue state',
    (tester) async {
      _phone(tester);
      final task = StudyTask(
        id: 'task-to-complete',
        title: '复习课程',
        due: DateTime(2020, 1, 1),
        repeatLabel: '每周',
        subtasks: [
          SubTask(title: '阅读章节'),
          SubTask(title: '整理笔记', done: true),
        ],
      );
      final kept = StudyTask(id: 'already-done', title: '已完成的其他任务', done: true);
      final prefs = await _showStudy(tester, [task, kept]);
      _expectProgress(tester, 0.5, 1, 2);
      expect(_rowText(task.id, '已逾期'), findsOneWidget);
      expect(_rowText(task.id, '子任务 1 / 2'), findsOneWidget);

      Future<StudyTask> toggle(String title) async {
        await tester.ensureVisible(_rowText(task.id, title));
        await tester.pumpAndSettle();
        await tester.tap(_rowText(task.id, title));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final saved = _reload(prefs);
        expect(saved.items.last.toJson(), kept.toJson());
        return saved.items.first;
      }

      var saved = await toggle(task.title);
      expect(saved.done, isTrue);
      expect(saved.subtasks.map((sub) => sub.done), [false, true]);
      _expectProgress(tester, 0.75, 2, 2);
      _expectChecked(tester, task.id, task.title, true);
      expect(_rowText(task.id, '已逾期'), findsNothing);
      expect(_rowText(task.id, '已完成'), findsOneWidget);
      expect(
        _renderedStyle(tester, _rowText(task.id, task.title)).decoration,
        TextDecoration.lineThrough,
      );

      saved = await toggle(task.subtasks.first.title);
      expect(saved.done, isTrue);
      expect(saved.subtasks.map((sub) => sub.done), [true, true]);
      _expectChecked(tester, task.id, task.subtasks.first.title, true);
      _expectProgress(tester, 1, 2, 2);

      saved = await toggle(task.title);
      expect(saved.done, isFalse);
      expect(saved.subtasks.map((sub) => sub.done), [true, true]);
      _expectProgress(tester, 0.75, 1, 2);
      expect(_rowText(task.id, '已逾期'), findsOneWidget);
      expect(_rowText(task.id, '已完成'), findsNothing);
      expect(
        _renderedStyle(tester, _rowText(task.id, task.title)).decoration,
        TextDecoration.none,
      );

      saved = await toggle(task.subtasks.last.title);
      expect(saved.done, isFalse);
      expect(saved.subtasks.map((sub) => sub.done), [true, false]);
      expect(saved.due, task.due);
      expect(saved.repeatLabel, task.repeatLabel);
      await _mountStudy(tester);
      _expectProgress(tester, 0.5, 1, 2);
      expect(_rowText(task.id, '子任务 1 / 2'), findsOneWidget);
      _expectChecked(tester, task.id, task.title, false);
      _expectChecked(tester, task.id, task.subtasks.first.title, true);
      _expectChecked(tester, task.id, task.subtasks.last.title, false);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'card edit targets its identity and preserves existing task fields',
    (tester) async {
      _phone(tester);
      final kept = StudyTask(id: 'same-title-kept', title: '同名任务');
      final task = StudyTask(
        id: 'same-title-edited',
        title: kept.title,
        done: true,
        due: DateTime(2030, 6, 12),
        repeatLabel: '每周',
        subtasks: [
          SubTask(title: '完成的步骤', done: true),
          SubTask(title: '继续的步骤'),
        ],
      );
      final original = task.toJson();
      final prefs = await _showStudy(tester, [kept, task]);
      await _reach(tester, _action(task.id, '编辑'));
      await tester.tap(_action(task.id, '编辑'));
      await tester.pumpAndSettle();
      expect(find.text(fmtDate(task.due!)), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '每周'))
            .selected,
        isTrue,
      );
      await tester.enterText(find.byType(TextField).first, '更新后的任务');
      final save = find.widgetWithText(LiquidGlassButton, '保存');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(_reload(prefs).items.map((item) => item.toJson()), [
        kept.toJson(),
        {...original, 'title': '更新后的任务'},
      ]);
      expect(_rowText(task.id, '更新后的任务'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'delete removes only its task without changing remaining progress',
    (tester) async {
      _phone(tester);
      final kept = StudyTask(
        id: 'kept-task',
        title: '同名任务',
        done: true,
        due: DateTime(2030, 4, 5),
        repeatLabel: '每天',
        subtasks: [SubTask(title: '保留的子任务', done: true)],
      );
      final removed = StudyTask(id: 'removed-task', title: kept.title);
      final prefs = await _showStudy(tester, [kept, removed]);
      await tester.ensureVisible(_action(removed.id, '删除'));
      await tester.pumpAndSettle();
      await tester.tap(_action(removed.id, '删除'));
      await tester.pumpAndSettle();
      expect(_reload(prefs).items.map((item) => item.toJson()), [
        kept.toJson(),
      ]);
      expect(_row(removed.id), findsNothing);
      expect(_rowText(kept.id, kept.title), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      _expectProgress(tester, 1, 1, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty page starts at zero and both new actions call the callback',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      var creations = 0;
      final prefs = await _showStudy(
        tester,
        [],
        textScale: 2,
        onNewTask: () => creations++,
      );
      await _reach(tester, find.byTooltip('添一件事，新建任务 · 拆成今天能做的'));
      await tester.tap(find.byTooltip('添一件事，新建任务 · 拆成今天能做的'));
      expect(creations, 1);
      await _reach(tester, find.byType(LinearProgressIndicator));
      _expectProgress(tester, 0, 0, 0);
      await _reach(tester, find.text('还没有任务'));
      final newTask = find.widgetWithText(LiquidGlassButton, '词间小记');
      await _reach(tester, newTask);
      await tester.tap(newTask);
      expect(creations, 2);
      expect(_reload(prefs).items, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'goal editing preserves cancelled and blank input and saves text',
    (tester) async {
      _phone(tester);
      const original = '保留原学习目标';
      final prefs = await _showStudy(tester, [], goal: original);
      for (final entry in [
        (input: '取消的目标', action: '取消', expected: original),
        (input: '   ', action: '保存', expected: original),
        (input: '  每周完成课程复习  ', action: '保存', expected: '每周完成课程复习'),
      ]) {
        await tester.tap(find.byTooltip('编辑目标'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          original,
        );
        await tester.enterText(find.byType(TextField), entry.input);
        await tester.tap(
          find.widgetWithText(
            entry.action == '保存' ? LiquidGlassButton : TextButton,
            entry.action,
          ),
        );
        await tester.pumpAndSettle();
        expect(_reload(prefs).goalTitle, entry.expected);
        expect(find.text(entry.expected), findsOneWidget);
        if (entry.input.trim().isEmpty) {
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.text('请输入学习目标'), findsOneWidget);
          await tester.tap(find.widgetWithText(TextButton, '取消'));
          await tester.pumpAndSettle();
        }
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await _mountStudy(tester);
      expect(find.text('每周完成课程复习'), findsOneWidget);
    },
  );

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets(
      'study cards inherit $mode theme colors and the selected font',
      (tester) async {
        _phone(tester);
        final scheme = SchemeFactory.generate(
          seedArgb: xushiDefaultSeed,
          brightness: mode == 'light' ? Brightness.light : Brightness.dark,
          style: XushiColorStyle.tinted,
          pureBlack: mode == 'black',
        );
        const goal = '主题学习目标';
        final task = StudyTask(
          id: 'themed-task',
          title: '主题任务',
          due: DateTime(2020, 1, 1),
          repeatLabel: '每周',
          subtasks: [SubTask(title: '完成的子任务', done: true)],
        );
        await _showStudy(
          tester,
          [task],
          goal: goal,
          theme: SchemeFactory.themeData(scheme, 'serif'),
        );
        for (final item in [
          (text: find.text(goal), color: scheme.onSurface),
          (text: find.text('已完成 0 / 1 个任务'), color: scheme.onSurfaceVariant),
          (text: _rowText(task.id, task.title), color: scheme.onSurface),
          (text: _rowText(task.id, '每周'), color: scheme.onSurfaceVariant),
          (text: _rowText(task.id, '已逾期'), color: scheme.onErrorContainer),
          (text: _rowText(task.id, '完成的子任务'), color: scheme.onSurfaceVariant),
        ]) {
          final style = _renderedStyle(tester, item.text);
          expect(style.color, item.color);
          expect(style.fontFamily, 'serif');
        }
        // Task rows are plain list rows now (no Card surface).
        if (mode == 'black') {
          expect(
            Theme.of(tester.element(_row(task.id))).scaffoldBackgroundColor,
            Colors.black,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
