import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _texture(int width, int height,
    {required bool horizontal}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint();
  final length = horizontal ? width : height;
  for (var i = 0; i < length; i++) {
    final value = (i * 255 / (length - 1)).round();
    paint.color = ui.Color.fromARGB(255, value, value, value);
    canvas.drawRect(
      horizontal
          ? ui.Rect.fromLTWH(i.toDouble(), 0, 1, height.toDouble())
          : ui.Rect.fromLTWH(0, i.toDouble(), width.toDouble(), 1),
      paint,
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

Future<Uint8List> _render(ui.FragmentProgram program, ui.Image source,
    {required double refraction,
    required double radius,
    double rim = 0,
    ui.Offset shapeOrigin = ui.Offset.zero,
    ui.Size? shapeSize,
    List<double> transform = const [1, 0, 0, 1]}) async {
  final width = source.width;
  final height = source.height;
  final shader = program.fragmentShader()
    ..setFloat(0, width.toDouble())
    ..setFloat(1, height.toDouble())
    ..setFloat(2, radius)
    ..setFloat(3, 0)
    ..setFloat(4, 0)
    ..setFloat(5, 0)
    ..setFloat(6, 0)
    ..setFloat(7, refraction)
    ..setFloat(8, rim)
    ..setFloat(9, .5)
    ..setFloat(10, 0)
    ..setFloat(11, shapeSize == null ? 0 : shapeOrigin.dx)
    ..setFloat(12, shapeSize == null ? 0 : shapeOrigin.dy)
    ..setFloat(13, shapeSize?.width ?? 0)
    ..setFloat(14, shapeSize?.height ?? 0)
    ..setFloat(15, transform[0])
    ..setFloat(16, transform[1])
    ..setFloat(17, transform[2])
    ..setFloat(18, transform[3])
    ..setImageSampler(0, source);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..shader = shader,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final bytes = Uint8List.fromList(data.buffer.asUint8List());
  image.dispose();
  picture.dispose();
  shader.dispose();
  return bytes;
}

int _red(Uint8List pixels, int width, int x, int y) =>
    pixels[(y * width + x) * 4];

void main() {
  testWidgets('invalid shape size falls back to input-space geometry',
      (tester) async {
    await tester.runAsync(() async {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
      final source = await _texture(128, 64, horizontal: false);
      final legacy = await _render(program, source, refraction: 12, radius: 16);
      final fallback = await _render(program, source,
          refraction: 12,
          radius: 16,
          shapeOrigin: const ui.Offset(50, 20),
          shapeSize: ui.Size.zero);
      expect(fallback, orderedEquals(legacy));
      source.dispose();
    });
  });

  for (final scale in [1, 2]) {
    testWidgets(
        'explicit shape coordinates preserve translation at scale $scale',
        (tester) async {
      await tester.runAsync(() async {
        final program =
            await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
        final width = 320 * scale;
        final height = 140 * scale;
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        final paint = ui.Paint();
        for (var y = 0; y < height; y += 12 * scale) {
          for (var x = 0; x < width; x += 12 * scale) {
            final light = (x ~/ (12 * scale) + y ~/ (12 * scale)).isEven;
            paint.color =
                light ? const ui.Color(0xffd0d0d0) : const ui.Color(0xff303030);
            canvas.drawRect(
                ui.Rect.fromLTWH(
                    x.toDouble(), y.toDouble(), 12.0 * scale, 12.0 * scale),
                paint);
          }
        }
        final picture = recorder.endRecording();
        final source = await picture.toImage(width, height);
        picture.dispose();
        final size = ui.Size(80.0 * scale, 64.0 * scale);
        Future<Uint8List> at(int x, int y, double refraction) => _render(
              program,
              source,
              refraction: refraction * scale,
              radius: 24.0 * scale,
              shapeOrigin:
                  ui.Offset(x * scale.toDouble(), y * scale.toDouble()),
              shapeSize: size,
            );
        final first = await at(20, 38, 26);
        final flat = await at(20, 38, 0);
        var refractedDifference = 0;
        for (var y = 0; y < 64 * scale; y++) {
          for (var x = 0; x < 80 * scale; x++) {
            final i = ((y + 38 * scale) * width + x + 20 * scale) * 4;
            refractedDifference += (first[i] - flat[i]).abs();
          }
        }
        expect(refractedDifference, greaterThan(1000));
        for (final (x, yOrigin) in [(116, 62), (212, 14)]) {
          final moved = await at(x, yOrigin, 26);
          var difference = 0;
          for (var y = 0; y < 64 * scale; y++) {
            for (var px = 0; px < 80 * scale; px++) {
              final a = ((y + 38 * scale) * width + px + 20 * scale) * 4;
              final b = ((y + yOrigin * scale) * width + px + x * scale) * 4;
              for (var c = 0; c < 3; c++) {
                difference += (first[a + c] - moved[b + c]).abs();
              }
            }
          }
          final mean = difference / (80 * 64 * scale * scale * 3);
          expect(mean, lessThan(1),
              reason: 'Shape-local rendering must move with the texture.');
        }
        source.dispose();
      });
    });
  }

  testWidgets(
      'rotated geometry refracts like its equivalent axis-aligned shape',
      (tester) async {
    await tester.runAsync(() async {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
      final source = await _texture(160, 120, horizontal: true);
      final rotated = await _render(program, source,
          refraction: 20,
          radius: 16,
          shapeOrigin: const ui.Offset(120, 20),
          shapeSize: const ui.Size(80, 64),
          transform: const [0, -1, 1, 0]);
      final axisAligned = await _render(program, source,
          refraction: 20,
          radius: 16,
          shapeOrigin: const ui.Offset(56, 20),
          shapeSize: const ui.Size(64, 80));
      var difference = 0;
      for (var y = 20; y < 100; y++) {
        for (var x = 56; x < 120; x++) {
          for (var c = 0; c < 3; c++) {
            final index = (y * 160 + x) * 4 + c;
            difference += (rotated[index] - axisAligned[index]).abs();
          }
        }
      }
      expect(difference / (64 * 80 * 3), lessThan(1));
      source.dispose();
    });
  });

  testWidgets('rim light stays near both contours', (tester) async {
    await tester.runAsync(() async {
      final program =
          await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
      final source = await _texture(128, 64, horizontal: true);
      final flat = await _render(program, source, refraction: 0, radius: 16);
      final lit =
          await _render(program, source, refraction: 0, radius: 16, rim: .35);
      source.dispose();
      int delta(int y) =>
          (_red(lit, 128, 64, y) - _red(flat, 128, 64, y)).abs();
      expect(delta(1), greaterThan(30));
      expect(delta(62), greaterThan(30));
      expect(delta(25), lessThan(3));
    });
  });

  for (final scale in [1, 2]) {
    for (final horizontal in [false, true]) {
      testWidgets(
          'shader refracts ${horizontal ? 'horizontal' : 'vertical'} '
          'texture at the edge, scale $scale', (tester) async {
        await tester.runAsync(() async {
          final program =
              await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
          final width = 128 * scale;
          final source =
              await _texture(width, 64 * scale, horizontal: horizontal);
          final flat = await _render(program, source,
              refraction: 0, radius: 16 * scale.toDouble());
          final bent = await _render(program, source,
              refraction: 12 * scale.toDouble(), radius: 16 * scale.toDouble());
          source.dispose();
          int delta(int x, int y) => (_red(bent, width, x * scale, y * scale) -
                  _red(flat, width, x * scale, y * scale))
              .abs();
          final nearEdge = horizontal ? delta(4, 32) : delta(64, 4);
          final oppositeEdge = horizontal ? delta(123, 32) : delta(64, 59);
          final face = horizontal ? delta(25, 32) : delta(64, 25);
          expect(nearEdge, greaterThan(12),
              reason: 'The textured background must shift at the bevel.');
          expect(oppositeEdge, greaterThan(12),
              reason: 'The opposite edge must refract too.');
          expect(face, lessThan(nearEdge / 2),
              reason: 'The face should bend less than the edge.');
        });
      });
    }
  }
}
