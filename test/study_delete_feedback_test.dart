import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/study_page.dart';
import 'package:xushi/ui/global_glass.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _studyKey = 'flutter.seq.study.v1';
const _error = '删除失败，请重试。';

StudyTask _original() => StudyTask(
  id: 'edited',
  title: '原学习任务',
  done: true,
  due: DateTime(2030, 6, 12),
  repeatLabel: '每周',
  subtasks: [
    SubTask(title: '完成第一步', done: true),
    SubTask(title: '待办第二步'),
    SubTask(title: '完成第三步', done: true),
  ],
);
StudyTask _other() => StudyTask(id: 'kept', title: '保留任务');

class _Disk {
  final data = <String, Object>{
    _studyKey: jsonEncode([_original().toJson(), _other().toJson()]),
    'flutter.seq.days.seeded': true,
    'flutter.seq.days.v1': '[]',
    'flutter.seq.study.seeded': true,
  };
  final writes = <String>[];
  int taskWrites = 0;
  Completer<void>? release;
  bool reject = false;
  bool throwing = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    writes.add(key);
    if (key == _studyKey) {
      taskWrites++;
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
  Size size = const Size(600, 1200),
  double scale = 1,
  int extraTasks = 0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  if (extraTasks > 0) {
    disk.data[_studyKey] = jsonEncode([
      _original().toJson(),
      _other().toJson(),
      for (var i = 0; i < extraTasks; i++)
        StudyTask(id: 'extra-$i', title: '滚动测试任务 $i').toJson(),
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
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: ServicesScope(
          services: services,
          child: StudyPage(onNewTask: () {}),
        ),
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
  fail('Task form control not reachable: $target');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<StudyRepo> _reload() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

Finder _card(String id, Finder matching) =>
    find.descendant(of: find.byKey(ValueKey(id)), matching: matching);
Finder _toggle(String label, {String id = 'edited'}) =>
    _card(id, find.widgetWithText(CheckboxListTile, label));
Finder get _retry => _card('edited', find.widgetWithText(TextButton, '重试删除'));

Finder _delete([String id = 'edited']) => _card(id, find.byTooltip('删除'));

void main() {
  for (final throwing in [false, true]) {
    testWidgets(
      'delete ${throwing ? 'exception' : 'false'} retains data and retries',
      (tester) async {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final original = services.study.items.first;
        final sub = original.subtasks.first;
        disk.reject = true;
        disk.throwing = throwing;
        await _tap(tester, _delete());
        expect(services.study.items.first, same(original));
        expect(original.subtasks.first, same(sub));
        expect(original.toJson(), _original().toJson());
        expect(disk.data, before);
        expect(find.text(_error), findsOneWidget);
        expect(_retry, findsOneWidget);
        expect(disk.taskWrites, 1);
        expect(tester.takeException(), isNull);
        disk.reject = false;
        await _tap(tester, _retry);
        expect(find.byKey(const ValueKey('edited')), findsNothing);
        expect(find.text(_error), findsNothing);
        expect((await _reload()).items.map((item) => item.toJson()), [
          _other().toJson(),
        ]);
        expect(disk.taskWrites, 2);
        await _tap(tester, _delete('kept'));
        expect(find.text('还没有任务'), findsOneWidget);
        expect((await _reload()).items, isEmpty);
        expect(disk.data[_studyKey], '[]');
        expect(disk.taskWrites, 3);
        expect(disk.writes.every((key) => key == _studyKey), isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'pending deletion locks its card and preserves another queued task',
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
        expect(disk.taskWrites, 1);
        expect(disk.data, before);
        expect(services.study.items.first.toJson(), _original().toJson());
        expect(find.text('正在删除任务…'), findsOneWidget);
        for (final tile in tester.widgetList<CheckboxListTile>(
          _card('edited', find.byType(CheckboxListTile)),
        )) {
          expect(tile.onChanged, isNull);
        }
        for (final button in tester.widgetList<IconButton>(
          _card('edited', find.byType(IconButton)),
        )) {
          expect(button.onPressed, isNull);
        }
        await _tap(tester, _toggle('原学习任务'));
        await _tap(tester, _toggle('待办第二步'));
        await _tap(tester, _card('edited', find.byTooltip('编辑')));
        expect(find.byType(BottomSheet), findsNothing);
        expect(disk.taskWrites, 1);
        await _tap(tester, _toggle('保留任务', id: 'kept'));
        expect(services.study.isUpdating('kept'), isTrue);
        expect(disk.taskWrites, 1);
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        final kept = _other()..done = true;
        final reloaded = (await _reload()).items;
        expect(reloaded.last.completedAt, isNotNull);
        kept.completedAt = reloaded.last.completedAt;
        expect(reloaded.map((item) => item.toJson()), [
          if (failing) _original().toJson(),
          kept.toJson(),
        ]);
        if (failing) {
          expect(_retry, findsOneWidget);
          expect(find.text(_error), findsOneWidget);
        }
        expect(disk.taskWrites, 2);
        expect(find.text('正在删除任务…'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('editor and completion writes block deletion until settled', (
    tester,
  ) async {
    for (final editor in [false, true]) {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final release = Completer<void>();
        disk.release = release;
        if (editor) {
          await _tap(tester, _card('edited', find.byTooltip('编辑')));
          await tester.enterText(_field('任务名称'), '待保存的新名称');
          await _tap(tester, _button('保存'));
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        } else {
          await _tap(tester, _toggle('待办第二步'));
        }
        expect(services.study.isUpdating('edited'), isTrue);
        expect(
          tester
              .widget<IconButton>(
                _card(
                  'edited',
                  find.byWidgetPredicate(
                    (widget) => widget is IconButton && widget.tooltip == '删除',
                  ),
                ),
              )
              .onPressed,
          isNull,
        );
        await _tap(tester, _delete());
        expect(disk.taskWrites, 1);
        expect(disk.data, before);
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        expect(services.study.isUpdating('edited'), isFalse);
        await _tap(tester, _delete());
        expect((await _reload()).items.map((item) => item.toJson()), [
          _other().toJson(),
        ]);
        expect(disk.taskWrites, 2);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('new completion replaces failed deletion and its retry intent', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    disk.reject = true;
    await _tap(tester, _delete());
    expect(_retry, findsOneWidget);
    await _tap(tester, _toggle('待办第二步'));
    expect(_retry, findsNothing);
    expect(find.text(_error), findsNothing);
    expect(find.text('完成状态保存失败，请重试。'), findsOneWidget);
    expect(services.study.items.first.toJson(), _original().toJson());
    disk.reject = false;
    await _tap(
      tester,
      _card('edited', find.widgetWithText(TextButton, '重试保存')),
    );
    final expected = _original();
    expected.subtasks[1].done = true;
    expect((await _reload()).items.first.toJson(), expected.toJson());
    expect(disk.taskWrites, 3);
    expect(_retry, findsNothing);
    // Conversely, a new delete intent replaces an earlier failed completion.
    disk.reject = true;
    await _tap(tester, _toggle('原学习任务'));
    expect(find.text('完成状态保存失败，请重试。'), findsOneWidget);
    await _tap(tester, _delete());
    expect(find.text('完成状态保存失败，请重试。'), findsNothing);
    expect(_retry, findsOneWidget);
    disk.reject = false;
    await _tap(tester, _retry);
    expect((await _reload()).items.map((item) => item.toJson()), [
      _other().toJson(),
    ]);
    expect(disk.taskWrites, 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('successful edit invalidates failed deletion retry', (
    tester,
  ) async {
    final (disk, _) = await _mount(tester);
    disk.reject = true;
    await _tap(tester, _delete());
    expect(_retry, findsOneWidget);
    await _tap(tester, _card('edited', find.byTooltip('编辑')));
    await tester.enterText(_field('任务名称'), '编辑后的保留任务');
    await _tap(tester, _sheet(find.byTooltip('删除子任务 1')));
    disk.reject = false;
    await _tap(tester, _button('保存'));
    expect(_retry, findsNothing);
    expect(find.text(_error), findsNothing);
    final expected = _original()..title = '编辑后的保留任务';
    expected.subtasks.removeAt(0);
    expect((await _reload()).items.first.toJson(), expected.toJson());
    expect(disk.taskWrites, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'stale delete retry cannot delete an updated or same-id replacement',
    (tester) async {
      final (disk, services) = await _mount(tester);
      disk.reject = true;
      await _tap(tester, _delete());
      await _reach(tester, _retry);
      final point = tester.getCenter(_retry);
      disk.reject = false;
      final edited = _original()..title = '外部编辑后的任务';
      await services.study.update(edited);
      // The old retry is mounted until the next frame; touch it before rebuilding.
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(_retry, findsNothing);
      expect(disk.taskWrites, 2);
      expect((await _reload()).items.first.toJson(), edited.toJson());
      disk.reject = true;
      await _tap(tester, _delete());
      await _reach(tester, _retry);
      final replacementPoint = tester.getCenter(_retry);
      disk.reject = false;
      await services.study.remove('edited');
      final replacement = StudyTask(
        id: 'edited',
        title: '同编号的新任务',
        subtasks: [SubTask(title: '新步骤')],
      );
      await services.study.add(replacement);
      await tester.tapAt(replacementPoint);
      await tester.pumpAndSettle();
      expect(_retry, findsNothing);
      expect(disk.taskWrites, 5);
      expect((await _reload()).items.last.toJson(), replacement.toJson());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'disposed card lets pending deletion finish without UI exceptions',
    (tester) async {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final release = Completer<void>();
        disk.release = release;
        await _tap(tester, _delete());
        expect(disk.taskWrites, 1);
        await tester.pumpWidget(const SizedBox.shrink());
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        final expected = [if (failing) _original().toJson(), _other().toJson()];
        expect(services.study.items.map((item) => item.toJson()), expected);
        expect((await _reload()).items.map((item) => item.toJson()), expected);
        if (failing) expect(disk.data, before);
        expect(disk.taskWrites, 1);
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
      extraTasks: 18,
    );
    final before = Map<String, Object>.of(disk.data);
    final release = Completer<void>();
    disk.release = release;
    await _tap(tester, _delete());
    final last = _toggle('滚动测试任务 17', id: 'extra-17');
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
    expect(services.study.items.first.toJson(), _original().toJson());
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
    expect(disk.taskWrites, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow double-text deletion error and retry are reachable', (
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
    expect(services.study.items.first.toJson(), _original().toJson());
    expect(disk.data, before);
    for (final target in [find.text(_error), _retry]) {
      await _reach(tester, target);
      final bounds = tester.getRect(target);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(320));
      expect(bounds.top, greaterThanOrEqualTo(24));
      expect(bounds.bottom, lessThanOrEqualTo(544));
    }
    disk.reject = false;
    await _tap(tester, _retry);
    expect(find.text(_error), findsNothing);
    expect((await _reload()).items.map((item) => item.toJson()), [
      _other().toJson(),
    ]);
    expect(disk.taskWrites, 2);
    expect(tester.takeException(), isNull);
  });
}
