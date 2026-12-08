import 'dart:convert';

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

void _phone(WidgetTester tester, {Size size = const Size(600, 900)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
}

DateTime _day() => DateUtils.dateOnly(DateTime.now());

Future<void> _keyboard(WidgetTester tester, double height) async {
  tester.view.viewInsets = FakeViewPadding(bottom: height);
  tester.view.padding = FakeViewPadding(top: 24, bottom: height == 0 ? 24 : 0);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<SharedPreferences> _showSchedule(
  WidgetTester tester, {
  List<ScheduleEvent> events = const [],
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
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          alwaysUse24HourFormat: true,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: ServicesScope(services: services, child: const SchedulePage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return SharedPreferences.getInstance();
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);

Finder _field(String label) => _inSheet(
  find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  ),
);

Finder get _save => _inSheet(find.widgetWithText(LiquidGlassButton, '保存'));
Finder get _cancel => _inSheet(find.widgetWithText(TextButton, '取消'));
Finder get _clearEnd => _inSheet(find.byTooltip('清除结束时间'));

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

Future<void> _openNew(WidgetTester tester) async {
  // The "new" button lives in the page heading: if the list is still
  // scrolled from opening an existing event, the heading can sit
  // above the cache extent and leave the tree, so ensureVisible finds
  // nothing. Reset the page scroll offset first (the 0.3.4
  // Dock-clearance padding changed the list's scroll geometry;
  // see CI #109).
  final page = find.byType(Scrollable).first;
  tester.state<ScrollableState>(page).position.jumpTo(0);
  await tester.pumpAndSettle();
  await _tap(tester, find.byTooltip('新建日程'));
  expect(_inSheet(find.text('新建日程')), findsOneWidget);
}

Future<void> _openExisting(WidgetTester tester, ScheduleEvent event) async {
  final title = find.descendant(
    of: find.byKey(ValueKey(event.id)),
    matching: find.text(event.title),
  );
  await tester.scrollUntilVisible(
    title,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await _tap(tester, title);
  expect(_inSheet(find.text('编辑日程')), findsOneWidget);
}

ScheduleRepo _reload(SharedPreferences prefs) {
  final repo = ScheduleRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

Future<void> _enterPickedTime(WidgetTester tester, TimeOfDay time) async {
  final dialog = find.byType(TimePickerDialog);
  final labels = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(labels.inputTimeModeButtonLabel));
  await tester.pumpAndSettle();
  final fields = find.descendant(of: dialog, matching: find.byType(TextField));
  expect(fields, findsNWidgets(2));
  await tester.enterText(fields.first, time.hour.toString());
  await tester.enterText(fields.last, time.minute.toString());
  await tester.pumpAndSettle();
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

Future<void> _closePicker(
  WidgetTester tester, {
  required Type type,
  required bool save,
}) async {
  final dialog = find.byType(type);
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

Future<void> _pickTime(
  WidgetTester tester,
  String label,
  TimeOfDay time,
) async {
  await _tap(tester, _inSheet(find.text(label)));
  await _enterPickedTime(tester, time);
  await _closePicker(tester, type: TimePickerDialog, save: true);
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
      _phone(tester, size: const Size(320, 568));
      final event = ScheduleEvent(
        id: 'existing-event',
        title: '现有日程',
        date: _day(),
        startMinutes: 8 * 60,
        endMinutes: 10 * 60,
        note: '原备注',
      );
      final prefs = await _showSchedule(tester, events: [event], textScale: 2);
      await _openExisting(tester, event);
      await _keyboard(tester, 280);
      for (final target in [
        _field('标题'),
        _field('备注（选填）'),
        _inSheet(find.text('日期')),
        _inSheet(find.text('开始时间')),
        _inSheet(find.text('结束时间')),
        _clearEnd,
        _cancel,
        _save,
      ]) {
        await _reach(tester, target);
      }
      expect(tester.getRect(_save).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _save);
      await _keyboard(tester, 0);
      expect(_reload(prefs).items.single.toJson(), event.toJson());

      await _openNew(tester);
      await tester.enterText(_field('标题'), '  新日程  ');
      await _reach(tester, _field('备注（选填）'));
      await tester.enterText(_field('备注（选填）'), '  第一行备注\n第二行备注  ');
      await _keyboard(tester, 280);
      for (final target in [
        _field('标题'),
        _field('备注（选填）'),
        _inSheet(find.text('日期')),
        _inSheet(find.text('开始时间')),
        _inSheet(find.text('结束时间')),
        _save,
      ]) {
        await _reach(tester, target);
      }
      expect(tester.getRect(_save).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _save);
      await _keyboard(tester, 0);
      final events = _reload(prefs).items;
      expect(events, hasLength(2));
      final created = events.singleWhere((item) => item.id != event.id);
      expect(created.title, '新日程');
      expect(created.note, '第一行备注\n第二行备注');
      expect(created.date, _day());
      expect(created.startMinutes, 9 * 60);
      expect(created.endMinutes, isNull);
      expect(
        events.singleWhere((item) => item.id == event.id).toJson(),
        event.toJson(),
      );
      expect(find.byType(BottomSheet), findsNothing);

      final originalJson = prefs.getString('seq.schedule.v1');
      await _openNew(tester);
      await _keyboard(tester, 280);
      await _reach(tester, _cancel);
      expect(tester.getRect(_cancel).bottom, lessThanOrEqualTo(568 - 280));
      await _tap(tester, _cancel);
      await _keyboard(tester, 0);
      expect(find.byType(BottomSheet), findsNothing);
      expect(prefs.getString('seq.schedule.v1'), originalJson);
    },
  );

  testWidgets(
    'equal and earlier end disable saving until a later time is chosen',
    (tester) async {
      _phone(tester);
      final prefs = await _showSchedule(tester);
      final originalJson = prefs.getString('seq.schedule.v1');
      await _openNew(tester);
      await tester.enterText(_field('标题'), '时间校验');
      for (final invalid in [
        const TimeOfDay(hour: 9, minute: 0),
        const TimeOfDay(hour: 8, minute: 30),
      ]) {
        await _pickTime(tester, '结束时间', invalid);
        expect(_inSheet(find.text('结束时间需晚于开始时间')), findsOneWidget);
        expect(tester.widget<LiquidGlassButton>(_save).onPressed, isNull);
        await _tap(tester, _save);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(prefs.getString('seq.schedule.v1'), originalJson);
        expect(_reload(prefs).items, isEmpty);
      }
      await _pickTime(tester, '结束时间', const TimeOfDay(hour: 10, minute: 15));
      expect(_inSheet(find.text('结束时间需晚于开始时间')), findsNothing);
      await _tap(tester, _save);
      final saved = _reload(prefs).items.single;
      expect(saved.startMinutes, 9 * 60);
      expect(saved.endMinutes, 10 * 60 + 15);
    },
  );

  testWidgets(
    'date picker cancellation and selection preserve its date range',
    (tester) async {
      _phone(tester);
      final event = ScheduleEvent(
        id: 'date-fixture',
        title: '日期编辑',
        date: _day(),
        startMinutes: 11 * 60,
        endMinutes: 12 * 60,
      );
      final prefs = await _showSchedule(tester, events: [event]);
      final originalJson = prefs.getString('seq.schedule.v1');
      await _openExisting(tester, event);
      await _tap(tester, _inSheet(find.text('日期')));
      final dialog = find.byType(DatePickerDialog);
      final picker = tester.widget<DatePickerDialog>(dialog);
      expect(picker.initialDate, event.date);
      expect(picker.firstDate, DateTime(2020));
      expect(picker.lastDate, DateTime(2100));
      await _enterPickedDate(tester, DateTime(2020, 2, 29));
      await _closePicker(tester, type: DatePickerDialog, save: false);
      expect(_inSheet(find.text(fmtDate(event.date))), findsOneWidget);
      expect(prefs.getString('seq.schedule.v1'), originalJson);

      await _tap(tester, _inSheet(find.text('日期')));
      expect(tester.widget<DatePickerDialog>(dialog).initialDate, event.date);
      final selected = DateTime(2099, 12, 31);
      await _enterPickedDate(tester, selected);
      await _closePicker(tester, type: DatePickerDialog, save: true);
      expect(_inSheet(find.text(fmtDate(selected))), findsOneWidget);
      expect(prefs.getString('seq.schedule.v1'), originalJson);
      await _tap(tester, _save);
      expect(_reload(prefs).items.single.toJson(), {
        ...event.toJson(),
        'date': selected.toIso8601String(),
      });
    },
  );

  testWidgets(
    'time picker cancel, select and independent clear preserve drafts',
    (tester) async {
      _phone(tester);
      final prefs = await _showSchedule(tester);
      final originalJson = prefs.getString('seq.schedule.v1');
      await _openNew(tester);
      await tester.enterText(_field('标题'), '时间选择');
      expect(_inSheet(find.text('09:00')), findsOneWidget);
      expect(_inSheet(find.text('未设置')), findsOneWidget);
      expect(_clearEnd, findsNothing);

      await _tap(tester, _inSheet(find.text('结束时间')));
      final dialog = find.byType(TimePickerDialog);
      expect(
        tester.widget<TimePickerDialog>(dialog).initialTime,
        const TimeOfDay(hour: 9, minute: 0),
      );
      await _enterPickedTime(tester, const TimeOfDay(hour: 10, minute: 30));
      await _closePicker(tester, type: TimePickerDialog, save: false);
      expect(_inSheet(find.text('未设置')), findsOneWidget);
      expect(_clearEnd, findsNothing);

      await _pickTime(tester, '开始时间', const TimeOfDay(hour: 13, minute: 5));
      expect(_inSheet(find.text('13:05')), findsOneWidget);
      await _tap(tester, _inSheet(find.text('结束时间')));
      expect(
        tester.widget<TimePickerDialog>(dialog).initialTime,
        const TimeOfDay(hour: 13, minute: 5),
      );
      await _enterPickedTime(tester, const TimeOfDay(hour: 14, minute: 45));
      await _closePicker(tester, type: TimePickerDialog, save: true);
      expect(_inSheet(find.text('14:45')), findsOneWidget);
      expect(_clearEnd, findsOneWidget);

      for (final item in [
        (label: '开始时间', initial: const TimeOfDay(hour: 13, minute: 5)),
        (label: '结束时间', initial: const TimeOfDay(hour: 14, minute: 45)),
      ]) {
        await _tap(tester, _inSheet(find.text(item.label)));
        expect(
          tester.widget<TimePickerDialog>(dialog).initialTime,
          item.initial,
        );
        await _enterPickedTime(tester, const TimeOfDay(hour: 16, minute: 20));
        await _closePicker(tester, type: TimePickerDialog, save: false);
      }
      expect(_inSheet(find.text('13:05')), findsOneWidget);
      expect(_inSheet(find.text('14:45')), findsOneWidget);
      expect(prefs.getString('seq.schedule.v1'), originalJson);
      await _tap(tester, _save);
      final event = _reload(prefs).items.single;
      expect(event.startMinutes, 13 * 60 + 5);
      expect(event.endMinutes, 14 * 60 + 45);

      await _openExisting(tester, event);
      await _tap(tester, _clearEnd);
      expect(dialog, findsNothing);
      expect(_inSheet(find.text('未设置')), findsOneWidget);
      expect(_inSheet(find.text('13:05')), findsOneWidget);
      expect(_clearEnd, findsNothing);
      await _tap(tester, _save);
      expect(_reload(prefs).items.single.toJson(), {
        ...event.toJson(),
        'endMinutes': null,
      });
    },
  );

  testWidgets(
    'cancel preserves raw JSON and saved edits keep identity and peers',
    (tester) async {
      _phone(tester);
      final event = ScheduleEvent(
        id: 'existing-event',
        title: '原始日程',
        date: _day(),
        startMinutes: 8 * 60 + 30,
        endMinutes: 10 * 60,
        note: '原始备注',
      );
      final unrelated = ScheduleEvent(
        id: 'unrelated-event',
        title: '另一日的日程',
        date: _day().add(const Duration(days: 1)),
        startMinutes: 13 * 60,
        endMinutes: 15 * 60,
        note: '完整保留的备注',
      );
      final prefs = await _showSchedule(tester, events: [event, unrelated]);
      final originalJson = prefs.getString('seq.schedule.v1');
      await _openExisting(tester, event);
      await tester.enterText(_field('标题'), '不保存的标题');
      await tester.enterText(_field('备注（选填）'), '不保存的备注');
      await _tap(tester, _inSheet(find.text('日期')));
      await _enterPickedDate(tester, DateTime(2030, 1, 2));
      await _closePicker(tester, type: DatePickerDialog, save: true);
      await _pickTime(tester, '开始时间', const TimeOfDay(hour: 7, minute: 15));
      await _tap(tester, _clearEnd);
      await _tap(tester, _cancel);
      expect(find.byType(BottomSheet), findsNothing);
      expect(prefs.getString('seq.schedule.v1'), originalJson);
      expect(_reload(prefs).items.map((item) => item.toJson()), [
        event.toJson(),
        unrelated.toJson(),
      ]);

      await _openExisting(tester, event);
      expect(
        tester.widget<TextField>(_field('标题')).controller!.text,
        event.title,
      );
      expect(
        tester.widget<TextField>(_field('备注（选填）')).controller!.text,
        event.note,
      );
      expect(_inSheet(find.text(fmtDate(event.date))), findsOneWidget);
      expect(_inSheet(find.text('08:30')), findsOneWidget);
      expect(_inSheet(find.text('10:00')), findsOneWidget);
      await tester.enterText(_field('标题'), '  更新后的日程  ');
      await tester.enterText(_field('备注（选填）'), '  \n  ');
      await _tap(tester, _save);
      expect(_reload(prefs).items.map((item) => item.toJson()), [
        {...event.toJson(), 'title': '更新后的日程', 'note': null},
        unrelated.toJson(),
      ]);
    },
  );

  testWidgets(
    'blank title shows a focused visible error and can be corrected',
    (tester) async {
      _phone(tester, size: const Size(320, 568));
      final prefs = await _showSchedule(tester, textScale: 2);
      final originalJson = prefs.getString('seq.schedule.v1');
      await _openNew(tester);
      await tester.enterText(_field('标题'), '   ');
      await _keyboard(tester, 280);
      await _tap(tester, _save);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(prefs.getString('seq.schedule.v1'), originalJson);
      expect(find.text('请输入标题').hitTestable(), findsOneWidget);
      final errorRect = tester.getRect(find.text('请输入标题'));
      expect(errorRect.top, greaterThanOrEqualTo(24));
      expect(errorRect.bottom, lessThanOrEqualTo(568 - 280));
      final editable = tester.widget<EditableText>(
        find.descendant(of: _field('标题'), matching: find.byType(EditableText)),
      );
      expect(editable.focusNode.hasFocus, isTrue);
      expect(
        tester.widget<TextField>(_field('标题')).decoration!.errorText,
        '请输入标题',
      );
      await tester.enterText(_field('标题'), '  有效标题  ');
      await tester.pumpAndSettle();
      expect(find.text('请输入标题'), findsNothing);
      await _tap(tester, _save);
      await _keyboard(tester, 0);
      expect(_reload(prefs).items.single.title, '有效标题');
      expect(find.byType(BottomSheet), findsNothing);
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
      await _showSchedule(
        tester,
        theme: SchemeFactory.themeData(scheme, 'serif'),
      );
      await _openNew(tester);
      for (final label in ['新建日程', '日程信息', '日期与时间', '日期', '开始时间', '结束时间']) {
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
      for (final field in tester.widgetList<EditableText>(
        _inSheet(find.byType(EditableText)),
      )) {
        expect(field.style.fontFamily, 'serif');
        expect(field.style.color, scheme.onSurface);
      }
      final editorTheme = Theme.of(tester.element(_field('标题')));
      expect(editorTheme.colorScheme, scheme);
      if (mode == 'black') {
        expect(editorTheme.scaffoldBackgroundColor, Colors.black);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
