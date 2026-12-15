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
const _error = '删除失败，请重试。';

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
  int extraEvents = 0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  if (extraEvents > 0) {
    disk.data[_scheduleKey] = jsonEncode([
      _original().toJson(),
      _other().toJson(),
      for (var i = 0; i < extraEvents; i++)
        ScheduleEvent(
          id: 'extra-$i',
          title: '滚动日程 $i',
          date: _day(),
          startMinutes: 700 + i * 5,
        ).toJson(),
    ]);
  }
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

Future<void> _selectDay(WidgetTester tester, DateTime day) async {
  final chip = find.byKey(ValueKey(day));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

Finder _card(String id, Finder matching) =>
    find.descendant(of: find.byKey(ValueKey(id)), matching: matching);
Finder _delete([String id = 'edited']) => _card(id, find.byTooltip('删除'));
Finder get _retry => _card('edited', find.widgetWithText(TextButton, '重试删除'));

void main() {
  for (final throwing in [false, true]) {
    testWidgets(
      'delete ${throwing ? 'exception' : 'false'} retains record and retries',
      (tester) async {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final original = services.schedule.items.first;
        disk.reject = true;
        disk.throwing = throwing;
        await _tap(tester, _delete());
        expect(services.schedule.items.first, same(original));
        expect(original.toJson(), _original().toJson());
        expect(disk.data, before);
        expect(find.text(_error), findsOneWidget);
        expect(_retry, findsOneWidget);
        expect(disk.eventWrites, 1);
        expect(tester.takeException(), isNull);
        disk.reject = false;
        await _tap(tester, _retry);
        expect(find.byKey(const ValueKey('edited')), findsNothing);
        expect(find.text(_error), findsNothing);
        expect((await _reload()).items.map((item) => item.toJson()), [
          _other().toJson(),
        ]);
        expect(disk.eventWrites, 2);
        await _tap(tester, _delete('kept'));
        expect(find.text('这一天没有日程'), findsOneWidget);
        expect((await _reload()).items, isEmpty);
        expect(disk.data[_scheduleKey], '[]');
        expect(disk.eventWrites, 3);
        expect(disk.writes.every((key) => key == _scheduleKey), isTrue);
        _selectedDay(tester, _day());
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('pending delete locks only its row and preserves another edit', (
    tester,
  ) async {
    for (final failing in [false, true]) {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      final release = Completer<void>();
      disk.release = release;
      await _reach(tester, _delete());
      final point = tester.getCenter(_delete());
      await tester.tapAt(point);
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(disk.eventWrites, 1);
      expect(disk.data, before);
      expect(services.schedule.items.first.toJson(), _original().toJson());
      expect(find.text('正在删除日程…'), findsOneWidget);
      for (final button in tester.widgetList<IconButton>(
        _card('edited', find.byType(IconButton)),
      )) {
        expect(button.onPressed, isNull);
      }
      await _tap(tester, _card('edited', find.text('原日程')));
      await _tap(tester, _card('edited', find.byTooltip('查看详情')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(disk.eventWrites, 1);
      await _tap(tester, _card('kept', find.text('保留记录')));
      await tester.enterText(_title, '保留记录的新名称');
      await _tap(tester, _button('保存'));
      expect(disk.eventWrites, 1);
      if (failing) {
        release.completeError(PlatformException(code: 'write_failed'));
      } else {
        release.complete();
      }
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      final kept = _other()..title = '保留记录的新名称';
      expect((await _reload()).items.map((item) => item.toJson()), [
        if (failing) _original().toJson(),
        kept.toJson(),
      ]);
      if (failing) {
        expect(_retry, findsOneWidget);
        expect(find.text(_error), findsOneWidget);
      }
      expect(disk.eventWrites, 2);
      expect(find.text('正在删除日程…'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'dismissed editor then deletion follows the existing write queue',
    (tester) async {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final release = Completer<void>();
        disk.release = release;
        await _open(tester);
        await tester.enterText(_title, '待保存的日程');
        await _tap(tester, _button('保存'));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await _tap(tester, _delete());
        expect(disk.eventWrites, 1);
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        expect(disk.eventWrites, 2);
        expect(services.schedule.items.map((item) => item.toJson()), [
          _other().toJson(),
        ]);
        expect((await _reload()).items.map((item) => item.toJson()), [
          _other().toJson(),
        ]);
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'queued deletion failure after editor replacement remains retryable',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final editRelease = Completer<void>();
      final deleteRelease = Completer<void>();
      disk.release = editRelease;
      await _open(tester);
      await tester.enterText(_title, '先完成编辑的日程');
      await _tap(tester, _button('保存'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, _delete());
      disk.release = deleteRelease;
      editRelease.complete();
      await tester.pumpAndSettle();
      expect(disk.eventWrites, 2);
      final edited = _original()..title = '先完成编辑的日程';
      expect(services.schedule.items.first.toJson(), edited.toJson());
      expect(find.text('正在删除日程…'), findsOneWidget);
      deleteRelease.completeError(PlatformException(code: 'write_failed'));
      await tester.pumpAndSettle();
      expect(find.text(_error), findsOneWidget);
      expect(_retry, findsOneWidget);
      expect((await _reload()).items.map((item) => item.toJson()), [
        edited.toJson(),
        _other().toJson(),
      ]);
      await _tap(tester, _retry);
      expect(disk.eventWrites, 3);
      expect((await _reload()).items.map((item) => item.toJson()), [
        _other().toJson(),
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'successful edit clears failed deletion and retains timing and notes',
    (tester) async {
      final (disk, _) = await _mount(tester);
      disk.reject = true;
      await _tap(tester, _delete());
      expect(_retry, findsOneWidget);
      await _open(tester);
      await tester.enterText(_title, '编辑后保留的日程');
      await tester.enterText(_note, '编辑后的备注');
      disk.reject = false;
      await _tap(tester, _button('保存'));
      expect(_retry, findsNothing);
      expect(find.text(_error), findsNothing);
      final expected = _original()
        ..title = '编辑后保留的日程'
        ..note = '编辑后的备注';
      expect((await _reload()).items.map((item) => item.toJson()), [
        expected.toJson(),
        _other().toJson(),
      ]);
      expect(disk.eventWrites, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('stale delete and retry cannot remove replaced records', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    await _reach(tester, _delete());
    final deletePoint = tester.getCenter(_delete());
    final edited = _original()..title = '已更新的日程';
    await services.schedule.update(edited);
    await tester.tapAt(deletePoint);
    await tester.pumpAndSettle();
    expect(disk.eventWrites, 1);
    expect((await _reload()).items.first.toJson(), edited.toJson());
    disk.reject = true;
    await _tap(tester, _delete());
    await _reach(tester, _retry);
    final retryPoint = tester.getCenter(_retry);
    disk.reject = false;
    final editedAgain = ScheduleEvent.fromJson(edited.toJson())..title = '再次更新';
    await services.schedule.update(editedAgain);
    await tester.tapAt(retryPoint);
    await tester.pumpAndSettle();
    expect(_retry, findsNothing);
    expect(disk.eventWrites, 3);
    expect((await _reload()).items.first.toJson(), editedAgain.toJson());
    disk.reject = true;
    await _tap(tester, _delete());
    await _reach(tester, _retry);
    final replacementPoint = tester.getCenter(_retry);
    disk.reject = false;
    await services.schedule.remove('edited');
    final replacement = ScheduleEvent(
      id: 'edited',
      title: '同编号的新日程',
      date: _day(),
      startMinutes: 480,
      note: '新备注',
    );
    await services.schedule.add(replacement);
    await tester.tapAt(replacementPoint);
    await tester.pumpAndSettle();
    expect(_retry, findsNothing);
    expect(disk.eventWrites, 6);
    expect((await _reload()).items.last.toJson(), replacement.toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'disposed row lets deletion settle without asynchronous UI errors',
    (tester) async {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final release = Completer<void>();
        disk.release = release;
        await _tap(tester, _delete());
        await tester.pumpWidget(const SizedBox.shrink());
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        final expected = [if (failing) _original().toJson(), _other().toJson()];
        expect(services.schedule.items.map((item) => item.toJson()), expected);
        expect((await _reload()).items.map((item) => item.toJson()), expected);
        if (failing) expect(disk.data, before);
        expect(disk.eventWrites, 1);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('pending and failed deletion survives scrolling offscreen', (
    tester,
  ) async {
    final (disk, services) = await _mount(
      tester,
      size: const Size(400, 600),
      extraEvents: 18,
    );
    final before = Map<String, Object>.of(disk.data);
    final release = Completer<void>();
    disk.release = release;
    await _tap(tester, _delete());
    final last = _card('extra-17', find.text('滚动日程 17'));
    await tester.scrollUntilVisible(
      last,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(_delete().hitTestable(), findsNothing);
    release.completeError(PlatformException(code: 'write_failed'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(disk.data, before);
    expect(services.schedule.items.first.toJson(), _original().toJson());
    for (var i = 0; i < 40 && _delete().hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    await _reach(tester, _retry);
    await tester.scrollUntilVisible(
      last,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 40 && _retry.hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    expect(_retry.hitTestable(), findsOneWidget);
    await _tap(tester, _retry);
    expect((await _reload()).items.any((item) => item.id == 'edited'), isFalse);
    expect(disk.eventWrites, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow double-text deletion error and retry remain reachable', (
    tester,
  ) async {
    final (disk, services) = await _mount(
      tester,
      size: const Size(320, 568),
      scale: 2,
    );
    final before = Map<String, Object>.of(disk.data);
    disk.reject = true;
    await _tap(tester, _delete());
    for (final target in [find.text(_error), _retry]) {
      await _reach(tester, target);
      final bounds = tester.getRect(target);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(320));
      expect(bounds.top, greaterThanOrEqualTo(24));
      expect(bounds.bottom, lessThanOrEqualTo(544));
    }
    expect(disk.data, before);
    expect(services.schedule.items.first.toJson(), _original().toJson());
    disk.reject = false;
    await _tap(tester, _retry);
    expect((await _reload()).items.map((item) => item.toJson()), [
      _other().toJson(),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'switching dates during deletion cannot change navigation or other events',
    (tester) async {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final tomorrow = ScheduleEvent(
          id: 'tomorrow',
          title: '明日保留',
          date: _day(1),
          startMinutes: 500,
          endMinutes: 550,
          note: '不改动',
        );
        await services.schedule.add(tomorrow);
        await tester.pumpAndSettle();
        final before = Map<String, Object>.of(disk.data);
        final release = Completer<void>();
        disk.release = release;
        await _tap(tester, _delete());
        await _selectDay(tester, _day(1));
        expect(find.text('明日保留'), findsOneWidget);
        await _selectDay(tester, _day());
        expect(find.text('正在删除日程…'), findsOneWidget);
        for (final button in tester.widgetList<IconButton>(
          _card('edited', find.byType(IconButton)),
        )) {
          expect(button.onPressed, isNull);
        }
        await _selectDay(tester, _day(1));
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        _selectedDay(tester, _day(1));
        expect(find.text('明日保留'), findsOneWidget);
        expect(find.text(_error), findsNothing);
        final expected = [
          if (failing) _original().toJson(),
          _other().toJson(),
          tomorrow.toJson(),
        ];
        expect(
          (await _reload()).items.map((event) => event.toJson()),
          expected,
        );
        if (failing) expect(disk.data, before);
        await _selectDay(tester, _day());
        expect(find.text('原日程'), failing ? findsOneWidget : findsNothing);
        if (failing) {
          expect(find.text(_error), findsOneWidget);
          expect(_retry, findsOneWidget);
          await _tap(tester, _retry);
          expect((await _reload()).items.map((event) => event.toJson()), [
            _other().toJson(),
            tomorrow.toJson(),
          ]);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'queued date move then deletion failure preserves the moved event',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final editRelease = Completer<void>();
      final deleteRelease = Completer<void>();
      disk.release = editRelease;
      await _open(tester);
      await tester.enterText(_title, '已移至明日');
      await _pickDate(tester, _day(1));
      await _tap(tester, _button('保存'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, _delete());
      disk.release = deleteRelease;
      editRelease.complete();
      await tester.pumpAndSettle();
      _selectedDay(tester, _day());
      expect(find.text('已移至明日'), findsNothing);
      deleteRelease.completeError(PlatformException(code: 'write_failed'));
      await tester.pumpAndSettle();
      final edited = _original()
        ..title = '已移至明日'
        ..date = _day(1);
      expect(services.schedule.items.first.toJson(), edited.toJson());
      expect((await _reload()).items.map((event) => event.toJson()), [
        edited.toJson(),
        _other().toJson(),
      ]);
      _selectedDay(tester, _day());
      await _selectDay(tester, _day(1));
      expect(find.text('已移至明日'), findsOneWidget);
      expect(find.text(_error), findsOneWidget);
      expect(_retry, findsOneWidget);
      await _tap(tester, _retry);
      expect((await _reload()).items.map((event) => event.toJson()), [
        _other().toJson(),
      ]);
      _selectedDay(tester, _day(1));
      expect(find.text('这一天没有日程'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
