import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

void main() {
  for (final (width, dpr) in [(400.0, 1.0), (240.0, 3.0)]) {
    for (final floating in [false, true]) {
      for (final right in [false, true]) {
        testWidgets(
            'lens fits during ${right ? 'right' : 'left'} flick, floating=$floating, width=$width, dpr=$dpr',
            (tester) async {
          tester.view.devicePixelRatio = dpr;
          tester.view.physicalSize = Size(500 * dpr, 300 * dpr);
          addTearDown(tester.view.reset);
          final selected = ValueNotifier(right ? 0 : 3);
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox.shrink());
            selected.dispose();
          });
          await tester.pumpWidget(MaterialApp(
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
            ))),
          ));
          await tester.pumpAndSettle();
          final dock = tester.getRect(find.byType(NavigationDock));
          void check(String phase) {
            final lens = tester.getRect(find.byKey(const ValueKey('dock-lens-surface')));
            expect(lens.left, greaterThanOrEqualTo(dock.left - .01),
                reason: phase);
            expect(lens.right, lessThanOrEqualTo(dock.right + .01),
                reason: phase);
            expect(lens.top, greaterThanOrEqualTo(dock.top - .01),
                reason: phase);
            expect(lens.bottom, lessThanOrEqualTo(dock.bottom + .01),
                reason: phase);
            if (floating) {
              final surface =
                  RRect.fromRectAndRadius(dock, const Radius.circular(32));
              final lensShape = RRect.fromRectAndRadius(
                lens,
                Radius.elliptical(
                    26 * lens.width / (width / 4 - 10), 26 * lens.height / 52),
              );
              for (var y = lens.top.ceil(); y < lens.bottom; y += 2) {
                for (var x = lens.left.ceil(); x < lens.right; x += 2) {
                  final point = Offset(x.toDouble(), y.toDouble());
                  if (lensShape.contains(point)) {
                    expect(surface.contains(point), isTrue,
                        reason:
                            '$phase: lens contour point $point falls outside rounded dock');
                  }
                }
              }
            }
          }

          final gesture = await tester.startGesture(Offset(
              dock.left + (right ? width / 8 : width * 7 / 8), dock.center.dy));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          check('pressed at edge');
          expect(tester.getRect(find.byKey(const ValueKey('dock-lens-surface'))).center.dx,
              closeTo(dock.left + (right ? width / 8 : width * 7 / 8), .01));
          await gesture.moveTo(
              Offset(dock.left + (right ? width * 7 / 8 : width / 8),
                  dock.center.dy),
              timeStamp: const Duration(milliseconds: 8));
          await tester.pump();
          check('dragged to edge');
          expect(tester.getRect(find.byKey(const ValueKey('dock-lens-surface'))).center.dx,
              closeTo(dock.left + (right ? width * 7 / 8 : width / 8), .01));
          await gesture.up(timeStamp: const Duration(milliseconds: 9));
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 8));
            check('settle frame $i');
          }
          await tester.pumpAndSettle();
          expect(selected.value, right ? 3 : 0);
        });
      }
    }
  }

  testWidgets('one wide item remains in bounds when pressed', (tester) async {
    await tester.pumpWidget(MaterialApp(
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
      ))),
    ));
    final dock = tester.getRect(find.byType(NavigationDock));
    final gesture = await tester.startGesture(dock.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final lens = tester.getRect(find.byKey(const ValueKey('dock-lens-surface')));
    expect(lens.left, greaterThanOrEqualTo(dock.left - .01));
    expect(lens.right, lessThanOrEqualTo(dock.right + .01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
