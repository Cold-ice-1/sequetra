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
const _error = '完成状态保存失败，请重试。';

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
Finder get _retry => _card('edited', find.widgetWithText(TextButton, '重试保存'));

void main() {
  for (final subtask in [false, true]) {
    for (final throwing in [false, true]) {
      testWidgets(
        '${subtask ? 'subtask' : 'main'} ${throwing ? 'exception' : 'false'} retains completion and retries',
        (tester) async {
          final (disk, services) = await _mount(tester);
          final before = Map<String, Object>.of(disk.data);
          final original = services.study.items.first;
          final originalSub = original.subtasks[1];
          disk.reject = true;
          disk.throwing = throwing;
          final tile = _toggle(subtask ? '待办第二步' : '原学习任务');
          await _tap(tester, tile);
          expect(services.study.items.first, same(original));
          expect(services.study.items.first.subtasks[1], same(originalSub));
          expect(original.toJson(), _original().toJson());
          expect(disk.data, before);
          expect(tester.widget<CheckboxListTile>(tile).value, !subtask);
          expect(find.text(_error), findsOneWidget);
          expect(_retry, findsOneWidget);
          expect(disk.taskWrites, 1);
          expect(tester.takeException(), isNull);
          disk.reject = false;
          await _tap(tester, _retry);
          expect(find.text(_error), findsNothing);
          expect(_retry, findsNothing);
          final expected = _original();
          if (subtask) {
            expected.subtasks[1].done = true;
          } else {
            expected.done = false;
          }
          expect((await _reload()).items.map((task) => task.toJson()), [
            expected.toJson(),
            _other().toJson(),
          ]);
          expect(tester.widget<CheckboxListTile>(tile).value, subtask);
          expect(disk.taskWrites, 2);
          expect(disk.writes.every((key) => key == _studyKey), isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'pending completion locks its task and preserves other queued tasks',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      final release = Completer<void>();
      disk.release = release;
      final main = _toggle('原学习任务');
      await _reach(tester, main);
      final point = tester.getCenter(main);
      await tester.tapAt(point);
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(disk.taskWrites, 1);
      expect(disk.data, before);
      expect(services.study.items.first.toJson(), _original().toJson());
      expect(find.text('正在保存任务…'), findsOneWidget);
      final tiles = _card('edited', find.byType(CheckboxListTile));
      for (final tile in tester.widgetList<CheckboxListTile>(tiles)) {
        expect(tile.onChanged, isNull);
      }
      for (final button in tester.widgetList<IconButton>(
        _card('edited', find.byType(IconButton)),
      )) {
        expect(button.onPressed, isNull);
      }
      await _tap(tester, _toggle('待办第二步'));
      await _tap(tester, _card('edited', find.byTooltip('编辑')));
      expect(find.byType(BottomSheet), findsNothing);
      expect(disk.taskWrites, 1);
      await _tap(tester, _toggle('保留任务', id: 'kept'));
      expect(services.study.isUpdating('kept'), isTrue);
      expect(disk.taskWrites, 1);
      release.complete();
      await tester.pumpAndSettle();
      final edited = _original()..done = false;
      final kept = _other()..done = true;
      final reloaded = (await _reload()).items;
      // Completing stamps completedAt for the heatmap.
      expect(reloaded.last.completedAt, isNotNull);
      kept.completedAt = reloaded.last.completedAt;
      expect(reloaded.map((task) => task.toJson()), [
        edited.toJson(),
        kept.toJson(),
      ]);
      expect(disk.taskWrites, 2);
      expect(find.text('正在保存任务…'), findsNothing);
      expect(tester.widget<CheckboxListTile>(main).onChanged, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'new intent replaces failed retry and sequential toggles keep latest values',
    (tester) async {
      final (disk, _) = await _mount(tester);
      disk.reject = true;
      await _tap(tester, _toggle('原学习任务'));
      expect(find.text(_error), findsOneWidget);
      await _tap(tester, _toggle('待办第二步'));
      expect(disk.taskWrites, 2);
      disk.reject = false;
      await _tap(tester, _retry);
      final expected = _original();
      expected.subtasks[1].done = true;
      var reloaded = (await _reload()).items.first;
      expected.completedAt = reloaded.completedAt;
      expect(reloaded.toJson(), expected.toJson());
      expect(find.text(_error), findsNothing);
      await _tap(tester, _toggle('原学习任务'));
      await _tap(tester, _toggle('待办第二步'));
      await _tap(tester, _toggle('原学习任务'));
      reloaded = (await _reload()).items.first;
      expect(
        reloaded.toJson(),
        (_original()..completedAt = reloaded.completedAt).toJson(),
      );
      expect(disk.taskWrites, 6);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'successful edit clears obsolete completion retry and keeps subtask mapping',
    (tester) async {
      final (disk, _) = await _mount(tester);
      disk.reject = true;
      await _tap(tester, _toggle('待办第二步'));
      expect(_retry, findsOneWidget);
      await _tap(tester, _card('edited', find.byTooltip('编辑')));
      await tester.enterText(_field('任务名称'), '编辑后的任务');
      await _tap(tester, _sheet(find.byTooltip('删除子任务 1')));
      disk.reject = false;
      await _tap(tester, _button('保存'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(_error), findsNothing);
      expect(_retry, findsNothing);
      final expected = _original()..title = '编辑后的任务';
      expected.subtasks.removeAt(0);
      expect((await _reload()).items.first.toJson(), expected.toJson());
      expect(disk.taskWrites, 2);
      await _tap(tester, _toggle('待办第二步'));
      expected.subtasks.first.done = true;
      expect((await _reload()).items.first.toJson(), expected.toJson());
      expect(disk.taskWrites, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disposed card lets pending success or failure finish safely', (
    tester,
  ) async {
    for (final failing in [false, true]) {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      final release = Completer<void>();
      disk.release = release;
      await _tap(tester, _toggle('原学习任务'));
      expect(disk.taskWrites, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      if (failing) {
        release.completeError(PlatformException(code: 'write_failed'));
      } else {
        release.complete();
      }
      await tester.pumpAndSettle();
      expect(services.study.isUpdating('edited'), isFalse);
      final expected = _original()..done = failing;
      expect(services.study.items.first.toJson(), expected.toJson());
      if (failing) expect(disk.data, before);
      expect((await _reload()).items.first.toJson(), expected.toJson());
      expect(disk.taskWrites, 1);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'same-id replacement clears stale failure without writing its old draft',
    (tester) async {
      final (disk, services) = await _mount(tester);
      disk.reject = true;
      await _tap(tester, _toggle('原学习任务'));
      expect(_retry, findsOneWidget);
      await _reach(tester, _retry);
      final retryPoint = tester.getCenter(_retry);
      disk.reject = false;
      final edited = _original()..title = '外部编辑后的任务';
      await services.study.update(edited);
      // The old retry still exists until a frame; it must not restore its draft.
      await tester.tapAt(retryPoint);
      await tester.pumpAndSettle();
      expect(find.text(_error), findsNothing);
      expect(_retry, findsNothing);
      expect(disk.taskWrites, 2);
      expect((await _reload()).items.first.toJson(), edited.toJson());
      disk.reject = true;
      await _tap(tester, _toggle(edited.title));
      expect(_retry, findsOneWidget);
      disk.reject = false;
      await services.study.remove('edited');
      final replacement = StudyTask(
        id: 'edited',
        title: '新的同编号任务',
        due: DateTime(2040, 1, 2),
        subtasks: [SubTask(title: '新的步骤')],
      );
      await services.study.add(replacement);
      await tester.pumpAndSettle();
      expect(find.text(_error), findsNothing);
      expect(_retry, findsNothing);
      expect((await _reload()).items.last.toJson(), replacement.toJson());
      expect(disk.taskWrites, 5);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pending and failed completion survives scrolling offscreen', (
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
    await _tap(tester, _toggle('原学习任务'));
    final last = _toggle('滚动测试任务 17', id: 'extra-17');
    await tester.scrollUntilVisible(
      last,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(_toggle('原学习任务').hitTestable(), findsNothing);
    release.completeError(PlatformException(code: 'write_failed'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(disk.data, before);
    expect(services.study.items.first.toJson(), _original().toJson());
    // The newly added error may not be laid out while its card is offscreen.
    for (
      var i = 0;
      i < 40 && _toggle('原学习任务').hitTestable().evaluate().isEmpty;
      i++
    ) {
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    await _reach(tester, _retry);
    expect(_retry.hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(
      last,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(_retry.hitTestable(), findsNothing);
    // Scroll back using actual gestures; the failure must survive recycling.
    for (var i = 0; i < 40 && _retry.hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    expect(_retry.hitTestable(), findsOneWidget);
    await _tap(tester, _retry);
    expect(find.text(_error), findsNothing);
    expect((await _reload()).items.first.done, isFalse);
    expect(disk.taskWrites, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow double-text completion error and retry are reachable', (
    tester,
  ) async {
    final (disk, services) = await _mount(
      tester,
      size: const Size(320, 568),
      scale: 2,
    );
    final before = Map<String, Object>.of(disk.data);
    disk.reject = true;
    await _tap(tester, _toggle('待办第二步'));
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
    expect((await _reload()).items.first.subtasks[1].done, isTrue);
    expect(tester.takeException(), isNull);
  });
}
