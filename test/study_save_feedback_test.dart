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
const _error = '保存失败，请重试。';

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
Finder get _title => _field('任务名称');
Finder _button(String label) => _sheet(
  find.byWidgetPredicate(
    (widget) =>
        (widget is ButtonStyleButton || widget is LiquidGlassButton) &&
        (widget as dynamic).child is Text &&
        ((widget as dynamic).child as Text).data == label,
  ),
);
Finder _repeat(String label) => _sheet(find.widgetWithText(ChoiceChip, label));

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

Future<void> _open(WidgetTester tester, {String id = 'edited'}) async {
  await _tap(
    tester,
    find.descendant(
      of: find.byKey(ValueKey(id)),
      matching: find.byTooltip('编辑'),
    ),
  );
  expect(_title, findsOneWidget);
}

Future<StudyRepo> _reload() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  for (final throwing in [false, true]) {
    testWidgets(
      'edit ${throwing ? 'exception' : 'false'} retains draft and retries',
      (tester) async {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final memory = services.study.items
            .map((task) => task.toJson())
            .toList();
        final original = services.study.items.first;
        disk.reject = true;
        disk.throwing = throwing;
        await _open(tester);
        await tester.enterText(_title, '  待保存的任务  ');
        await _tap(tester, _button('保存'));
        expect(services.study.items.first, same(original));
        expect(
          services.study.items.map((task) => task.toJson()).toList(),
          memory,
        );
        expect(disk.data, before);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text(_error), findsOneWidget);
        expect(tester.widget<TextField>(_title).controller!.text, '  待保存的任务  ');
        expect(tester.widget<TextField>(_title).readOnly, isFalse);
        expect(disk.taskWrites, 1);
        expect(tester.takeException(), isNull);
        disk.reject = false;
        await _tap(tester, _button('保存'));
        expect(find.byType(BottomSheet), findsNothing);
        final saved = (await _reload()).items;
        expect(saved, hasLength(2));
        expect(saved.first.toJson(), {
          ..._original().toJson(),
          'title': '待保存的任务',
        });
        expect(saved.last.toJson(), _other().toJson());
        expect(disk.taskWrites, 2);
        expect(disk.writes.every((key) => key == _studyKey), isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'retry keeps subtask completion with surviving rows and edited rules',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      await _open(tester);
      await _tap(tester, _sheet(find.byTooltip('删除子任务 1')));
      await _reach(tester, _field('子任务 1'));
      await tester.enterText(_field('子任务 1'), '  修改待办步骤  ');
      await _tap(tester, _sheet(find.widgetWithText(TextButton, '添加子任务')));
      await _reach(tester, _field('子任务 3'));
      await tester.enterText(_field('子任务 3'), '  新的步骤  ');
      await _tap(tester, _sheet(find.widgetWithText(TextButton, '添加子任务')));
      await _tap(tester, _repeat('每天'));
      await _tap(tester, _sheet(find.byTooltip('清除截止日期')));
      disk.reject = true;
      await _tap(tester, _button('保存'));
      expect(disk.data, before);
      expect(services.study.items.first.toJson(), _original().toJson());
      expect(find.text(_error), findsOneWidget);
      expect(
        tester.widget<TextField>(_field('子任务 1')).controller!.text,
        '  修改待办步骤  ',
      );
      expect(
        tester.widget<TextField>(_field('子任务 2')).decoration!.helperText,
        '已完成',
      );
      expect(tester.widget<ChoiceChip>(_repeat('每天')).selected, isTrue);
      expect(_sheet(find.byTooltip('清除截止日期')), findsNothing);
      disk.reject = false;
      await _tap(tester, _button('保存'));
      final saved = (await _reload()).items;
      expect(saved.first.toJson(), {
        ..._original().toJson(),
        'due': null,
        'repeatLabel': '每天',
        'subtasks': [
          {'title': '修改待办步骤', 'done': false},
          {'title': '完成第三步', 'done': true},
          {'title': '新的步骤', 'done': false},
        ],
      });
      expect(saved.last.toJson(), _other().toJson());
      expect(disk.taskWrites, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending save locks all draft controls and duplicate physical touches',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      final release = Completer<void>();
      disk.release = release;
      await _open(tester);
      await tester.enterText(_title, '只保存一次');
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
      for (final chip in tester.widgetList<ChoiceChip>(
        _sheet(find.byType(ChoiceChip)),
      )) {
        expect(chip.onSelected, isNull);
      }
      for (final button in tester.widgetList<IconButton>(
        _sheet(find.byType(IconButton)),
      )) {
        expect(button.onPressed, isNull);
      }
      expect(
        tester
            .widget<TextButton>(
              _sheet(find.widgetWithText(TextButton, '添加子任务')),
            )
            .onPressed,
        isNull,
      );
      await _tap(tester, _sheet(find.text('截止日期')));
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(disk.taskWrites, 1);
      expect(disk.data, before);
      expect(services.study.items.first.toJson(), _original().toJson());
      release.complete();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect((await _reload()).items.first.toJson(), {
        ..._original().toJson(),
        'title': '只保存一次',
      });
      expect(disk.taskWrites, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending native dismissal cannot let old completion close a new editor',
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
          await tester.enterText(_title, '先提交的草稿');
          await _tap(tester, _button('保存'));
          expect(disk.taskWrites, 1);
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
          await _open(tester, id: 'kept');
          await tester.enterText(_title, '新表单的未保存草稿');
          release.complete();
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(
            tester.widget<TextField>(_title).controller!.text,
            '新表单的未保存草稿',
          );
          expect(find.text(_error), findsNothing);
          expect(disk.taskWrites, 1);
          if (failing) {
            expect(disk.data, before);
            expect(services.study.items.first.toJson(), _original().toJson());
          } else {
            expect(services.study.items.first.title, '先提交的草稿');
            expect((await _reload()).items.first.title, '先提交的草稿');
          }
          await _tap(tester, _button('取消'));
          expect(find.byType(BottomSheet), findsNothing);
          expect(disk.taskWrites, 1);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'dismissed pending edit locks its card without losing later completion',
    (tester) async {
      for (final failing in [false, true]) {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        final release = Completer<void>();
        disk.release = release;
        await _open(tester);
        await _tap(tester, _sheet(find.byTooltip('删除子任务 1')));
        await _reach(tester, _field('子任务 1'));
        await tester.enterText(_field('子任务 1'), '修改待办步骤');
        await _tap(tester, _button('保存'));
        expect(disk.taskWrites, 1);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        final card = find.byKey(const ValueKey('edited'));
        Finder inCard(Finder matching) =>
            find.descendant(of: card, matching: matching);
        final toggles = inCard(find.byType(CheckboxListTile));
        expect(toggles, findsNWidgets(4));
        for (final tile in tester.widgetList<CheckboxListTile>(toggles)) {
          expect(tile.onChanged, isNull);
        }
        for (final label in ['编辑', '删除']) {
          expect(
            tester
                .widget<IconButton>(
                  inCard(
                    find.byWidgetPredicate(
                      (widget) =>
                          widget is IconButton && widget.tooltip == label,
                    ),
                  ),
                )
                .onPressed,
            isNull,
          );
          await _tap(tester, inCard(find.byTooltip(label)));
        }
        expect(inCard(find.text('正在保存任务…')), findsOneWidget);
        await _tap(
          tester,
          inCard(find.widgetWithText(CheckboxListTile, '原学习任务')),
        );
        await _tap(
          tester,
          inCard(find.widgetWithText(CheckboxListTile, '待办第二步')),
        );
        expect(services.study.items.first.toJson(), _original().toJson());
        expect(find.byType(BottomSheet), findsNothing);
        final otherToggle = find.descendant(
          of: find.byKey(const ValueKey('kept')),
          matching: find.byType(CheckboxListTile),
        );
        expect(
          tester.widget<CheckboxListTile>(otherToggle).onChanged,
          isNotNull,
        );
        await _tap(tester, otherToggle);
        // Completion now confirms only after its own queued write succeeds.
        expect(services.study.items.last.done, isFalse);
        expect(services.study.isUpdating('kept'), isTrue);
        expect(disk.data, before);
        expect(disk.taskWrites, 1);
        if (failing) {
          release.completeError(PlatformException(code: 'write_failed'));
        } else {
          release.complete();
        }
        await tester.pumpAndSettle();
        expect(disk.taskWrites, 2);
        expect(inCard(find.text('正在保存任务…')), findsNothing);
        for (final tile in tester.widgetList<CheckboxListTile>(toggles)) {
          expect(tile.onChanged, isNotNull);
        }
        for (final label in ['编辑', '删除']) {
          expect(
            tester
                .widget<IconButton>(
                  inCard(
                    find.byWidgetPredicate(
                      (widget) =>
                          widget is IconButton && widget.tooltip == label,
                    ),
                  ),
                )
                .onPressed,
            isNotNull,
          );
        }
        final expected = {
          ..._original().toJson(),
          if (!failing)
            'subtasks': [
              {'title': '修改待办步骤', 'done': false},
              {'title': '完成第三步', 'done': true},
            ],
        };
        final saved = (await _reload()).items;
        expect(saved.first.toJson(), expected);
        expect(saved.last.done, isTrue);
        expect(saved.last.completedAt, isNotNull);
        expect(
          saved.last.toJson()..remove('completedAt'),
          {..._other().toJson(), 'done': true}..remove('completedAt'),
        );
        await _tap(
          tester,
          inCard(find.widgetWithText(CheckboxListTile, '原学习任务')),
        );
        await _tap(
          tester,
          inCard(
            find.widgetWithText(CheckboxListTile, failing ? '待办第二步' : '修改待办步骤'),
          ),
        );
        final reloaded = (await _reload()).items;
        expect(reloaded.first.done, isFalse);
        expect(reloaded.first.subtasks.map((sub) => sub.toJson()).toList(), [
          if (failing) {'title': '完成第一步', 'done': true},
          {'title': failing ? '待办第二步' : '修改待办步骤', 'done': true},
          {'title': '完成第三步', 'done': true},
        ]);
        expect(reloaded.last.done, isTrue);
        expect(disk.taskWrites, 4);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('old card touches before rebuild cannot mutate a detached task', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester, size: const Size(600, 1800));
    final card = find.byKey(const ValueKey('edited'));
    Finder tile(String label) => find.descendant(
      of: card,
      matching: find.widgetWithText(CheckboxListTile, label),
    );
    expect(tile('原学习任务').hitTestable(), findsOneWidget);
    expect(tile('待办第二步').hitTestable(), findsOneWidget);
    final mainPoint = tester.getCenter(tile('原学习任务'));
    final subPoint = tester.getCenter(tile('待办第二步'));
    final old = services.study.items.first;
    final draft = StudyTask.fromJson(old.toJson())..title = '更新后的任务';
    draft.subtasks.removeAt(0);
    draft.subtasks.first.title = '修改待办步骤';
    await services.study.update(draft);
    // The repository has settled but AnimatedBuilder has not rebuilt the old
    // card. Dispatch real taps to its still-mounted main and subtask controls.
    await tester.tapAt(mainPoint);
    await tester.tapAt(subPoint);
    await tester.pumpAndSettle();
    expect(old.toJson(), _original().toJson());
    expect(services.study.items.first.toJson(), draft.toJson());
    expect(disk.taskWrites, 1);
    expect((await _reload()).items.first.toJson(), draft.toJson());
    await _tap(tester, tile('更新后的任务'));
    await _tap(tester, tile('修改待办步骤'));
    final saved = (await _reload()).items;
    expect(saved.first.toJson(), {
      ...draft.toJson(),
      'done': false,
      'subtasks': [
        {'title': '修改待办步骤', 'done': true},
        {'title': '完成第三步', 'done': true},
      ],
    });
    expect(saved.last.toJson(), _other().toJson());
    expect(old.toJson(), _original().toJson());
    expect(disk.taskWrites, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel before save and after failure preserves original data', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    final before = Map<String, Object>.of(disk.data);
    await _open(tester);
    await tester.enterText(_title, '不保存的修改');
    await _tap(tester, _sheet(find.byTooltip('删除子任务 1')));
    await _tap(tester, _button('取消'));
    expect(disk.taskWrites, 0);
    expect(disk.data, before);
    await _open(tester);
    expect(tester.widget<TextField>(_title).controller!.text, '原学习任务');
    expect(tester.widget<TextField>(_field('子任务 1')).controller!.text, '完成第一步');
    disk.reject = true;
    await tester.enterText(_title, '失败后取消');
    await _tap(tester, _button('保存'));
    await _tap(tester, _button('取消'));
    expect(disk.taskWrites, 1);
    expect(disk.data, before);
    expect(services.study.items.first.toJson(), _original().toJson());
    expect(tester.takeException(), isNull);
  });

  testWidgets('a removed task cannot be recreated by a stale editor', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    await _open(tester);
    await tester.enterText(_title, '过期草稿');
    await services.study.remove('edited');
    await tester.pumpAndSettle();
    final afterRemove = Map<String, Object>.of(disk.data);
    await _tap(tester, _button('保存'));
    expect(find.text('这条学习任务已不存在，请取消后重新打开。'), findsOneWidget);
    expect(tester.widget<LiquidGlassButton>(_button('保存')).onPressed, isNull);
    expect(tester.widget<TextField>(_title).controller!.text, '过期草稿');
    expect(disk.data, afterRemove);
    expect(disk.taskWrites, 1);
    expect(services.study.items.single.toJson(), _other().toJson());
    await _tap(tester, _button('取消'));
    expect(find.byType(BottomSheet), findsNothing);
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
    expect(services.study.items.first.toJson(), _original().toJson());
    disk.reject = false;
    await _tap(tester, _button('保存'));
    expect(find.byType(BottomSheet), findsNothing);
    expect((await _reload()).items.first.title, '键盘下保留草稿');
    expect(tester.takeException(), isNull);
  });
}
