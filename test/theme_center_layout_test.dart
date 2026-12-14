import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/theme_center.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';
import 'package:xushi/ui/controls.dart';

const _themeKey = 'xushi_theme_v1';
// iOS inset-grouped section headers.
const _sectionLabels = ['外观', '数据与备份', '通知', '关于'];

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

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('320x568 at ${scale}x keeps settings reachable', (
      tester,
    ) async {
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
        find.text('导出备份'),
        find.text('导入备份'),
        find.text('恢复导入前快照'),
        find.text('数据状态'),
        find.byType(Switch), // 通知开关
        find.text('关于序时'),
        find.text('1.2.1+24'),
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
      await _top(tester);
      expect(find.byTooltip('返回').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await _animate(tester);
    });
  }

  testWidgets('dock animation choices update settings', (tester) async {
    _viewport(tester, size: const Size(600, 900));
    final store = await _open(tester);
    await _choosePopup<XushiNavStyle>(tester, '贴边');
    expect(store.settings.navStyle, XushiNavStyle.fixed);
    await _choosePopup<XushiTabAnimation>(tester, '淡入');
    expect(store.settings.tabAnimation, XushiTabAnimation.fade);
    expect(store.settings.glassLevel, XushiGlassLevel.ultra);
    expect(find.textContaining('实时预览'), findsNothing);
    expect(find.text('玻璃验证'), findsNothing);
    expect(find.textContaining('折射对比'), findsNothing);
    await _choosePopup<XushiNavStyle>(tester, '悬浮');
    await _choosePopup<XushiTabAnimation>(tester, '滑动');
    expect(store.settings.navStyle, XushiNavStyle.floating);
    expect(store.settings.tabAnimation, XushiTabAnimation.slide);
    expect(store.settings.glassLevel, XushiGlassLevel.ultra);
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });

  testWidgets('legacy font and scale data loads without settings rows', (
    tester,
  ) async {
    _viewport(tester, size: const Size(600, 900));
    final store = await _open(
      tester,
      systemScale: 1.7,
      settings: const ThemeSettings(
        fontFamily: 'monospace',
        textScaleEnabled: true,
        textScale: 1.2,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    final business = _readBusiness(prefs);
    expect(find.text('字体'), findsNothing);
    expect(find.text('文字缩放'), findsNothing);
    expect(store.settings.fontFamily, 'monospace');
    expect(store.settings.textScale, 1.2);
    expect(_readBusiness(prefs), business);
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });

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
      for (final text in [title]) {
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

    await _reach(tester, find.byType(Switch));
    // Default off; turning it on reveals the test-notification row.
    expect(find.textContaining('默认关闭'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.text('发送测试通知'), findsNothing);
    await tester.tap(find.byType(Switch));
    await _animate(tester);
    expect(find.textContaining('专注结束与日程开始时提醒'), findsOneWidget);
    expect(find.text('发送测试通知'), findsOneWidget);
    expect(find.text('开源许可'), findsNothing);
    await _tapRow(tester, '关于序时');
    expect(find.textContaining('版本 1.2.1+24'), findsOneWidget);
    await tester.tap(find.text('好'));
    await _animate(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await _animate(tester);
  });
}
