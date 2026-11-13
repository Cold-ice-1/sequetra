import 'package:flutter/material.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart'
    show GlassSurface;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's glass contract, after the flutter_liquid_glasses
/// integration (this file previously asserted the self-made shader lens's
/// backdrop coverage; the Dock is now two package glass layers, so the
/// assertions changed with it):
///
/// * The floating Dock is exactly TWO package glass layers (its body
///   surface and the moving lens); the body layer covers the whole Dock
///   rect.
/// * The fixed Dock has one glass layer (the lens only) by design.
/// * The moving lens stays inside the Dock through press, drag
///   and spring settle — the same geometry the old test protected.
/// * No duplicate glyph row exists anymore: the old refraction-source
///   copy was removed with the shader lens.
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
            'dual glass layers cover dock, lens stays inside, floating=$floating, dpr=$dpr, level=$level',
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
            if (floating) {
              // Body surface first in tree order, lens second.
              final layer =
                  tester.getRect(find.byType(GlassSurface).first);
              expect(find.byType(GlassSurface), findsNWidgets(2),
                  reason: '$phase: body and lens are the two layers');
              expect(layer.left, closeTo(dock.left, .01), reason: phase);
              expect(layer.top, closeTo(dock.top, .01), reason: phase);
              expect(layer.right, closeTo(dock.right, .01), reason: phase);
              expect(layer.bottom, closeTo(dock.bottom, .01),
                  reason: phase);
            } else {
              expect(find.byType(GlassSurface), findsOneWidget,
                  reason: '$phase: the fixed Dock keeps only the lens layer');
            }
            final lens = tester.getRect(
                find.byKey(const ValueKey('dock-lens-surface')));
            expect(lens.left, greaterThanOrEqualTo(dock.left - .01),
                reason: phase);
            expect(lens.right, lessThanOrEqualTo(dock.right + .01),
                reason: phase);
            expect(lens.top, greaterThanOrEqualTo(dock.top - .01),
                reason: phase);
            expect(lens.bottom, lessThanOrEqualTo(dock.bottom + .01),
                reason: phase);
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
