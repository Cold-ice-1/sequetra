import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';

void _phone(WidgetTester tester, {Size size = const Size(320, 568)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<SharedPreferences> _showFocus(
  WidgetTester tester, {
  double textScale = 1,
  ThemeData? theme,
  int focusMinutes = 25,
  int shortBreakMinutes = 5,
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': '[]',
    'seq.study.seeded': true,
    'seq.focus.len': focusMinutes,
    'seq.focus.short': shortBreakMinutes,
  });
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: Scaffold(
      body: ServicesScope(services: services, child: const FocusPage()),
    ),
  ));
  await tester.pumpAndSettle();
  return SharedPreferences.getInstance();
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    180,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await tester.pump();
  expect(target.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Finder _timer(String status) => find.byWidgetPredicate((widget) =>
    widget is Semantics &&
    widget.excludeSemantics &&
    (widget.properties.label ?? '').endsWith('，$status'));

Finder _timerNumbers() => find.descendant(
      of: _timer('准备开始'),
      matching: find.byWidgetPredicate((widget) =>
          widget is Text &&
          RegExp(r'^\d+(?::\d+)?$').hasMatch(widget.data ?? '')),
    );

Map<String, dynamic> _session(SharedPreferences prefs) =>
    jsonDecode(prefs.getString('seq.focus.session')!) as Map<String, dynamic>;

TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(find.descendant(
      of: text,
      matching: find.byType(RichText),
    ))
    .text
    .style!;

void main() {
  for (final textScale in [1.0, 2.0]) {
    testWidgets(
        'small phone fits the longest countdown at ${textScale}x text size',
        (tester) async {
      _phone(tester);
      await _showFocus(tester, textScale: textScale, focusMinutes: 180);
      expect(tester.takeException(), isNull);
      final timer = _timer('准备开始');
      await _reach(tester, timer);
      expect(tester.getSemantics(timer).label, '专注，剩余 180 分钟 0 秒，准备开始');
      for (final element in find
          .descendant(of: timer, matching: find.byType(Text))
          .evaluate()) {
        final text = element.widget as Text;
        final scaler = text.textScaler ?? MediaQuery.textScalerOf(element);
        expect(scaler.scale(20), 20 * textScale);
      }
      final numbers = tester
          .widgetList<Text>(_timerNumbers())
          .map((text) => text.data!)
          .toList();
      expect(numbers, isNotEmpty);
      for (final number in numbers) {
        await _reach(
            tester, find.descendant(of: timer, matching: find.text(number)));
      }
      for (final label in [
        '专注 180',
        '短休 5',
        '长休 15',
        '开始',
        '重置',
        '今日专注',
        '今日时长',
        '本轮进度',
        '时长设置',
        '专注时长',
        '长休息',
      ]) {
        await _reach(tester, find.text(label));
      }
    });
  }

  testWidgets('large text steppers preserve bounds and persist each duration',
      (tester) async {
    _phone(tester);
    final prefs = await _showFocus(tester,
        textScale: 2, focusMinutes: 180, shortBreakMinutes: 1);

    Future<void> change(String tooltip, {bool disabled = false}) async {
      final button = find.byTooltip(tooltip);
      await _reach(tester, button);
      final control = tester.widget<IconButton>(find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == tooltip));
      expect(control.onPressed == null, disabled);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await change('增加专注时长', disabled: true);
    expect(prefs.getInt('seq.focus.len'), 180);
    await change('减少专注时长');
    expect(prefs.getInt('seq.focus.len'), 179);
    expect(prefs.getString('seq.focus.session'), isNull);
    await change('减少短休息', disabled: true);
    expect(prefs.getInt('seq.focus.short'), 1);
    await change('增加短休息');
    expect(prefs.getInt('seq.focus.short'), 2);
    await change('增加长休息');
    expect(prefs.getInt('seq.focus.long'), 16);

    await tester.scrollUntilVisible(
      _timer('准备开始'),
      -180,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 50,
    );
    await tester.pumpAndSettle();
    expect(tester.getSemantics(_timer('准备开始')).label, '专注，剩余 179 分钟 0 秒，准备开始');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'controls persist start pause resume reset and lock phase changes',
      (tester) async {
    _phone(tester, size: const Size(600, 1100));
    final prefs = await _showFocus(tester);

    void expectPhasesEnabled(bool enabled) {
      // Apple segmented control: three Semantics buttons, no chips.
      final segments = tester
          .widgetList<Semantics>(find.byWidgetPredicate((widget) =>
              widget is Semantics &&
              const {'专注 25', '短休 5', '长休 15'}
                  .contains(widget.properties.label)))
          .toList();
      expect(segments, hasLength(3));
      expect(
          segments.every(
              (segment) => segment.properties.enabled == enabled),
          isTrue);
    }

    Future<void> press(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      // The running timer uses wall-clock time; do not pumpAndSettle here.
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    expectPhasesEnabled(true);
    await press('开始');
    final started = _session(prefs);
    expect(started['phase'], 0);
    expect(started['running'], isTrue);
    expect(started['remainingMs'], 25 * 60000);
    expect(
        started['endAtMs'], greaterThan(DateTime.now().millisecondsSinceEpoch));
    expectPhasesEnabled(false);
    expect(find.text('暂停'), findsOneWidget);
    expect(tester.getSemantics(_timer('进行中')).label,
        matches(r'^专注，剩余 \d+ 分钟 \d+ 秒，进行中$'));

    await press('暂停');
    final paused = _session(prefs);
    expect(paused['phase'], 0);
    expect(paused['running'], isFalse);
    expect(paused['remainingMs'], inInclusiveRange(1, started['remainingMs']));
    expectPhasesEnabled(false);
    expect(find.text('继续'), findsOneWidget);
    expect(tester.getSemantics(_timer('已暂停')).label,
        matches(r'^专注，剩余 \d+ 分钟 \d+ 秒，已暂停$'));

    await press('继续');
    final resumed = _session(prefs);
    expect(resumed['phase'], 0);
    expect(resumed['running'], isTrue);
    expect(resumed['remainingMs'], paused['remainingMs']);
    expect(resumed['cycle'], started['cycle']);
    expectPhasesEnabled(false);
    expect(find.text('暂停'), findsOneWidget);

    await press('重置');
    expect(prefs.getString('seq.focus.session'), isNull);
    expect(tester.getSemantics(_timer('准备开始')).label, '专注，剩余 25 分钟 0 秒，准备开始');
    expect(find.text('开始'), findsOneWidget);
    expectPhasesEnabled(true);

    await press('短休 5');
    expect(
        tester
            .widget<Semantics>(find.byWidgetPredicate((widget) =>
                widget is Semantics &&
                widget.properties.label == '短休 5'))
            .properties
            .selected,
        isTrue);
    expect(tester.getSemantics(_timer('准备开始')).label, '短休息，剩余 5 分钟 0 秒，准备开始');
    expect(prefs.getString('seq.focus.session'), isNull);
    expect(prefs.getString('seq.focus.days'), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('timer inherits $mode theme colors and selected font',
        (tester) async {
      _phone(tester, size: const Size(600, 1100));
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      await _showFocus(tester, theme: SchemeFactory.themeData(scheme, 'serif'));
      final numbers = _timerNumbers();
      expect(numbers, findsWidgets);
      for (final number in numbers.evaluate()) {
        final style = _renderedStyle(tester, find.byWidget(number.widget));
        expect(style.fontFamily, 'serif');
        expect(style.color, scheme.onSurface);
      }
      for (final item in [
        (text: '专注', color: scheme.onSurface),
        (text: '准备开始', color: scheme.onSurfaceVariant),
      ]) {
        final style = _renderedStyle(tester, find.text(item.text).first);
        expect(style.fontFamily, 'serif');
        expect(style.color, item.color);
      }
      final stats = find.ancestor(
        of: find.text('今日专注'),
        matching: find.byType(Card),
      );
      expect(tester.widget<Card>(stats).color, scheme.surfaceContainerLow);
      if (mode == 'black') {
        expect(
            Theme.of(tester.element(find.byType(FocusPage)))
                .scaffoldBackgroundColor,
            Colors.black);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
