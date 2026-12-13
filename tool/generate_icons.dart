// Generates Sequetra's launcher icon assets from the brand-mark
// geometry — pure Dart, no dependencies, so the release build can
// reproduce the exact assets anywhere (CI runs this before packaging:
// `dart run tool/generate_icons.dart`, then copies android-res/ into
// android/app/src/main/res/).
//
// Design: the in-app brand mark, drawn from the same measured
// geometry as lib/ui/brand_mark.dart (blue timeline, three nodes,
// teal final node, three rounded bars on a light rounded square) so
// the in-app brand and the home-screen icon are one system.
// brand_mark.dart is the single source of truth for the geometry;
// the constants below copy its values and must be kept in sync with
// it. Coordinates mirror assets/icon/icon.svg's 1024px viewBox
// exactly. Rasterize at each output density so edges retain
// antialiasing instead of nearest-neighbor downsampling.
//
// Colors: tile #F8F9FD, blue #2378ED, teal #24C7C4, adaptive
// background #F8F9FD.
//
// Usage: dart run tool/generate_icons.dart
import 'dart:io';
import 'dart:math' as math;

const int kTileBg = 0xFFF8F9FD;
const int kBlue = 0xFF2378ED;
const int kTeal = 0xFF24C7C4;
const int kWhite = 0xFFFFFFFF;
const int kAdaptiveBg = 0xFFF8F9FD;

// Brand-mark geometry in unit space, copied from
// lib/ui/brand_mark.dart (see the header comment: that file is the
// single source of truth). Draw order: tile, line, bars, nodes.
const _tileRadius = 0.225;
const _nodeX = 0.295;
const _nodeYs = [0.287, 0.500, 0.715];
const _lineHalfWidth = 0.014;
const _barLeft = 0.428;
const _barRights = [0.731, 0.666, 0.774];
const _barHalfHeight = 0.030;
const _nodeRadius = 0.0525;

class Canvas {
  Canvas(this.size) : px = List<int>.filled(size * size * 4, 0);
  final int size;
  final List<int> px;

  void blend(int x, int y, int argb, double alpha) {
    if (x < 0 || y < 0 || x >= size || y >= size) return;
    final i = (y * size + x) * 4;
    final a = ((argb >> 24) & 0xff) / 255.0 * alpha;
    final r = (argb >> 16) & 0xff, g = (argb >> 8) & 0xff, b = argb & 0xff;
    final da = px[i + 3] / 255.0;
    final outA = a + da * (1 - a);
    if (outA == 0) return;
    px[i] = ((r * a + px[i] * da * (1 - a)) / outA).round();
    px[i + 1] = ((g * a + px[i + 1] * da * (1 - a)) / outA).round();
    px[i + 2] = ((b * a + px[i + 2] * da * (1 - a)) / outA).round();
    px[i + 3] = (outA * 255).round();
  }

  /// Fills a shape given by a signed-distance function (unit space),
  /// with 4x supersampling for antialiasing. [colorAt] is evaluated per
  /// sub-sample, so gradients stay smooth instead of banding.
  void fillColor(
    double Function(double x, double y) sdf,
    int Function(double ux, double uy) colorAt, {
    double scale = 1,
    double off = 0,
  }) {
    const ss = 4;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var covered = 0;
        var r = 0, g = 0, b = 0, a = 0;
        for (var sy = 0; sy < ss; sy++) {
          for (var sx = 0; sx < ss; sx++) {
            final ux = ((x + (sx + 0.5) / ss) / size - off) / scale;
            final uy = ((y + (sy + 0.5) / ss) / size - off) / scale;
            if (sdf(ux, uy) <= 0) {
              covered++;
              final c = colorAt(ux, uy);
              r += (c >> 16) & 0xff;
              g += (c >> 8) & 0xff;
              b += c & 0xff;
              a += (c >> 24) & 0xff;
            }
          }
        }
        if (covered > 0) {
          final n = covered;
          blend(
            x,
            y,
            ((a ~/ n) << 24) | ((r ~/ n) << 16) | ((g ~/ n) << 8) | (b ~/ n),
            covered / (ss * ss),
          );
        }
      }
    }
  }

  /// Solid-color fill; see [fillColor].
  void fill(
    double Function(double x, double y) sdf,
    int argb, {
    double scale = 1,
    double off = 0,
  }) {
    fillColor(sdf, (_, __) => argb, scale: scale, off: off);
  }
}

double sdCircle(double cx, double cy, double r, double x, double y) {
  final dx = x - cx, dy = y - cy;
  return math.sqrt(dx * dx + dy * dy) - r;
}

double sdRoundRect(
  double x0,
  double y0,
  double x1,
  double y1,
  double r,
  double x,
  double y,
) {
  final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  final hx = (x1 - x0) / 2 - r, hy = (y1 - y0) / 2 - r;
  final qx = (x - cx).abs() - hx, qy = (y - cy).abs() - hy;
  final ax = math.max(qx, 0.0), ay = math.max(qy, 0.0);
  return math.sqrt(ax * ax + ay * ay) + math.min(math.max(qx, qy), 0.0) - r;
}

/// The brand-mark elements (line, bars, nodes) without the tile, so the
/// same drawing serves the legacy tile and the transparent adaptive
/// foreground. In monochrome mode every element becomes white, so the
/// themed silhouette matches the foreground alpha pixel for pixel.
void drawBrandElements(Canvas c, {double scale = 1, double off = 0, int? mono}) {
  final mark = mono ?? kBlue;
  final last = mono ?? kTeal;
  // Connecting line (sharp rect, mirroring BrandMark's drawRect).
  c.fill(
    (x, y) => sdRoundRect(
      _nodeX - _lineHalfWidth,
      _nodeYs.first,
      _nodeX + _lineHalfWidth,
      _nodeYs.last,
      0,
      x,
      y,
    ),
    mark,
    scale: scale,
    off: off,
  );
  // Bars.
  for (var i = 0; i < 3; i++) {
    c.fill(
      (x, y) => sdRoundRect(
        _barLeft,
        _nodeYs[i] - _barHalfHeight,
        _barRights[i],
        _nodeYs[i] + _barHalfHeight,
        _barHalfHeight,
        x,
        y,
      ),
      mark,
      scale: scale,
      off: off,
    );
  }
  // Nodes.
  for (var i = 0; i < 3; i++) {
    c.fill(
      (x, y) => sdCircle(_nodeX, _nodeYs[i], _nodeRadius, x, y),
      i == 2 ? last : mark,
      scale: scale,
      off: off,
    );
  }
}

List<int> encodePng(Canvas c) {
  final raw = <int>[];
  for (var y = 0; y < c.size; y++) {
    raw.add(0);
    raw.addAll(c.px.sublist(y * c.size * 4, (y + 1) * c.size * 4));
  }
  final idat = ZLibEncoder().convert(raw);
  final out = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  void chunk(String type, List<int> data) {
    final len = data.length;
    out.addAll([
      (len >> 24) & 255,
      (len >> 16) & 255,
      (len >> 8) & 255,
      len & 255,
    ]);
    final body = [...type.codeUnits, ...data];
    out.addAll(body);
    final crc = _crc32(body);
    out.addAll([
      (crc >> 24) & 255,
      (crc >> 16) & 255,
      (crc >> 8) & 255,
      crc & 255,
    ]);
  }

  final ihdr = <int>[
    // width, height (square), bit depth 8, color type 6 (RGBA),
    // compression 0, filter 0, interlace 0.
    (c.size >> 24) & 255, (c.size >> 16) & 255, (c.size >> 8) & 255,
    c.size & 255,
    (c.size >> 24) & 255, (c.size >> 16) & 255, (c.size >> 8) & 255,
    c.size & 255,
    8, 6, 0, 0, 0,
  ];
  chunk('IHDR', ihdr);
  chunk('IDAT', idat);
  chunk('IEND', []);
  return out;
}

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final b in data) {
    crc ^= b;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? (0xEDB88320 ^ (crc >> 1)) : (crc >> 1);
    }
  }
  return crc ^ 0xFFFFFFFF;
}

Canvas legacyIcon(int size) {
  final c = Canvas(size);
  c.fill((x, y) => sdRoundRect(0, 0, 1, 1, _tileRadius, x, y), kTileBg);
  drawBrandElements(c);
  return c;
}

Canvas foregroundIcon(int size, {bool monochrome = false}) {
  // Foreground: brand-mark elements in the adaptive safe zone. The
  // scale/offset transform keeps the whole silhouette inside the
  // circular 66dp safe zone; the light tile lives on the background.
  final c = Canvas(size);
  drawBrandElements(c, scale: 0.80, off: 0.10, mono: monochrome ? kWhite : null);
  return c;
}

Future<void> main() => generateIcons();

Future<void> generateIcons({String root = 'assets/icon'}) async {
  await Directory(root).create(recursive: true);
  await File('$root/icon_master.png').writeAsBytes(encodePng(legacyIcon(1024)));
  // Adaptive icon definitions. The Flutter template ships no
  // adaptive icon at all, and an earlier cleanup lost these XML files
  // (they were produced by a retired image script) — the generator
  // owns the complete asset set so a build can never ship without
  // them again.
  const adaptiveXml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
''';
  final anydpi = Directory('$root/android-res/mipmap-anydpi-v26');
  await anydpi.create(recursive: true);
  await File('${anydpi.path}/ic_launcher.xml').writeAsString(adaptiveXml);
  await File('${anydpi.path}/ic_launcher_round.xml').writeAsString(adaptiveXml);
  final values = Directory('$root/android-res/values');
  await values.create(recursive: true);
  await File('${values.path}/ic_launcher_colors.xml')
      .writeAsString('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#F8F9FD</color>
</resources>
''');
  final res = Directory('$root/android-res');
  const densities = {
    'mdpi': 1.0,
    'hdpi': 1.5,
    'xhdpi': 2.0,
    'xxhdpi': 3.0,
    'xxxhdpi': 4.0,
  };
  for (final e in densities.entries) {
    final dir = Directory('${res.path}/mipmap-${e.key}');
    await dir.create(recursive: true);
    await File('${dir.path}/ic_launcher.png')
        .writeAsBytes(encodePng(legacyIcon((48 * e.value).round())));
    await File('${dir.path}/ic_launcher_foreground.png')
        .writeAsBytes(encodePng(foregroundIcon((108 * e.value).round())));
    await File('${dir.path}/ic_launcher_monochrome.png').writeAsBytes(
      encodePng(foregroundIcon((108 * e.value).round(), monochrome: true)),
    );
  }
  stdout.writeln('icons generated under $root');
}
