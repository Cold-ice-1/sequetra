import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';

Future<Uint8List> _capture(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final bytes = Uint8List.fromList(data.buffer.asUint8List());
    image.dispose();
    return bytes;
  }))!;
}

int _difference(Uint8List a, Uint8List b) {
  expect(a.length, b.length);
  var sum = 0;
  for (var i = 0; i < a.length; i += 4) {
    sum += (a[i] - b[i]).abs();
    sum += (a[i + 1] - b[i + 1]).abs();
    sum += (a[i + 2] - b[i + 2]).abs();
  }
  return sum;
}

class _Checker extends CustomPainter {
  const _Checker();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    const cell = 12.0;
    for (var y = 0; y < size.height; y += cell.toInt()) {
      for (var x = 0; x < size.width; x += cell.toInt()) {
        paint.color = ((x ~/ cell + y ~/ cell) % 2 == 0)
            ? const Color(0xff303030)
            : const Color(0xffd0d0d0);
        canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), cell, cell), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Checker oldDelegate) => false;
}

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(500, 300);
  addTearDown(tester.view.reset);
}

Future<void> _ready(WidgetTester tester) async {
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
}

Widget _fixture(Key key, Widget child,
        {Widget background = const ColoredBox(color: Color(0xff777777))}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 160,
              height: 80,
              child: Stack(fit: StackFit.expand, children: [
                background,
                child,
              ]),
            ),
          ),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final skip = !ui.ImageFilter.isShaderFilterSupported;

  testWidgets('explicit geometry follows a translated BackdropFilter input',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('explicit-geometry-capture');
    final left = ValueNotifier<double>(20);
    final program = await tester.runAsync(
        () => ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag'));
    final shader = program!.fragmentShader();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      shader.dispose();
      left.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 320,
              height: 140,
              child: Stack(children: [
                const Positioned.fill(child: CustomPaint(painter: _Checker())),
                ValueListenableBuilder<double>(
                  valueListenable: left,
                  builder: (context, x, _) {
                    shader
                      ..setFloat(0, 320)
                      ..setFloat(1, 140)
                      ..setFloat(2, 24)
                      ..setFloat(3, Colors.blueGrey.r)
                      ..setFloat(4, Colors.blueGrey.g)
                      ..setFloat(5, Colors.blueGrey.b)
                      ..setFloat(6, .16)
                      ..setFloat(7, 26)
                      ..setFloat(8, .5)
                      ..setFloat(9, .5)
                      ..setFloat(10, .6)
                      ..setFloat(11, x)
                      ..setFloat(12, 38)
                      ..setFloat(13, 80)
                      ..setFloat(14, 64)
                      ..setFloat(15, 1)
                      ..setFloat(16, 0)
                      ..setFloat(17, 0)
                      ..setFloat(18, 1);
                    return Positioned(
                      left: x,
                      top: 38,
                      width: 80,
                      height: 64,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.shader(shader),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    );
                  },
                ),
              ]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    final first = await _capture(tester, key);
    for (final x in [116, 212]) {
      left.value = x.toDouble();
      await tester.pump();
      final moved = await _capture(tester, key);
      var difference = 0;
      for (var y = 0; y < 64; y++) {
        for (var px = 0; px < 80; px++) {
          final a = ((y + 38) * 320 + px + 20) * 4;
          final b = ((y + 38) * 320 + px + x) * 4;
          for (var c = 0; c < 3; c++) {
            difference += (first[a + c] - moved[b + c]).abs();
          }
        }
      }
      final mean = difference / (80 * 64 * 3);
      debugPrint('explicit input geometry x=$x: mean RGB error=$mean');
      expect(mean, lessThan(1));
    }
    expect(tester.takeException(), isNull);
  }, skip: skip);

  testWidgets('repeating texture remains consistent when moved',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('translation-capture');
    final left = ValueNotifier<double>(20);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      left.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 320,
              height: 140,
              child: Stack(children: [
                const Positioned.fill(child: CustomPaint(painter: _Checker())),
                ValueListenableBuilder<double>(
                  valueListenable: left,
                  builder: (context, x, _) => Positioned(
                    left: x,
                    top: 38,
                    width: 80,
                    height: 64,
                    child: LiquidGlassLens(
                      level: XushiGlassLevel.ultra,
                      borderRadius: BorderRadius.circular(24),
                      tint: Colors.blueGrey,
                      highlightX: .5,
                      highlightStrength: .6,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    ));
    await _ready(tester);
    final first = await _capture(tester, key);
    // Verify the unfiltered checker itself repeats at the chosen offsets.
    for (final x in [116, 212]) {
      var backgroundDifference = 0;
      for (var y = 102; y < 140; y++) {
        for (var px = 0; px < 80; px++) {
          final a = (y * 320 + px + 20) * 4;
          final b = (y * 320 + px + x) * 4;
          for (var c = 0; c < 3; c++) {
            backgroundDifference += (first[a + c] - first[b + c]).abs();
          }
        }
      }
      expect(backgroundDifference, 0);
    }
    final errors = <double>[];
    for (final x in [116, 212]) {
      // The checker repeats every 24px in x, so each lens has the same
      // backdrop in local coordinates. A translation must not change it.
      left.value = x.toDouble();
      await tester.pump();
      final moved = await _capture(tester, key);
      var difference = 0;
      for (var y = 0; y < 64; y++) {
        for (var px = 0; px < 80; px++) {
          final a = ((y + 38) * 320 + px + 20) * 4;
          final b = ((y + 38) * 320 + px + x) * 4;
          for (var c = 0; c < 3; c++) {
            difference += (first[a + c] - moved[b + c]).abs();
          }
        }
      }
      final mean = difference / (80 * 64 * 3);
      debugPrint('repeating backdrop translation x=$x: mean RGB error=$mean');
      errors.add(mean);
    }
    expect(errors.reduce((a, b) => a > b ? a : b), lessThan(1),
        reason: 'Identical local backgrounds should render the same lens.');
    expect(tester.takeException(), isNull);
  }, skip: skip);

  testWidgets('moving lens and backdrop sample their current positions',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('moving-capture');
    final left = ValueNotifier<double>(20);
    final swapped = ValueNotifier<bool>(false);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      left.dispose();
      swapped.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 320,
              height: 100,
              child: Stack(children: [
                Positioned.fill(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: swapped,
                    builder: (context, value, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: value
                              ? const [Color(0xffc0c0c0), Color(0xff202020)]
                              : const [Color(0xff202020), Color(0xffc0c0c0)],
                          stops: const [.5, .5],
                        ),
                      ),
                    ),
                  ),
                ),
                ValueListenableBuilder<double>(
                  valueListenable: left,
                  builder: (context, value, _) => Positioned(
                    left: value,
                    top: 18,
                    width: 80,
                    height: 64,
                    child: LiquidGlassLens(
                      level: XushiGlassLevel.ultra,
                      borderRadius: BorderRadius.circular(24),
                      tint: Colors.blueGrey,
                      highlightX: .5,
                      highlightStrength: 0,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    ));
    await _ready(tester);
    int red(Uint8List pixels, int x) => pixels[(50 * 320 + x) * 4];
    final first = await _capture(tester, key);
    final dark = red(first, 60);
    left.value = 220;
    await tester.pump();
    final moved = await _capture(tester, key);
    final light = red(moved, 260);
    expect(light - dark, greaterThan(60),
        reason:
            'A moved lens must sample the background under its new center.');
    swapped.value = true;
    await tester.pump();
    final changed = await _capture(tester, key);
    final darkAgain = red(changed, 260);
    expect(light - darkAgain, greaterThan(60),
        reason: 'A stationary lens must respond to background changes.');
    expect((darkAgain - dark).abs(), lessThan(8));
    expect(tester.takeException(), isNull);
    debugPrint('moving lens center red: $dark -> $light -> $darkAgain');
  }, skip: skip);

  testWidgets('moving lens refracts textured background at each position',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('checker-capture');
    const tint = Colors.blueGrey;
    final left = ValueNotifier<double>(20);
    final refraction = ValueNotifier<bool>(true);
    ui.FragmentShader? flatShader;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      flatShader?.dispose();
      left.dispose();
      refraction.dispose();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 320,
              height: 140,
              child: Stack(children: [
                const Positioned.fill(child: CustomPaint(painter: _Checker())),
                AnimatedBuilder(
                  animation: Listenable.merge([left, refraction]),
                  builder: (context, _) => Positioned(
                    left: left.value,
                    top: 38,
                    width: 80,
                    height: 64,
                    child: refraction.value
                        ? LiquidGlassLens(
                            level: XushiGlassLevel.ultra,
                            borderRadius: BorderRadius.circular(24),
                            tint: tint,
                            highlightX: .5,
                            highlightStrength: .6,
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: BackdropFilter(
                              filter: ui.ImageFilter.shader(flatShader!),
                              child: const SizedBox.expand(),
                            ),
                          ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    ));
    await _ready(tester);
    flatShader = GlassProgram.program!.fragmentShader()
      ..setFloat(0, 80)
      ..setFloat(1, 64)
      ..setFloat(2, 24)
      ..setFloat(3, tint.r)
      ..setFloat(4, tint.g)
      ..setFloat(5, tint.b)
      ..setFloat(6, .16)
      ..setFloat(7, 0)
      ..setFloat(8, .5)
      ..setFloat(9, .5)
      ..setFloat(10, .6)
      ..setFloat(11, 0)
      ..setFloat(12, 0)
      ..setFloat(13, 0)
      ..setFloat(14, 0)
      ..setFloat(15, 1)
      ..setFloat(16, 0)
      ..setFloat(17, 0)
      ..setFloat(18, 1);
    for (final x in [20.0, 110.0, 220.0]) {
      left.value = x;
      refraction.value = true;
      await tester.pump();
      final bent = await _capture(tester, key);
      refraction.value = false;
      await tester.pump();
      final flat = await _capture(tester, key);
      var inside = 0;
      var outside = 0;
      for (var y = 0; y < 140; y++) {
        for (var px = 0; px < 320; px++) {
          final i = (y * 320 + px) * 4;
          final difference = (bent[i] - flat[i]).abs() +
              (bent[i + 1] - flat[i + 1]).abs() +
              (bent[i + 2] - flat[i + 2]).abs();
          if (px >= x && px < x + 80 && y >= 38 && y < 102) {
            inside += difference;
          } else {
            outside += difference;
          }
        }
      }
      debugPrint('moving lens x=$x: inside=$inside outside=$outside');
      expect(inside, greaterThan(1000),
          reason: 'The lens must refract the checker at this position.');
      expect(outside, 0, reason: 'The lens must not change outside pixels.');
    }
    expect(tester.takeException(), isNull);
  }, skip: skip);

  testWidgets('changing a mounted lens highlight updates its rendered pixels',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('capture');
    final highlight = ValueNotifier<double>(.2);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      highlight.dispose();
    });
    await tester.pumpWidget(_fixture(
      key,
      ValueListenableBuilder<double>(
        valueListenable: highlight,
        builder: (context, value, _) => LiquidGlassLens(
          level: XushiGlassLevel.ultra,
          borderRadius: BorderRadius.circular(24),
          tint: Colors.blueGrey,
          highlightX: value,
          highlightStrength: 1,
        ),
      ),
    ));
    await _ready(tester);
    final before = await _capture(tester, key);
    highlight.value = .8;
    await tester.pump();
    final after = await _capture(tester, key);
    final changed = _difference(before, after);
    debugPrint('lens highlight RGB difference: $changed');
    expect(changed, greaterThan(1000),
        reason: 'Changing the highlight must change the real filtered output.');
    highlight.value = .2;
    await tester.pump();
    final restored = await _capture(tester, key);
    expect(_difference(before, restored), lessThan(100),
        reason: 'Restoring the highlight must restore the filtered output.');
    expect(tester.takeException(), isNull);
  }, skip: skip);

  testWidgets('changing a mounted surface tint updates its rendered pixels',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('capture');
    final tint = ValueNotifier<Color>(Colors.blue);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      tint.dispose();
    });
    await tester.pumpWidget(_fixture(
      key,
      ValueListenableBuilder<Color>(
        valueListenable: tint,
        builder: (context, value, _) => LiquidGlassSurface(
          level: XushiGlassLevel.ultra,
          borderRadius: BorderRadius.circular(24),
          tint: value,
          child: const SizedBox.expand(),
        ),
      ),
    ));
    await _ready(tester);
    final before = await _capture(tester, key);
    tint.value = Colors.red;
    await tester.pump();
    final after = await _capture(tester, key);
    final changed = _difference(before, after);
    debugPrint('surface tint RGB difference: $changed');
    expect(changed, greaterThan(1000),
        reason: 'Changing the tint must change the real filtered output.');
    tint.value = Colors.blue;
    await tester.pump();
    final restored = await _capture(tester, key);
    expect(_difference(before, restored), lessThan(100),
        reason: 'Restoring the tint must restore the filtered output.');
    expect(tester.takeException(), isNull);
  }, skip: skip);

  testWidgets('the real lens refracts a textured backdrop under Impeller',
      (tester) async {
    _viewport(tester);
    const key = ValueKey('capture');
    const tint = Colors.blueGrey;
    const background = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff202020), Color(0xffd0d0d0)],
        ),
      ),
    );
    await tester.pumpWidget(_fixture(
      key,
      LiquidGlassLens(
        level: XushiGlassLevel.ultra,
        borderRadius: BorderRadius.circular(24),
        tint: tint,
        highlightX: .5,
        highlightStrength: .6,
      ),
      background: background,
    ));
    await _ready(tester);
    final refracted = await _capture(tester, key);

    // Render the same material and clip with just refraction set to zero.
    final shader = GlassProgram.program!.fragmentShader()
      ..setFloat(0, 160)
      ..setFloat(1, 80)
      ..setFloat(2, 24)
      ..setFloat(3, tint.r)
      ..setFloat(4, tint.g)
      ..setFloat(5, tint.b)
      ..setFloat(6, .16)
      ..setFloat(7, 0)
      ..setFloat(8, .5)
      ..setFloat(9, .5)
      ..setFloat(10, .6)
      ..setFloat(11, 0)
      ..setFloat(12, 0)
      ..setFloat(13, 0)
      ..setFloat(14, 0)
      ..setFloat(15, 1)
      ..setFloat(16, 0)
      ..setFloat(17, 0)
      ..setFloat(18, 1);
    await tester.pumpWidget(_fixture(
      key,
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ui.ImageFilter.shader(shader),
          child: const SizedBox.expand(),
        ),
      ),
      background: background,
    ));
    await tester.pump();
    final flat = await _capture(tester, key);
    final changed = _difference(refracted, flat);
    debugPrint('textured backdrop refraction RGB difference: $changed');
    expect(changed, greaterThan(1000),
        reason: 'Refraction must displace a real textured backdrop.');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    shader.dispose();
  }, skip: skip);
}
