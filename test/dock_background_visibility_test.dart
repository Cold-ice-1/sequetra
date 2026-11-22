import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassQuality, GlassTabBar;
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
  test('dock glass theme carries the FlClash-tuned values', () {
    final theme = xushiDockGlassTheme();
    // Light saturation stays at the ios27 preset (FlClash pill, light);
    // dark is raised from the preset 1.4 (FlClash pill, dark).
    expect(theme.light.settings?.saturation, 2.1);
    expect(theme.dark.settings?.saturation,
        GlassTokens.dockDarkSaturation);
    // The pill itself has zero dispersion; the rainbow lives only on
    // the lens, via the indicator settings.
    expect(theme.light.settings?.chromaticAberration, 0);
    expect(theme.dark.settings?.chromaticAberration, 0);
    expect(theme.light.indicatorSettings?.chromaticAberration,
        GlassTokens.dockIndicatorChromaticAberration);
    expect(theme.dark.indicatorSettings?.chromaticAberration,
        GlassTokens.dockIndicatorChromaticAberration);
    // FlClash shadows: light 0.08/24/(0,8) + 0.04/3/(0,1); dark x3.
    expect(theme.light.settings?.shadow, hasLength(2));
    expect(theme.dark.settings?.shadow, hasLength(2));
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
    expect(find.byType(GlassTabBar), findsOneWidget);
    expect(tester.widget<GlassTabBar>(find.byType(GlassTabBar)).quality,
        GlassQuality.standard);
    level.value = XushiGlassLevel.ultra;
    await tester.pump();
    expect(tester.widget<GlassTabBar>(find.byType(GlassTabBar)).quality,
        GlassQuality.premium);
    level.value = XushiGlassLevel.standard;
    await tester.pump();
    expect(tester.widget<GlassTabBar>(find.byType(GlassTabBar)).quality,
        GlassQuality.standard);
    expect(tester.takeException(), isNull);
  });

  // The Dock's glass is now the liquid_glass_widgets bar, not the
  // retired flutter_liquid_glasses surfaces. These tests assert the
  // current behaviour on every backend (no skip): in widget tests there
  // is no Impeller, so the library renders its fallback and the
  // textured background must still be visible through the Dock's glass
  // bar. True Impeller refraction is verified by the glass lab page
  // and, ultimately, a real device.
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
      // Exactly one glass bar; the retired self-made lens must not be
      // in the Dock tree.
      expect(find.byType(GlassTabBar), findsOneWidget);
      expect(find.byType(LiquidGlassLens), findsNothing);
      final bar = tester.getRect(find.byType(GlassTabBar));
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
