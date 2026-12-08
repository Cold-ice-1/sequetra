import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/days_page.dart';
import 'package:xushi/ui/global_glass.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _daysKey = 'flutter.seq.days.v1';
const _error = '保存失败，请重试。';

ImportantDay _original() => ImportantDay(
    id: 'edited',
    title: '原纪念日',
    date: DateTime(2025, 1, 29),
    yearlyRepeat: true,
    lunarRepeat: true);
ImportantDay _other() =>
    ImportantDay(id: 'kept', title: '保留记录', date: DateTime(2090, 5, 6));

class _Disk {
  final data = <String, Object>{
    _daysKey: jsonEncode([_original().toJson(), _other().toJson()]),
    'flutter.seq.days.seeded': true,
    'flutter.seq.study.v1': '[]',
    'flutter.seq.study.seeded': true,
  };
  final writes = <String>[];
  int dayWrites = 0;
  Completer<void>? release;
  bool reject = false;
  bool throwing = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    writes.add(key);
    if (key == _daysKey) {
      dayWrites++;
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

Future<(_Disk, Services)> _mount(WidgetTester tester,
    {Size size = const Size(600, 1000), double scale = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, disk.handle);
  final services = await Services.load();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    SharedPreferences.resetStatic();
  });
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(
        body: ServicesScope(services: services, child: const DaysPage())),
  ));
  await tester.pumpAndSettle();
  return (disk, services);
}

Finder _sheet(Finder matching) =>
    find.descendant(of: find.byType(BottomSheet), matching: matching);
Finder get _field => _sheet(find.byType(TextField));
Finder _button(String label) => _sheet(find.byWidgetPredicate((widget) =>
    (widget is ButtonStyleButton || widget is LiquidGlassButton) &&
    (widget as dynamic).child is Text &&
    ((widget as dynamic).child as Text).data == label));
Finder _toggle(String label) =>
    _sheet(find.widgetWithText(SwitchListTile, label));

Future<void> _reach(WidgetTester tester, Finder target) async {
  final scroll = find.byType(BottomSheet).evaluate().isNotEmpty
      ? _sheet(find.byType(Scrollable)).first
      : find.byType(Scrollable).first;
  for (var i = 0; i < 40; i++) {
    if (target.evaluate().isNotEmpty &&
        target.hitTestable().evaluate().isNotEmpty) return;
    final viewport = tester.getRect(scroll);
    final above = target.evaluate().isNotEmpty &&
        tester.getRect(target).center.dy < viewport.top;
    await tester.timedDragFrom(Offset(viewport.left + 8, viewport.center.dy),
        Offset(0, above ? 150 : -150), const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }
  fail('Day form control not reachable: $target');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, {bool create = false}) async {
  await _tap(
      tester,
      create
          ? find.byTooltip('新建重要日')
          : find.descendant(
              of: find.byKey(const ValueKey('edited')),
              matching: find.text('原纪念日')));
  expect(_field, findsOneWidget);
}

Future<DaysRepo> _reload() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = DaysRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  for (final create in [false, true]) {
    for (final throwing in [false, true]) {
      testWidgets(
          '${create ? 'new' : 'edited'} day ${throwing ? 'exception' : 'false'} retains draft and retries',
          (tester) async {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final memory = services.days.items.map((day) => day.toJson()).toList();
        disk.reject = true;
        disk.throwing = throwing;
        await _open(tester, create: create);
        await tester.enterText(_field, '  待保存的纪念日  ');
        await _tap(tester, _button('保存'));
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text(_error), findsOneWidget);
        expect(
            tester.widget<TextField>(_field).controller!.text, '  待保存的纪念日  ');
        expect(tester.widget<TextField>(_field).readOnly, isFalse);
        expect(services.days.items.map((day) => day.toJson()).toList(), memory);
        expect(disk.data, before);
        expect(disk.dayWrites, 1);
        expect(tester.takeException(), isNull);
        if (!create) {
          expect(tester.widget<SwitchListTile>(_toggle('每年重复')).value, isTrue);
          expect(tester.widget<SwitchListTile>(_toggle('按农历重复')).value, isTrue);
        }
        disk.reject = false;
        await _tap(tester, _button('保存'));
        expect(find.byType(BottomSheet), findsNothing);
        final saved = (await _reload()).items;
        expect(saved, hasLength(create ? 3 : 2));
        expect(saved.singleWhere((day) => day.id == 'kept').toJson(),
            _other().toJson());
        final changed = saved.singleWhere((day) => day.title == '待保存的纪念日');
        if (create) {
          expect(saved.singleWhere((day) => day.id == 'edited').toJson(),
              _original().toJson());
          expect(changed.id, isNot(anyOf('edited', 'kept')));
          expect(changed.yearlyRepeat, isFalse);
          expect(changed.lunarRepeat, isFalse);
        } else {
          expect(
              changed.toJson(), {..._original().toJson(), 'title': '待保存的纪念日'});
        }
        expect(disk.dayWrites, 2);
        expect(disk.writes.every((key) => key == _daysKey), isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'pending save stays open, locks controls and ignores duplicate touches',
      (tester) async {
    final (disk, services) = await _mount(tester);
    final before = Map<String, Object>.of(disk.data);
    final release = Completer<void>();
    disk.release = release;
    await _open(tester);
    await tester.enterText(_field, '只保存一次');
    await _reach(tester, _button('保存'));
    final point = tester.getCenter(_button('保存'));
    await tester.tapAt(point);
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(_button('保存中…'), findsOneWidget);
    expect(tester.widget<LiquidGlassButton>(_button('保存中…')).onPressed, isNull);
    expect(tester.widget<ButtonStyleButton>(_button('取消')).onPressed, isNull);
    expect(tester.widget<TextField>(_field).readOnly, isTrue);
    for (final toggle in tester
        .widgetList<SwitchListTile>(_sheet(find.byType(SwitchListTile)))) {
      expect(toggle.onChanged, isNull);
    }
    await _tap(tester, _sheet(find.text('日期')));
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(disk.dayWrites, 1);
    expect(disk.data, before);
    expect(services.days.items.first.toJson(), _original().toJson());
    release.complete();
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect((await _reload()).items.first.toJson(),
        {..._original().toJson(), 'title': '只保存一次'});
    expect(disk.dayWrites, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'explicit pending dismissal cannot let old completion close a new editor',
      (tester) async {
    for (final close in ['back', 'barrier', 'drag']) {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final release = Completer<void>();
        disk.release = release;
        disk.reject = failing;
        disk.throwing = failing;
        await _open(tester);
        await tester.enterText(_field, '先提交的草稿');
        await _tap(tester, _button('保存'));
        expect(disk.dayWrites, 1);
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
                const Duration(milliseconds: 500));
          }
        }
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing, reason: close);
        await _open(tester);
        await tester.enterText(_field, '新表单的未保存草稿');
        release.complete();
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(tester.widget<TextField>(_field).controller!.text, '新表单的未保存草稿');
        expect(find.text(_error), findsNothing);
        expect(disk.dayWrites, 1);
        if (failing) {
          expect(disk.data, before);
          expect(services.days.items.first.toJson(), _original().toJson());
        } else {
          expect(services.days.items.first.title, '先提交的草稿');
          expect((await _reload()).items.first.title, '先提交的草稿');
        }
        await _tap(tester, _button('取消'));
        expect(find.byType(BottomSheet), findsNothing);
        expect(disk.dayWrites, 1);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
      'cancel before saving or after failure never changes original data',
      (tester) async {
    final (disk, services) = await _mount(tester);
    final before = Map<String, Object>.of(disk.data);
    await _open(tester);
    await tester.enterText(_field, '不保存的修改');
    await _tap(tester, _toggle('每年重复'));
    await _tap(tester, _button('取消'));
    expect(disk.dayWrites, 0);
    expect(disk.data, before);
    await _open(tester);
    expect(tester.widget<TextField>(_field).controller!.text, '原纪念日');
    expect(tester.widget<SwitchListTile>(_toggle('每年重复')).value, isTrue);
    disk.reject = true;
    await tester.enterText(_field, '失败后取消');
    await _tap(tester, _button('保存'));
    await _tap(tester, _button('取消'));
    expect(disk.dayWrites, 1);
    expect(disk.data, before);
    expect(services.days.items.first.toJson(), _original().toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets('a removed day cannot be recreated by a stale editor',
      (tester) async {
    final (disk, services) = await _mount(tester);
    await _open(tester);
    await tester.enterText(_field, '过期草稿');
    await services.days.remove('edited');
    await tester.pumpAndSettle();
    final afterRemove = Map<String, Object>.of(disk.data);
    await _tap(tester, _button('保存'));
    expect(find.text('这条重要日已不存在，请取消后重新打开。'), findsOneWidget);
    expect(tester.widget<LiquidGlassButton>(_button('保存')).onPressed, isNull);
    expect(tester.widget<TextField>(_field).controller!.text, '过期草稿');
    expect(disk.data, afterRemove);
    expect(disk.dayWrites, 1);
    expect(services.days.items.single.toJson(), _other().toJson());
    await _tap(tester, _button('取消'));
    expect(find.byType(BottomSheet), findsNothing);
    expect((await _reload()).items.single.toJson(), _other().toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow double-text keyboard keeps failure and retry reachable',
      (tester) async {
    final (disk, services) =
        await _mount(tester, size: const Size(320, 568), scale: 2);
    final before = Map<String, Object>.of(disk.data);
    await _open(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    await _reach(tester, _field);
    await tester.enterText(_field, '键盘下保留草稿');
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
    expect(services.days.items.first.toJson(), _original().toJson());
    disk.reject = false;
    await _tap(tester, _button('保存'));
    expect(find.byType(BottomSheet), findsNothing);
    expect((await _reload()).items.first.title, '键盘下保留草稿');
    expect(tester.takeException(), isNull);
  });
}
