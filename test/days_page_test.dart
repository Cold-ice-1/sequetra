import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/lunar.dart';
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
  addTearDown(tester.view.reset);
}

Future<SharedPreferences> _showDays(
  WidgetTester tester,
  List<ImportantDay> days, {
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

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

// Rows are plain InkWell list rows now (no Card); the hero title
// has no InkWell ancestor, so this anchors the list row only.
Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(InkWell));

Finder _rowText(String title, String text) =>
    find.descendant(of: _row(title), matching: find.text(text));

DaysRepo _reload(SharedPreferences prefs) {
  final repo = DaysRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

void main() {
  testWidgets('small phone keeps long cards reachable at twice the text size', (
    tester,
  ) async {
    _phone(tester);
    final day = ImportantDay(
      id: 'far-future',
      title: '和最重要的人一起纪念这一段值得永远珍藏的美好时光',
      date: DateTime(2099, 12, 31),
    );
    expect(day.daysUntil(DateTime.now()), greaterThanOrEqualTo(10000));
    await _showDays(tester, [day], textScale: 2);
    expect(tester.takeException(), isNull);
    await _reach(tester, find.text(day.title).first);
    await _reach(tester, find.text(fmtDate(day.date)).first);
    await _reach(tester, _rowText(day.title, day.title));
    await _reach(tester, _rowText(day.title, fmtDate(day.date)));
    await _reach(tester, find.byTooltip('删除'));
  });

  for (final scenario in [
    (offset: 0, label: '就是今天'),
    (offset: 17, label: '还有 17 天'),
    (offset: -17, label: '已过去 17 天'),
  ]) {
    testWidgets('hero and list explain ${scenario.label}', (tester) async {
      _phone(tester, size: const Size(600, 900));
      final today = DateUtils.dateOnly(DateTime.now());
      final day = ImportantDay(
        title: '日期状态',
        date: today.add(Duration(days: scenario.offset)),
      );
      await _showDays(tester, [day]);
      final heroLabel = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == scenario.label &&
            widget.excludeSemantics,
      );
      expect(heroLabel, findsOneWidget);
      expect(
        tester
            .getSemantics(heroLabel)
            .label
            .split('\n')
            .where((label) => label == scenario.label),
        hasLength(1),
      );
      expect(_rowText(day.title, scenario.label).hitTestable(), findsOneWidget);
      expect(find.text('-17'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('hero skips a past one-time day for the nearest future day', (
    tester,
  ) async {
    _phone(tester, size: const Size(600, 900));
    final today = DateUtils.dateOnly(DateTime.now());
    final past = ImportantDay(
      title: '已经过去的日子',
      date: today.subtract(const Duration(days: 5)),
    );
    final future = ImportantDay(
      title: '十天后的日子',
      date: today.add(const Duration(days: 10)),
    );
    await _showDays(tester, [past, future]);
    // The hero is the future day: its countdown reads '还有 10 天'.
    final heroLabel = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == '还有 10 天' &&
          widget.excludeSemantics,
    );
    expect(heroLabel, findsOneWidget);
    // The future day shows twice (hero + list row); the past one-time
    // day shows only in the list.
    expect(find.text(future.title), findsNWidgets(2));
    expect(find.text(past.title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list edits preserve identity and recurrence and cancellation', (
    tester,
  ) async {
    _phone(tester);
    final day = ImportantDay(
      id: 'editable-day',
      title: '原纪念日',
      date: DateTime(2025, 1, 29),
      yearlyRepeat: true,
      lunarRepeat: true,
    );
    final original = day.toJson();
    final prefs = await _showDays(tester, [day]);

    Future<void> openEditor() async {
      final title = _rowText(day.title, day.title);
      await _reach(tester, title);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(find.text('编辑重要日'), findsOneWidget);
    }

    await openEditor();
    await tester.enterText(find.byType(TextField), '取消的修改');
    await tester.ensureVisible(find.widgetWithText(SwitchListTile, '每年重复'));
    await tester.tap(find.widgetWithText(SwitchListTile, '每年重复'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_reload(prefs).items.single.toJson(), original);

    await openEditor();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      day.title,
    );
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '每年重复'))
          .value,
      isTrue,
    );
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '按农历重复'))
          .value,
      isTrue,
    );
    await tester.enterText(find.byType(TextField), '更新后的纪念日');
    final save = find.widgetWithText(LiquidGlassButton, '保存');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(_reload(prefs).items.single.toJson(), {
      ...original,
      'title': '更新后的纪念日',
    });
    expect(find.byType(BottomSheet), findsNothing);
    expect(_rowText('更新后的纪念日', '更新后的纪念日'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delete removes only its row and never opens the editor', (
    tester,
  ) async {
    _phone(tester, size: const Size(600, 900));
    final kept = ImportantDay(
      id: 'keep-day',
      title: '保留的农历纪念日',
      date: DateTime(2025, 1, 29),
      yearlyRepeat: true,
      lunarRepeat: true,
    );
    final removed = ImportantDay(
      id: 'remove-day',
      title: '删除的日期',
      date: DateUtils.dateOnly(DateTime.now()),
    );
    final prefs = await _showDays(tester, [kept, removed]);
    final delete = find.descendant(
      of: _row(removed.title),
      matching: find.byTooltip('删除'),
    );
    await _reach(tester, delete);
    await tester.tap(delete);
    await tester.pump();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.pumpAndSettle();
    expect(_reload(prefs).items.map((day) => day.toJson()), [kept.toJson()]);
    expect(find.text(removed.title), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recurring dates, lunar labels and row order follow the model', (
    tester,
  ) async {
    _phone(tester, size: const Size(600, 1600));
    final today = DateUtils.dateOnly(DateTime.now());
    final days = [
      ImportantDay(
        title: '未来的一次性日期',
        date: today.add(const Duration(days: 400)),
      ),
      ImportantDay(
        title: '公历周年',
        date: DateTime(today.year - 4, today.month, today.day + 2),
        yearlyRepeat: true,
      ),
      ImportantDay(
        title: '农历周年',
        date: DateTime(2025, 1, 29),
        yearlyRepeat: true,
        lunarRepeat: true,
      ),
      ImportantDay(
        title: '已经过去的日期',
        date: today.subtract(const Duration(days: 3)),
      ),
    ];
    final prefs = await _showDays(tester, days);
    final sorted = _reload(prefs).sorted(today);
    // One delete button per list row, in row order; each row's
    // title text sits beside its date badge.
    final rowTitles = find.byTooltip('删除').evaluate().map((element) {
      final row = find.ancestor(
        of: find.byWidget(element.widget),
        matching: find.byType(InkWell),
      );
      return tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .firstWhere((text) => sorted.any((day) => day.title == text.data))
          .data;
    });
    expect(rowTitles, sorted.map((day) => day.title));
    expect(find.text(sorted.first.title).first.hitTestable(), findsOneWidget);
    for (final day in days) {
      final next = day.nextOccurrence(today);
      expect(_rowText(day.title, fmtDate(next)), findsOneWidget);
      expect(
        find.descendant(
          of: _row(day.title),
          matching: find.textContaining(
            '农历${LunarCalendar.fromSolar(next)!.label}',
          ),
        ),
        findsOneWidget,
      );
      if (day.yearlyRepeat) {
        expect(
          find.descendant(
            of: _row(day.title),
            matching: find.textContaining(
              day.lunarRepeat ? '每年重复（农历）' : '每年重复',
            ),
          ),
          findsOneWidget,
        );
      }
    }
    expect(
      _reload(prefs).items.map((day) => day.toJson()),
      days.map((day) => day.toJson()),
    );
    expect(tester.takeException(), isNull);
  });

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('cards inherit $mode theme colors and the selected font', (
      tester,
    ) async {
      _phone(tester, size: const Size(600, 900));
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      final day = ImportantDay(
        title: '主题纪念日',
        date: DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 17)),
      );
      await _showDays(tester, [
        day,
      ], theme: SchemeFactory.themeData(scheme, 'serif'));
      for (final text in [
        find.text(day.title).first,
        find.text(fmtDate(day.date)).first,
        find.text('17'),
      ]) {
        final style = _renderedStyle(tester, text);
        expect(style.color, scheme.onSurface);
        expect(style.fontFamily, 'serif');
      }
      for (final item in [
        (text: day.title, color: scheme.onSurface),
        (text: fmtDate(day.date), color: scheme.onSurfaceVariant),
        // Countdown is a filled primary chip now: onPrimary text.
        (text: '还有 17 天', color: scheme.onPrimary),
      ]) {
        final style = _renderedStyle(tester, _rowText(day.title, item.text));
        expect(style.color, item.color);
        expect(style.fontFamily, 'serif');
      }
      if (mode == 'black') {
        expect(
          Theme.of(tester.element(_row(day.title))).scaffoldBackgroundColor,
          Colors.black,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
