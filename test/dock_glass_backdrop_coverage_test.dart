import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's glass contract, after the custom-Dock rebuild (0.3.7).
///
/// * The glass Dock is exactly ONE own pill ([DockGlassPill]) and it
///   covers the whole Dock rect, floating or fixed.
/// * A drag across the bar still commits the final cell; the bar never
///   throws through press, drag and settle.
/// * No duplicate glyph row exists: the lens content is a single
///   selected-glyph copy inside the lens, not a refraction source
///   copy of the whole row.
///
/// The lens geometry is owned by the own Dock again: during a drag
/// the lens rect follows the finger (jelly-deformed, lift-grown) and
/// stays inside the Dock rect.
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
            'single own pill covers dock, drag commits, floating=$floating, dpr=$dpr, level=$level',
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
            expect(find.byType(DockGlassPill), findsOneWidget,
                reason: '$phase: the glass Dock is a single own pill');
            final bar = tester.getRect(find.byType(DockGlassPill));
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
          // While dragging the raised lens is built and stays inside
          // the Dock rect, centred under the finger.
          final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
          expect(lens.left, greaterThanOrEqualTo(dock.left - 1));
          expect(lens.right, lessThanOrEqualTo(dock.right + 1));
          expect((lens.center.dx - (dock.left + 250)).abs(), lessThan(3),
              reason: 'the lens centre follows the finger while dragging');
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
