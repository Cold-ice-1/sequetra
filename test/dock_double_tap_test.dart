import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.calendar_month, 'Days'),
  DockItem(Icons.timer, 'Focus'),
  DockItem(Icons.school, 'Study'),
  DockItem(Icons.event, 'Schedule'),
];

Future<(ValueNotifier<int>, List<int>)> _mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(500, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final selected = ValueNotifier(0);
  final calls = <int>[];
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selected.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 20, top: 100),
            child: SizedBox(
              width: 400,
              child: ValueListenableBuilder<int>(
                valueListenable: selected,
                builder: (context, value, _) => NavigationDock(
                  items: _items,
                  selectedIndex: value,
                  onSelect: (index) {
                    calls.add(index);
                    selected.value = index;
                  },
                  glassLevel: XushiGlassLevel.none,
                  floating: true,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (selected, calls);
}

Rect _dock(WidgetTester tester) =>
    tester.getRect(find.byType(NavigationDock));
Rect _lens(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('dock-lens')));
Offset _cell(WidgetTester tester, int i) =>
    tester.getRect(find.byKey(ValueKey('dock-item-$i'))).center;

void main() {
  testWidgets('double tap on another tab commits once and settles centred',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 2));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(_cell(tester, 2));
    await tester.pumpAndSettle();
    expect(selected.value, 2);
    expect(calls, [2], reason: 'second tap on the committed tab is a no-op');
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 2).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap on the current tab does not move or recommit',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    final rest = _lens(tester);
    await tester.tapAt(_cell(tester, 0));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(_cell(tester, 0));
    await tester.pumpAndSettle();
    expect(selected.value, 0);
    expect(calls, isEmpty);
    expect(_lens(tester).center.dx, closeTo(rest.center.dx, 1));
    expect(_lens(tester).width, closeTo(rest.width, 1));
  });

  testWidgets('rapid alternating taps converge on the last tap',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    for (final i in [3, 1, 3, 1, 2]) {
      await tester.tapAt(_cell(tester, i));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(selected.value, 2);
    expect(calls.last, 2);
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 2).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('lens deformation fully relaxes after a fast drag',
      (tester) async {
    final (selected, _) = await _mount(tester);
    final restWidth = _lens(tester).width;
    final g = await tester.startGesture(_cell(tester, 0));
    // Several fast moves so the jelly stretch engages.
    for (var x = 80.0; x <= 240; x += 40) {
      await g.moveTo(Offset(_dock(tester).left + x, _dock(tester).center.dy));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(selected.value, 2);
    // Selected cell width is the same for every index, so the resting
    // lens width must return to the pre-drag resting width.
    expect(_lens(tester).width, closeTo(restWidth, 1.5),
        reason: 'jelly stretch must not persist after settle');
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 2).dx, 1));
  });

  testWidgets('tap during settle then double tap still converges',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(_cell(tester, 1));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(_cell(tester, 1));
    await tester.pumpAndSettle();
    expect(selected.value, 1);
    expect(calls, [3, 1]);
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 1).dx, 1));
    expect(tester.takeException(), isNull);
  });

  // Regression guard for the double-tap stutter: the second tap on the
  // cell the lens is already travelling to must be absorbed, not stop
  // the position spring + cell-layout animation and restart both from
  // zero velocity. Observable as the per-frame lens step and the
  // selected-cell width step collapsing after the second tap.
  testWidgets('second tap on the travelling target does not stall '
      'position or layout', (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    var prevCenter = _lens(tester).center.dx;
    var prevCellWidth = tester
        .getRect(find.byKey(const ValueKey('dock-item-3')))
        .width;
    var stepBefore = 0.0;
    var widthStepBefore = 0.0;
    // 144ms into the travel: spring and layout both still in flight.
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final center = _lens(tester).center.dx;
      final cellWidth = tester
          .getRect(find.byKey(const ValueKey('dock-item-3')))
          .width;
      stepBefore = center - prevCenter;
      widthStepBefore = cellWidth - prevCellWidth;
      prevCenter = center;
      prevCellWidth = cellWidth;
    }
    expect(
      stepBefore,
      greaterThan(2),
      reason: 'lens must still be travelling before the second tap',
    );
    expect(
      widthStepBefore,
      greaterThan(0.5),
      reason: 'layout must still be expanding before the second tap',
    );

    await tester.tapAt(_cell(tester, 3));
    await tester.pump(const Duration(milliseconds: 16));
    final stepAfter = _lens(tester).center.dx - prevCenter;
    final widthStepAfter =
        tester.getRect(find.byKey(const ValueKey('dock-item-3'))).width -
        prevCellWidth;
    expect(
      stepAfter,
      greaterThan(stepBefore * 0.55),
      reason: 'position spring must not restart from zero velocity',
    );
    expect(
      widthStepAfter,
      greaterThan(widthStepBefore * 0.55),
      reason: 'cell layout must not restart on the second tap',
    );
    await tester.pumpAndSettle();
    expect(selected.value, 3);
    expect(calls, [3]);
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 3).dx, 1));
    expect(tester.takeException(), isNull);
  });

  // Double tap on the already-selected tab at rest: the first tap gets
  // press feedback, the second (while press/elevation are reversing)
  // must not re-forward them — the lens width keeps shrinking back to
  // rest instead of growing again, and nothing recommits.
  testWidgets('double tap on current tab does not restart press', (
    tester,
  ) async {
    final (selected, calls) = await _mount(tester);
    // Middle tab: at an end tab the edge-fit clamp hides press growth.
    await tester.tapAt(_cell(tester, 1));
    await tester.pumpAndSettle();
    final rest = _lens(tester);
    final g = await tester.startGesture(_cell(tester, 1));
    await tester.pump(); // ticker start frame
    await tester.pump(const Duration(milliseconds: 64));
    expect(
      _lens(tester).height,
      greaterThan(rest.height + 1),
      reason: 'first press on the current tab still gives feedback',
    );
    await g.up();
    await tester.pump(const Duration(milliseconds: 48));
    final shrinking = _lens(tester).height;
    expect(shrinking, lessThan(rest.height + 6));
    // Second contact held briefly, as in a real double tap: press
    // must not re-forward while it is still reversing.
    final g2 = await tester.startGesture(_cell(tester, 1));
    await tester.pump(); // ticker start frame
    await tester.pump(const Duration(milliseconds: 48));
    expect(
      _lens(tester).height,
      lessThan(shrinking + 0.3),
      reason: 'second tap must not restart press/elevation',
    );
    expect(
      _lens(tester).center.dx,
      closeTo(rest.center.dx, 0.5),
      reason: 'position must not restart on the current tab',
    );
    await g2.up();
    await tester.pumpAndSettle();
    expect(selected.value, 1);
    expect(calls, [1]);
    expect(_lens(tester).height, closeTo(rest.height, 1));
    expect(tester.takeException(), isNull);
  });

  // Rapid tap on a *different* tab mid-travel: the retargeted spring
  // keeps the interrupted velocity, so the lens first continues in its
  // travel direction and decelerates, instead of stopping dead and
  // restarting from zero velocity toward the new target.
  testWidgets('rapid tap on a different tab preserves travel velocity', (
    tester,
  ) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    var prevCenter = _lens(tester).center.dx;
    var stepBefore = 0.0;
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final center = _lens(tester).center.dx;
      stepBefore = center - prevCenter;
      prevCenter = center;
    }
    expect(
      stepBefore,
      greaterThan(8),
      reason: 'lens must be travelling fast before the retarget',
    );
    await tester.tapAt(_cell(tester, 1));
    // Two frames: a restarted ticker's first frame is its start frame.
    await tester.pump(const Duration(milliseconds: 32));
    final stepAfter = _lens(tester).center.dx - prevCenter;
    expect(
      stepAfter,
      greaterThan(4),
      reason: 'retarget must keep the interrupted spring velocity',
    );
    await tester.pumpAndSettle();
    expect(selected.value, 1);
    expect(calls, [3, 1]);
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 1).dx, 1));
    expect(tester.takeException(), isNull);
  });

  // The pill reads as a clear liquid lens (resident refraction, tint
  // clearing while travelling) inside the unchanged strong-optics
  // budget: same lens caps, dispersion only at ultra.
  test('pill lens is clearer at rest and travel within the optics budget', () {
    final scheme = ThemeData.light().colorScheme;
    final standard = DockLiquidStyle.resolve(
      level: XushiGlassLevel.standard,
      scheme: scheme,
    );
    final ultra = DockLiquidStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: scheme,
    );
    expect(ultra.pillLensHeight, lessThanOrEqualTo(10));
    expect(ultra.pillLensAmount, lessThanOrEqualTo(14));
    expect(ultra.chromaticAberration, isFalse);
    expect(standard.chromaticAberration, isFalse);
    expect(
      ultra.pillRestLensFactor,
      greaterThanOrEqualTo(0.7),
      reason: 'resident rest lens must be clearly visible',
    );
    expect(standard.pillRestLensFactor, greaterThanOrEqualTo(0.45));
    expect(
      ultra.pillSurfaceColor.a,
      lessThan(0.7),
      reason: 'clearer pill surface lets the refraction show',
    );
    expect(DockLiquidLens.tintAlphaFactor(0), 1);
    expect(
      DockLiquidLens.tintAlphaFactor(1),
      lessThanOrEqualTo(0.2),
      reason: 'travelling lens clears to near-transparent glass',
    );
  });
}
