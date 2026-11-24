import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Chassis contract (spec §A.4): flat HCT colour, never a gradient;
/// secondary hue/chroma, light tone 90 / dark tone 4, alpha 0.85;
/// fades out as the lens lifts (alpha × (1 − lift)).
const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

void main() {
  test('chassis color is the flat HCT color at tone 90 / 4', () {
    final light = GlassTokens.dockChassisColor(
        ThemeData.light().colorScheme);
    final dark = GlassTokens.dockChassisColor(
        ThemeData.dark().colorScheme);
    expect(light, isNot(dark));
    expect(light.a, closeTo(GlassTokens.dockChassisAlpha, 0.01));
    expect(dark.a, closeTo(GlassTokens.dockChassisAlpha, 0.01));
  });

  testWidgets('chassis is a flat color, never a gradient', (tester) async {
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
    final chassis = tester.widget<DockChassis>(find.byType(DockChassis));
    expect(chassis.effectiveColor.a, closeTo(0.85, 0.01),
        reason: 'at rest (lift 0) the chassis sits at alpha 0.85');
    final box = tester.widget<DecoratedBox>(
        find.descendant(
            of: find.byType(DockChassis),
            matching: find.byType(DecoratedBox)));
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.gradient, isNull,
        reason: 'a gradient chassis is the instant knockoff tell');
    expect(decoration.color, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chassis fades out as the lens lifts', (tester) async {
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
    final gesture = await tester.startGesture(
        Offset(dock.left + 1.5 * dock.width / 4, dock.center.dy));
    // One frame first: the lift ticker anchors its start time to the
    // next frame after the down event, so a single timed pump would
    // leave lift at 0 (CI #124). The timed pump below then advances it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final lifted = tester.widget<DockChassis>(find.byType(DockChassis));
    expect(lifted.effectiveColor.a, lessThan(0.4),
        reason: 'lift ≈ 1: the chassis has faded out for the lens');
    await gesture.cancel();
    await tester.pumpAndSettle();
    final rested = tester.widget<DockChassis>(find.byType(DockChassis));
    expect(rested.effectiveColor.a, closeTo(0.85, 0.05),
        reason: 'after the lens drops, the chassis is back at 0.85');
    expect(tester.takeException(), isNull);
  });

  testWidgets('chassis rect sits under the selected tab', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            child: NavigationDock(
              items: _items,
              selectedIndex: 2,
              onSelect: (_) {},
              glassLevel: XushiGlassLevel.ultra,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(NavigationDock));
    final chassis = tester.getRect(find.byType(DockChassis));
    expect(chassis.center.dx,
        closeTo(dock.left + 2.5 * dock.width / 4, 1),
        reason: 'the chassis is centred on the selected cell');
    expect(chassis.width, closeTo(dock.width / 4 - 10, 1));
    expect(tester.takeException(), isNull);
  });
}
