import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';

class _Checker extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var y = 0; y < size.height; y += 10) {
      for (var x = 0; x < size.width; x += 10) {
        paint.color = (x ~/ 10 + y ~/ 10).isEven
            ? const Color(0xffeeeeee)
            : const Color(0xff222222);
        canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 10, 10), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Future<Uint8List> _capture(WidgetTester tester, Key key, int scale) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale.toDouble());
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final result = Uint8List.fromList(bytes.buffer.asUint8List());
    image.dispose();
    return result;
  }))!;
}

void main() {
  for (final scale in [1, 2]) {
    for (final surface in [false, true]) {
      for (final (size, targetRadius, equivalent) in [
        (const Size(30, 64), 15.0, true),
        (const Size(80, 24), 12.0, true),
        (const Size(80, 64), 12.0, false),
      ]) {
        testWidgets(
            'glass radius is ${equivalent ? 'normalized' : 'responsive'}, $size, surface=$surface, ${scale}x',
            (tester) async {
          tester.view.devicePixelRatio = scale.toDouble();
          tester.view.physicalSize = Size(500.0 * scale, 300.0 * scale);
          addTearDown(tester.view.reset);
          final radius = ValueNotifier<double>(24);
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox.shrink());
            radius.dispose();
          });
          const key = ValueKey('radius-full-window');
          await tester.pumpWidget(MaterialApp(
              home: RepaintBoundary(
            key: key,
            child: Scaffold(
                body: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _Checker())),
              Center(
                  child: SizedBox.fromSize(
                      size: size,
                      child: ValueListenableBuilder<double>(
                        valueListenable: radius,
                        builder: (context, value, _) => surface
                            ? LiquidGlassSurface(
                                level: XushiGlassLevel.ultra,
                                borderRadius: BorderRadius.circular(value),
                                tint: Colors.blueGrey,
                                child: const SizedBox.expand(),
                              )
                            : LiquidGlassLens(
                                level: XushiGlassLevel.ultra,
                                borderRadius: BorderRadius.circular(value),
                                tint: Colors.blueGrey,
                                highlightX: .5,
                                highlightStrength: .6,
                              ),
                      ))),
            ])),
          )));
          await tester.runAsync(() async {
            for (var i = 0;
                i < 40 && GlassProgram.state.value == GlassProgramState.loading;
                i++) {
              await Future<void>.delayed(const Duration(milliseconds: 25));
            }
          });
          await tester.pump();
          expect(GlassProgram.state.value, GlassProgramState.ready);
          expect(GlassProgram.usageFailed, isFalse);
          expect(GlassDiagnostics.instance.fallbackActive, isFalse);
          final oversized = await _capture(tester, key, scale);
          final bounds = tester.getRect(
              find.byType(surface ? LiquidGlassSurface : LiquidGlassLens));
          radius.value = targetRadius;
          await tester.pump();
          final normalized = await _capture(tester, key, scale);
          var difference = 0;
          var count = 0;
          for (var y = (bounds.top * scale).ceil();
              y < bounds.bottom * scale;
              y++) {
            for (var x = (bounds.left * scale).ceil();
                x < bounds.right * scale;
                x++) {
              final i = (y * 500 * scale + x) * 4;
              for (var c = 0; c < 3; c++) {
                difference += (oversized[i + c] - normalized[i + c]).abs();
                count++;
              }
            }
          }
          final mean = difference / count;
          debugPrint(
              'glass radius size=$size surface=$surface scale=$scale mean=$mean');
          if (equivalent) {
            expect(mean, lessThan(1),
                reason:
                    'Equivalent clips should use equivalent shader geometry.');
          } else {
            expect(mean, greaterThan(1),
                reason:
                    'A real radius change must still change the rendered shape.');
          }
          expect(tester.takeException(), isNull);
        }, skip: !ui.ImageFilter.isShaderFilterSupported);
      }
    }
  }
}
