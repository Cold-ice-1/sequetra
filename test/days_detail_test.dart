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

Future<(SharedPreferences, Services)> _mount(
  WidgetTester tester,
  List<ImportantDay> days, {
  Size size = const Size(600, 1000),
  double scale = 1,
  ThemeData? theme,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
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
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: ServicesScope(services: services, child: const DaysPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (await SharedPreferences.getInstance(), services);
}

Finder _sheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);
Finder _button(String label) => _sheet(
  find.byWidgetPredicate((widget) {
    if (widget is! ButtonStyleButton && widget is! LiquidGlassButton) {
      return false;
    }
    // Sticky-footer labels sit in a FittedBox so they scale
    // down at large text sizes instead of stacking.
    var child = (widget as dynamic).child as Widget?;
    if (child is FittedBox) child = child.child;
    return child is Text && child.data == label;
  }),
);

Future<void> _reach(WidgetTester tester, Finder target) async {
  final sheet = find.byType(BottomSheet);
  final scroll = sheet.evaluate().isNotEmpty
      ? _sheet(find.byType(Scrollable)).first
      : find.byType(Scrollable).first;
  for (var attempt = 0; attempt < 40; attempt++) {
    if (target.evaluate().isNotEmpty &&
        target.hitTestable().evaluate().isNotEmpty) {
      expect(tester.takeException(), isNull);
      return;
    }
    final viewport = tester.getRect(scroll);
    final above =
        target.evaluate().isNotEmpty &&
        tester.getRect(target).center.dy < viewport.top;
    await tester.timedDragFrom(
      Offset(viewport.left + 8, viewport.center.dy),
      Offset(0, above ? 170 : -170),
      const Duration(milliseconds: 350),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
  fail('Detail control is not reachable: $target');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _open(WidgetTester tester, String id) async {
  await _tap(
    tester,
    find.descendant(
      of: find.byKey(ValueKey(id)),
      matching: find.byTooltip('查看详情'),
    ),
  );
  expect(_sheet(find.text('重要日详情')), findsOneWidget);
}

Map<String, Object?> _snapshot(SharedPreferences prefs) => {
  for (final key in prefs.getKeys()) key: prefs.get(key),
};

DaysRepo _reload(SharedPreferences prefs) {
  final repo = DaysRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  testWidgets('details show the selected record and close without writes', (
    tester,
  ) async {
    final days = [
      ImportantDay(id: 'nearest', title: '列表首条', date: DateTime(2020, 1, 2)),
      ImportantDay(id: 'selected', title: '选中的纪念日', date: DateTime(2090, 5, 6)),
    ];
    final (prefs, _) = await _mount(tester, days);
    final before = _snapshot(prefs);
    for (final back in [false, true]) {
      await _open(tester, 'selected');
      expect(_sheet(find.text('选中的纪念日')), findsOneWidget);
      expect(_sheet(find.text('列表首条')), findsNothing);
      expect(_sheet(find.byType(TextField)), findsNothing);
      expect(_sheet(find.text('原始日期')), findsOneWidget);
      expect(_sheet(find.text('不重复')), findsOneWidget);
      if (back) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      } else {
        await _tap(tester, _button('关闭'));
      }
      expect(find.byType(BottomSheet), findsNothing);
      expect(_snapshot(prefs), before);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'details explain today, future and past without negative counts',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      for (final scenario in [
        (offset: 0, label: '就是今天'),
        (offset: 17, label: '还有 17 天'),
        (offset: -17, label: '已过去 17 天'),
      ]) {
        final day = ImportantDay(
          id: 'countdown',
          title: '日期状态',
          date: today.add(Duration(days: scenario.offset)),
        );
        await _mount(tester, [day]);
        await _open(tester, day.id);
        final countdown = _sheet(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.label == scenario.label,
          ),
        );
        expect(countdown, findsOneWidget);
        expect(tester.getSemantics(countdown).label, scenario.label);
        expect(_sheet(find.text('-17')), findsNothing);
        await _tap(tester, _button('关闭'));
      }
    },
  );

  testWidgets('rapid detail entry and edit taps open only one intended sheet', (
    tester,
  ) async {
    final day = ImportantDay(
      id: 'rapid',
      title: '连续点击记录',
      date: DateTime(2090, 5, 6),
    );
    final (prefs, _) = await _mount(tester, [day]);
    final before = _snapshot(prefs);
    final entry = find.descendant(
      of: find.byKey(ValueKey(day.id)),
      matching: find.byTooltip('查看详情'),
    );
    await _reach(tester, entry);
    final entryPoint = tester.getCenter(entry);
    await tester.tapAt(entryPoint);
    await tester.tapAt(entryPoint);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await _reach(tester, _button('编辑重要日'));
    final editPoint = tester.getCenter(_button('编辑重要日'));
    await tester.tapAt(editPoint);
    await tester.tapAt(editPoint);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(_sheet(find.byType(TextField)), findsOneWidget);
    await _tap(tester, _button('取消'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(DaysPage), findsOneWidget);
    expect(_snapshot(prefs), before);
  });

  testWidgets('solar and lunar repeats distinguish original and next dates', (
    tester,
  ) async {
    for (final lunar in [false, true]) {
      final day = ImportantDay(
        id: 'recurring',
        title: '重复纪念日',
        date: DateTime(2025, 1, 29),
        yearlyRepeat: true,
        lunarRepeat: lunar,
      );
      final (prefs, _) = await _mount(tester, [day]);
      final before = _snapshot(prefs);
      await _open(tester, day.id);
      expect(_sheet(find.text('原始日期')), findsOneWidget);
      expect(_sheet(find.text(fmtDate(day.date))), findsOneWidget);
      expect(_sheet(find.text('原始农历')), findsOneWidget);
      expect(
        _sheet(find.textContaining(LunarCalendar.fromSolar(day.date)!.label)),
        findsWidgets,
      );
      expect(_sheet(find.text('重复方式')), findsOneWidget);
      expect(_sheet(find.text(lunar ? '每年（农历）' : '每年（公历）')), findsOneWidget);
      expect(_sheet(find.text('下次日期')), findsOneWidget);
      expect(
        _sheet(find.text(fmtDate(day.nextOccurrence(DateTime.now())))),
        findsWidgets,
      );
      await _tap(tester, _button('关闭'));
      expect(_snapshot(prefs), before);
    }
  });

  testWidgets(
    'detail edit handoff preserves identity, recurrence and cancellation',
    (tester) async {
      final day = ImportantDay(
        id: 'edited',
        title: '原纪念日',
        date: DateTime(2025, 1, 29),
        yearlyRepeat: true,
        lunarRepeat: true,
      );
      final other = ImportantDay(
        id: 'other',
        title: '保留记录',
        date: DateTime(2090, 1, 1),
      );
      final (prefs, _) = await _mount(tester, [day, other]);
      final before = _snapshot(prefs);
      await _open(tester, day.id);
      await _tap(tester, _button('编辑重要日'));
      expect(_sheet(find.text('重要日详情')), findsNothing);
      expect(_sheet(find.byType(TextField)), findsOneWidget);
      await tester.enterText(_sheet(find.byType(TextField)), '未保存的修改');
      await _tap(tester, _button('取消'));
      expect(_snapshot(prefs), before);
      await _open(tester, day.id);
      await _tap(tester, _button('编辑重要日'));
      await tester.enterText(_sheet(find.byType(TextField)), '  更新纪念日  ');
      await _tap(tester, _button('保存'));
      final reread = _reload(prefs).items;
      expect(reread.singleWhere((item) => item.id == day.id).toJson(), {
        ...day.toJson(),
        'title': '更新纪念日',
      });
      expect(
        reread.singleWhere((item) => item.id == other.id).toJson(),
        other.toJson(),
      );
      await _open(tester, day.id);
      expect(_sheet(find.text('更新纪念日')), findsOneWidget);
      await _tap(tester, _button('关闭'));
    },
  );

  testWidgets(
    'open details refresh from repository and handle record removal',
    (tester) async {
      final day = ImportantDay(
        id: 'live',
        title: '原始记录',
        date: DateTime(2025, 1, 29),
      );
      final (prefs, services) = await _mount(tester, [day]);
      await _open(tester, day.id);
      services.days.items.single.title = '同步后的记录';
      await services.days.save();
      await tester.pumpAndSettle();
      expect(_sheet(find.text('同步后的记录')), findsOneWidget);
      expect(_sheet(find.text('原始记录')), findsNothing);
      await services.days.remove(day.id);
      await tester.pumpAndSettle();
      expect(_sheet(find.text('这条重要日已不存在。')), findsOneWidget);
      expect(_button('编辑重要日'), findsNothing);
      await _tap(tester, _button('关闭'));
      expect(_reload(prefs).items, isEmpty);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow double-text detail remains scrollable with reachable actions',
    (tester) async {
      final day = ImportantDay(
        id: 'long-title',
        title: '和最重要的人一起纪念这一段值得永远珍藏的美好时光并继续期待未来',
        date: DateTime(2099, 12, 31),
      );
      final (prefs, _) = await _mount(
        tester,
        [day],
        size: const Size(320, 568),
        scale: 2,
      );
      final before = _snapshot(prefs);
      await _open(tester, day.id);
      for (final target in [
        _sheet(find.text(day.title)),
        _sheet(find.text('原始日期')),
        _sheet(find.text('不重复')),
        _button('编辑重要日'),
        _button('关闭'),
      ]) {
        await _reach(tester, target);
        final bounds = tester.getRect(target);
        expect(bounds.left, greaterThanOrEqualTo(0));
        expect(bounds.right, lessThanOrEqualTo(320));
      }
      await _tap(tester, _button('关闭'));
      expect(_snapshot(prefs), before);
    },
  );

  testWidgets(
    'details inherit light, dark, pure-black colors and selected font',
    (tester) async {
      for (final mode in ['light', 'dark', 'black']) {
        final scheme = SchemeFactory.generate(
          seedArgb: xushiDefaultSeed,
          brightness: mode == 'light' ? Brightness.light : Brightness.dark,
          style: XushiColorStyle.tinted,
          pureBlack: mode == 'black',
        );
        final day = ImportantDay(
          id: 'themed',
          title: '主题纪念日',
          date: DateTime(2090, 5, 6),
        );
        await _mount(tester, [
          day,
        ], theme: SchemeFactory.themeData(scheme, 'serif'));
        await _open(tester, day.id);
        final title = _sheet(find.text(day.title));
        final text = tester.widget<RichText>(
          find.descendant(of: title, matching: find.byType(RichText)),
        );
        expect(text.text.style!.fontFamily, 'serif');
        expect(text.text.style!.color, scheme.onSurface);
        expect(Theme.of(tester.element(title)).colorScheme, scheme);
        await _tap(tester, _button('关闭'));
      }
    },
  );
}
