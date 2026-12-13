import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.calendar_month, 'Days'),
  DockItem(Icons.timer, 'Focus'),
  DockItem(Icons.book, 'Study'),
  DockItem(Icons.event, 'Schedule'),
];

class _Background extends CustomPainter {
  const _Background(this.solid);
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    if (solid) {
      canvas.drawColor(const Color(0xff808080), BlendMode.src);
      return;
    }
    final paint = Paint();
    for (var x = 0; x < size.width; x += 12) {
      paint.color =
          (x ~/ 12).isEven ? const Color(0xffeeeeee) : const Color(0xff111111);
      canvas.drawRect(Rect.fromLTWH(x.toDouble(), 0, 12, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _Background oldDelegate) =>
      oldDelegate.solid != solid;
}

Future<Uint8List> _capture(WidgetTester tester, Key key, int scale) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale.toDouble());
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final bytes = Uint8List.fromList(data.buffer.asUint8List());
    image.dispose();
    return bytes;
  }))!;
}

void main() {
  testWidgets('dock liquid quality follows the level', (tester) async {
    final level = ValueNotifier(XushiGlassLevel.standard);
    final backdrop = LayerBackdrop();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      level.dispose();
      backdrop.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 400,
            child: ValueListenableBuilder<XushiGlassLevel>(
              valueListenable: level,
              builder: (context, value, _) => NavigationDock(
                items: _items,
                selectedIndex: 1,
                onSelect: (_) {},
                glassLevel: value,
                backdrop: backdrop,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(DockLiquidSurface), findsOneWidget);
    expect(find.byType(DockLiquidLens), findsOneWidget);
    expect(find.byType(DrawBackdrop), findsNWidgets(2));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(
      tester.widget<DockLiquidSurface>(find.byType(DockLiquidSurface)).level,
      XushiGlassLevel.standard,
    );

    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(
      tester.widget<DockLiquidSurface>(find.byType(DockLiquidSurface)).level,
      XushiGlassLevel.ultra,
    );
    expect(find.byType(DrawBackdrop), findsNWidgets(2));
    expect(find.byType(BackdropFilter), findsNothing);

    level.value = XushiGlassLevel.none;
    await tester.pump();
    expect(find.byType(DockLiquidSurface), findsOneWidget);
    expect(find.byType(DockLiquidLens), findsOneWidget);
    expect(find.byType(DrawBackdrop), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // The Dock refracts a captured page backdrop (BackdropLayer, as
  // in the shell). A textured background must still change the
  // bar's pixels compared with a flat grey background; an opaque
  // slab would make the mean difference ~0.
  for (final scale in [1, 2]) {
    testWidgets(
      'real dock retains textured background through its glass bar at ${scale}x',
      (tester) async {
        tester.view.physicalSize = Size(500.0 * scale, 300.0 * scale);
        tester.view.devicePixelRatio = scale.toDouble();
        addTearDown(tester.view.reset);
        final solid = ValueNotifier(false);
        final selected = ValueNotifier(1);
        final backdrop = LayerBackdrop();
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          solid.dispose();
          selected.dispose();
          backdrop.dispose();
        });
        const key = ValueKey('dock-background-capture');
        await tester.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: key,
              child: Scaffold(
                body: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: BackdropLayer(
                        backdrop: backdrop,
                        child: ValueListenableBuilder<bool>(
                          valueListenable: solid,
                          builder: (context, value, _) =>
                              CustomPaint(painter: _Background(value)),
                        ),
                      ),
                    ),
                    Center(
                      child: SizedBox(
                        width: 400,
                        child: ValueListenableBuilder<int>(
                          valueListenable: selected,
                          builder: (context, index, _) => NavigationDock(
                            items: _items,
                            selectedIndex: index,
                            onSelect: (value) => selected.value = value,
                            glassLevel: XushiGlassLevel.ultra,
                            backdrop: backdrop,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DockLiquidSurface), findsOneWidget);
        expect(find.byType(DockLiquidLens), findsOneWidget);
        expect(find.byType(DrawBackdrop), findsNWidgets(2));
    expect(find.byType(BackdropFilter), findsNothing);
        final bar = tester.getRect(find.byType(DockLiquidSurface));
        for (final index in [1, 2]) {
          selected.value = index;
          solid.value = false;
          await tester.pumpAndSettle();
          final textured = await _capture(tester, key, scale);
          solid.value = true;
          await tester.pump();
          final flat = await _capture(tester, key, scale);
          var difference = 0;
          var count = 0;
          for (var y = (bar.top * scale).ceil(); y < bar.bottom * scale; y++) {
            for (var x = (bar.left * scale).ceil();
                x < bar.right * scale;
                x++) {
              final i = (y * 500 * scale + x) * 4;
              for (var c = 0; c < 3; c++) {
                difference += (textured[i + c] - flat[i + c]).abs();
                count++;
              }
            }
          }
          final mean = difference / count;
          debugPrint(
            'dock background scale=$scale index=$index mean RGB=$mean',
          );
          expect(
            mean,
            greaterThan(3),
            reason:
                'The Ultra liquid-glass bar should preserve visible background detail.',
          );
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
