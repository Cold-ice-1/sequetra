import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';

class _Checker extends CustomPainter {
  const _Checker();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var y = 0; y < size.height; y += 12) {
      for (var x = 0; x < size.width; x += 12) {
        paint.color = ((x ~/ 12 + y ~/ 12).isEven)
            ? const Color(0xffd0d0d0)
            : const Color(0xff303030);
        canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 12, 12), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Checker oldDelegate) => false;
}

Future<Uint8List> _capture(WidgetTester tester, Key key, int scale) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale.toDouble());
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final result = Uint8List.fromList(data.buffer.asUint8List());
    image.dispose();
    return result;
  }))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final noImpeller = !ui.ImageFilter.isShaderFilterSupported;
  for (final (scale, filtered, explicit, retained, affine) in [
    (1, false, true, false, false),
    (2, false, true, false, false),
    (1, true, true, false, false),
    (1, false, false, false, false),
    (2, false, false, false, false),
    (1, true, false, false, false),
    (1, false, false, true, false),
    (1, false, false, true, true),
    (2, true, false, true, true),
  ]) {
    testWidgets(
        '${explicit ? 'explicit input geometry' : 'actual lens'}: window translation at ${scale}x, filtered=$filtered, retained=$retained, affine=$affine',
        (tester) async {
      tester.view.devicePixelRatio = scale.toDouble();
      tester.view.physicalSize = Size(500.0 * scale, 300.0 * scale);
      addTearDown(tester.view.reset);
      final left = ValueNotifier<double>(20);
      ui.FragmentShader? shader;
      if (explicit) {
        final program = await tester.runAsync(
            () => ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag'));
        shader = program!.fragmentShader();
      }
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        left.dispose();
        shader?.dispose();
      });
      const key = ValueKey('full-window-capture');
      final scene = SizedBox(
        width: 320,
        height: 140,
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _Checker())),
          ValueListenableBuilder<double>(
            valueListenable: left,
            child: retained
                ? LiquidGlassLens(
                    level: XushiGlassLevel.ultra,
                    borderRadius: BorderRadius.circular(24),
                    tint: Colors.blueGrey,
                    highlightX: .5,
                    highlightStrength: .6,
                  )
                : null,
            builder: (context, x, retainedChild) {
              Widget glass;
              if (explicit) {
                final current = shader!;
                final d = scale.toDouble();
                current
                  ..setFloat(0, 500 * d)
                  ..setFloat(1, 300 * d)
                  ..setFloat(2, 24 * d)
                  ..setFloat(3, Colors.blueGrey.r)
                  ..setFloat(4, Colors.blueGrey.g)
                  ..setFloat(5, Colors.blueGrey.b)
                  ..setFloat(6, .16)
                  ..setFloat(7, 26 * d)
                  ..setFloat(8, .5)
                  ..setFloat(9, .5)
                  ..setFloat(10, .6)
                  ..setFloat(11, (filtered ? x : 90 + x) * d)
                  ..setFloat(12, (filtered ? 38 : 118) * d)
                  ..setFloat(13, 80 * d)
                  ..setFloat(14, 64 * d)
                  ..setFloat(15, 1)
                  ..setFloat(16, 0)
                  ..setFloat(17, 0)
                  ..setFloat(18, 1);
                glass = ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.shader(current),
                    child: const SizedBox.expand(),
                  ),
                );
              } else {
                glass = retainedChild ??
                    LiquidGlassLens(
                      level: XushiGlassLevel.ultra,
                      borderRadius: BorderRadius.circular(24),
                      tint: Colors.blueGrey,
                      highlightX: .5,
                      highlightStrength: .6,
                    );
              }
              return Positioned(
                left: retained ? 0 : x,
                top: 38,
                width: 80,
                height: 64,
                child: retained
                    ? Transform.translate(
                        offset: Offset(x, 0),
                        child: Transform.rotate(
                          angle: affine ? .15 : 0,
                          child: Transform.scale(
                            scaleX: affine ? 1.1 : 1,
                            scaleY: affine ? .9 : 1,
                            child: RepaintBoundary(child: glass),
                          ),
                        ))
                    : glass,
              );
            },
          ),
        ]),
      );
      await tester.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: Scaffold(
            body: Center(
              child: filtered
                  ? ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(sigmaX: .5, sigmaY: .5),
                      child: scene,
                    )
                  : scene,
            ),
          ),
        ),
      ));
      if (!explicit) {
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
      } else {
        await tester.pump();
      }
      final first = await _capture(tester, key, scale);
      final width = 500 * scale;
      final errors = <double>[];
      for (final x in [116, 212]) {
        var backgroundDifference = 0;
        for (var y = 104 * scale; y < 130 * scale; y++) {
          for (var px = 0; px < 80 * scale; px++) {
            final a = ((y + 80 * scale) * width + px + 110 * scale) * 4;
            final b = ((y + 80 * scale) * width + px + (90 + x) * scale) * 4;
            for (var c = 0; c < 3; c++) {
              backgroundDifference += (first[a + c] - first[b + c]).abs();
            }
          }
        }
        expect(
            backgroundDifference / (80 * 26 * scale * scale * 3), lessThan(.5),
            reason: 'The unfiltered source patches must match.');
        left.value = x.toDouble();
        await tester.pump();
        final moved = await _capture(tester, key, scale);
        var difference = 0;
        for (var y = 0; y < 64 * scale; y++) {
          for (var px = 0; px < 80 * scale; px++) {
            final a = ((y + 118 * scale) * width + px + 110 * scale) * 4;
            final b = ((y + 118 * scale) * width + px + (90 + x) * scale) * 4;
            for (var c = 0; c < 3; c++) {
              difference += (first[a + c] - moved[b + c]).abs();
            }
          }
        }
        final mean = difference / (80 * 64 * scale * scale * 3);
        debugPrint(
            'window explicit=$explicit scale=$scale filtered=$filtered x=$x mean=$mean');
        errors.add(mean);
      }
      expect(errors.reduce((a, b) => a > b ? a : b), lessThan(1),
          reason:
              'The same local background should look the same through a translated lens.');
      expect(tester.takeException(), isNull);
    }, skip: noImpeller);
  }
  for (final scale in [1, 2]) {
    testWidgets(
        'retained lens follows image-filter subpass toggles at ${scale}x',
        (tester) async {
      tester.view.devicePixelRatio = scale.toDouble();
      tester.view.physicalSize = Size(500.0 * scale, 300.0 * scale);
      addTearDown(tester.view.reset);
      final enabled = ValueNotifier(false);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        enabled.dispose();
      });
      const key = ValueKey('subpass-toggle-capture');
      final scene = SizedBox(
        width: 320,
        height: 140,
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _Checker())),
          Positioned(
            left: 116,
            top: 38,
            width: 80,
            height: 64,
            child: RepaintBoundary(
                child: LiquidGlassLens(
              level: XushiGlassLevel.ultra,
              borderRadius: BorderRadius.circular(24),
              tint: Colors.blueGrey,
              highlightX: .5,
              highlightStrength: .6,
            )),
          ),
        ]),
      );
      Widget app() => MaterialApp(
            home: RepaintBoundary(
              key: key,
              child: Scaffold(
                  body: Center(
                child: ValueListenableBuilder<bool>(
                  valueListenable: enabled,
                  child: scene,
                  builder: (context, value, child) => ImageFiltered(
                    enabled: value,
                    imageFilter: ui.ImageFilter.blur(sigmaX: .5, sigmaY: .5),
                    child: child,
                  ),
                ),
              )),
            ),
          );
      await tester.pumpWidget(app());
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
      final original = await _capture(tester, key, scale);
      // Capture each reference from a freshly mounted tree. A toggle must
      // match the independently rendered state on its very first frame.
      await tester.pumpWidget(const SizedBox.shrink());
      enabled.value = true;
      await tester.pumpWidget(app());
      await tester.pump();
      final filtered = await _capture(tester, key, scale);
      var filterDifference = 0;
      for (var y = 190 * scale; y < 215 * scale; y++) {
        for (var x = 90 * scale; x < 410 * scale; x++) {
          final i = (y * 500 * scale + x) * 4;
          for (var c = 0; c < 3; c++) {
            filterDifference += (filtered[i + c] - original[i + c]).abs();
          }
        }
      }
      expect(filterDifference, greaterThan(1000),
          reason:
              'The enabled filter must visibly change the reference pixels.');
      await tester.pumpWidget(const SizedBox.shrink());
      enabled.value = false;
      await tester.pumpWidget(app());
      await tester.pump();
      for (final state in [true, false, true, false]) {
        enabled.value = state;
        await tester.pump();
        final current = await _capture(tester, key, scale);
        final expected = state ? filtered : original;
        var difference = 0;
        for (var y = 118 * scale; y < 182 * scale; y++) {
          for (var x = 206 * scale; x < 286 * scale; x++) {
            final i = (y * 500 * scale + x) * 4;
            for (var c = 0; c < 3; c++) {
              difference += (current[i + c] - expected[i + c]).abs();
            }
          }
        }
        final mean = difference / (80 * 64 * scale * scale * 3);
        debugPrint('subpass enabled=$state scale=$scale mean=$mean');
        expect(mean, lessThan(1),
            reason: 'The first frame must use the correct input space.');
      }
      expect(tester.takeException(), isNull);
    }, skip: noImpeller);
  }
  for (final scale in [1, 2]) {
    testWidgets('lens translation inside an opacity layer at ${scale}x',
        (tester) async {
      tester.view.devicePixelRatio = scale.toDouble();
      tester.view.physicalSize = Size(500.0 * scale, 300.0 * scale);
      addTearDown(tester.view.reset);
      final left = ValueNotifier<double>(20);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        left.dispose();
      });
      const key = ValueKey('opacity-capture');
      await tester.pumpWidget(MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: Scaffold(
              body: Center(
                  child: Opacity(
            opacity: .8,
            child: SizedBox(
                width: 320,
                height: 140,
                child: Stack(children: [
                  const Positioned.fill(
                      child: CustomPaint(painter: _Checker())),
                  ValueListenableBuilder<double>(
                    valueListenable: left,
                    child: LiquidGlassLens(
                      level: XushiGlassLevel.ultra,
                      borderRadius: BorderRadius.circular(24),
                      tint: Colors.blueGrey,
                      highlightX: .5,
                      highlightStrength: .6,
                    ),
                    builder: (context, x, child) => Positioned(
                      left: x,
                      top: 38,
                      width: 80,
                      height: 64,
                      child: RepaintBoundary(child: child!),
                    ),
                  ),
                ])),
          ))),
        ),
      ));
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
      final original = await _capture(tester, key, scale);
      for (final x in [116, 212]) {
        var sourceDifference = 0;
        for (var y = 190 * scale; y < 215 * scale; y++) {
          for (var px = 0; px < 80 * scale; px++) {
            final a = (y * 500 * scale + px + 110 * scale) * 4;
            final b = (y * 500 * scale + px + (90 + x) * scale) * 4;
            for (var c = 0; c < 3; c++) {
              sourceDifference += (original[a + c] - original[b + c]).abs();
            }
          }
        }
        expect(sourceDifference / (80 * 25 * scale * scale * 3), lessThan(.5),
            reason: 'The unfiltered source must repeat at each position.');
        left.value = x.toDouble();
        await tester.pump();
        final moved = await _capture(tester, key, scale);
        var difference = 0;
        for (var y = 0; y < 64 * scale; y++) {
          for (var px = 0; px < 80 * scale; px++) {
            final a = ((y + 118 * scale) * 500 * scale + px + 110 * scale) * 4;
            final b =
                ((y + 118 * scale) * 500 * scale + px + (90 + x) * scale) * 4;
            for (var c = 0; c < 3; c++) {
              difference += (original[a + c] - moved[b + c]).abs();
            }
          }
        }
        final mean = difference / (80 * 64 * scale * scale * 3);
        debugPrint('opacity scale=$scale x=$x mean=$mean');
        expect(mean, lessThan(1),
            reason: 'A repeating texture should yield the same lens.');
      }
      expect(tester.takeException(), isNull);
    }, skip: noImpeller);
  }
}
