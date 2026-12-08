import 'dart:convert';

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
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
}

Future<void> _keyboard(WidgetTester tester, double height) async {
  tester.view.viewInsets = FakeViewPadding(bottom: height);
  tester.view.padding = FakeViewPadding(top: 24, bottom: height == 0 ? 24 : 0);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<SharedPreferences> _showStudy(
  WidgetTester tester,
  List<StudyTask> tasks, {
  double textScale = 1,
  ThemeData? theme,
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': jsonEncode(tasks.map((task) => task.toJson()).toList()),
    'seq.study.seeded': true,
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
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: ServicesScope(
          services: services,
          child: StudyPage(onNewTask: () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return SharedPreferences.getInstance();
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);

Finder get _save => _inSheet(find.widgetWithText(LiquidGlassButton, '保存'));
Finder get _cancel => _inSheet(find.widgetWithText(TextButton, '取消'));
Finder _field(String label) => _inSheet(
  find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  ),
);

Finder _repeat(String label) =>
    _inSheet(find.widgetWithText(ChoiceChip, label));

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _open(WidgetTester tester, String id) async {
  final edit = find.descendant(
    of: find.byKey(ValueKey(id)),
    matching: find.byTooltip('编辑'),
  );
  await tester.scrollUntilVisible(
    edit,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await _tap(tester, edit);
  expect(_inSheet(find.text('编辑任务')), findsOneWidget);
}

StudyRepo _reload(SharedPreferences prefs) {
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

Map<String, Object?> _snapshot(SharedPreferences prefs) => {
  for (final key in prefs.getKeys()) key: prefs.get(key),
};

Future<void> _enterPickedDate(WidgetTester tester, DateTime date) async {
  final dialog = find.byType(DatePickerDialog);
  final labels = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(labels.inputDateModeButtonLabel));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: dialog, matching: find.byType(TextField)),
    labels.formatCompactDate(date),
  );
  await tester.pumpAndSettle();
}

Future<void> _closePicker(WidgetTester tester, {required bool save}) async {
  final dialog = find.byType(DatePickerDialog);
  final labels = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(
    find.descendant(
      of: dialog,
      matching: find.text(
        save ? labels.okButtonLabel : labels.cancelButtonLabel,
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

StudyTask _task() => StudyTask(
  id: 'editor-fixture',
  title: '复习课程',
  done: true,
  due: DateTime(2030, 6, 12),
  repeatLabel: '每周',
  subtasks: [
    SubTask(title: '完成第一步', done: true),
    SubTask(title: '待办第二步'),
    SubTask(title: '完成第三步', done: true),
  ],
);

void main() {
  testWidgets('deleting the first subtask preserves surviving completion', (
    tester,
  ) async {
    _phone(tester);
    final task = _task();
    final prefs = await _showStudy(tester, [task]);
    await _open(tester, task.id);
    await _tap(tester, _inSheet(find.byTooltip('删除子任务 1')));
    await tester.enterText(_field('子任务 1'), '  继续第二步  ');
    await _tap(tester, _save);
    final saved = _reload(prefs).items.single;
    expect(saved.subtasks.map((sub) => sub.title), ['继续第二步', '完成第三步']);
    expect(saved.subtasks.map((sub) => sub.done), [false, true]);
  });

  testWidgets(
    'deleting a focused middle row and appending preserves draft flags',
    (tester) async {
      _phone(tester);
      final task = _task();
      final prefs = await _showStudy(tester, [task]);
      await _open(tester, task.id);
      await tester.enterText(_field('子任务 2'), '即将删除的内容');
      await _tap(tester, _inSheet(find.byTooltip('删除子任务 2')));
      expect(
        tester.widget<TextField>(_field('子任务 2')).controller!.text,
        '完成第三步',
      );
      await tester.enterText(_field('子任务 1'), '   ');
      await tester.enterText(_field('子任务 2'), '  保留完成状态  ');
      await _tap(tester, _inSheet(find.text('添加子任务')));
      await tester.enterText(_field('子任务 3'), '  新增待办  ');
      await _tap(tester, _inSheet(find.text('添加子任务')));
      await tester.enterText(_field('子任务 4'), '   ');
      await _tap(tester, _save);
      final saved = _reload(prefs).items.single;
      expect(saved.subtasks.map((sub) => sub.title), ['保留完成状态', '新增待办']);
      expect(saved.subtasks.map((sub) => sub.done), [true, false]);
      expect(saved.id, task.id);
      expect(saved.done, isTrue);
    },
  );

  testWidgets(
    'cancel preserves preferences and reopening then editing keeps identity',
    (tester) async {
      _phone(tester);
      final task = _task();
      final kept = StudyTask(id: 'untouched-task', title: task.title);
      final prefs = await _showStudy(tester, [kept, task]);
      final original = _snapshot(prefs);
      await _open(tester, task.id);
      await tester.enterText(_field('任务名称'), '不会保存的任务');
      await tester.enterText(_field('子任务 1'), '不会保存的步骤');
      await _tap(tester, _inSheet(find.byTooltip('清除截止日期')));
      await _tap(tester, _repeat('每天'));
      await _tap(tester, _inSheet(find.byTooltip('删除子任务 2')));
      await _tap(tester, _inSheet(find.text('添加子任务')));
      await tester.enterText(_field('子任务 3'), '不会保存的新增步骤');
      await _tap(tester, _cancel);
      expect(find.byType(BottomSheet), findsNothing);
      expect(_snapshot(prefs), original);

      await _open(tester, task.id);
      expect(
        tester.widget<TextField>(_field('任务名称')).controller!.text,
        task.title,
      );
      expect(_inSheet(find.text(fmtDate(task.due!))), findsOneWidget);
      expect(tester.widget<ChoiceChip>(_repeat('每周')).selected, isTrue);
      for (var i = 0; i < task.subtasks.length; i++) {
        expect(
          tester.widget<TextField>(_field('子任务 ${i + 1}')).controller!.text,
          task.subtasks[i].title,
        );
      }
      await tester.enterText(_field('任务名称'), '  更新后的任务  ');
      await _tap(tester, _save);
      expect(_reload(prefs).items.map((item) => item.toJson()), [
        kept.toJson(),
        {...task.toJson(), 'title': '更新后的任务'},
      ]);
      expect(find.byType(BottomSheet), findsNothing);
    },
  );

  testWidgets(
    'due picker cancels, chooses and clears while repeat rules persist',
    (tester) async {
      _phone(tester);
      final task = _task();
      final prefs = await _showStudy(tester, [task]);
      final original = _snapshot(prefs);
      await _open(tester, task.id);
      await _tap(tester, _inSheet(find.text('截止日期')));
      final dialog = find.byType(DatePickerDialog);
      final picker = tester.widget<DatePickerDialog>(dialog);
      expect(picker.initialDate, task.due);
      expect(picker.firstDate, DateTime(2020));
      expect(picker.lastDate, DateTime(2100));
      await _enterPickedDate(tester, DateTime(2024, 2, 29));
      await _closePicker(tester, save: false);
      expect(_inSheet(find.text(fmtDate(task.due!))), findsOneWidget);
      expect(_snapshot(prefs), original);

      await _tap(tester, _inSheet(find.text('截止日期')));
      expect(tester.widget<DatePickerDialog>(dialog).initialDate, task.due);
      final selected = DateTime(2099, 12, 31);
      await _enterPickedDate(tester, selected);
      await _closePicker(tester, save: true);
      expect(_inSheet(find.text(fmtDate(selected))), findsOneWidget);
      expect(_snapshot(prefs), original);
      await _tap(tester, _repeat('每天'));
      expect(tester.widget<ChoiceChip>(_repeat('每天')).selected, isTrue);
      expect(tester.widget<ChoiceChip>(_repeat('每周')).selected, isFalse);
      await _tap(tester, _save);
      expect(_reload(prefs).items.single.toJson(), {
        ...task.toJson(),
        'due': selected.toIso8601String(),
        'repeatLabel': '每天',
      });

      await _open(tester, task.id);
      await _tap(tester, _inSheet(find.byTooltip('清除截止日期')));
      expect(_inSheet(find.text('未设置')), findsOneWidget);
      expect(_inSheet(find.byTooltip('清除截止日期')), findsNothing);
      await _tap(tester, _repeat('不重复'));
      expect(tester.widget<ChoiceChip>(_repeat('不重复')).selected, isTrue);
      await _tap(tester, _save);
      final saved = _reload(prefs).items.single;
      expect(saved.id, task.id);
      expect(saved.done, isTrue);
      expect(saved.due, isNull);
      expect(saved.repeatLabel, isNull);
      expect(
        saved.subtasks.map((sub) => sub.toJson()),
        task.subtasks.map((sub) => sub.toJson()),
      );
    },
  );

  testWidgets(
    'blank title is rejected visibly above keyboard and can be corrected',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      final task = _task();
      final prefs = await _showStudy(tester, [task], textScale: 2);
      final original = _snapshot(prefs);
      await _open(tester, task.id);
      await tester.enterText(_field('任务名称'), '   ');
      await _keyboard(tester, 280);
      await _tap(tester, _save);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(_snapshot(prefs), original);
      final error = _inSheet(find.text('请输入任务名称'));
      expect(error.hitTestable(), findsOneWidget);
      expect(tester.getRect(error).top, greaterThanOrEqualTo(24));
      expect(tester.getRect(error).bottom, lessThanOrEqualTo(568 - 280));
      final input = tester.widget<EditableText>(
        find.descendant(
          of: _field('任务名称'),
          matching: find.byType(EditableText),
        ),
      );
      expect(input.focusNode.hasFocus, isTrue);
      expect(
        tester.widget<TextField>(_field('任务名称')).decoration!.errorText,
        '请输入任务名称',
      );
      await tester.enterText(_field('任务名称'), '  有效任务名称  ');
      await tester.pumpAndSettle();
      expect(error, findsNothing);
      await _tap(tester, _save);
      await _keyboard(tester, 0);
      expect(_reload(prefs).items.single.title, '有效任务名称');
      expect(find.byType(BottomSheet), findsNothing);
    },
  );

  testWidgets(
    'small phone reaches fields, repeat, subtasks, save and cancel at 2x',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      final task = _task();
      final prefs = await _showStudy(tester, [task], textScale: 2);
      await _open(tester, task.id);
      await tester.enterText(_field('任务名称'), '大字体编辑任务');
      await _keyboard(tester, 280);
      await _reach(tester, _inSheet(find.text('任务信息')));
      await _reach(tester, _inSheet(find.text('截止日期')));
      await _tap(tester, _inSheet(find.byTooltip('清除截止日期')));
      await _reach(tester, _inSheet(find.text('重复规则')));
      for (final label in ['每天', '每周', '不重复']) {
        await _tap(tester, _repeat(label));
      }
      await _reach(tester, _inSheet(find.text('子任务')));
      await _reach(tester, _field('子任务 3'));
      await tester.enterText(_field('子任务 3'), '可见的子任务内容');
      await _tap(tester, _inSheet(find.text('添加子任务')));
      await _reach(tester, _field('子任务 4'));
      await tester.enterText(_field('子任务 4'), '小屏新增步骤');
      await _tap(tester, _inSheet(find.byTooltip('删除子任务 2')));
      await _reach(tester, _save);
      expect(tester.getRect(_save).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _save);
      await _keyboard(tester, 0);
      final saved = _reload(prefs).items.single;
      expect(saved.title, '大字体编辑任务');
      expect(saved.due, isNull);
      expect(saved.repeatLabel, isNull);
      expect(saved.subtasks.map((sub) => sub.title), [
        '完成第一步',
        '可见的子任务内容',
        '小屏新增步骤',
      ]);
      expect(saved.subtasks.map((sub) => sub.done), [true, true, false]);

      final original = _snapshot(prefs);
      await _open(tester, task.id);
      await _keyboard(tester, 280);
      await _reach(tester, _field('任务名称'));
      await tester.enterText(_field('任务名称'), '取消的修改');
      await _reach(tester, _cancel);
      expect(tester.getRect(_cancel).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _cancel);
      await _keyboard(tester, 0);
      expect(find.byType(BottomSheet), findsNothing);
      expect(_snapshot(prefs), original);
    },
  );

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('editor inherits $mode theme colors and selected typography', (
      tester,
    ) async {
      _phone(tester);
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      final task = _task();
      await _showStudy(tester, [
        task,
      ], theme: SchemeFactory.themeData(scheme, 'serif'));
      await _open(tester, task.id);
      for (final label in ['编辑任务', '任务信息', '重复规则', '子任务']) {
        final style = _renderedStyle(tester, _inSheet(find.text(label)));
        expect(style.fontFamily, 'serif');
        expect(style.color, scheme.onSurface);
      }
      for (final item in [
        (text: '保存', color: scheme.onPrimaryContainer),
        (text: '取消', color: scheme.primary),
      ]) {
        final style = _renderedStyle(tester, _inSheet(find.text(item.text)));
        expect(style.fontFamily, 'serif');
        expect(style.color, item.color);
      }
      for (final input in tester.widgetList<EditableText>(
        _inSheet(find.byType(EditableText)),
      )) {
        expect(input.style.fontFamily, 'serif');
        expect(input.style.color, scheme.onSurface);
      }
      final editorTheme = Theme.of(tester.element(_field('任务名称')));
      expect(editorTheme.colorScheme, scheme);
      if (mode == 'black') {
        expect(editorTheme.scaffoldBackgroundColor, Colors.black);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
