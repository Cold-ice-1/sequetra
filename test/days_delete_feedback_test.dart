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
const _error = '删除失败，请重试。';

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
    {Size size = const Size(600, 1000),
    double scale = 1,
    int extraDays = 0}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  if (extraDays > 0) {
    disk.data[_daysKey] = jsonEncode([
      _original().toJson(),
      _other().toJson(),
      for (var i = 0; i < extraDays; i++)
        ImportantDay(
                id: 'extra-$i',
                title: '滚动纪念日 $i',
                date: DateTime(2080, 1, i + 1))
            .toJson(),
    ]);
  }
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
      final original = services.days.items.first;
      disk.reject = true;
      disk.throwing = throwing;
      await _tap(tester, _delete());
      expect(services.days.items.first, same(original));
      expect(original.toJson(), _original().toJson());
      expect(disk.data, before);
      expect(find.text(_error), findsOneWidget);
      expect(_retry, findsOneWidget);
      expect(disk.dayWrites, 1);
      expect(tester.takeException(), isNull);
      disk.reject = false;
      await _tap(tester, _retry);
      expect(find.byKey(const ValueKey('edited')), findsNothing);
      expect(find.text(_error), findsNothing);
      expect((await _reload()).items.map((item) => item.toJson()),
          [_other().toJson()]);
      // The remaining date is now both the countdown hero and the list row.
      expect(find.text('保留记录'), findsNWidgets(2));
      expect(find.text('原纪念日'), findsNothing);
      expect(disk.dayWrites, 2);
      await _tap(tester, _delete('kept'));
      expect(find.text('还没有重要日'), findsOneWidget);
      expect((await _reload()).items, isEmpty);
      expect(disk.data[_daysKey], '[]');
      expect(disk.dayWrites, 3);
      expect(disk.writes.every((key) => key == _daysKey), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pending delete locks only its row and preserves another edit',
      (tester) async {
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
      expect(disk.dayWrites, 1);
      expect(disk.data, before);
      expect(services.days.items.first.toJson(), _original().toJson());
      expect(find.text('正在删除重要日…'), findsOneWidget);
      for (final button in tester
          .widgetList<IconButton>(_card('edited', find.byType(IconButton)))) {
        expect(button.onPressed, isNull);
      }
      await _tap(tester, _card('edited', find.text('原纪念日')));
      await _tap(tester, _card('edited', find.byTooltip('查看详情')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(disk.dayWrites, 1);
      await _tap(tester, _card('kept', find.text('保留记录')));
      await tester.enterText(_field, '保留记录的新名称');
      await _tap(tester, _button('保存'));
      expect(disk.dayWrites, 1);
      if (failing) {
        release.completeError(PlatformException(code: 'write_failed'));
      } else {
        release.complete();
      }
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      final kept = _other()..title = '保留记录的新名称';
      expect((await _reload()).items.map((item) => item.toJson()),
          [if (failing) _original().toJson(), kept.toJson()]);
      if (failing) {
        expect(_retry, findsOneWidget);
        expect(find.text(_error), findsOneWidget);
      }
      expect(disk.dayWrites, 2);
      expect(find.text('正在删除重要日…'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('dismissed editor then deletion follows the existing write queue',
      (tester) async {
    for (final failing in [false, true]) {
      final (disk, services) = await _mount(tester);
      final release = Completer<void>();
      disk.release = release;
      await _open(tester);
      await tester.enterText(_field, '待保存的重要日');
      await _tap(tester, _button('保存'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, _delete());
      expect(disk.dayWrites, 1);
      if (failing) {
        release.completeError(PlatformException(code: 'write_failed'));
      } else {
        release.complete();
      }
      await tester.pumpAndSettle();
      expect(disk.dayWrites, 2);
      expect(services.days.items.map((item) => item.toJson()),
          [_other().toJson()]);
      expect((await _reload()).items.map((item) => item.toJson()),
          [_other().toJson()]);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'queued deletion failure after editor replacement remains retryable',
      (tester) async {
    final (disk, services) = await _mount(tester);
    final editRelease = Completer<void>();
    final deleteRelease = Completer<void>();
    disk.release = editRelease;
    await _open(tester);
    await tester.enterText(_field, '先完成编辑的重要日');
    await _tap(tester, _button('保存'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, _delete());
    disk.release = deleteRelease;
    editRelease.complete();
    await tester.pumpAndSettle();
    expect(disk.dayWrites, 2);
    final edited = _original()..title = '先完成编辑的重要日';
    expect(services.days.items.first.toJson(), edited.toJson());
    expect(find.text('正在删除重要日…'), findsOneWidget);
    deleteRelease.completeError(PlatformException(code: 'write_failed'));
    await tester.pumpAndSettle();
    expect(find.text(_error), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect((await _reload()).items.map((item) => item.toJson()),
        [edited.toJson(), _other().toJson()]);
    await _tap(tester, _retry);
    expect(disk.dayWrites, 3);
    expect((await _reload()).items.map((item) => item.toJson()),
        [_other().toJson()]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'successful edit clears failed deletion without changing recurrence rules',
      (tester) async {
    final (disk, _) = await _mount(tester);
    disk.reject = true;
    await _tap(tester, _delete());
    expect(_retry, findsOneWidget);
    await _open(tester);
    await tester.enterText(_field, '编辑后保留的纪念日');
    await _tap(tester, _toggle('每年重复'));
    disk.reject = false;
    await _tap(tester, _button('保存'));
    expect(_retry, findsNothing);
    expect(find.text(_error), findsNothing);
    final expected = _original()
      ..title = '编辑后保留的纪念日'
      ..yearlyRepeat = false
      ..lunarRepeat = false;
    expect((await _reload()).items.map((item) => item.toJson()),
        [expected.toJson(), _other().toJson()]);
    expect(disk.dayWrites, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale delete and retry cannot remove replaced records',
      (tester) async {
    final (disk, services) = await _mount(tester);
    await _reach(tester, _delete());
    final deletePoint = tester.getCenter(_delete());
    final edited = _original()..title = '已更新的纪念日';
    await services.days.update(edited);
    await tester.tapAt(deletePoint);
    await tester.pumpAndSettle();
    expect(disk.dayWrites, 1);
    expect((await _reload()).items.first.toJson(), edited.toJson());
    disk.reject = true;
    await _tap(tester, _delete());
    await _reach(tester, _retry);
    final retryPoint = tester.getCenter(_retry);
    disk.reject = false;
    final editedAgain = ImportantDay.fromJson(edited.toJson())..title = '再次更新';
    await services.days.update(editedAgain);
    await tester.tapAt(retryPoint);
    await tester.pumpAndSettle();
    expect(_retry, findsNothing);
    expect(disk.dayWrites, 3);
    expect((await _reload()).items.first.toJson(), editedAgain.toJson());
    disk.reject = true;
    await _tap(tester, _delete());
    await _reach(tester, _retry);
    final replacementPoint = tester.getCenter(_retry);
    disk.reject = false;
    await services.days.remove('edited');
    final replacement = ImportantDay(
        id: 'edited', title: '同编号的新纪念日', date: DateTime(2085, 3, 4));
    await services.days.add(replacement);
    await tester.tapAt(replacementPoint);
    await tester.pumpAndSettle();
    expect(_retry, findsNothing);
    expect(disk.dayWrites, 6);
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
      expect(services.days.items.map((item) => item.toJson()), expected);
      expect((await _reload()).items.map((item) => item.toJson()), expected);
      if (failing) expect(disk.data, before);
      expect(disk.dayWrites, 1);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('pending and failed deletion survives scrolling offscreen',
      (tester) async {
    final (disk, services) =
        await _mount(tester, size: const Size(400, 600), extraDays: 18);
    final before = Map<String, Object>.of(disk.data);
    final release = Completer<void>();
    disk.release = release;
    await _tap(tester, _delete());
    final last = _card('extra-17', find.text('滚动纪念日 17'));
    await tester.scrollUntilVisible(last, 300,
        scrollable: find.byType(Scrollable).first, maxScrolls: 40);
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(_delete().hitTestable(), findsNothing);
    release.completeError(PlatformException(code: 'write_failed'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(disk.data, before);
    expect(services.days.items.first.toJson(), _original().toJson());
    for (var i = 0; i < 40 && _delete().hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    await _reach(tester, _retry);
    await tester.scrollUntilVisible(last, 300,
        scrollable: find.byType(Scrollable).first, maxScrolls: 40);
    await tester.pumpAndSettle();
    for (var i = 0; i < 40 && _retry.hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    expect(_retry.hitTestable(), findsOneWidget);
    await _tap(tester, _retry);
    expect((await _reload()).items.any((item) => item.id == 'edited'), isFalse);
    expect(disk.dayWrites, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow double-text deletion error and retry remain reachable',
      (tester) async {
    final (disk, services) =
        await _mount(tester, size: const Size(320, 568), scale: 2);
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
    expect(services.days.items.first.toJson(), _original().toJson());
    disk.reject = false;
    await _tap(tester, _retry);
    expect((await _reload()).items.map((item) => item.toJson()),
        [_other().toJson()]);
    expect(tester.takeException(), isNull);
  });
}
