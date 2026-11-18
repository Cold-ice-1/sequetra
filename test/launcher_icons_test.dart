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
  final raster = Raster(
    frame.image.width,
    frame.image.height,
    data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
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
        'ic_launcher_monochrome',
      ]) {
        rasters['$density/$layer'] = await decode(
          File('${output.path}/android-res/mipmap-$density/$layer.png'),
        );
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
        'ic_launcher_monochrome',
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
      expect(
        edgeAlpha.toSet().length,
        greaterThanOrEqualTo(6),
        reason: density,
      );
    }
  });

  test('master follows the brand-mark geometry in the approved SVG', () {
    final svg = File('assets/icon/icon.svg').readAsStringSync();
    // The brand-mark palette: light tile, saturated blue, teal final
    // node. The bead/track redesign must not silently come back: no
    // tile gradient, no mist blues.
    for (final color in ['#F8F9FD', '#2378ED', '#24C7C4']) {
      expect(svg, contains(color));
    }
    for (final token in ['tileGrad', '#6E9CC4', '#4A6FA5', '#2A4A6B']) {
      expect(svg, isNot(contains(token)));
    }
    Map<String, String> attributes(String tag) => {
      for (final m in RegExp(r'([\w-]+)="([^"]*)"').allMatches(tag))
        m[1]!: m[2]!,
    };
    int color(String value) =>
        0xff000000 | int.parse(value.substring(1), radix: 16);
    // Nodes: each SVG node circle centre must be its solid fill
    // colour (blue, blue, teal).
    var nodes = 0;
    for (final match in RegExp(r'<circle\b[^>]*>').allMatches(svg)) {
      final a = attributes(match[0]!);
      if (a['data-role'] != 'node') continue;
      nodes++;
      final x = double.parse(a['cx']!);
      final y = double.parse(a['cy']!);
      expect(
        master.argb(x.floor(), y.floor()),
        color(a['fill']!),
        reason: 'SVG node must rasterize at its approved colour',
      );
    }
    expect(nodes, 3);
    // Tile, bars, line: the tile rect is the light rounded square,
    // each bar centre is solid blue, and a point on the line between
    // the first two nodes is blue.
    var sawTile = false;
    var bars = 0;
    for (final match in RegExp(r'<rect\b[^>]*>').allMatches(svg)) {
      final a = attributes(match[0]!);
      final role = a['data-role'];
      if (role == 'tile') {
        sawTile = true;
        expect(a['fill'], '#F8F9FD');
        expect(double.parse(a['rx']!), 230.4);
        continue;
      }
      if (role == 'bar') {
        bars++;
        final cx = double.parse(a['x']!) + double.parse(a['width']!) / 2;
        final cy = double.parse(a['y']!) + double.parse(a['height']!) / 2;
        expect(
          master.argb(cx.floor(), cy.floor()),
          color(a['fill']!),
          reason: 'SVG bar centre must rasterize at its approved colour',
        );
      } else if (role == 'line') {
        final cx = double.parse(a['x']!) + double.parse(a['width']!) / 2;
        final y = double.parse(a['y']!) + double.parse(a['height']!) * 0.25;
        expect(
          master.argb(cx.floor(), y.floor()),
          color(a['fill']!),
          reason: 'SVG line must rasterize blue between the nodes',
        );
      }
    }
    expect(sawTile, isTrue);
    expect(bars, 3);
    // Tile background: light tile away from the mark, and the gap
    // between the line and the bars stays tile colour.
    for (final (x, y) in [(870, 102), (512, 922), (120, 512), (378, 512)]) {
      expect(master.argb(x, y), 0xFFF8F9FD, reason: 'tile at ($x, $y)');
    }
    // Corners stay transparent: the tile is a rounded square.
    expect(master.argb(0, 0), 0);
    expect(master.argb(1023, 0), 0);
    expect(master.argb(0, 1023), 0);
    expect(master.argb(1023, 1023), 0);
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
          expect(
            math.sqrt(dx * dx + dy * dy),
            lessThanOrEqualTo(safeRadius),
            reason: '$density foreground must survive circular masks',
          );
        }
      }
    }
  });

  test(
    'themed icon is a white silhouette of the same transparent foreground',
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
    },
  );

  test(
    'adaptive and round XML reference the generated layers and background',
    () {
      final root = '${output.path}/android-res';
      final xml = File('$root/mipmap-anydpi-v26/ic_launcher.xml')
          .readAsStringSync();
      expect(
        File('$root/mipmap-anydpi-v26/ic_launcher_round.xml')
            .readAsStringSync(),
        xml,
      );
      expect(
        xml,
        contains(
          '<background android:drawable="@color/ic_launcher_background"',
        ),
      );
      expect(
        xml,
        contains(
          '<foreground android:drawable="@mipmap/ic_launcher_foreground"',
        ),
      );
      expect(
        xml,
        contains(
          '<monochrome android:drawable="@mipmap/ic_launcher_monochrome"',
        ),
      );
      expect(
        File('$root/values/ic_launcher_colors.xml').readAsStringSync(),
        contains('<color name="ic_launcher_background">#F8F9FD</color>'),
      );
    },
  );
}
