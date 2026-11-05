import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/theme_center.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';
import 'package:xushi/ui/navigation_dock.dart';

// Keep the production page, services, store, and live theme rebuilding in the
// gesture path. The page's preview dock competes with its real outer ListView.
class _ThemeApp extends StatefulWidget {
  const _ThemeApp({
    required this.store,
    required this.services,
    required this.systemScale,
  });

  final ThemeStore store;
  final Services services;
  final double systemScale;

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
                  pureBlack: settings.pureBlack),
              settings.fontFamily);
          return MaterialApp(
            themeMode: settings.themeMode,
            theme: theme(Brightness.light),
            darkTheme: theme(Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(settings.textScaleEnabled
                    ? settings.textScale
                    : widget.systemScale),
              ),
              child: child!,
            ),
            home: ServicesScope(
              services: widget.services,
              child: ThemeCenterPage(store: store, onBack: () {}),
            ),
          );
        },
      );
}

Future<void> _open(
  WidgetTester tester, {
  XushiNavStyle navStyle = XushiNavStyle.floating,
  double textScale = 1,
  double dpr = 1,
}) async {
  // Each viewport sample gets fresh preview and store state.
  await tester.pumpWidget(const SizedBox.shrink());
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = Size(320 * dpr, 568 * dpr);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'seq.days.seeded': true,
    'seq.study.seeded': true,
    'seq.days.v1': '[]',
    'seq.study.v1': '[]',
    'seq.schedule.v1': '[]',
    'xushi_theme_v1': ThemeSettings(
      glassLevel: XushiGlassLevel.none,
      navStyle: navStyle,
    ).encode(),
  });
  final services = await Services.load();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  await tester.pumpWidget(_ThemeApp(
    store: ThemeStore(),
    services: services,
    systemScale: textScale,
  ));
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(
    tester.element(_previewDock),
    alignment: 0.65,
  );
  await tester.pumpAndSettle();
  expect(_previewDock.hitTestable(), findsOneWidget);
  expect(tester.takeException(), isNull);
}

Finder get _previewDock => find.byType(NavigationDock).first;

Finder get _previewLens => find.descendant(
    of: _previewDock, matching: find.byKey(const ValueKey('dock-lens')));

ScrollPosition _outerPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
        find.ancestor(of: _previewDock, matching: find.byType(Scrollable)))
    .position;

Offset _cellCenter(WidgetTester tester, int index) {
  final rect = tester.getRect(_previewDock);
  final count = tester.widget<NavigationDock>(_previewDock).items.length;
  return Offset(rect.left + (index + 0.5) * rect.width / count, rect.center.dy);
}

void _expectSelected(WidgetTester tester, int index) {
  expect(tester.widget<NavigationDock>(_previewDock).selectedIndex, index);
  expect(tester.getRect(_previewLens).center.dx,
      closeTo(_cellCenter(tester, index).dx, 1));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets(
      'horizontal intent keeps later vertical movement out of scrolling',
      (tester) async {
    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    final start = _cellCenter(tester, 0);
    final target = _cellCenter(tester, 2);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.moveTo(target, timeStamp: const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -64),
        timeStamp: const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up(timeStamp: const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    final selected = tester.widget<NavigationDock>(_previewDock).selectedIndex;
    final lensCenter = tester.getRect(_previewLens).center.dx;
    debugPrint('horizontal-first preview drag: '
        'offset $before -> ${position.pixels}; selectedIndex=$selected; '
        'lensCenter=$lensCenter; expectedCenter=${target.dx}');
    expect(tester.takeException(), isNull);
    expect(selected, 2);
    expect(lensCenter, closeTo(target.dx, 1));
    expect(position.pixels, closeTo(before, 0.01),
        reason: 'An established horizontal dock drag must own its gesture.');
  });

  testWidgets('vertical drag from an unselected preview cell only scrolls',
      (tester) async {
    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    expect(tester.widget<NavigationDock>(_previewDock).selectedIndex, 0);

    final gesture = await tester.startGesture(_cellCenter(tester, 3));
    await tester.pump(const Duration(milliseconds: 30));
    await gesture.moveBy(const Offset(0, -32),
        timeStamp: const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -64),
        timeStamp: const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up(timeStamp: const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    final selected = tester.widget<NavigationDock>(_previewDock).selectedIndex;
    final lensCenter = tester.getRect(_previewLens).center.dx;
    final expectedCenter = _cellCenter(tester, 0).dx;
    debugPrint('vertical preview drag: offset $before -> ${position.pixels}; '
        'selectedIndex=$selected; lensCenter=$lensCenter; '
        'expectedCenter=$expectedCenter');
    expect(position.pixels, greaterThan(before + 40),
        reason: 'The real outer ListView must receive the vertical drag.');
    expect(tester.takeException(), isNull);
    expect(selected, 0,
        reason: 'Scrolling from unselected cell 4 must not select it.');
    expect(lensCenter, closeTo(expectedCenter, 1),
        reason: 'The lens must return to the selected first cell.');
  });

  testWidgets('vertical intent stays cancelled after sideways and return moves',
      (tester) async {
    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    final start = _cellCenter(tester, 3);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, -48),
        timeStamp: const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, -32),
        timeStamp: const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(before + 20));
    _expectSelected(tester, 0);

    await gesture.moveTo(Offset(_cellCenter(tester, 1).dx, start.dy - 52),
        timeStamp: const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
    await gesture.moveTo(start, timeStamp: const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await gesture.up(timeStamp: const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
  });

  testWidgets(
      'other pointers neither cancel a tap nor take over a vertical owner',
      (tester) async {
    await _open(tester);
    final tapPosition = _outerPosition(tester);
    final beforeTap = tapPosition.pixels;
    final tapOwner =
        await tester.startGesture(_cellCenter(tester, 1), pointer: 31);
    final secondTap =
        await tester.startGesture(_cellCenter(tester, 3), pointer: 32);
    await secondTap.up(timeStamp: const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
    await tapOwner.up(timeStamp: const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    _expectSelected(tester, 1);
    expect(tapPosition.pixels, closeTo(beforeTap, 0.01));

    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    final owner =
        await tester.startGesture(_cellCenter(tester, 3), pointer: 11);
    await owner.moveBy(const Offset(0, -48),
        timeStamp: const Duration(milliseconds: 100));
    await owner.moveBy(const Offset(0, -32),
        timeStamp: const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(before + 20));
    _expectSelected(tester, 0);
    final afterScroll = position.pixels;

    for (final cancel in [false, true]) {
      final other = await tester.startGesture(_cellCenter(tester, 2),
          pointer: cancel ? 13 : 12);
      await other.moveTo(_cellCenter(tester, 1),
          timeStamp: const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      _expectSelected(tester, 0);
      if (cancel) {
        await other.cancel(timeStamp: const Duration(milliseconds: 250));
      } else {
        await other.up(timeStamp: const Duration(milliseconds: 250));
      }
      await tester.pumpAndSettle();
      _expectSelected(tester, 0);
    }

    await owner.up(timeStamp: const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
    expect(position.pixels, closeTo(afterScroll, 0.01));
    await tester.tapAt(_cellCenter(tester, 2));
    await tester.pumpAndSettle();
    _expectSelected(tester, 2);
  });

  testWidgets('vertical displacement arriving only on up does not select',
      (tester) async {
    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    final start = _cellCenter(tester, 3);
    final gesture = await tester.startGesture(start, pointer: 21);
    await tester.pump(const Duration(milliseconds: 100));
    // Deliver a genuine up with a newer position, without inventing a move.
    await gesture.updateWithCustomEvent(PointerUpEvent(
      pointer: 21,
      position: start + const Offset(4, -64),
      timeStamp: const Duration(milliseconds: 250),
    ));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
    expect(position.pixels, closeTo(before, 0.01),
        reason: 'An up alone must not synthesize scrolling.');
    await tester.tapAt(_cellCenter(tester, 1));
    await tester.pumpAndSettle();
    _expectSelected(tester, 1);
  });

  testWidgets('an ignored contact cannot scroll or inherit a released owner',
      (tester) async {
    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    final owner =
        await tester.startGesture(_cellCenter(tester, 0), pointer: 41);
    final other =
        await tester.startGesture(_cellCenter(tester, 3), pointer: 42);
    await other.moveBy(const Offset(0, -48),
        timeStamp: const Duration(milliseconds: 100));
    await other.moveBy(const Offset(0, -32),
        timeStamp: const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
    expect(position.pixels, closeTo(before, 0.01));

    await owner.moveTo(_cellCenter(tester, 1),
        timeStamp: const Duration(milliseconds: 200));
    await owner.up(timeStamp: const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    _expectSelected(tester, 1);
    await other.moveTo(_cellCenter(tester, 3),
        timeStamp: const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    _expectSelected(tester, 1);

    // A fresh down may own the next gesture while the ignored contact remains.
    final next = await tester.startGesture(_cellCenter(tester, 2), pointer: 43);
    await other.up(timeStamp: const Duration(milliseconds: 450));
    await next.up(timeStamp: const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    _expectSelected(tester, 2);
    expect(position.pixels, closeTo(before, 0.01));
  });

  testWidgets('unmounting with pending or accepted contacts releases routes',
      (tester) async {
    for (final drag in [false, true]) {
      await _open(tester);
      final owner = await tester.startGesture(_cellCenter(tester, 0));
      if (drag) {
        await owner.moveTo(_cellCenter(tester, 2),
            timeStamp: const Duration(milliseconds: 100));
      }
      final other = await tester.startGesture(_cellCenter(tester, 3));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      await owner.moveBy(const Offset(32, 0),
          timeStamp: const Duration(milliseconds: 200));
      await owner.up(timeStamp: const Duration(milliseconds: 250));
      await other.cancel(timeStamp: const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _open(tester);
      await tester.tapAt(_cellCenter(tester, 1));
      await tester.pumpAndSettle();
      _expectSelected(tester, 1);
    }
  });

  testWidgets('small tap jitter and pure horizontal drag still select',
      (tester) async {
    await _open(tester);
    final position = _outerPosition(tester);
    final before = position.pixels;
    final tap = await tester.startGesture(_cellCenter(tester, 3));
    await tap.moveBy(const Offset(6, -5),
        timeStamp: const Duration(milliseconds: 100));
    await tap.up(timeStamp: const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    _expectSelected(tester, 3);
    expect(position.pixels, closeTo(before, 0.01));

    final drag = await tester.startGesture(_cellCenter(tester, 3));
    await drag.moveTo(_cellCenter(tester, 1),
        timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    expect(tester.widget<NavigationDock>(_previewDock).selectedIndex, 3);
    expect(tester.getRect(_previewLens).center.dx,
        closeTo(_cellCenter(tester, 1).dx, 1));
    await drag.up(timeStamp: const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    _expectSelected(tester, 1);
    expect(position.pixels, closeTo(before, 0.01));
  });

  testWidgets('owner cancel restores the lens and permits a new gesture',
      (tester) async {
    for (final vertical in [false, true]) {
      await _open(tester);
      final position = _outerPosition(tester);
      final before = position.pixels;
      final start = _cellCenter(tester, 3);
      final owner = await tester.startGesture(start);
      await owner.moveTo(
          vertical ? start + const Offset(0, -48) : _cellCenter(tester, 1),
          timeStamp: const Duration(milliseconds: 100));
      if (vertical) {
        await owner.moveBy(const Offset(0, -32),
            timeStamp: const Duration(milliseconds: 150));
      }
      await tester.pump();
      await owner.cancel(timeStamp: const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      _expectSelected(tester, 0);
      if (vertical) {
        expect(position.pixels, greaterThan(before + 20));
      } else {
        expect(position.pixels, closeTo(before, 0.01));
      }
      final afterCancel = position.pixels;
      await tester.tapAt(_cellCenter(tester, 2));
      await tester.pumpAndSettle();
      _expectSelected(tester, 2);
      expect(position.pixels, closeTo(afterCancel, 0.01));
    }
  });

  testWidgets('narrow 2x previews arbitrate both dock styles at DPR 3',
      (tester) async {
    for (final style in XushiNavStyle.values) {
      await _open(tester, navStyle: style, textScale: 2, dpr: 3);
      expect(tester.widget<NavigationDock>(_previewDock).floating,
          style == XushiNavStyle.floating);
      expect(
          MediaQuery.textScalerOf(tester.element(_previewDock)).scale(14), 28);
      final position = _outerPosition(tester);
      final before = position.pixels;
      final gesture = await tester.startGesture(_cellCenter(tester, 3));
      await gesture.moveBy(const Offset(0, -48),
          timeStamp: const Duration(milliseconds: 100));
      await gesture.moveBy(const Offset(0, -32),
          timeStamp: const Duration(milliseconds: 150));
      await tester.pump();
      await gesture.up(timeStamp: const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(before + 20));
      _expectSelected(tester, 0);

      final afterScroll = position.pixels;
      await tester.tapAt(_cellCenter(tester, 2));
      await tester.pumpAndSettle();
      _expectSelected(tester, 2);
      final drag = await tester.startGesture(_cellCenter(tester, 2));
      await drag.moveTo(_cellCenter(tester, 0),
          timeStamp: const Duration(milliseconds: 100));
      await drag.up(timeStamp: const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      _expectSelected(tester, 0);
      expect(position.pixels, closeTo(afterScroll, 0.01));
    }
  });
}
