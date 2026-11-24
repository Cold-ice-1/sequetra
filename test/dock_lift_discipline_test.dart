import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Lift discipline (spec §A.10): the lens only drops once it is
/// fully raised AND has arrived — lift ≥ 0.975 and distance to
/// target ≤ 0.04. A single tap always shows one complete lift, never
/// a half-raised flicker. `lift = 0` builds no raised lens at all.
const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

void main() {
  test('shouldDrop needs a full lift and an arrived lens', () {
    expect(
        DockLiftDiscipline.shouldDrop(lift: 1.0, distanceToTarget: 0.0),
        isTrue);
    expect(
        DockLiftDiscipline.shouldDrop(lift: 0.975, distanceToTarget: 0.04),
        isTrue);
    // Almost lifted is not lifted.
    expect(
        DockLiftDiscipline.shouldDrop(lift: 0.974, distanceToTarget: 0.0),
        isFalse);
    // Lifted but still travelling is not dropped.
    expect(
        DockLiftDiscipline.shouldDrop(lift: 1.0, distanceToTarget: 0.041),
        isFalse);
    expect(
        DockLiftDiscipline.shouldDrop(lift: 0.5, distanceToTarget: 0.0),
        isFalse);
  });

  testWidgets('lift = 0 builds no raised lens at rest', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            child: NavigationDock(
              items: _items,
              selectedIndex: 1,
              onSelect: (_) {},
              glassLevel: XushiGlassLevel.ultra,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dock-lens')), findsNothing);
    expect(find.byType(DockGlassLens), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quick tap still shows one complete lift before dropping',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            child: NavigationDock(
              items: _items,
              selectedIndex: 1,
              onSelect: (_) {},
              glassLevel: XushiGlassLevel.ultra,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(NavigationDock));
    // Tap and release immediately: the lift must still rise to full
    // (250 ms) before it is allowed to drop — no half-lift flicker.
    await tester.tapAt(Offset(dock.left + 2.5 * dock.width / 4, dock.center.dy));
    // One frame first: the lift ticker anchors its start time to the
    // next frame after the down event, so a single timed pump would
    // leave lift at 0 (CI #124). The timed pump below then advances it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('dock-lens')), findsOneWidget,
        reason: '100 ms in, the lens is mid-rise, not dropped');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dock-lens')), findsNothing,
        reason: 'after the lift completed and the lens arrived, it drops');
    expect(tester.takeException(), isNull);
  });

  testWidgets('level none keeps its resting highlight lens (no lift rule)',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            child: NavigationDock(
              items: _items,
              selectedIndex: 1,
              onSelect: (_) {},
              glassLevel: XushiGlassLevel.none,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dock-lens')), findsOneWidget,
        reason: 'the none level resting lens is the highlight, always present');
    expect(tester.takeException(), isNull);
  });
}
