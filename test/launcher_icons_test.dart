import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import '../tool/generate_icons.dart' as icons;

class Raster {
  Raster(this.width, this.height, this.rgba);
  final int width;
  final int height;
  final Uint8List rgba;

  int argb(int x, int y) {
    final i = (y * width + x) * 4;
    return (rgba[i + 3] << 24) |
        (rgba[i] << 16) |
        (rgba[i + 1] << 8) |
        rgba[i + 2];
  }
}

Future<Raster> decode(File png) async {
  final codec = await ui.instantiateImageCodec(await png.readAsBytes());
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final raster = Raster(frame.image.width, frame.image.height,
      data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  frame.image.dispose();
  codec.dispose();
  return raster;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const sizes = {
    'mdpi': (48, 108),
    'hdpi': (72, 162),
    'xhdpi': (96, 216),
    'xxhdpi': (144, 324),
    'xxxhdpi': (192, 432),
  };
  late Directory output;
  late Raster master;
  final rasters = <String, Raster>{};

  setUpAll(() async {
    output = await Directory.systemTemp.createTemp('sequetra-icons-');
    await icons.generateIcons(root: output.path);
    master = await decode(File('${output.path}/icon_master.png'));
    for (final density in sizes.keys) {
      for (final layer in [
        'ic_launcher',
        'ic_launcher_foreground',
        'ic_launcher_monochrome'
      ]) {
        rasters['$density/$layer'] = await decode(
            File('${output.path}/android-res/mipmap-$density/$layer.png'));
      }
    }
  });
  tearDownAll(() async => output.delete(recursive: true));

  test('all density PNGs decode at Android launcher dimensions', () {
    expect((master.width, master.height), (1024, 1024));
    for (final entry in sizes.entries) {
      for (final layer in [
        'ic_launcher',
        'ic_launcher_foreground',
        'ic_launcher_monochrome'
      ]) {
        final r = rasters['${entry.key}/$layer']!;
        final size = layer == 'ic_launcher' ? entry.value.$1 : entry.value.$2;
        expect((r.width, r.height), (size, size));
      }
    }
  });

  test('low-density rounded edges retain subpixel coverage', () {
    for (final density in ['mdpi', 'hdpi']) {
      final r = rasters['$density/ic_launcher']!;
      final edgeAlpha = <int>[];
      for (var i = 3; i < r.rgba.length; i += 4) {
        if (r.rgba[i] > 0 && r.rgba[i] < 255) edgeAlpha.add(r.rgba[i]);
      }
      // Nearest-neighbor shrinking of the old master left only four
      // partially covered outline pixels, all with the same alpha.
      expect(edgeAlpha.length, greaterThan(20), reason: density);
      expect(edgeAlpha.toSet().length, greaterThanOrEqualTo(6),
          reason: density);
    }
  });

  test('master follows the approved SVG node and bar bounds and colors', () {
    final svg = File('assets/icon/icon.svg').readAsStringSync();
    Map<String, String> attributes(String tag) => {
          for (final m in RegExp(r'([\w-]+)="([^"]*)"').allMatches(tag))
            m[1]!: m[2]!,
        };
    int color(String value) =>
        0xff000000 | int.parse(value.substring(1), radix: 16);
    for (final match in RegExp(r'<circle\b[^>]*>').allMatches(svg)) {
      final a = attributes(match[0]!);
      final x = double.parse(a['cx']!);
      final y = double.parse(a['cy']!);
      final radius = double.parse(a['r']!);
      final expected = color(a['fill'] ?? '#2378ED');
      expect(master.argb(x.floor(), y.floor()), expected);
      expect(master.argb((x + radius).ceil() - 1, y.floor()), expected,
          reason: 'SVG node inner edge must not shrink through rounding');
      expect(master.argb((x + radius).ceil() + 1, y.floor()), 0xfff8f9fd);
    }
    for (final match in RegExp(r'<rect\b[^>]*>').allMatches(svg)) {
      final a = attributes(match[0]!);
      if (a['rx'] != '31') continue;
      final right = double.parse(a['x']!) + double.parse(a['width']!);
      final middle = double.parse(a['y']!) + double.parse(a['height']!) / 2;
      expect(master.argb(right.ceil() - 1, middle.floor()), 0xff2378ed,
          reason: 'SVG bar endpoint must retain its approved width');
    }
    expect(master.argb(302, 400), 0xff2378ed);
    expect(master.argb(512, 100), 0xfff8f9fd);
    expect(master.argb(0, 0), 0);
  });

  test('adaptive artwork stays inside the circular 66dp safe zone', () {
    for (final density in sizes.keys) {
      final r = rasters['$density/ic_launcher_foreground']!;
      final safeRadius = r.width * 33 / 108;
      for (var y = 0; y < r.height; y++) {
        for (var x = 0; x < r.width; x++) {
          if (r.rgba[(y * r.width + x) * 4 + 3] == 0) continue;
          final dx = x + .5 - r.width / 2;
          final dy = y + .5 - r.height / 2;
          expect(math.sqrt(dx * dx + dy * dy), lessThanOrEqualTo(safeRadius),
              reason: '$density foreground must survive circular masks');
        }
      }
    }
  });

  test('themed icon is a white silhouette of the same transparent foreground',
      () {
    for (final density in sizes.keys) {
      final fg = rasters['$density/ic_launcher_foreground']!;
      final mono = rasters['$density/ic_launcher_monochrome']!;
      expect(mono.argb(0, 0), 0);
      for (var i = 0; i < mono.rgba.length; i += 4) {
        expect(mono.rgba[i + 3], fg.rgba[i + 3]);
        if (mono.rgba[i + 3] == 0) continue;
        // rawRgba is premultiplied: white channels equal alpha.
        expect(mono.rgba.sublist(i, i + 3), List.filled(3, mono.rgba[i + 3]));
      }
    }
  });

  test('adaptive and round XML reference the generated layers and background',
      () {
    final root = '${output.path}/android-res';
    final xml =
        File('$root/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
    expect(
        File('$root/mipmap-anydpi-v26/ic_launcher_round.xml')
            .readAsStringSync(),
        xml);
    expect(
        xml,
        contains(
            '<background android:drawable="@color/ic_launcher_background"'));
    expect(
        xml,
        contains(
            '<foreground android:drawable="@mipmap/ic_launcher_foreground"'));
    expect(
        xml,
        contains(
            '<monochrome android:drawable="@mipmap/ic_launcher_monochrome"'));
    expect(File('$root/values/ic_launcher_colors.xml').readAsStringSync(),
        contains('<color name="ic_launcher_background">#F8F9FD</color>'));
  });
}
