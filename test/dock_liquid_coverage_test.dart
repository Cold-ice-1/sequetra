import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Coverage contract for the liquid-glass Dock:
///
/// * Standard/Ultra mount exactly one [DockLiquidSurface], one
///   [DockLiquidLens] and two [DrawBackdrop] glass elements (panel +
///   pill), and never a plain [BackdropFilter].
/// * None mounts the same surface/lens widgets as solid themed
///   surfaces with zero backdrop elements.
/// * The selected lens is always present at rest and stays inside
///   the Dock width at the end cells.
/// * Each item exposes one button/selected semantics node; the
///   accent copy adds none.
void main() {
  const items = [
    DockItem(Icons.calendar_month, 'Days'),
    DockItem(Icons.timer, 'Focus'),
    DockItem(Icons.book, 'Study'),
    DockItem(Icons.event, 'Schedule'),
  ];

  for (final level in XushiGlassLevel.values) {
    testWidgets('dock coverage at $level', (tester) async {
      final backdrop = LayerBackdrop();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        backdrop.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: BackdropLayer(
                    backdrop: backdrop,
                    child: const ColoredBox(color: Colors.blueGrey),
                  ),
                ),
                Center(
                  child: SizedBox(
                    width: 400,
                    child: NavigationDock(
                      items: items,
                      selectedIndex: 3,
                      onSelect: (_) {},
                      glassLevel: level,
                      backdrop: backdrop,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(DockLiquidSurface), findsOneWidget);
      expect(find.byType(DockLiquidLens), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      if (level == XushiGlassLevel.none) {
        expect(find.byType(DrawBackdrop), findsNothing);
      } else {
        expect(find.byType(DrawBackdrop), findsNWidgets(2));
      }
      final bar = tester.getRect(find.byType(DockLiquidSurface));
      final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
      expect(lens.left, greaterThanOrEqualTo(bar.left - 1));
      expect(lens.right, lessThanOrEqualTo(bar.right + 1));
      expect(lens.center.dx,
          closeTo(tester.getRect(find.byKey(const ValueKey('dock-item-3'))).center.dx, 4));
      for (final item in items) {
        expect(find.bySemanticsLabel(item.label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
