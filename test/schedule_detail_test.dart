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

DateTime _day([int offset = 0]) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + offset);
}

Future<(SharedPreferences, Services)> _mount(
  WidgetTester tester,
  List<ScheduleEvent> events, {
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
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': '[]',
    'seq.study.seeded': true,
    'seq.schedule.v1':
        jsonEncode(events.map((event) => event.toJson()).toList()),
  });
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(
      body: ServicesScope(services: services, child: const SchedulePage()),
    ),
  ));
  await tester.pumpAndSettle();
  return (await SharedPreferences.getInstance(), services);
}

Finder _sheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);
Finder _button(String label) => _sheet(find.byWidgetPredicate((widget) =>
    (widget is ButtonStyleButton || widget is LiquidGlassButton) &&
    (widget as dynamic).child is Text &&
    ((widget as dynamic).child as Text).data == label));
Finder _field(String label) => _sheet(find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label));
Finder _entry(String id) => find.descendant(
    of: find.byKey(ValueKey(id)), matching: find.byTooltip('查看详情'));

Future<void> _reach(WidgetTester tester, Finder target) async {
  final scroll = find.byType(BottomSheet).evaluate().isNotEmpty
      ? _sheet(find.byType(Scrollable)).first
      : find.byType(Scrollable).first;
  for (var attempt = 0; attempt < 40; attempt++) {
    if (target.evaluate().isNotEmpty &&
        target.hitTestable().evaluate().isNotEmpty) {
      expect(tester.takeException(), isNull);
      return;
    }
    final viewport = tester.getRect(scroll);
    final above = target.evaluate().isNotEmpty &&
        tester.getRect(target).center.dy < viewport.top;
    await tester.timedDragFrom(Offset(viewport.left + 8, viewport.center.dy),
        Offset(0, above ? 170 : -170), const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
  fail('Schedule detail control is not reachable: $target');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _open(WidgetTester tester, String id) async {
  await _tap(tester, _entry(id));
  expect(_sheet(find.text('日程详情')), findsOneWidget);
}

Map<String, Object?> _snapshot(SharedPreferences prefs) =>
    {for (final key in prefs.getKeys()) key: prefs.get(key)};

ScheduleRepo _reload(SharedPreferences prefs) {
  final repo = ScheduleRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  testWidgets('selected event details close, back and dismiss without writes',
      (tester) async {
    const note = '  第一行备注\n第二行备注\n\n保留空行和末尾空格  ';
    final events = [
      ScheduleEvent(
          id: 'other', title: '另一条安排', date: _day(), startMinutes: 480),
      ScheduleEvent(
          id: 'selected',
          title: '选中的安排',
          date: _day(),
          startMinutes: 600,
          endMinutes: 630,
          note: note),
    ];
    final (prefs, _) = await _mount(tester, events);
    final before = _snapshot(prefs);
    for (final close in ['button', 'back', 'barrier']) {
      await _open(tester, 'selected');
      expect(_sheet(find.text('选中的安排')), findsOneWidget);
      expect(_sheet(find.text('另一条安排')), findsNothing);
      expect(_sheet(find.byType(TextField)), findsNothing);
      expect(_sheet(find.text('10:00 – 10:30')), findsOneWidget);
      expect(_sheet(find.text(fmtDate(_day()))), findsOneWidget);
      expect(_sheet(find.text(note)), findsOneWidget);
      if (close == 'button') {
        await _tap(tester, _button('关闭'));
      } else if (close == 'back') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tapAt(const Offset(8, 40));
      }
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(_snapshot(prefs), before);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('time bounds and absent notes are shown without inventing an end',
      (tester) async {
    for (final fixture in [
      (start: 0, end: 1439, note: null, label: '00:00 – 23:59'),
      (start: 1439, end: null, note: '', label: '23:59'),
      (start: 540, end: null, note: null, label: '09:00'),
    ]) {
      final event = ScheduleEvent(
        id: 'times',
        title: '时间边界',
        date: _day(),
        startMinutes: fixture.start,
        endMinutes: fixture.end,
        note: fixture.note,
      );
      final (prefs, _) = await _mount(tester, [event]);
      final before = _snapshot(prefs);
      await _open(tester, event.id);
      expect(_sheet(find.text(fixture.label)), findsOneWidget);
      expect(_sheet(find.text('未设置结束时间')),
          fixture.end == null ? findsOneWidget : findsNothing);
      expect(_sheet(find.text('暂无备注')), findsOneWidget);
      await _tap(tester, _button('关闭'));
      expect(_snapshot(prefs), before);
    }
  });

  testWidgets('details follow the selected calendar day without changing it',
      (tester) async {
    final tomorrow = _day(1);
    final events = [
      ScheduleEvent(
          id: 'today', title: '今天安排', date: _day(), startMinutes: 600),
      ScheduleEvent(
          id: 'tomorrow', title: '明天安排', date: tomorrow, startMinutes: 720),
    ];
    final (prefs, _) = await _mount(tester, events);
    final before = _snapshot(prefs);
    final chip = find.byKey(ValueKey(tomorrow));
    expect(chip.hitTestable(), findsOneWidget);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await _open(tester, 'tomorrow');
    expect(_sheet(find.text(fmtDate(tomorrow))), findsOneWidget);
    expect(_sheet(find.text('明天安排')), findsOneWidget);
    await _tap(tester, _button('关闭'));
    expect(
        tester
            .getSemantics(chip)
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isTrue);
    expect(find.byKey(const ValueKey('today')), findsNothing);
    expect(_snapshot(prefs), before);
  });

  testWidgets('rapid detail and edit touches leave only one intended sheet',
      (tester) async {
    final event = ScheduleEvent(
        id: 'rapid', title: '连续点击', date: _day(), startMinutes: 600);
    final (prefs, _) = await _mount(tester, [event]);
    final before = _snapshot(prefs);
    await _reach(tester, _entry(event.id));
    final entryPoint = tester.getCenter(_entry(event.id));
    await tester.tapAt(entryPoint);
    await tester.tapAt(entryPoint);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await _reach(tester, _button('编辑日程'));
    final editPoint = tester.getCenter(_button('编辑日程'));
    await tester.tapAt(editPoint);
    await tester.tapAt(editPoint);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(_field('标题'), findsOneWidget);
    await _tap(tester, _button('取消'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(SchedulePage), findsOneWidget);
    expect(_snapshot(prefs), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'detail edit preserves data on cancel and saves date, title and note',
      (tester) async {
    final event = ScheduleEvent(
        id: 'edited',
        title: '原安排',
        date: _day(),
        startMinutes: 600,
        endMinutes: 700,
        note: '原备注');
    final other = ScheduleEvent(
        id: 'other', title: '保留安排', date: _day(), startMinutes: 800);
    final (prefs, _) = await _mount(tester, [event, other]);
    final before = _snapshot(prefs);
    await _open(tester, event.id);
    await _tap(tester, _button('编辑日程'));
    expect(_sheet(find.text('日程详情')), findsNothing);
    await tester.enterText(_field('标题'), '取消的安排');
    await tester.enterText(_field('备注（选填）'), '取消的备注');
    await _tap(tester, _button('取消'));
    expect(_snapshot(prefs), before);
    await _open(tester, event.id);
    await _tap(tester, _button('编辑日程'));
    await tester.enterText(_field('标题'), '  更新安排  ');
    await tester.enterText(_field('备注（选填）'), '  第一行\n第二行  ');
    await _tap(tester, _sheet(find.text('日期')));
    final dialog = find.byType(DatePickerDialog);
    final labels = MaterialLocalizations.of(tester.element(dialog));
    await tester.tap(find.byTooltip(labels.inputDateModeButtonLabel));
    await tester.pumpAndSettle();
    final next = _day(1);
    await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)),
        labels.formatCompactDate(next));
    await tester.tap(
        find.descendant(of: dialog, matching: find.text(labels.okButtonLabel)));
    await tester.pumpAndSettle();
    await _tap(tester, _button('保存'));
    final reread = _reload(prefs).items;
    expect(reread.singleWhere((item) => item.id == event.id).toJson(), {
      ...event.toJson(),
      'title': '更新安排',
      'note': '第一行\n第二行',
      'date': next.toIso8601String()
    });
    expect(reread.singleWhere((item) => item.id == other.id).toJson(),
        other.toJson());
    expect(
        tester
            .getSemantics(find.byKey(ValueKey(next)))
            .getSemanticsData()
            .flagsCollection
            .isSelected,
        Tristate.isTrue);
    await _open(tester, event.id);
    expect(_sheet(find.text('更新安排')), findsOneWidget);
    expect(_sheet(find.text('第一行\n第二行')), findsOneWidget);
    expect(_sheet(find.text(fmtDate(next))), findsOneWidget);
    await _tap(tester, _button('关闭'));
  });

  testWidgets('open details reflect repository updates and removal by identity',
      (tester) async {
    final event = ScheduleEvent(
        id: 'live', title: '原记录', date: _day(), startMinutes: 600);
    final (prefs, services) = await _mount(tester, [event]);
    await _open(tester, event.id);
    services.schedule.items.single
      ..title = '已更新记录'
      ..date = _day(1)
      ..startMinutes = 720
      ..endMinutes = 780
      ..note = '新备注';
    await services.schedule.save();
    await tester.pumpAndSettle();
    expect(_sheet(find.text('已更新记录')), findsOneWidget);
    expect(_sheet(find.text('12:00 – 13:00')), findsOneWidget);
    expect(_sheet(find.text(fmtDate(_day(1)))), findsOneWidget);
    expect(_sheet(find.text('新备注')), findsOneWidget);
    await services.schedule.remove(event.id);
    await tester.pumpAndSettle();
    expect(_sheet(find.text('这条日程已不存在。')), findsOneWidget);
    expect(_button('编辑日程'), findsNothing);
    await _tap(tester, _button('关闭'));
    expect(_reload(prefs).items, isEmpty);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'narrow double-text details keep long content and actions reachable',
      (tester) async {
    final event = ScheduleEvent(
      id: 'long',
      title: '把这一段需要认真安排和完整记录的学习与生活时光写进日程并保留所有细节',
      date: _day(),
      startMinutes: 600,
      endMinutes: 720,
      note: List.generate(8, (i) => '第${i + 1}行需要完整保留的备注，包含具体安排与需要提前准备的事情。')
          .join('\n'),
    );
    final (prefs, _) =
        await _mount(tester, [event], size: const Size(320, 568), scale: 2);
    final before = _snapshot(prefs);
    await _open(tester, event.id);
    for (final target in [
      _sheet(find.text(event.title)),
      _sheet(find.text(event.timeLabel)),
      _sheet(find.text(event.note!)),
      _button('编辑日程'),
      _button('关闭'),
    ]) {
      await _reach(tester, target);
      final bounds = tester.getRect(target);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(320));
    }
    await _tap(tester, _button('关闭'));
    expect(_snapshot(prefs), before);
  });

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
      final event = ScheduleEvent(
          id: 'theme', title: '主题安排', date: _day(), startMinutes: 600);
      await _mount(tester, [event],
          theme: SchemeFactory.themeData(scheme, 'serif'));
      await _open(tester, event.id);
      final title = _sheet(find.text(event.title));
      final text = tester.widget<RichText>(
          find.descendant(of: title, matching: find.byType(RichText)));
      expect(text.text.style!.fontFamily, 'serif');
      expect(text.text.style!.color, scheme.onSurface);
      expect(Theme.of(tester.element(title)).colorScheme, scheme);
      await _tap(tester, _button('关闭'));
    }
  });
}
