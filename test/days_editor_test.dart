import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/days_page.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

void _phone(WidgetTester tester, {Size size = const Size(320, 568)}) {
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

Future<SharedPreferences> _showDays(
  WidgetTester tester, {
  List<ImportantDay> days = const [],
  double textScale = 1,
  ThemeData? theme,
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': jsonEncode(days.map((day) => day.toJson()).toList()),
    'seq.days.seeded': true,
    'seq.study.v1': '[]',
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
        body: ServicesScope(services: services, child: const DaysPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return SharedPreferences.getInstance();
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);

Finder _toggle(String label) =>
    _inSheet(find.widgetWithText(SwitchListTile, label));

Finder get _save => _inSheet(find.widgetWithText(LiquidGlassButton, '保存'));
Finder get _cancel => _inSheet(find.widgetWithText(TextButton, '取消'));

Future<void> _openExisting(WidgetTester tester, String title) async {
  // Rows are plain InkWell list rows now (no Card); the hero title
  // has no InkWell ancestor, so this anchors the list row only.
  final rowTitle = find.descendant(
    of: find.ancestor(of: find.text(title), matching: find.byType(InkWell)),
    matching: find.text(title),
  );
  await _tap(tester, rowTitle);
  expect(_inSheet(find.text('编辑重要日')), findsOneWidget);
}

Future<void> _openNew(WidgetTester tester) async {
  await tester.ensureVisible(find.byTooltip('新建重要日'));
  await tester.tap(find.byTooltip('新建重要日'));
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _reach(WidgetTester tester, Finder target) async {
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

DaysRepo _reload(SharedPreferences prefs) {
  final repo = DaysRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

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

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

void main() {
  testWidgets(
    'small phone reaches fields, save and cancel above the keyboard',
    (tester) async {
      _phone(tester);
      final prefs = await _showDays(tester, textScale: 2);
      await _openNew(tester);
      await tester.enterText(find.byType(TextField), '大字体纪念日');
      await _keyboard(tester, 280);
      await _reach(tester, _inSheet(find.text('日期')));
      await _tap(tester, _toggle('每年重复'));
      await _tap(tester, _toggle('按农历重复'));
      await _reach(tester, _save);
      expect(tester.getRect(_save).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _save);
      await _keyboard(tester, 0);
      final saved = _reload(prefs).items.single;
      expect(saved.title, '大字体纪念日');
      expect(saved.yearlyRepeat, isTrue);
      expect(saved.lunarRepeat, isTrue);
      expect(find.byType(BottomSheet), findsNothing);

      final originalJson = prefs.getString('seq.days.v1');
      await _openNew(tester);
      await _keyboard(tester, 280);
      await _reach(tester, _inSheet(find.byType(TextField)));
      await _reach(tester, _cancel);
      expect(tester.getRect(_cancel).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _cancel);
      await _keyboard(tester, 0);
      expect(find.byType(BottomSheet), findsNothing);
      expect(prefs.getString('seq.days.v1'), originalJson);
    },
  );

  testWidgets(
    'date picker cancellation and selection preserve its date range',
    (tester) async {
      _phone(tester, size: const Size(600, 900));
      final day = ImportantDay(
        id: 'date-fixture',
        title: '日期编辑',
        date: DateTime(2025, 1, 29),
      );
      final prefs = await _showDays(tester, days: [day]);
      await _openExisting(tester, day.title);
      final originalJson = prefs.getString('seq.days.v1');
      await _tap(tester, _inSheet(find.text('日期')));
      final dialog = find.byType(DatePickerDialog);
      final picker = tester.widget<DatePickerDialog>(dialog);
      expect(picker.initialDate, day.date);
      expect(picker.firstDate, DateTime(1920));
      expect(picker.lastDate, DateTime(2100));
      await _enterPickedDate(tester, DateTime(2000, 2, 29));
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.text(
            MaterialLocalizations.of(tester.element(dialog)).cancelButtonLabel,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_inSheet(find.textContaining(fmtDate(day.date))), findsOneWidget);
      expect(prefs.getString('seq.days.v1'), originalJson);

      await _tap(tester, _inSheet(find.text('日期')));
      expect(tester.widget<DatePickerDialog>(dialog).initialDate, day.date);
      final selected = DateTime(2099, 12, 31);
      await _enterPickedDate(tester, selected);
      await tester.tap(
        find.descendant(
          of: dialog,
          matching: find.text(
            MaterialLocalizations.of(tester.element(dialog)).okButtonLabel,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_inSheet(find.textContaining(fmtDate(selected))), findsOneWidget);
      expect(prefs.getString('seq.days.v1'), originalJson);
      await _tap(tester, _save);
      final saved = _reload(prefs).items.single;
      expect(saved.id, day.id);
      expect(saved.date, selected);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('yearly recurrence gates lunar persistence and solar defaults', (
    tester,
  ) async {
    _phone(tester);
    final prefs = await _showDays(tester);
    await _openNew(tester);
    await tester.enterText(find.byType(TextField), '一次性日期');
    expect(_toggle('按农历重复'), findsNothing);
    await _tap(tester, _toggle('每年重复'));
    expect(tester.widget<SwitchListTile>(_toggle('按农历重复')).value, isFalse);
    await _tap(tester, _toggle('按农历重复'));
    expect(tester.widget<SwitchListTile>(_toggle('按农历重复')).value, isTrue);
    await _tap(tester, _toggle('每年重复'));
    expect(_toggle('按农历重复'), findsNothing);
    await _tap(tester, _save);
    final once = _reload(prefs).items.single;
    expect(once.yearlyRepeat, isFalse);
    expect(once.lunarRepeat, isFalse);

    await _openNew(tester);
    await tester.enterText(find.byType(TextField), '公历周年');
    await _tap(tester, _toggle('每年重复'));
    await _tap(tester, _save);
    final yearly = _reload(prefs).items
        .singleWhere((day) => day.title == '公历周年');
    expect(yearly.yearlyRepeat, isTrue);
    expect(yearly.lunarRepeat, isFalse);
  });

  testWidgets(
    'cancel leaves raw preferences intact and editing keeps identity',
    (tester) async {
      _phone(tester);
      final day = ImportantDay(
        id: 'existing-day',
        title: '原来的纪念日',
        date: DateTime(2025, 1, 29),
        yearlyRepeat: true,
        lunarRepeat: true,
      );
      final prefs = await _showDays(tester, days: [day]);
      final originalJson = prefs.getString('seq.days.v1');
      await _openExisting(tester, day.title);
      await tester.enterText(find.byType(TextField), '不会保存的名称');
      await _tap(tester, _toggle('每年重复'));
      await _tap(tester, _cancel);
      expect(prefs.getString('seq.days.v1'), originalJson);

      await _openExisting(tester, day.title);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        day.title,
      );
      expect(tester.widget<SwitchListTile>(_toggle('每年重复')).value, isTrue);
      expect(tester.widget<SwitchListTile>(_toggle('按农历重复')).value, isTrue);
      await tester.enterText(find.byType(TextField), '  更新后的纪念日  ');
      await _tap(tester, _save);
      expect(_reload(prefs).items.single.toJson(), {
        ...day.toJson(),
        'title': '更新后的纪念日',
      });
      expect(find.byType(BottomSheet), findsNothing);
    },
  );

  testWidgets('blank names show an error without saving and can be corrected', (
    tester,
  ) async {
    _phone(tester);
    final prefs = await _showDays(tester, textScale: 2);
    final originalJson = prefs.getString('seq.days.v1');
    await _openNew(tester);
    await tester.enterText(find.byType(TextField), '   ');
    await _keyboard(tester, 280);
    await _tap(tester, _save);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(prefs.getString('seq.days.v1'), originalJson);
    expect(find.text('请输入名称').hitTestable(), findsOneWidget);
    final errorRect = tester.getRect(find.text('请输入名称'));
    expect(errorRect.top, greaterThanOrEqualTo(24));
    expect(errorRect.bottom, lessThanOrEqualTo(568 - 280));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.errorText,
      '请输入名称',
    );
    await tester.enterText(find.byType(TextField), '  有效名称  ');
    await tester.pumpAndSettle();
    expect(find.text('请输入名称'), findsNothing);
    await _tap(tester, _save);
    await _keyboard(tester, 0);
    expect(_reload(prefs).items.single.title, '有效名称');
    expect(find.byType(BottomSheet), findsNothing);
  });

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('editor inherits $mode theme colors and selected typography', (
      tester,
    ) async {
      _phone(tester, size: const Size(600, 900));
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      await _showDays(tester, theme: SchemeFactory.themeData(scheme, 'serif'));
      await _openNew(tester);
      await _tap(tester, _toggle('每年重复'));
      for (final label in ['新建重要日', '基本信息', '重复规则', '每年重复', '按农历重复']) {
        final text = _inSheet(find.text(label));
        final style = _renderedStyle(tester, text);
        expect(style.fontFamily, 'serif');
        expect(style.color, scheme.onSurface);
      }
      for (final item in [
        (text: '保存', color: scheme.onPrimary),
        (text: '取消', color: scheme.primary),
      ]) {
        final style = _renderedStyle(tester, _inSheet(find.text(item.text)));
        expect(style.fontFamily, 'serif');
        expect(style.color, item.color);
      }
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.style.fontFamily, 'serif');
      expect(field.style.color, scheme.onSurface);
      final editorTheme = Theme.of(tester.element(find.byType(TextField)));
      expect(editorTheme.colorScheme, scheme);
      if (mode == 'black') {
        expect(editorTheme.scaffoldBackgroundColor, Colors.black);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
