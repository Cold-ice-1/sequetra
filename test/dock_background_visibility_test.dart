import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart'
    show GlassSurface;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';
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
  testWidgets('standard dock retains its original blur', (tester) async {
    final level = ValueNotifier(XushiGlassLevel.standard);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      level.dispose();
    });
    await tester.pumpWidget(MaterialApp(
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
          ),
        ),
      )),
    ));
    // The Dock's glass layers are now the package surfaces
    // (flutter_liquid_glasses), not the retired self-made
    // LiquidGlassSurface. Standard keeps its original 18 blur;
    // Ultra uses 6 under the refraction (glass_adapter.dart).
    // Body surface first in tree order, lens second.
    expect(
        tester
            .widget<GlassSurface>(find.byType(GlassSurface).first)
            .blurSigma,
        18);
    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(
        tester
            .widget<GlassSurface>(find.byType(GlassSurface).first)
            .blurSigma,
        6);
    // B-group visibility strengthening (2026-11-18): the Ultra Dock
    // surface carries a wider refraction band, a stronger rim and a
    // deeper tint so the glass reads on flat light backgrounds.
    final ultraParams = tester
        .widget<GlassSurface>(find.byType(GlassSurface).first)
        .params;
    expect(ultraParams.refractionHeight, 44);
    expect(ultraParams.refractionAmount, -56);
    expect(ultraParams.highlightStroke, 2.5);
    expect(ultraParams.highlightAlpha, 0.85);
    expect(ultraParams.tintColor[3], 0.30);
    level.value = XushiGlassLevel.standard;
    await tester.pump();
    expect(
        tester
            .widget<GlassSurface>(find.byType(GlassSurface).first)
            .blurSigma,
        18);
    // Standard keeps zero bending but shares the stronger rim/tint.
    final standardParams = tester
        .widget<GlassSurface>(find.byType(GlassSurface).first)
        .params;
    expect(standardParams.refractionHeight, 0);
    expect(standardParams.refractionAmount, 0);
    expect(standardParams.highlightStroke, 2.5);
    expect(standardParams.highlightAlpha, 0.85);
    expect(standardParams.tintColor[3], 0.30);
    expect(tester.takeException(), isNull);
  });

  // The Dock's glass is now the package surface (flutter_liquid_glasses),
  // not the retired self-made LiquidGlassLens. These tests assert the
  // current behaviour on every backend (no skip): in widget tests there
  // is no Impeller, so the package renders its honest blur + tint
  // fallback and the textured background must still be visible through
  // the Dock's body glass surface. True Impeller refraction is
  // verified by the glass lab page and, ultimately, a real device.
  for (final scale in [1, 2]) {
    testWidgets(
        'real dock retains textured background through its glass surface at ${scale}x',
        (tester) async {
      tester.view.physicalSize = Size(500.0 * scale, 300.0 * scale);
      tester.view.devicePixelRatio = scale.toDouble();
      addTearDown(tester.view.reset);
      final solid = ValueNotifier(false);
      final selected = ValueNotifier(1);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        solid.dispose();
        selected.dispose();
      });
      const key = ValueKey('dock-background-capture');
      await tester.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: Scaffold(
              body: Stack(children: [
            Positioned.fill(
                child: ValueListenableBuilder<bool>(
              valueListenable: solid,
              builder: (context, value, _) =>
                  CustomPaint(painter: _Background(value)),
            )),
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
                      ),
                    ))),
          ])),
        ),
      ));
      await tester.pumpAndSettle();
      // Exactly two package glass layers (body + lens), frosted at Ultra;
      // the retired self-made lens must not be in the Dock tree.
      expect(find.byType(GlassSurface), findsNWidgets(2));
      expect(
          tester.widget<GlassSurface>(find.byType(GlassSurface).first)
              .blurSigma,
          6);
      expect(find.byType(LiquidGlassLens), findsNothing);
      final surface = tester.getRect(find.byType(GlassSurface).first);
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
        for (var y = (surface.top * scale).ceil();
            y < surface.bottom * scale;
            y++) {
          for (var x = (surface.left * scale).ceil();
              x < surface.right * scale;
              x++) {
            final i = (y * 500 * scale + x) * 4;
            for (var c = 0; c < 3; c++) {
              difference += (textured[i + c] - flat[i + c]).abs();
              count++;
            }
          }
        }
        final mean = difference / count;
        debugPrint('dock background scale=$scale index=$index mean RGB=$mean');
        expect(mean, greaterThan(4),
            reason:
                'The Ultra glass surface should preserve visible background detail.');
      }
      expect(tester.takeException(), isNull);
    });
  }
}
