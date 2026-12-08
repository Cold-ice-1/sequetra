import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/pages/schedule_page.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

void _phone(WidgetTester tester, {Size size = const Size(600, 1200)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

DateTime _day([int offset = 0]) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + offset);
}

Future<void> _mountSchedule(
  WidgetTester tester, {
  double textScale = 1,
  ThemeData? theme,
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
        body: ServicesScope(services: services, child: const SchedulePage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<SharedPreferences> _showSchedule(
  WidgetTester tester,
  List<ScheduleEvent> events, {
  double textScale = 1,
  ThemeData? theme,
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': '[]',
    'seq.study.seeded': true,
    'seq.schedule.v1': jsonEncode(
      events.map((event) => event.toJson()).toList(),
    ),
  });
  await _mountSchedule(tester, textScale: textScale, theme: theme);
  return SharedPreferences.getInstance();
}

ScheduleRepo _reload(SharedPreferences prefs) {
  final repo = ScheduleRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

Finder _row(String id) => find.byKey(ValueKey(id));

Finder _rowText(String id, String text) =>
    find.descendant(of: _row(id), matching: find.text(text));

Finder _delete(String id) =>
    find.descendant(of: _row(id), matching: find.byTooltip('删除'));

Finder _dateChip(DateTime day) => find.byKey(ValueKey(DateUtils.dateOnly(day)));

String _weekday(DateTime day) => '周${'一二三四五六日'[day.weekday - 1]}';

String _heading(DateTime day) =>
    '${day.year}年${day.month}月${day.day}日 · ${_weekday(day)}';

Future<void> _reach(
  WidgetTester tester,
  Finder target, {
  double delta = 180,
}) async {
  await tester.scrollUntilVisible(
    target,
    delta,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _selectDay(WidgetTester tester, DateTime day) async {
  final chip = _dateChip(day);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  expect(chip.hitTestable(), findsOneWidget);
  await tester.tap(chip);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _scrollPageToTop(WidgetTester tester) async {
  // The page list can sit scrolled after ensureVisible aligns a date
  // chip to the top; the heading above the cache extent then leaves
  // the tree. Reset the offset so top-of-page widgets are mounted
  // before asserting on them (CI #109).
  final page = find.byType(Scrollable).first;
  tester.state<ScrollableState>(page).position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _expectSelected(WidgetTester tester, DateTime day) async {
  await _scrollPageToTop(tester);
  expect(
    tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .where((chip) => chip.selected),
    hasLength(1),
  );
  expect(tester.widget<ChoiceChip>(_dateChip(day)).selected, isTrue);
  final data = tester.getSemantics(_dateChip(day)).getSemanticsData();
  expect(data.flagsCollection.isSelected, Tristate.isTrue);
  expect(data.label, contains('${fmtDate(day)}，${_weekday(day)}'));
  expect(find.text(_heading(day)), findsOneWidget);
}

Future<void> _save(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final save = find.widgetWithText(LiquidGlassButton, '保存');
  await tester.scrollUntilVisible(
    save,
    120,
    scrollable: find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  expect(save.hitTestable(), findsOneWidget);
  await tester.tap(save);
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsNothing);
  expect(tester.takeException(), isNull);
}

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

void main() {
  testWidgets(
    'small phone keeps long schedule cards reachable at twice text size',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      final event = ScheduleEvent(
        id: 'long-event',
        title: '完成本学期所有需要认真整理和反复复习的课程笔记并写下自己的学习收获',
        date: _day(),
        startMinutes: 9 * 60 + 15,
        endMinutes: 23 * 60 + 45,
        note: '请携带完整的课程笔记和阅读资料并准备分享本次课程的学习问题和后续安排',
      );
      await _showSchedule(tester, [event], textScale: 2);
      expect(tester.takeException(), isNull);
      for (final text in [event.title, event.timeLabel, event.note!]) {
        await _reach(tester, _rowText(event.id, text));
        expect(tester.widget<Text>(_rowText(event.id, text)).maxLines, isNull);
      }
      await _reach(tester, _delete(event.id));
    },
  );

  testWidgets(
    'date strip exposes labels and selection across all fourteen days',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      final prefs = await _showSchedule(tester, [], textScale: 2);
      final original = prefs.getString('seq.schedule.v1');
      expect(find.byType(ChoiceChip), findsNWidgets(14));
      await tester.ensureVisible(_dateChip(_day()));
      await tester.pumpAndSettle();
      await _expectSelected(tester, _day());
      expect(
        tester.getSemantics(_dateChip(_day())).getSemanticsData().label,
        contains('今天'),
      );
      final dateScroll = find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      );
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: dateScroll, matching: find.byType(Scrollable)),
          )
          .position;
      final initialOffset = position.pixels;
      await tester.drag(dateScroll, const Offset(-160, 0));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(initialOffset));
      for (final offset in [-3, 10, 0]) {
        final day = _day(offset);
        await _selectDay(tester, day);
        await _expectSelected(tester, day);
        expect(
          find.descendant(
            of: _dateChip(day),
            matching: find.text('${day.day}'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: _dateChip(day),
            matching: find.text(offset == 0 ? '今天' : _weekday(day)),
          ),
          findsOneWidget,
        );
      }
      expect(prefs.getString('seq.schedule.v1'), original);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('events are time sorted and filtered by selected calendar day', (
    tester,
  ) async {
    _phone(tester);
    final late = ScheduleEvent(
      id: 'late-event',
      title: '下午的课程',
      date: _day().add(const Duration(hours: 16)),
      startMinutes: 16 * 60,
    );
    final early = ScheduleEvent(
      id: 'early-event',
      title: '早上的课程',
      date: _day(),
      startMinutes: 8 * 60 + 30,
      endMinutes: 10 * 60,
    );
    final other = ScheduleEvent(
      id: 'tomorrow-event',
      title: '明天的课程',
      date: _day(1),
      startMinutes: 7 * 60,
      note: '明天携带的材料',
    );
    final prefs = await _showSchedule(tester, [late, other, early]);
    final original = prefs.getString('seq.schedule.v1');
    expect(
      tester.getTopLeft(_row(early.id)).dy,
      lessThan(tester.getTopLeft(_row(late.id)).dy),
    );
    expect(_rowText(late.id, late.timeLabel), findsOneWidget);
    expect(_rowText(early.id, early.timeLabel), findsOneWidget);
    expect(_row(other.id), findsNothing);
    await _selectDay(tester, _day(1));
    expect(_rowText(other.id, other.title), findsOneWidget);
    expect(_rowText(other.id, other.note!), findsOneWidget);
    expect(_row(early.id), findsNothing);
    expect(_row(late.id), findsNothing);
    await _selectDay(tester, _day());
    expect(
      tester.getTopLeft(_row(early.id)).dy,
      lessThan(tester.getTopLeft(_row(late.id)).dy),
    );
    expect(_row(other.id), findsNothing);
    expect(prefs.getString('seq.schedule.v1'), original);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'card editing cancels and saves against the same event identity',
    (tester) async {
      _phone(tester);
      final kept = ScheduleEvent(
        id: 'same-title-kept',
        title: '同名日程',
        date: _day(),
        startMinutes: 9 * 60,
      );
      final edited = ScheduleEvent(
        id: 'same-title-edited',
        title: kept.title,
        date: _day().add(const Duration(hours: 1)),
        startMinutes: 13 * 60 + 40,
        endMinutes: 15 * 60 + 25,
        note: '原来的日程备注',
      );
      final prefs = await _showSchedule(tester, [kept, edited]);
      final original = prefs.getString('seq.schedule.v1');
      await tester.tap(_rowText(edited.id, edited.title));
      await tester.pumpAndSettle();
      expect(find.text('编辑日程'), findsOneWidget);
      expect(find.text(fmtDate(edited.date)), findsOneWidget);
      expect(find.text('13:40'), findsOneWidget);
      expect(find.text('15:25'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '取消的日程标题');
      await tester.enterText(find.byType(TextField).last, '取消的日程备注');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(prefs.getString('seq.schedule.v1'), original);
      expect(_rowText(edited.id, edited.title), findsOneWidget);

      await tester.tap(_rowText(edited.id, edited.title));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        edited.title,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        edited.note,
      );
      await tester.enterText(find.byType(TextField).first, '  更新后的日程  ');
      await tester.enterText(find.byType(TextField).last, '  更新后的备注  ');
      await _save(tester);
      expect(_reload(prefs).items.map((event) => event.toJson()), [
        kept.toJson(),
        {...edited.toJson(), 'title': '更新后的日程', 'note': '更新后的备注'},
      ]);
      expect(_rowText(edited.id, '更新后的日程'), findsOneWidget);
      expect(_rowText(edited.id, '更新后的备注'), findsOneWidget);
      expect(_rowText(edited.id, edited.timeLabel), findsOneWidget);
      await _mountSchedule(tester);
      expect(_rowText(edited.id, '更新后的日程'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('delete refreshes visible events and preserves another day', (
    tester,
  ) async {
    _phone(tester);
    final removed = ScheduleEvent(
      id: 'removed-event',
      title: '同名日程',
      date: _day(),
      startMinutes: 9 * 60,
    );
    final kept = ScheduleEvent(
      id: 'same-title-kept',
      title: removed.title,
      date: _day(),
      startMinutes: 10 * 60,
      endMinutes: 11 * 60 + 30,
      note: '保留的同名日程备注',
    );
    final otherDay = ScheduleEvent(
      id: 'other-day',
      title: '另一天的日程',
      date: _day(1),
      startMinutes: 12 * 60,
      note: '保留另一天的数据',
    );
    final prefs = await _showSchedule(tester, [removed, kept, otherDay]);
    await tester.tap(_delete(removed.id));
    await tester.pumpAndSettle();
    expect(_reload(prefs).items.map((event) => event.toJson()), [
      kept.toJson(),
      otherDay.toJson(),
    ]);
    expect(_row(removed.id), findsNothing);
    expect(_rowText(kept.id, kept.title), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    await tester.tap(_delete(kept.id));
    await tester.pumpAndSettle();
    expect(_reload(prefs).items.map((event) => event.toJson()), [
      otherDay.toJson(),
    ]);
    expect(_row(kept.id), findsNothing);
    expect(find.text('这一天没有日程'), findsOneWidget);
    await _selectDay(tester, _day(1));
    expect(_rowText(otherDay.id, otherDay.title), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both empty-day actions create for the selected date', (
    tester,
  ) async {
    _phone(tester, size: const Size(320, 568));
    final prefs = await _showSchedule(tester, [], textScale: 2);
    final selected = _day(2);
    await _selectDay(tester, selected);
    await _reach(tester, find.byTooltip('新建日程'), delta: -180);
    await tester.tap(find.byTooltip('新建日程'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text(fmtDate(selected)), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_reload(prefs).items, isEmpty);
    await _reach(tester, find.text('这一天没有日程'));
    final newEvent = find.widgetWithText(LiquidGlassButton, '新建日程');
    await _reach(tester, newEvent);
    await tester.tap(newEvent);
    await tester.pumpAndSettle();
    expect(find.text(fmtDate(selected)), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '选中日期的新日程');
    await _save(tester);
    final saved = _reload(prefs).items.single;
    expect(saved.date, selected);
    expect(saved.title, '选中日期的新日程');
    expect(saved.startMinutes, 9 * 60);
    expect(saved.endMinutes, isNull);
    expect(saved.note, isNull);
    await _reach(tester, _rowText(saved.id, saved.title));
    expect(find.text('这一天没有日程'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('schedule cards inherit $mode theme colors and selected font', (
      tester,
    ) async {
      _phone(tester);
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      final event = ScheduleEvent(
        id: 'themed-event',
        title: '主题日程',
        date: _day(),
        startMinutes: 8 * 60 + 15,
        endMinutes: 10 * 60 + 45,
        note: '主题备注',
      );
      await _showSchedule(tester, [
        event,
      ], theme: SchemeFactory.themeData(scheme, 'serif'));
      for (final item in [
        (text: _rowText(event.id, event.title), color: scheme.onSurface),
        (text: _rowText(event.id, event.timeLabel), color: scheme.primary),
        (text: _rowText(event.id, event.note!), color: scheme.onSurfaceVariant),
        (
          text: find.descendant(
            of: _dateChip(_day()),
            matching: find.text('今天'),
          ),
          color: scheme.onPrimaryContainer,
        ),
        (
          text: find.descendant(
            of: _dateChip(_day(-3)),
            matching: find.text('${_day(-3).day}'),
          ),
          color: scheme.onSurface,
        ),
      ]) {
        final style = _renderedStyle(tester, item.text);
        expect(style.color, item.color);
        expect(style.fontFamily, 'serif');
      }
      final card = find.descendant(
        of: _row(event.id),
        matching: find.byType(Card),
      );
      expect(tester.widget<Card>(card).color, scheme.surfaceContainerLow);
      if (mode == 'black') {
        expect(
          Theme.of(tester.element(card)).scaffoldBackgroundColor,
          Colors.black,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
