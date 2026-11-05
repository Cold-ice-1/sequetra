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
      ..setFloat(10, .6);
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
