import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/schedule_page.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/ui/global_glass.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _scheduleKey = 'flutter.seq.schedule.v1';
const _error = '保存失败，请重试。';

DateTime _day([int offset = 0]) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + offset);
}

ScheduleEvent _original() => ScheduleEvent(
  id: 'edited',
  title: '原日程',
  date: _day(),
  startMinutes: 540,
  endMinutes: 600,
  note: '原备注',
);
ScheduleEvent _other() =>
    ScheduleEvent(id: 'kept', title: '保留记录', date: _day(), startMinutes: 660);

class _Disk {
  final data = <String, Object>{
    _scheduleKey: jsonEncode([_original().toJson(), _other().toJson()]),
    'flutter.seq.days.v1': '[]',
    'flutter.seq.days.seeded': true,
    'flutter.seq.study.v1': '[]',
    'flutter.seq.study.seeded': true,
  };
  final writes = <String>[];
  int eventWrites = 0;
  Completer<void>? release;
  bool reject = false;
  bool throwing = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    writes.add(key);
    if (key == _scheduleKey) {
      eventWrites++;
      final barrier = release;
      release = null;
      if (barrier != null) await barrier.future;
      if (reject) {
        if (throwing) throw PlatformException(code: 'write_failed');
        return false;
      }
    }
    if (call.method == 'remove') {
      data.remove(key);
    } else {
      data[key] = args['value']!;
    }
    return true;
  }
}

Future<(_Disk, Services)> _mount(
  WidgetTester tester, {
  Size size = const Size(600, 1000),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    _channel,
    disk.handle,
  );
  final services = await Services.load();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      null,
    );
    SharedPreferences.resetStatic();
  });
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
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
  return (disk, services);
}

Finder _sheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);
Finder _field(String label) => _sheet(
  find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  ),
);
Finder get _title => _field('标题');
Finder get _note => _field('备注（选填）');
Finder _button(String label) => _sheet(
  find.byWidgetPredicate(
    (widget) =>
        (widget is ButtonStyleButton || widget is LiquidGlassButton) &&
        (widget as dynamic).child is Text &&
        ((widget as dynamic).child as Text).data == label,
  ),
);
Future<void> _reach(WidgetTester tester, Finder target) async {
  final scroll = find.byType(BottomSheet).evaluate().isNotEmpty
      ? _sheet(find.byType(Scrollable)).first
      : find.byType(Scrollable).first;
  for (var i = 0; i < 40; i++) {
    if (target.evaluate().isNotEmpty &&
        target.hitTestable().evaluate().isNotEmpty)
      return;
    final viewport = tester.getRect(scroll);
    final above =
        target.evaluate().isNotEmpty &&
        tester.getRect(target).center.dy < viewport.top;
    await tester.timedDragFrom(
      Offset(viewport.left + 8, viewport.center.dy),
      Offset(0, above ? 150 : -150),
      const Duration(milliseconds: 350),
    );
    await tester.pumpAndSettle();
  }
  fail('Schedule form control not reachable: $target');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, {bool create = false}) async {
  if (create) {
    // Add lives in the shell's fixed header (1.3.0); standalone
    // page tests drive the same entry the header calls.
    tester.state<SchedulePageState>(find.byType(SchedulePage)).openNewEvent();
    await tester.pumpAndSettle();
  } else {
    await _tap(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('edited')),
        matching: find.text('原日程'),
      ),
    );
  }
  expect(_title, findsOneWidget);
}

Future<ScheduleRepo> _reload() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = ScheduleRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void _selectedDay(WidgetTester tester, DateTime day) {
  final heading = tester.widget<PageHeading>(find.byType(PageHeading));
  expect(
    heading.eyebrow,
    startsWith('${day.year}年${day.month}月${day.day}日 · '),
  );
}

Future<void> _pickDate(WidgetTester tester, DateTime date) async {
  await _tap(tester, _sheet(find.text('日期')));
  final dialog = find.byType(DatePickerDialog);
  final labels = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(labels.inputDateModeButtonLabel));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: dialog, matching: find.byType(TextField)),
    labels.formatCompactDate(date),
  );
  await tester.tap(
    find.descendant(of: dialog, matching: find.text(labels.okButtonLabel)),
  );
  await tester.pumpAndSettle();
}

Future<void> _pickTime(
  WidgetTester tester,
  String label,
  TimeOfDay time,
) async {
  await _tap(tester, _sheet(find.text(label)));
  final dialog = find.byType(TimePickerDialog);
  final labels = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(labels.inputTimeModeButtonLabel));
  await tester.pumpAndSettle();
  final fields = find.descendant(of: dialog, matching: find.byType(TextField));
  await tester.enterText(fields.first, time.hour.toString());
  await tester.enterText(fields.last, time.minute.toString());
  await tester.tap(
    find.descendant(of: dialog, matching: find.text(labels.okButtonLabel)),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final create in [false, true]) {
    for (final throwing in [false, true]) {
      testWidgets(
        '${create ? 'new' : 'edited'} event ${throwing ? 'exception' : 'false'} retains draft and retries',
        (tester) async {
          final (disk, services) = await _mount(tester);
          final before = Map<String, Object>.of(disk.data);
          final memory = services.schedule.items
              .map((event) => event.toJson())
              .toList();
          final original = services.schedule.items.first;
          await _open(tester, create: create);
          await tester.enterText(_title, '  待保存的日程  ');
          await tester.enterText(_note, '  第一行\n第二行  ');
          final selected = _day(2);
          await _pickDate(tester, selected);
          await _pickTime(tester, '开始时间', const TimeOfDay(hour: 8, minute: 15));
          await _pickTime(tester, '结束时间', const TimeOfDay(hour: 9, minute: 45));
          disk.reject = true;
          disk.throwing = throwing;
          await _tap(tester, _button('保存'));
          expect(services.schedule.items.first, same(original));
          expect(
            services.schedule.items.map((event) => event.toJson()).toList(),
            memory,
          );
          expect(disk.data, before);
          _selectedDay(tester, _day());
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(find.text(_error), findsOneWidget);
          expect(
            tester.widget<TextField>(_title).controller!.text,
            '  待保存的日程  ',
          );
          expect(
            tester.widget<TextField>(_note).controller!.text,
            '  第一行\n第二行  ',
          );
          expect(tester.widget<TextField>(_title).readOnly, isFalse);
          expect(_sheet(find.text(fmtDate(selected))), findsOneWidget);
          expect(_sheet(find.text('08:15')), findsOneWidget);
          expect(_sheet(find.text('09:45')), findsOneWidget);
          expect(disk.eventWrites, 1);
          expect(tester.takeException(), isNull);
          disk.reject = false;
          await _tap(tester, _button('保存'));
          expect(find.byType(BottomSheet), findsNothing);
          _selectedDay(tester, selected);
          final saved = (await _reload()).items;
          expect(saved, hasLength(create ? 3 : 2));
          expect(
            saved.singleWhere((event) => event.id == 'kept').toJson(),
            _other().toJson(),
          );
          final changed = saved.singleWhere((event) => event.title == '待保存的日程');
          if (create) {
            expect(
              saved.singleWhere((event) => event.id == 'edited').toJson(),
              _original().toJson(),
            );
            expect(changed.id, isNot(anyOf('edited', 'kept')));
          } else {
            expect(changed.id, 'edited');
          }
          expect(changed.toJson(), {
            'id': changed.id,
            'title': '待保存的日程',
            'date': selected.toIso8601String(),
            'startMinutes': 495,
            'endMinutes': 585,
            'note': '第一行\n第二行',
          });
          expect(disk.eventWrites, 2);
          expect(disk.writes.every((key) => key == _scheduleKey), isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'pending save locks controls and changes selected day only after success',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      await _open(tester);
      await tester.enterText(_title, '只保存一次');
      final selected = _day(2);
      await _pickDate(tester, selected);
      final release = Completer<void>();
      disk.release = release;
      await _reach(tester, _button('保存'));
      final point = tester.getCenter(_button('保存'));
      await tester.tapAt(point);
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(_button('保存中…'), findsOneWidget);
      expect(
        tester.widget<LiquidGlassButton>(_button('保存中…')).onPressed,
        isNull,
      );
      expect(tester.widget<ButtonStyleButton>(_button('取消')).onPressed, isNull);
      for (final field in tester.widgetList<TextField>(
        _sheet(find.byType(TextField)),
      )) {
        expect(field.readOnly, isTrue);
      }
      expect(
        tester
            .widget<IconButton>(
              _sheet(
                find.byWidgetPredicate(
                  (widget) =>
                      widget is IconButton && widget.tooltip == '清除结束时间',
                ),
              ),
            )
            .onPressed,
        isNull,
      );
      for (final label in ['日期', '开始时间', '结束时间']) {
        await _tap(tester, _sheet(find.text(label)));
        expect(find.byType(DatePickerDialog), findsNothing);
        expect(find.byType(TimePickerDialog), findsNothing);
      }
      expect(disk.eventWrites, 1);
      expect(disk.data, before);
      expect(services.schedule.items.first.toJson(), _original().toJson());
      _selectedDay(tester, _day());
      release.complete();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      _selectedDay(tester, selected);
      expect((await _reload()).items.first.toJson(), {
        ..._original().toJson(),
        'title': '只保存一次',
        'date': selected.toIso8601String(),
      });
      expect(disk.eventWrites, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'native pending dismissal cannot close a new form or force date navigation',
    (tester) async {
      for (final close in ['back', 'barrier', 'drag']) {
        for (final failing in [false, true]) {
          final (disk, services) = await _mount(tester);
          final before = Map<String, Object>.of(disk.data);
          await _open(tester);
          await tester.enterText(_title, '先提交的草稿');
          final selected = _day(2);
          await _pickDate(tester, selected);
          final release = Completer<void>();
          disk.release = release;
          disk.reject = failing;
          disk.throwing = failing;
          await _tap(tester, _button('保存'));
          expect(disk.eventWrites, 1);
          if (close == 'back') {
            await tester.binding.handlePopRoute();
          } else {
            final bounds = tester.getRect(find.byType(BottomSheet));
            if (close == 'barrier') {
              await tester.tapAt(Offset(8, bounds.top / 2));
            } else {
              await tester.timedDragFrom(
                Offset(bounds.center.dx, bounds.top + 16),
                Offset(0, bounds.height + 100),
                const Duration(milliseconds: 500),
              );
            }
          }
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsNothing, reason: close);
          _selectedDay(tester, _day());
          await _open(tester, create: true);
          await tester.enterText(_title, '新表单的未保存草稿');
          release.complete();
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(
            tester.widget<TextField>(_title).controller!.text,
            '新表单的未保存草稿',
          );
          expect(find.text(_error), findsNothing);
          expect(disk.eventWrites, 1);
          _selectedDay(tester, _day());
          if (failing) {
            expect(disk.data, before);
            expect(
              services.schedule.items.first.toJson(),
              _original().toJson(),
            );
          } else {
            expect((await _reload()).items.first.toJson(), {
              ..._original().toJson(),
              'title': '先提交的草稿',
              'date': selected.toIso8601String(),
            });
          }
          await _tap(tester, _button('取消'));
          expect(find.byType(BottomSheet), findsNothing);
          _selectedDay(tester, _day());
          expect(disk.eventWrites, 1);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'cancel before save or after failure preserves data and selected day',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      await _open(tester);
      await tester.enterText(_title, '不保存的修改');
      await tester.enterText(_note, '不保存的备注');
      await _pickDate(tester, _day(2));
      await _tap(tester, _sheet(find.byTooltip('清除结束时间')));
      await _tap(tester, _button('取消'));
      expect(disk.eventWrites, 0);
      expect(disk.data, before);
      _selectedDay(tester, _day());
      await _open(tester);
      expect(tester.widget<TextField>(_title).controller!.text, '原日程');
      expect(tester.widget<TextField>(_note).controller!.text, '原备注');
      expect(_sheet(find.text('10:00')), findsOneWidget);
      await _pickDate(tester, _day(2));
      disk.reject = true;
      await tester.enterText(_title, '失败后取消');
      await _tap(tester, _button('保存'));
      await _tap(tester, _button('取消'));
      expect(disk.eventWrites, 1);
      expect(disk.data, before);
      expect(services.schedule.items.first.toJson(), _original().toJson());
      _selectedDay(tester, _day());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a removed event cannot be recreated by a stale editor', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    await _open(tester);
    await tester.enterText(_title, '过期草稿');
    await services.schedule.remove('edited');
    await tester.pumpAndSettle();
    final afterRemove = Map<String, Object>.of(disk.data);
    await _tap(tester, _button('保存'));
    expect(find.text('这条日程已不存在，请取消后重新打开。'), findsOneWidget);
    expect(tester.widget<LiquidGlassButton>(_button('保存')).onPressed, isNull);
    expect(tester.widget<TextField>(_title).controller!.text, '过期草稿');
    expect(disk.data, afterRemove);
    expect(disk.eventWrites, 1);
    expect(services.schedule.items.single.toJson(), _other().toJson());
    await _tap(tester, _button('取消'));
    expect(find.byType(BottomSheet), findsNothing);
    expect((await _reload()).items.single.toJson(), _other().toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets('old card taps resolve the latest event before rebuild', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    final card = find.byKey(const ValueKey('edited'));
    final title = find.descendant(of: card, matching: find.text('原日程'));
    await _reach(tester, title);
    final point = tester.getCenter(title);
    final latest = ScheduleEvent(
      id: 'edited',
      title: '已经更新的日程',
      date: _day(),
      startMinutes: 720,
      endMinutes: 780,
      note: '已经更新的备注',
    );
    await services.schedule.update(latest);
    // Do not pump: the still-mounted card closes over the old event object.
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_title).controller!.text, latest.title);
    expect(tester.widget<TextField>(_note).controller!.text, latest.note);
    expect(_sheet(find.text('12:00')), findsOneWidget);
    expect(_sheet(find.text('13:00')), findsOneWidget);
    expect(disk.eventWrites, 1);
    await _tap(tester, _button('取消'));
    expect((await _reload()).items.first.toJson(), latest.toJson());
    final updatedTitle = find.descendant(
      of: card,
      matching: find.text(latest.title),
    );
    await _reach(tester, updatedTitle);
    final deletedPoint = tester.getCenter(updatedTitle);
    await services.schedule.remove('edited');
    await tester.tapAt(deletedPoint);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(disk.eventWrites, 2);
    expect((await _reload()).items.single.toJson(), _other().toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow double-text keyboard keeps failure and retry reachable', (
    tester,
  ) async {
    final (disk, services) = await _mount(
      tester,
      size: const Size(320, 568),
      scale: 2,
    );
    final before = Map<String, Object>.of(disk.data);
    await _open(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    await _reach(tester, _title);
    await tester.enterText(_title, '键盘下保留草稿');
    disk.reject = true;
    await _tap(tester, _button('保存'));
    for (final target in [find.text(_error), _button('保存'), _button('取消')]) {
      await _reach(tester, target);
      final bounds = tester.getRect(target);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(320));
      expect(bounds.bottom, lessThanOrEqualTo(288));
    }
    expect(disk.data, before);
    expect(services.schedule.items.first.toJson(), _original().toJson());
    disk.reject = false;
    await _tap(tester, _button('保存'));
    expect(find.byType(BottomSheet), findsNothing);
    expect((await _reload()).items.first.title, '键盘下保留草稿');
    expect(tester.takeException(), isNull);
  });
}
