import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';
import 'package:xushi/ui/navigation_dock.dart';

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
            'backdrop covers transformed lens, floating=$floating, dpr=$dpr, level=$level',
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
          final source = find.descendant(
            of: find.byType(NavigationDock),
            matching: find.byType(OverflowBox),
          );
          expect(source, findsOneWidget);
          final row =
              find.descendant(of: source, matching: find.byType(Row)).first;
          void check(String phase) {
            final sourceRect = tester.getRect(source);
            final lens = tester.getRect(find.byType(LiquidGlassLens));
            expect(sourceRect.left, lessThanOrEqualTo(lens.left + .01),
                reason: phase);
            expect(sourceRect.right, greaterThanOrEqualTo(lens.right - .01),
                reason: phase);
            expect(sourceRect.top, lessThanOrEqualTo(lens.top + .01),
                reason: phase);
            expect(sourceRect.bottom, greaterThanOrEqualTo(lens.bottom - .01),
                reason: phase);
            final rowRect = tester.getRect(row);
            expect(rowRect.left, closeTo(dock.left, .01),
                reason: 'source row remains aligned, $phase');
            expect(rowRect.top, closeTo(dock.top, .01),
                reason: 'source row remains aligned, $phase');
            expect(rowRect.width, closeTo(dock.width, .01));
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
