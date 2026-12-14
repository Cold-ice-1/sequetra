import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/shell.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';
import 'package:xushi/ui/snap_sheet.dart';
import 'package:xushi/ui/global_glass.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _studyKey = 'flutter.seq.study.v1';

// Keep the real plugin's cache, repositories, Services, and shell callbacks.
// The channel boundary controls when the independent persisted snapshot changes.
class _Disk {
  final data = <String, Object>{
    'flutter.seq.days.v1': '[]',
    'flutter.seq.days.seeded': true,
    _studyKey: '[]',
    'flutter.seq.study.seeded': true,
  };
  Completer<void>? release;
  int studyWrites = 0;
  bool reject = false;
  bool throwOnReject = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    if (key == _studyKey) {
      studyWrites++;
      final barrier = release;
      release = null;
      if (barrier != null) await barrier.future;
      if (reject) {
        if (throwOnReject) {
          throw PlatformException(code: 'write_failed');
        }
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

Future<_Disk> _showShell(
  WidgetTester tester, {
  Size size = const Size(600, 1200),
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
  final store = ThemeStore();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
    store.dispose();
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
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: ServicesScope(
        services: services,
        child: ShellPage(store: store),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('计划').last);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return disk;
}

Finder _inSheet(Finder matching) =>
    find.descendant(of: find.byType(SnapSheet), matching: matching);
Finder get _save => _inSheet(find.widgetWithText(LiquidGlassButton, '保存任务'));
Finder get _cancel => _inSheet(find.widgetWithText(TextButton, '取消'));
Finder _field(String label) => _inSheet(
  find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == label,
  ),
);
Finder get _due => _inSheet(
  find.byWidgetPredicate(
    (widget) => widget is Semantics && widget.properties.label == '截止日期',
  ),
);

Rect _surface(WidgetTester tester) =>
    tester.getRect(_inSheet(find.byType(DecoratedBox)).first);

Future<void> _open(WidgetTester tester) async {
  final entry = find.byTooltip('添一件事，新建任务 · 拆成今天能做的');
  // At 2x on a small phone the entry sits below the fold and the
  // lazy list has not built it yet; scroll the visible page.
  for (var i = 0; i < 12 && entry.evaluate().isEmpty; i++) {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.dragFrom(
      Offset(size.width / 2, size.height * 0.6),
      const Offset(0, -220),
    );
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
  expect(find.byType(SnapSheet), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Future<void> _keyboard(WidgetTester tester, double height) async {
  tester.view.viewInsets = FakeViewPadding(bottom: height);
  tester.view.padding = FakeViewPadding(top: 24, bottom: height == 0 ? 24 : 0);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

// Use the actual pointer arbitration, including lazy children. ensureVisible
// alone can jump the controller without exercising the physical sheet.
Future<void> _reach(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 45; attempt++) {
    final surface = _surface(tester);
    var direction = -1.0;
    if (target.evaluate().isNotEmpty) {
      final rect = tester.getRect(target);
      if (rect.top >= surface.top + 18 &&
          rect.bottom <= surface.bottom &&
          target.hitTestable().evaluate().isNotEmpty) {
        expect(tester.takeException(), isNull);
        return;
      }
      if (rect.top < surface.top + 18) direction = 1;
    }
    await tester.timedDragFrom(
      Offset(surface.left + 8, surface.center.dy),
      Offset(0, direction * 90),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
  }
  fail('The task sheet did not expose $target through dragging.');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  await _reach(tester, _field(label));
  await tester.enterText(_field(label), text);
  await tester.pumpAndSettle();
}

Future<void> _pickDate(
  WidgetTester tester,
  DateTime date, {
  bool save = true,
}) async {
  await _tap(tester, _due);
  final dialog = find.byType(DatePickerDialog);
  final picker = tester.widget<DatePickerDialog>(dialog);
  expect(picker.firstDate, DateTime(2020));
  expect(picker.lastDate, DateTime(2100));
  final labels = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(labels.inputDateModeButtonLabel));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: dialog, matching: find.byType(TextField)),
    labels.formatCompactDate(date),
  );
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

Future<StudyRepo> _reloadDisk() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

void main() {
  testWidgets('blank title stays open with feedback and can be corrected', (
    tester,
  ) async {
    final disk = await _showShell(tester);
    final original = Map.of(disk.data);
    await _open(tester);
    await _enter(tester, '任务名称', '   ');
    await _tap(tester, _save);
    expect(find.byType(SnapSheet), findsOneWidget);
    expect(disk.data, original);
    expect(disk.studyWrites, 0);
    final error = _inSheet(find.text('请输入任务名称'));
    expect(error.hitTestable(), findsOneWidget);
    final input = tester.widget<EditableText>(
      find.descendant(of: _field('任务名称'), matching: find.byType(EditableText)),
    );
    expect(input.focusNode.hasFocus, isTrue);
    await _enter(tester, '任务名称', '  有效任务  ');
    expect(error, findsNothing);
    await _tap(tester, _save);
    expect(find.byType(SnapSheet), findsNothing);
    expect((await _reloadDisk()).items.single.title, '有效任务');
  });

  testWidgets('cancel preserves disk and reopening resets all draft fields', (
    tester,
  ) async {
    final disk = await _showShell(tester);
    final original = Map.of(disk.data);
    await _open(tester);
    await _enter(tester, '任务名称', '取消的任务');
    await _enter(tester, '子任务（选填）', '取消的步骤');
    await _pickDate(tester, DateTime(2030, 6, 12));
    await _tap(tester, _cancel);
    expect(find.byType(SnapSheet), findsNothing);
    expect(disk.data, original);
    expect(disk.studyWrites, 0);
    await _open(tester);
    expect(tester.widget<TextField>(_field('任务名称')).controller!.text, isEmpty);
    await _reach(tester, _field('子任务（选填）'));
    expect(
      tester.widget<TextField>(_field('子任务（选填）')).controller!.text,
      isEmpty,
    );
    await _reach(tester, _due);
    expect(_inSheet(find.text('未设置')), findsOneWidget);
    expect(_inSheet(find.byTooltip('清除截止日期')), findsNothing);
  });

  testWidgets('date can cancel, choose, and clear before trimmed persistence', (
    tester,
  ) async {
    final disk = await _showShell(tester);
    final original = Map.of(disk.data);
    await _open(tester);
    await _enter(tester, '任务名称', '  完成课程  ');
    await _enter(tester, '子任务（选填）', '  阅读第一章  ');
    await _pickDate(tester, DateTime(2030, 6, 12), save: false);
    expect(_inSheet(find.text('未设置')), findsOneWidget);
    final firstDate = DateTime(2030, 6, 12);
    await _pickDate(tester, firstDate);
    expect(_inSheet(find.text(fmtDate(firstDate))), findsOneWidget);
    await _pickDate(tester, DateTime(2031, 2, 2), save: false);
    expect(_inSheet(find.text(fmtDate(firstDate))), findsOneWidget);
    await _tap(tester, _inSheet(find.byTooltip('清除截止日期')));
    expect(_inSheet(find.text('未设置')), findsOneWidget);
    expect(_inSheet(find.byTooltip('清除截止日期')), findsNothing);
    final savedDate = DateTime(2032, 2, 29);
    await _pickDate(tester, savedDate);
    expect(disk.data, original);
    await _tap(tester, _save);
    final saved = (await _reloadDisk()).items.single;
    expect(saved.title, '完成课程');
    expect(saved.subtasks.single.title, '阅读第一章');
    expect(saved.subtasks.single.done, isFalse);
    expect(saved.due, savedDate);
    expect(saved.done, isFalse);
    expect(saved.repeatLabel, isNull);
    expect(disk.studyWrites, 1);
    expect(find.byType(SnapSheet), findsNothing);
  });

  for (final throws in [false, true]) {
    testWidgets(
      'write ${throws ? 'exception' : 'false'} retains draft for retry',
      (tester) async {
        final disk = await _showShell(tester);
        final original = Map.of(disk.data);
        await _open(tester);
        await _enter(tester, '任务名称', '  继续学习  ');
        await _enter(tester, '子任务（选填）', '  完成第一步  ');
        disk
          ..reject = true
          ..throwOnReject = throws;
        await _tap(tester, _save);
        expect(find.byType(SnapSheet), findsOneWidget);
        expect(disk.data, original);
        expect(_inSheet(find.text('保存失败，请重试。')).hitTestable(), findsOneWidget);
        expect(
          tester.widget<TextField>(_field('任务名称')).controller!.text,
          '  继续学习  ',
        );
        expect(
          tester.widget<TextField>(_field('子任务（选填）')).controller!.text,
          '  完成第一步  ',
        );
        expect(tester.takeException(), isNull);
        disk.reject = false;
        await _tap(tester, _save);
        final saved = (await _reloadDisk()).items.single;
        expect(saved.title, '继续学习');
        expect(saved.subtasks.single.title, '完成第一步');
        expect(disk.studyWrites, 2);
        expect(find.byType(SnapSheet), findsNothing);
      },
    );
  }

  testWidgets('pending save accepts only one rapid tap and one record', (
    tester,
  ) async {
    final disk = await _showShell(tester);
    await _open(tester);
    await _enter(tester, '任务名称', '只保存一次');
    await _enter(tester, '子任务（选填）', '   ');
    await _reach(tester, _save);
    final release = Completer<void>();
    disk.release = release;
    try {
      final position = tester.getCenter(_save);
      await tester.tapAt(position);
      await tester.tapAt(position);
      await tester.pump();
      expect(disk.studyWrites, 1);
      expect(jsonDecode(disk.data[_studyKey]! as String), isEmpty);
      expect(find.byType(SnapSheet), findsOneWidget);
    } finally {
      release.complete();
    }
    await tester.pumpAndSettle();
    final saved = (await _reloadDisk()).items.single;
    expect(saved.title, '只保存一次');
    expect(saved.subtasks, isEmpty);
    expect(saved.due, isNull);
    expect(disk.studyWrites, 1);
    expect(find.byType(SnapSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dismissed pending save cannot close a newly opened form', (
    tester,
  ) async {
    final disk = await _showShell(tester);
    await _open(tester);
    await _enter(tester, '任务名称', '先保存的任务');
    await _reach(tester, _save);
    final release = Completer<void>();
    disk.release = release;
    try {
      await tester.tap(_save);
      await tester.pump();
      expect(disk.studyWrites, 1);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SnapSheet), findsNothing);
      await _open(tester);
      await _enter(tester, '任务名称', '新的草稿');
    } finally {
      release.complete();
    }
    await tester.pumpAndSettle();
    expect(find.byType(SnapSheet), findsOneWidget);
    expect(tester.widget<TextField>(_field('任务名称')).controller!.text, '新的草稿');
    expect((await _reloadDisk()).items.single.title, '先保存的任务');
    expect(tester.takeException(), isNull);
    await _tap(tester, _cancel);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
      '320px phone reaches fields and actions above keyboard at ${scale}x',
      (tester) async {
        final disk = await _showShell(
          tester,
          size: const Size(320, 568),
          scale: scale,
        );
        final settings = find.byTooltip('设置');
        expect(settings.hitTestable(), findsOneWidget);
        expect(tester.getRect(settings).right, lessThanOrEqualTo(320));
        await _open(tester);
        await _keyboard(tester, 280);
        expect(_surface(tester).top, greaterThanOrEqualTo(24));
        expect(_surface(tester).bottom, lessThanOrEqualTo(288));
        await _reach(tester, _inSheet(find.text('任务信息')));
        await _enter(tester, '任务名称', '小屏任务');
        await _enter(tester, '子任务（选填）', '小屏步骤');
        await _reach(tester, _due);
        await _reach(tester, _save);
        expect(tester.getRect(_save).bottom, lessThanOrEqualTo(288));
        await _tap(tester, _save);
        expect((await _reloadDisk()).items.single.title, '小屏任务');
        await _keyboard(tester, 0);
        final original = Map.of(disk.data);
        await _open(tester);
        await _keyboard(tester, 280);
        await _enter(tester, '任务名称', '   ');
        await _tap(tester, _save);
        final error = _inSheet(find.text('请输入任务名称'));
        expect(error.hitTestable(), findsOneWidget);
        expect(tester.getRect(error).bottom, lessThanOrEqualTo(288));
        await _reach(tester, _cancel);
        expect(tester.getRect(_cancel).bottom, lessThanOrEqualTo(288));
        await _tap(tester, _cancel);
        expect(disk.data, original);
        expect(find.byType(SnapSheet), findsNothing);
        await _keyboard(tester, 0);
      },
    );
  }

  testWidgets(
    'form inherits light, dark, pure-black colors and selected font',
    (tester) async {
      for (final mode in ['light', 'dark', 'black']) {
        final scheme = SchemeFactory.generate(
          seedArgb: xushiDefaultSeed,
          brightness: mode == 'light' ? Brightness.light : Brightness.dark,
          style: XushiColorStyle.tinted,
          pureBlack: mode == 'black',
        );
        await _showShell(
          tester,
          theme: SchemeFactory.themeData(scheme, 'serif'),
        );
        await _open(tester);
        for (final label in ['新建学习任务', '任务信息', '截止日期']) {
          final text = _inSheet(find.text(label));
          await _reach(tester, text);
          final style = _renderedStyle(tester, text);
          expect(style.fontFamily, 'serif');
          expect(style.color, scheme.onSurface);
        }
        for (final item in [
          (finder: _save, text: '保存任务', color: scheme.onPrimary),
          (finder: _cancel, text: '取消', color: scheme.primary),
        ]) {
          await _reach(tester, item.finder);
          final style = _renderedStyle(tester, _inSheet(find.text(item.text)));
          expect(style.fontFamily, 'serif');
          expect(style.color, item.color);
        }
        await _reach(tester, _field('任务名称'));
        final input = tester.widget<EditableText>(
          find.descendant(
            of: _field('任务名称'),
            matching: find.byType(EditableText),
          ),
        );
        expect(input.style.fontFamily, 'serif');
        expect(input.style.color, scheme.onSurface);
        expect(Theme.of(tester.element(_field('任务名称'))).colorScheme, scheme);
        await _tap(tester, _cancel);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      }
    },
  );
}
