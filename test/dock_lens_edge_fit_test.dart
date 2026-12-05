import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

/// During a flick the always-present lens rect follows the
/// finger, stays inside the Dock rect, and the bar itself never
/// moves. What this file also keeps is the behavioural contract the
/// old assertions protected: a flick across the bar ends on the final
/// tab, and the bar never throws — at both widths/DPRs, both styles,
/// and both flick directions.
void main() {
  for (final (width, dpr) in [(400.0, 1.0), (240.0, 3.0)]) {
    for (final floating in [false, true]) {
      for (final right in [false, true]) {
        testWidgets(
          'flick ${right ? 'right' : 'left'} ends on the far tab, floating=$floating, width=$width, dpr=$dpr',
          (tester) async {
            tester.view.devicePixelRatio = dpr;
            tester.view.physicalSize = Size(500 * dpr, 300 * dpr);
            addTearDown(tester.view.reset);
            final selected = ValueNotifier(right ? 0 : 3);
            addTearDown(() async {
              await tester.pumpWidget(const SizedBox.shrink());
              selected.dispose();
            });
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: width,
                      child: ValueListenableBuilder<int>(
                        valueListenable: selected,
                        builder: (context, index, _) => NavigationDock(
                          items: _items,
                          selectedIndex: index,
                          onSelect: (value) => selected.value = value,
                          glassLevel: XushiGlassLevel.standard,
                          floating: floating,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final dock = tester.getRect(find.byType(NavigationDock));

            final gesture = await tester.startGesture(
              Offset(
                dock.left + (right ? width / 8 : width * 7 / 8),
                dock.center.dy,
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 120));
            await gesture.moveTo(
              Offset(
                dock.left + (right ? width * 7 / 8 : width / 8),
                dock.center.dy,
              ),
              timeStamp: const Duration(milliseconds: 8),
            );
            await tester.pump();
            // Lens rect sampled mid-flick: inside the Dock, roughly
            // one cell wide (jelly + press growth widen it
            // a little), centred under the finger.
            final lens = tester.getRect(
              find.byKey(const ValueKey('dock-lens')),
            );
            expect(lens.left, greaterThanOrEqualTo(dock.left - 1));
            expect(lens.right, lessThanOrEqualTo(dock.right + 1));
            expect(lens.top, greaterThanOrEqualTo(dock.top - 1));
            expect(lens.bottom, lessThanOrEqualTo(dock.bottom + 1));
            expect(lens.width, greaterThan(width / 4 - 20));
            expect(lens.width, lessThan(width / 4 + 40));
            expect(
              (lens.center.dx -
                      (dock.left + (right ? width * 7 / 8 : width / 8)))
                  .abs(),
              lessThan(3),
              reason: 'the lens centre follows the finger mid-flick',
            );
            await gesture.up(timeStamp: const Duration(milliseconds: 9));
            await tester.pumpAndSettle();
            expect(selected.value, right ? 3 : 0);
            expect(
              tester.getRect(find.byType(NavigationDock)),
              dock,
              reason: 'the bar must not shift during a flick',
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('one wide item stays put when pressed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: NavigationDock(
                items: const [DockItem(Icons.home, 'Home')],
                selectedIndex: 0,
                onSelect: (_) {},
                glassLevel: XushiGlassLevel.standard,
              ),
            ),
          ),
        ),
      ),
    );
    final dock = tester.getRect(find.byType(NavigationDock));
    final gesture = await tester.startGesture(dock.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(NavigationDock)), dock);
    expect(tester.takeException(), isNull);
  });
}
