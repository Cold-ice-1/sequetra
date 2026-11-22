import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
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
  test('dock glass tables carry the FlClash-tuned values', () {
    final lightScheme = ThemeData.light().colorScheme;
    final darkScheme = ThemeData.dark().colorScheme;
    final light = DockGlassUniformTable.light(lightScheme);
    final dark = DockGlassUniformTable.dark(darkScheme);
    // Pill saturation: light 2.1, dark 1.925 (FlClash pill).
    expect(light.pillSaturation, 2.1);
    expect(dark.pillSaturation, GlassTokens.dockDarkSaturation);
    // The pill itself has zero dispersion; the rainbow lives only on
    // the lens edge (6.5) and inside the lens content (3.6).
    expect(light.lensDispersion, GlassTokens.dockLensDispersion);
    expect(light.lensContentDispersion,
        GlassTokens.dockLensContentDispersion);
    // Contrast flips sign in the dark (spec section D rule 1).
    expect(light.pillContrast, 0.4);
    expect(dark.pillContrast, -0.4);
    // Hairline disappears in the dark; the side line is kept.
    expect(light.pillHairline, 0.35);
    expect(dark.pillHairline, 0.0);
    // FlClash shadows: light 0.08/24/(0,8) + 0.04/3/(0,1); dark x3.
    final lightShadows = GlassTokens.dockShadows(Brightness.light);
    final darkShadows = GlassTokens.dockShadows(Brightness.dark);
    expect(lightShadows, hasLength(2));
    expect(darkShadows, hasLength(2));
    expect(darkShadows[0].color.a,
        closeTo(lightShadows[0].color.a * 3, 0.01));
    expect(darkShadows[1].color.a,
        closeTo(lightShadows[1].color.a * 3, 0.01));
  });

  testWidgets('dock glass quality follows the level', (tester) async {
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
    expect(find.byType(DockGlassPill), findsOneWidget);
    expect(tester.widget<DockGlassPill>(find.byType(DockGlassPill)).glassLevel,
        XushiGlassLevel.standard);
    expect(
        tester
            .widget<DockGlassPill>(find.byType(DockGlassPill))
            .isStandardFrost,
        isTrue);
    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(tester.widget<DockGlassPill>(find.byType(DockGlassPill)).glassLevel,
        XushiGlassLevel.ultra);
    expect(
        tester
            .widget<DockGlassPill>(find.byType(DockGlassPill))
            .isStandardFrost,
        isFalse);
    level.value = XushiGlassLevel.standard;
    await tester.pump();
    expect(tester.widget<DockGlassPill>(find.byType(DockGlassPill)).glassLevel,
        XushiGlassLevel.standard);
    expect(tester.takeException(), isNull);
  });

  // The Dock's glass is now the own pill, not the retired
  // flutter_liquid_glasses surfaces and not the 0.3.6 library bar.
  // These tests assert the current behaviour on every backend (no
  // skip): in widget tests there is no Impeller, so the pill renders
  // its honest blur fallback and the textured background must still
  // be visible through the Dock's glass bar. True Impeller refraction
  // is verified by the glass lab page and, ultimately, a real device.
  //
  // CI RISK (SUMMARY risk 1, still open): the pixel threshold below
  // (mean RGB > 4) depends on the fallback being translucent blur,
  // not an opaque slab. If the fallback ever renders opaque, the mean
  // falls to ~0 and this test fails — confirm the fallback shape
  // first, then decide whether to lower the threshold or drop the
  // pixel assertion (keeping the widget-count assertions).
  for (final scale in [1, 2]) {
    testWidgets(
        'real dock retains textured background through its glass bar at ${scale}x',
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
      // Exactly one own pill; the retired self-made lens must not be
      // in the Dock tree.
      expect(find.byType(DockGlassPill), findsOneWidget);
      expect(find.byType(LiquidGlassLens), findsNothing);
      final bar = tester.getRect(find.byType(DockGlassPill));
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
        debugPrint('dock background scale=$scale index=$index mean RGB=$mean');
        expect(mean, greaterThan(4),
            reason:
                'The Ultra glass bar should preserve visible background detail.');
      }
      expect(tester.takeException(), isNull);
    });
  }
}
