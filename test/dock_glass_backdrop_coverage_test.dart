import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassTabBar;
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's glass contract, after the liquid_glass_widgets
/// integration (this file previously asserted the flutter_liquid_glasses
/// dual-layer lens's backdrop coverage):
///
/// * The glass Dock is exactly ONE [GlassTabBar] and it covers the
///   whole Dock rect, floating or fixed.
/// * A drag across the bar still commits the final cell; the bar never
///   throws through press, drag and settle.
/// * No duplicate glyph row exists: the library draws the selected
///   tab's glyph in its own overlay, not as a refraction source copy.
///
/// The indicator's own geometry is owned by the library now and is not
/// asserted here — its test suite covers it.
const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

void main() {
  for (final level in [XushiGlassLevel.standard, XushiGlassLevel.ultra]) {
    for (final floating in [false, true]) {
      for (final dpr in [1.0, 3.0]) {
        testWidgets(
            'single glass bar covers dock, drag commits, floating=$floating, dpr=$dpr, level=$level',
            (tester) async {
          tester.view.physicalSize = Size(500 * dpr, 300 * dpr);
          tester.view.devicePixelRatio = dpr;
          addTearDown(tester.view.reset);
          final selected = ValueNotifier(1);
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox.shrink());
            selected.dispose();
          });
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: Center(
                    child: SizedBox(
              width: 400,
              child: ValueListenableBuilder<int>(
                valueListenable: selected,
                builder: (context, index, _) => NavigationDock(
                  items: _items,
                  selectedIndex: index,
                  onSelect: (value) => selected.value = value,
                  glassLevel: level,
                  floating: floating,
                ),
              ),
            ))),
          ));
          await tester.pumpAndSettle();
          final dock = tester.getRect(find.byType(NavigationDock));
          void check(String phase) {
            expect(find.byType(GlassTabBar), findsOneWidget,
                reason: '$phase: the glass Dock is a single GlassTabBar');
            final bar = tester.getRect(find.byType(GlassTabBar));
            expect(bar.left, closeTo(dock.left, 1), reason: phase);
            expect(bar.top, closeTo(dock.top, 1), reason: phase);
            expect(bar.right, closeTo(dock.right, 1), reason: phase);
            expect(bar.bottom, closeTo(dock.bottom, 1), reason: phase);
            expect(
              find.descendant(
                of: find.byType(NavigationDock),
                matching: find.byType(OverflowBox),
              ),
              findsNothing,
              reason: '$phase: no duplicate glyph row',
            );
          }

          check('idle');
          final gesture = await tester
              .startGesture(Offset(dock.left + 150, dock.center.dy));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          check('pressed');
          await gesture.moveTo(Offset(dock.left + 250, dock.center.dy),
              timeStamp: const Duration(milliseconds: 8));
          await tester.pump();
          check('dragging');
          await gesture.up(timeStamp: const Duration(milliseconds: 9));
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 8));
            check('settle frame $i');
          }
          await tester.pumpAndSettle();
          expect(selected.value, 2);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
