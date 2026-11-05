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
    double rim = 0}) async {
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
