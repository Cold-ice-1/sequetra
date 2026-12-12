import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/theme_center.dart';
import 'package:xushi/perf/frame_stats.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';
import 'package:xushi/ui/controls.dart';
import 'package:xushi/ui/liquid_glass.dart';

const _themeKey = 'xushi_theme_v1';
// iOS inset-grouped section headers.
const _sectionLabels = ['外观', '液态玻璃', '数据与备份', '通知', '关于', '开发者'];

Map<String, Object> _businessData() => {
  'seq.days.seeded': true,
  'seq.study.seeded': true,
  'seq.days.v1': '[]',
  'seq.study.v1': '[]',
  'seq.schedule.v1': '[]',
  'seq.focus.len': 35,
  'seq.focus.short': 7,
  'seq.focus.long': 20,
  'seq.focus.days': jsonEncode({
    '2026-01-01': {'completed': 3, 'minutes': 105},
  }),
  'seq.focus.session': jsonEncode({
    'phase': 0,
    'running': false,
    'endAtMs': null,
    'remainingMs': 600000,
    'cycle': 2,
  }),
};

Map<String, Object?> _readBusiness(SharedPreferences prefs) => {
  for (final key in prefs.getKeys())
    if (key != _themeKey) key: prefs.get(key),
};

// Real schemes, services and store, with the same live theme rebuild and
// store ownership as the app. No stubs for the production preview widgets.
class _ThemeApp extends StatefulWidget {
  const _ThemeApp({
    required this.store,
    required this.services,
    required this.systemScale,
    required this.onBack,
  });
  final ThemeStore store;
  final Services services;
  final double systemScale;
  final VoidCallback onBack;
  @override
  State<_ThemeApp> createState() => _ThemeAppState();
}

class _ThemeAppState extends State<_ThemeApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) {
      final store = widget.store;
      final settings = store.settings;
      ThemeData theme(Brightness brightness) => SchemeFactory.themeData(
        SchemeFactory.generate(
          seedArgb: store.seedFor(brightness),
          brightness: brightness,
          style: settings.colorStyle,
          pureBlack: settings.pureBlack,
        ),
        settings.fontFamily,
      );
      return MaterialApp(
        themeMode: settings.themeMode,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              settings.textScaleEnabled
                  ? settings.textScale
                  : widget.systemScale,
            ),
          ),
          child: child!,
        ),
        home: ServicesScope(
          services: widget.services,
          child: ThemeCenterPage(store: store, onBack: widget.onBack),
        ),
      );
    },
  );
}

void _viewport(
  WidgetTester tester, {
  Size size = const Size(320, 568),
  double inset = 0,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.padding = FakeViewPadding(top: inset, bottom: inset);
  tester.view.viewPadding = FakeViewPadding(top: inset, bottom: inset);
  addTearDown(tester.view.reset);
}

Future<ThemeStore> _open(
  WidgetTester tester, {
  ThemeSettings settings = const ThemeSettings(),
  double systemScale = 1,
  VoidCallback? onBack,
  bool restorePreferences = false,
}) async {
  if (!restorePreferences) {
    SharedPreferences.setMockInitialValues({
      ..._businessData(),
      _themeKey: settings.encode(),
    });
  }
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  final store = ThemeStore();
  await tester.pumpWidget(
    _ThemeApp(
      store: store,
      services: services,
      systemScale: systemScale,
      onBack: onBack ?? () {},
    ),
  );
  await _animate(tester);
  return store;
}

Future<void> _animate(WidgetTester tester) async {
  // Glass/dock previews may schedule ongoing frames; use bounded pumps.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  expect(tester.takeException(), isNull);
}

Finder _section(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate(
    (widget) => widget.runtimeType.toString() == '_GroupHeader',
  ),
);

/// A segmented-control option (appearance / glass quality), found by
/// its selected-state semantics.
Finder _option(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.label == label &&
      widget.properties.selected != null,
);

/// Taps a settings row by its title text (expanding rows, entries).
Future<void> _tapRow(WidgetTester tester, String title) =>
    _tap(tester, find.text(title).first);

/// Opens a popup settings row and chooses [label] from the menu.
Future<void> _choosePopup<T>(WidgetTester tester, String label) async {
  await _tap(tester, find.byType(PopupMenuButton<T>));
  await tester.tap(find.text(label).last);
  await _animate(tester);
}

Future<void> _reach(
  WidgetTester tester,
  Finder target, {
  bool hitTestable = true,
}) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 100,
  );
  await tester.ensureVisible(target);
  await _animate(tester);
  if (hitTestable) {
    expect(
      target.hitTestable(),
      findsOneWidget,
      reason:
          'Target ${target.evaluate().map((e) => e.widget)} at '
          '${tester.getRect(target)} must be reachable',
    );
  } else {
    // Disabled scale readouts are deliberately under IgnorePointer, but must
    // remain fully visible when the user scrolls to them.
    final rect = tester.getRect(target);
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(size.width));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(size.height));
  }
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await _animate(tester);
}

Future<void> _top(WidgetTester tester) async {
  tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .jumpTo(0);
  await _animate(tester);
}

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .text
    .style!;

void _expectOption(
  WidgetTester tester,
  String label, {
  required bool selected,
  bool enabled = true,
}) {
  final data = tester.getSemantics(_option(label)).getSemanticsData();
  expect(data.label, label);
  expect(data.flagsCollection.isButton, isTrue);
  expect(
    data.flagsCollection.isSelected,
    selected ? Tristate.isTrue : Tristate.isFalse,
  );
  expect(
    data.flagsCollection.isEnabled,
    enabled ? Tristate.isTrue : Tristate.isFalse,
  );
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      '320x568 at ${scale}x keeps settings and diagnostics reachable',
      (tester) async {
        _viewport(tester);
        await _open(tester, systemScale: scale);
        for (final label in _sectionLabels) {
          final text = find.descendant(
            of: _section(label),
            matching: find.text(label),
          );
          // A stacked section's outer center may be blank space beside its
          // action. Reach the actual heading and check actions separately.
          await _reach(tester, text);
          final context = tester.element(text);
          final widget = tester.widget<Text>(text);
          expect(
            (widget.textScaler ?? MediaQuery.textScalerOf(context)).scale(20),
            20 * scale,
          );
          expect(tester.getSemantics(text).flagsCollection.isHeader, isTrue);
        }
        for (final target in [
          _option('跟随系统'),
          _option('浅色'),
          _option('深色'),
          find.byType(XushiToggle).first, // 纯黑模式
          find.byType(PopupMenuButton<XushiColorStyle>),
          find.byType(PopupMenuButton<XushiNavStyle>),
          find.byType(PopupMenuButton<XushiTabAnimation>),
          find.byType(PopupMenuButton<String>), // 字体
          _option('关闭'),
          _option('标准'),
          _option('极致'),
          find.text('玻璃验证'),
          find.text('导出备份'),
          find.text('导入备份'),
          find.text('恢复导入前快照'),
          find.text('数据状态'),
          find.text('未启用'), // 通知：如实未启用
          find.text('关于序时'),
          find.text('1.0.0+20'),
        ]) {
          await _reach(tester, target);
        }
        // Expandable detail controls, in place inside their groups.
        await _top(tester);
        await _tapRow(tester, '主题色');
        for (final target in [
          find.text('自定义'),
          find.text('浅色主色'),
          find.text('深色主色'),
          find.text('当前：跟随系统'),
        ]) {
          await _reach(tester, target);
        }
        await _tapRow(tester, '文字缩放');
        await _reach(tester, find.byType(XushiToggle).last);
        for (final label in ['1.00×', '序时，让每一天都有秩序。']) {
          await _reach(tester, find.text(label), hitTestable: false);
        }
        await _tapRow(tester, '帧耗时与玻璃诊断');
        await _reach(tester, find.text('重置统计'));
        for (final label in [
          '构建耗时 平均 / P95',
          '光栅耗时 平均 / P95',
          '单帧总耗时 P95 / P99',
          '最差单帧总耗时',
          '超 16.7ms 帧预算占比（60Hz）',
          '超 11.1ms 帧预算占比（90Hz）',
          '超 8.3ms 帧预算占比（120Hz）',
          '玻璃渲染后端',
          '玻璃 Shader 状态',
          '玻璃降级中',
        ]) {
          await _reach(tester, find.text(label));
          final rect = tester.getRect(find.text(label));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(320));
        }
        await _top(tester);
        expect(find.byTooltip('返回').hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await _animate(tester);
      },
    );
  }

  testWidgets('frame budget diagnostics distinguish no samples from data', (
    tester,
  ) async {
    _viewport(tester);
    await _open(tester);
    final stats = FrameStats.instance;
    stats.reset();
    try {
      await _tapRow(tester, '帧耗时与玻璃诊断');
      final label = find.text('超 11.1ms 帧预算占比（90Hz）');
      // Scroll the row into view without asserting hit-testability.
      // Reachability of this label is covered by the 320x568 test;
      // the hit-test expect here was flaky (passed CI #46, failed
      // #47), and the no-samples/data assertions below only need
      // the row to exist in the tree.
      await tester.scrollUntilVisible(
        label,
        180,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 100,
      );
      await tester.ensureVisible(label);
      await _animate(tester);
      final row = find.ancestor(
        of: label,
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_PerfRow',
        ),
      );
      expect(
        find.descendant(of: row, matching: find.text('暂无样本')),
        findsOneWidget,
      );
      ui.FrameTiming frame(int micros) => ui.FrameTiming(
        vsyncStart: 0,
        buildStart: 0,
        buildFinish: 1000,
        rasterStart: 1000,
        rasterFinish: micros,
        rasterFinishWallTime: micros,
      );
      tester.binding.platformDispatcher.onReportTimings!([
        frame(10000),
        frame(12000),
      ]);
      await tester.pump();
      expect(
        find.descendant(of: row, matching: find.text('50.0%')),
        findsOneWidget,
      );
      expect(find.textContaining('总耗时阈值占比不等于实际掉帧率'), findsOneWidget);
      stats.reset();
      await tester.pump();
      expect(
        find.descendant(of: row, matching: find.text('暂无样本')),
        findsOneWidget,
      );
    } finally {
      stats.reset();
      await tester.pumpWidget(const SizedBox.shrink());
      await _animate(tester);
    }
  });

  testWidgets('wide layout stays centered and respects safe areas and back', (
    tester,
  ) async {
    _viewport(tester, size: const Size(1200, 900), inset: 28);
    var backCount = 0;
    await _open(tester, onBack: () => backCount++);
    final back = find.byTooltip('返回');
    expect(tester.getRect(back).top, greaterThanOrEqualTo(28));
    await tester.tap(back);
    expect(backCount, 1);
    await _reach(tester, _option('跟随系统'));
    final groupCard = find
        .byWidgetPredicate((w) => w.runtimeType.toString() == '_GroupCard')
        .first;
    final cardRect = tester.getRect(groupCard);
    expect(cardRect.width, lessThanOrEqualTo(760));
    expect(cardRect.center.dx, closeTo(600, 1));
    await _reach(tester, find.byType(XushiToggle).first);
    expect(
      tester.getRect(find.byType(XushiToggle).first).bottom,
      lessThanOrEqualTo(872),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });

  testWidgets(
    'mode and pure black choices keep callbacks and disabled states',
    (tester) async {
      _viewport(tester, size: const Size(600, 900));
      final store = await _open(tester);
      await _tap(tester, _option('浅色'));
      expect(store.settings.themeMode, ThemeMode.light);
      _expectOption(tester, '浅色', selected: true);
      // Pure black is a toggle row, disabled outside dark appearance.
      Finder pureBlackToggle() => find.byType(XushiToggle).first;
      await _reach(tester, pureBlackToggle());
      expect(tester.widget<XushiToggle>(pureBlackToggle()).enabled, isFalse);
      expect(tester.widget<XushiToggle>(pureBlackToggle()).value, isFalse);
      await tester.tap(pureBlackToggle());
      await _animate(tester);
      expect(store.settings.pureBlack, isFalse);
      await _top(tester);
      await _tap(tester, _option('深色'));
      expect(store.settings.themeMode, ThemeMode.dark);
      await _reach(tester, pureBlackToggle());
      expect(tester.widget<XushiToggle>(pureBlackToggle()).enabled, isTrue);
      await tester.tap(pureBlackToggle());
      await _animate(tester);
      expect(store.settings.pureBlack, isTrue);
      expect(
        Theme.of(tester.element(find.byType(ThemeCenterPage)))
            .colorScheme
            .surface,
        Colors.black,
      );
      await _top(tester);
      await _tap(tester, _option('跟随系统'));
      expect(store.settings.themeMode, ThemeMode.system);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await _animate(tester);
      await _reach(tester, pureBlackToggle());
      expect(tester.widget<XushiToggle>(pureBlackToggle()).enabled, isTrue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await _animate(tester);
      expect(tester.widget<XushiToggle>(pureBlackToggle()).enabled, isFalse);
      expect(store.settings.pureBlack, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await _animate(tester);
    },
  );

  testWidgets('accent and color style retain preset custom cancel and remove', (
    tester,
  ) async {
    _viewport(tester, size: const Size(600, 900));
    final store = await _open(tester);
    // Colour dots are named (blue palette); custom colours use hex.
    Finder swatch(String name) => find.ancestor(
      of: find.text(name),
      matching: find.byWidgetPredicate(
        (widget) => widget.runtimeType.toString() == '_ColorDot',
      ),
    );
    await _tapRow(tester, '主题色');
    await _tap(tester, swatch(xushiPresetColorNames[1]));
    expect(store.settings.seedColor, xushiPresetColors[1]);
    expect(
      tester
          .getSemantics(swatch(xushiPresetColorNames[1]))
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    await _tap(tester, swatch('跟随系统'));
    expect(store.settings.seedColor, isNull);
    await _tap(tester, find.text('自定义'));
    await tester.enterText(find.byType(TextField), '#123ABC');
    await tester.tap(find.text('取消'));
    await _animate(tester);
    expect(store.settings.customColors, isEmpty);
    expect(store.settings.seedColor, isNull);
    await _tap(tester, find.text('自定义'));
    await tester.enterText(find.byType(TextField), '#123ABC');
    await tester.tap(find.text('使用'));
    await _animate(tester);
    expect(store.settings.customColors, [0xFF123ABC]);
    expect(store.settings.seedColor, 0xFF123ABC);
    expect(find.text('当前：#123ABC'), findsOneWidget);
    await _reach(tester, swatch('#123ABC'));
    await tester.longPress(swatch('#123ABC'));
    await _animate(tester);
    expect(store.settings.customColors, isEmpty);
    expect(store.settings.seedColor, isNull);
    await _tap(tester, find.byType(PopupMenuButton<XushiColorStyle>));
    await tester.tap(find.text('单色'));
    await _animate(tester);
    expect(store.settings.colorStyle, XushiColorStyle.monochrome);
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });

  for (final startWidth in [320.0, 600.0]) {
    testWidgets(
      'glass proof stays inside its card after drag and resize, width=$startWidth',
      (tester) async {
        _viewport(tester, size: Size(startWidth, 900));
        await _open(tester);
        final pillText = find.text('极致 · 可拖动');
        await _reach(tester, pillText);
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(
          (position.pixels - 250).clamp(0.0, position.maxScrollExtent),
        );
        await _animate(tester);
        expect(pillText.hitTestable(), findsOneWidget);
        final surface = find.ancestor(
          of: pillText,
          matching: find.byType(LiquidGlassSurface),
        );
        final card = find.ancestor(
          of: pillText,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.height == 148,
          ),
        );
        expect(surface, findsOneWidget);
        expect(card, findsOneWidget);
        void checkBounds() {
          final cardRect = tester.getRect(card);
          final pillRect = tester.getRect(surface);
          expect(pillRect.left, greaterThanOrEqualTo(cardRect.left + 16 - .01));
          expect(pillRect.right, lessThanOrEqualTo(cardRect.right - 16 + .01));
        }

        checkBounds();
        final before = tester.getRect(surface).left;
        final gesture = await tester.startGesture(tester.getCenter(pillText));
        for (final dx in [30.0, 100.0, 200.0]) {
          await gesture.moveBy(Offset(dx, 0));
          await tester.pump();
        }
        await gesture.up();
        await _animate(tester);
        expect(
          tester.getRect(surface).left,
          greaterThan(before + 40),
          reason: 'The drag must actually move the proof surface.',
        );
        checkBounds();
        if (startWidth > 320) {
          tester.view.physicalSize = const Size(320, 900);
          await _animate(tester);
          checkBounds();
        }
        expect(pillText.hitTestable(), findsOneWidget);
        final reverse = await tester.startGesture(tester.getCenter(pillText));
        for (final dx in [-30.0, -100.0, -200.0]) {
          await reverse.moveBy(Offset(dx, 0));
          await tester.pump();
        }
        await reverse.up();
        await _animate(tester);
        final cardRect = tester.getRect(card);
        final pillRect = tester.getRect(surface);
        expect(pillRect.left, closeTo(cardRect.left + 16, .01));
        checkBounds();
        final rapid = await tester.startGesture(tester.getCenter(pillText));
        for (var i = 0; i < 4; i++) {
          await rapid.moveBy(const Offset(30, 0));
        }
        await tester.pump();
        expect(
          tester.getRect(surface).left,
          greaterThan(pillRect.left + 45),
          reason: 'Pointer updates in one frame must accumulate.',
        );
        checkBounds();
        await rapid.up();
        await _animate(tester);
        final scrollBefore = position.pixels;
        final leftBefore = tester.getRect(surface).left;
        final scroll = await tester.startGesture(tester.getCenter(pillText));
        for (final dy in [-30.0, -60.0, -80.0]) {
          await scroll.moveBy(Offset(0, dy));
          await tester.pump();
        }
        await scroll.up();
        await _animate(tester);
        expect(
          position.pixels,
          greaterThan(scrollBefore + 30),
          reason: 'Vertical gestures must still scroll the settings page.',
        );
        expect(tester.getRect(surface).left, closeTo(leftBefore, .01));
        await tester.pumpWidget(const SizedBox.shrink());
        await _animate(tester);
      },
    );
  }

  testWidgets('dock animation and glass choices update settings and preview', (
    tester,
  ) async {
    _viewport(tester, size: const Size(600, 900));
    final store = await _open(tester);
    await _choosePopup<XushiNavStyle>(tester, '固定');
    expect(store.settings.navStyle, XushiNavStyle.fixed);
    await _choosePopup<XushiTabAnimation>(tester, '淡入');
    expect(store.settings.tabAnimation, XushiTabAnimation.fade);
    await _tap(tester, _option('极致'));
    expect(store.settings.glassLevel, XushiGlassLevel.ultra);
    await _top(tester);
    expect(find.textContaining('实时预览'), findsOneWidget);
    expect(find.textContaining('玻璃极致'), findsOneWidget);
    await _choosePopup<XushiNavStyle>(tester, '悬浮');
    await _choosePopup<XushiTabAnimation>(tester, '滑动');
    await _tap(tester, _option('关闭'));
    expect(store.settings.navStyle, XushiNavStyle.floating);
    expect(store.settings.tabAnimation, XushiTabAnimation.slide);
    expect(store.settings.glassLevel, XushiGlassLevel.none);
    await _top(tester);
    expect(
      find.textContaining('玻璃关闭'),
      findsOneWidget,
      reason: 'preview sample follows the glass quality tier',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });

  testWidgets(
    'font and scale apply live and survive teardown without changing data',
    (tester) async {
      _viewport(tester, size: const Size(600, 900));
      var store = await _open(tester, systemScale: 1.7);
      final prefs = await SharedPreferences.getInstance();
      final business = _readBusiness(prefs);
      await _tap(tester, find.byType(PopupMenuButton<String>));
      await tester.tap(find.text('等宽 Mono'));
      await _animate(tester);
      expect(store.settings.fontFamily, 'monospace');
      await _tapRow(tester, '文字缩放');
      await _tap(tester, find.byType(XushiToggle).last);
      expect(store.settings.textScaleEnabled, isTrue);
      await _reach(tester, find.byType(Slider));
      final slider = tester.getRect(find.byType(Slider));
      await tester.tapAt(
        Offset(slider.left + slider.width * 0.75, slider.center.dy),
      );
      await _animate(tester);
      expect(store.settings.textScale, greaterThan(1));
      final sample = find.text('序时，让每一天都有秩序。');
      await _reach(tester, sample);
      expect(_renderedStyle(tester, sample).fontFamily, 'monospace');
      expect(
        MediaQuery.textScalerOf(tester.element(sample)).scale(20),
        20 * store.settings.textScale,
      );
      await _top(tester);
      expect(
        _renderedStyle(tester, find.text('设置').first).fontFamily,
        'monospace',
      );
      expect(
        _renderedStyle(tester, find.text('序时').first).fontFamily,
        'monospace',
      );
      // Teardown after the UI event and before its 250 ms persistence debounce.
      await _reach(tester, find.byType(XushiToggle).last);
      await tester.tap(find.byType(XushiToggle).last);
      await tester.pump();
      final saved = store.settings.encode();
      expect(store.settings.textScaleEnabled, isFalse);
      expect(MediaQuery.textScalerOf(tester.element(sample)).scale(20), 34);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await prefs.reload();
      expect(prefs.getString(_themeKey), saved);
      expect(_readBusiness(prefs), business);
      store = await _open(tester, systemScale: 1.7, restorePreferences: true);
      expect(store.settings.encode(), saved);
      expect(_readBusiness(prefs), business);
      await tester.pumpWidget(const SizedBox.shrink());
      await _animate(tester);
    },
  );

  testWidgets('light dark and pure black keep inherited font and text colors', (
    tester,
  ) async {
    _viewport(tester, size: const Size(600, 900));
    for (final settings in [
      const ThemeSettings(themeMode: ThemeMode.light, fontFamily: 'serif'),
      const ThemeSettings(themeMode: ThemeMode.dark, fontFamily: 'serif'),
      const ThemeSettings(
        themeMode: ThemeMode.dark,
        pureBlack: true,
        fontFamily: 'serif',
      ),
    ]) {
      await _open(tester, settings: settings);
      final title = find.text('设置').first;
      final theme = Theme.of(tester.element(title));
      expect(
        theme.brightness,
        settings.themeMode == ThemeMode.light
            ? Brightness.light
            : Brightness.dark,
      );
      if (settings.pureBlack) expect(theme.colorScheme.surface, Colors.black);
      for (final text in [title, find.text('序时').first]) {
        final style = _renderedStyle(tester, text);
        expect(style.fontFamily, 'serif');
        expect(style.color, theme.colorScheme.onSurface);
      }
      await _reach(tester, _option('跟随系统'));
      final style = _renderedStyle(tester, find.text('跟随系统').first);
      expect(style.fontFamily, 'serif');
      // Unselected segment label uses the secondary label colour.
      expect(style.color, theme.colorScheme.onSurfaceVariant);
      await tester.pumpWidget(const SizedBox.shrink());
      await _animate(tester);
    }
  });

  testWidgets('backup export/import, notification honesty and about version', (
    tester,
  ) async {
    _viewport(tester, size: const Size(600, 1000));
    await _open(tester);

    await _tapRow(tester, '导出备份');
    expect(find.text('导出备份'), findsWidgets);
    expect(find.textContaining('明文 JSON，未加密'), findsWidgets);
    final selectable = tester.widget<SelectableText>(
      find.byType(SelectableText).first,
    );
    expect(selectable.data, contains('"kind": "sequetra-backup"'));
    expect(selectable.data, contains('"schemaVersion": 1'));
    await tester.tap(find.text('关闭').last);
    await _animate(tester);

    await _tapRow(tester, '导入备份');
    await tester.enterText(
      find.byType(TextField),
      '{"app":"sequetra","kind":"sequetra-backup","schemaVersion":1,'
      '"data":{"days":[{"id":"imp-1","title":"导入日",'
      '"date":"2028-01-01T00:00:00.000"}],"study":[],"schedule":[],'
      '"focusDays":{}}}',
    );
    await tester.tap(find.text('解析预览'));
    await _animate(tester);
    expect(find.text('确认导入'), findsOneWidget);
    expect(find.textContaining('重要日 1 条'), findsOneWidget);
    await tester.tap(find.text('开始导入'));
    await _animate(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('导入完成'), findsOneWidget);
    await tester.tap(find.text('好'));
    await _animate(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seq.days.v1'), contains('导入日'));
    expect(
      prefs.getString('seq.backup.snapshot.v1'),
      isNotNull,
      reason: 'pre-import snapshot stored',
    );
    await _reach(tester, find.text('可恢复'));

    await _reach(tester, find.text('未启用'));
    expect(find.textContaining('未接入系统通知插件'), findsOneWidget);
    await _tapRow(tester, '关于序时');
    expect(find.textContaining('版本 1.0.0+20'), findsOneWidget);
    await tester.tap(find.text('好'));
    await _animate(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });
}
