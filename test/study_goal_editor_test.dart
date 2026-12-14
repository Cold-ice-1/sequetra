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
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _goalKey = 'flutter.seq.study.goal';
const _tasksKey = 'flutter.seq.study.v1';
const _original = '保留原学习目标';

class _Disk {
  final data = <String, Object>{
    'flutter.seq.days.v1': '[]',
    'flutter.seq.days.seeded': true,
    'flutter.seq.study.seeded': true,
    _goalKey: _original,
    _tasksKey: jsonEncode([
      StudyTask(
        id: 'kept-task',
        title: '保留任务',
        done: true,
        subtasks: [SubTask(title: '保留子任务', done: true)],
      ).toJson(),
    ]),
  };
  Completer<void>? release;
  int writes = 0;
  bool reject = false;
  bool throwOnReject = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    if (key == _goalKey) {
      writes++;
      final barrier = release;
      release = null;
      if (barrier != null) await barrier.future;
      if (reject) {
        if (throwOnReject) throw PlatformException(code: 'write_failed');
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
  ThemeData? theme,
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
  addTearDown(() {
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
      theme: theme,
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

Finder get _dialog => find.byType(AlertDialog);
Finder get _field =>
    find.descendant(of: _dialog, matching: find.byType(TextField));
Finder _button(String text) => find.descendant(
  of: _dialog,
  matching: find.byWidgetPredicate(
    (widget) =>
        (widget is ButtonStyleButton || widget is LiquidGlassButton) &&
        (widget as dynamic).child is Text &&
        ((widget as dynamic).child as Text).data == text,
  ),
);

Future<void> _open(WidgetTester tester) async {
  final entry = find.byTooltip('编辑目标');
  if (entry.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      entry,
      180,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
  expect(_dialog, findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<StudyRepo> _reload() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  final keyboardTop =
      tester.view.physicalSize.height - tester.view.viewInsets.bottom;
  for (var attempt = 0; attempt < 25; attempt++) {
    final rect = tester.getRect(target);
    if (target.hitTestable().evaluate().isNotEmpty &&
        rect.bottom <= keyboardTop) {
      expect(tester.takeException(), isNull);
      return;
    }
    final scroll = find
        .descendant(of: _dialog, matching: find.byType(Scrollable))
        .first;
    final viewport = tester.getRect(scroll);
    final down = rect.center.dy < viewport.top && rect.bottom <= keyboardTop;
    // Drag beside the field to exercise the dialog's outer scrolling, not
    // EditableText selection or its own multiline scrolling.
    await tester.timedDragFrom(
      Offset(viewport.left + 8, viewport.center.dy),
      Offset(0, down ? 45 : -45),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
  fail('Dialog target cannot be reached above the keyboard: $target');
}

void main() {
  testWidgets('blank goal stays editable and correction saves trimmed text', (
    tester,
  ) async {
    final (disk, services) = await _mount(tester);
    final before = Map<String, Object>.of(disk.data);
    await _open(tester);
    await tester.enterText(_field, '   ');
    await tester.tap(_button('保存'));
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget);
    expect(find.text('请输入学习目标'), findsOneWidget);
    expect(disk.data, before);
    expect(disk.writes, 0);
    expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
    await tester.enterText(_field, '  每周完成课程复习  ');
    await tester.pump();
    expect(find.text('请输入学习目标'), findsNothing);
    await tester.tap(_button('保存'));
    await tester.pumpAndSettle();
    expect(_dialog, findsNothing);
    expect(disk.data[_goalKey], '每周完成课程复习');
    expect(services.study.goalTitle, '每周完成课程复习');
    expect((await _reload()).goalTitle, '每周完成课程复习');
    expect(disk.data[_tasksKey], before[_tasksKey]);
    expect(disk.writes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cancel, barrier and back retain storage and reopening resets draft',
    (tester) async {
      final (disk, _) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      for (final close in ['cancel', 'barrier', 'back']) {
        await _open(tester);
        expect(tester.widget<TextField>(_field).controller!.text, _original);
        await tester.enterText(_field, '取消的草稿');
        if (close == 'cancel') {
          await tester.tap(_button('取消'));
        } else if (close == 'barrier') {
          await tester.tapAt(const Offset(8, 50));
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
        expect(_dialog, findsNothing);
        expect(disk.data, before);
        expect(disk.writes, 0);
        expect(tester.takeException(), isNull);
      }
    },
  );

  for (final throwing in [false, true]) {
    testWidgets(
      'failed goal write ${throwing ? 'exception' : 'false'} retains draft and retries',
      (tester) async {
        final (disk, services) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        disk.reject = true;
        disk.throwOnReject = throwing;
        await _open(tester);
        await tester.enterText(_field, '  新学习目标  ');
        await tester.tap(_button('保存'));
        await tester.pumpAndSettle();
        expect(_dialog, findsOneWidget);
        expect(find.text('保存失败，请重试。'), findsOneWidget);
        expect(tester.widget<TextField>(_field).controller!.text, '  新学习目标  ');
        expect(tester.widget<TextField>(_field).readOnly, isFalse);
        expect(services.study.goalTitle, _original);
        expect(disk.data, before);
        expect((await _reload()).goalTitle, _original);
        expect(disk.writes, 1);
        expect(tester.takeException(), isNull);
        disk.reject = false;
        await tester.tap(_button('保存'));
        await tester.pumpAndSettle();
        expect(_dialog, findsNothing);
        expect((await _reload()).goalTitle, '新学习目标');
        expect(services.study.goalTitle, '新学习目标');
        expect(disk.data[_tasksKey], before[_tasksKey]);
        expect(disk.writes, 2);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'pending save blocks duplicate taps, back and barrier until persisted',
    (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      final release = Completer<void>();
      disk.release = release;
      await _open(tester);
      await tester.enterText(_field, '只保存一次');
      await tester.tap(_button('保存'));
      await tester.tap(_button('保存'));
      await tester.pumpAndSettle();
      expect(disk.writes, 1);
      expect(disk.data, before);
      expect(services.study.goalTitle, _original);
      expect(_button('保存中…'), findsOneWidget);
      expect(tester.widget<TextField>(_field).readOnly, isTrue);
      expect(tester.widget<ButtonStyleButton>(_button('取消')).onPressed, isNull);
      expect(
        tester.widget<LiquidGlassButton>(_button('保存中…')).onPressed,
        isNull,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      await tester.tapAt(const Offset(8, 50));
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      expect(disk.writes, 1);
      release.complete();
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      expect((await _reload()).goalTitle, '只保存一次');
      expect(disk.data[_tasksKey], before[_tasksKey]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending save finishing after disposal cannot pop replacement UI',
    (tester) async {
      final (disk, _) = await _mount(tester);
      final release = Completer<void>();
      disk.release = release;
      await _open(tester);
      await tester.enterText(_field, '离开前提交的目标');
      await tester.tap(_button('保存'));
      await tester.pumpAndSettle();
      expect(disk.writes, 1);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: const Scaffold(body: Text('替代页面')),
        ),
      );
      await tester.pumpAndSettle();
      release.complete();
      await tester.pumpAndSettle();
      expect(find.text('替代页面'), findsOneWidget);
      expect((await _reload()).goalTitle, '离开前提交的目标');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow phone at double text size reaches goal, errors and actions above keyboard',
    (tester) async {
      final (disk, _) = await _mount(
        tester,
        size: const Size(320, 568),
        scale: 2,
      );
      final before = Map<String, Object>.of(disk.data);
      await _open(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      tester.view.padding = const FakeViewPadding(top: 24);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _reach(tester, _field);
      await tester.enterText(_field, '   ');
      await _reach(tester, _button('保存'));
      await tester.tap(_button('保存'));
      await tester.pumpAndSettle();
      await _reach(tester, find.text('请输入学习目标'));
      expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
      await _reach(tester, _field);
      await tester.enterText(_field, '在窄屏键盘下保存学习目标');
      disk.reject = true;
      final release = Completer<void>();
      disk.release = release;
      await _reach(tester, _button('保存'));
      await tester.tap(_button('保存'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _reach(tester, _button('保存中…'));
      expect(
        tester.widget<LiquidGlassButton>(_button('保存中…')).onPressed,
        isNull,
      );
      expect(disk.data, before);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      release.complete();
      await tester.pumpAndSettle();
      await _reach(tester, find.text('保存失败，请重试。'));
      expect(disk.data, before);
      await _reach(tester, _button('取消'));
      await tester.tap(_button('取消'));
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      expect(disk.data, before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('goal dialog inherits light, dark, pure-black palette and font', (
    tester,
  ) async {
    for (final mode in ['light', 'dark', 'black']) {
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      final theme = SchemeFactory.themeData(scheme, 'serif');
      await _mount(tester, theme: theme);
      await _open(tester);
      final context = tester.element(_field);
      expect(Theme.of(context).colorScheme, scheme);
      final editable = tester.widget<EditableText>(
        find.descendant(of: _field, matching: find.byType(EditableText)),
      );
      expect(editable.style.fontFamily, 'serif');
      expect(editable.style.color, scheme.onSurface);
      final dialogMaterial = find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first;
      expect(
        tester.widget<Material>(dialogMaterial).color,
        scheme.surfaceContainerLow.withValues(
          alpha: mode == 'light' ? 0.9 : 0.85,
        ),
      );
      await tester.tap(_button('取消'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
