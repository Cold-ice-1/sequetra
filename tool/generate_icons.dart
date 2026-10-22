// Generates Sequetra's launcher icon assets from the approved vector
// geometry — pure Dart, no dependencies, so the release build can
// reproduce the exact assets anywhere (CI runs this before packaging).
//
// Coordinates below mirror assets/icon/icon.svg's 1024px viewBox exactly.
// Keep the approved geometry unchanged; rasterize at each output density
// so its edges retain antialiasing instead of nearest-neighbor downsampling.
// Colors: blue #2378ED, teal #24C7C4, background #F8F9FD.
//
// Usage: dart run tool/generate_icons.dart
import 'dart:io';
import 'dart:math' as math;

const int kBlue = 0xFF2378ED;
const int kTeal = 0xFF24C7C4;
const int kBg = 0xFFF8F9FD;
const int kWhite = 0xFFFFFFFF;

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
  /// with 4x supersampling for antialiasing.
  void fill(double Function(double x, double y) sdf, int argb,
      {double scale = 1, double off = 0}) {
    const ss = 4;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var covered = 0;
        for (var sy = 0; sy < ss; sy++) {
          for (var sx = 0; sx < ss; sx++) {
            final ux = ((x + (sx + 0.5) / ss) / size - off) / scale;
            final uy = ((y + (sy + 0.5) / ss) / size - off) / scale;
            if (sdf(ux, uy) <= 0) covered++;
          }
        }
        if (covered > 0) blend(x, y, argb, covered / (ss * ss));
      }
    }
  }
}

double sdCircle(double cx, double cy, double r, double x, double y) {
  final dx = x - cx, dy = y - cy;
  return math.sqrt(dx * dx + dy * dy) - r;
}

double sdRoundRect(
    double x0, double y0, double x1, double y1, double r, double x, double y) {
  final cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  final hx = (x1 - x0) / 2 - r, hy = (y1 - y0) / 2 - r;
  final qx = (x - cx).abs() - hx, qy = (y - cy).abs() - hy;
  final ax = math.max(qx, 0.0), ay = math.max(qy, 0.0);
  return math.sqrt(ax * ax + ay * ay) + math.min(math.max(qx, qy), 0.0) - r;
}

void drawElements(Canvas c, {double scale = 1, double off = 0, int? mono}) {
  final blue = mono ?? kBlue;
  final teal = mono ?? kTeal;
  const ys = [294.0, 512.0, 732.0];
  const tops = [263.0, 481.0, 701.0];
  const widths = [311.0, 244.0, 355.0];
  // line
  c.fill((x, y) => sdRoundRect(288, 294, 317, 732, 0, x * 1024, y * 1024), blue,
      scale: scale, off: off);
  // bars
  for (var i = 0; i < 3; i++) {
    c.fill(
        (x, y) => sdRoundRect(438, tops[i], 438 + widths[i], tops[i] + 62, 31,
            x * 1024, y * 1024),
        blue,
        scale: scale,
        off: off);
  }
  // nodes
  for (var i = 0; i < 3; i++) {
    c.fill((x, y) => sdCircle(302, ys[i], 54, x * 1024, y * 1024),
        i == 2 ? teal : blue,
        scale: scale, off: off);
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
    out.addAll(
        [(len >> 24) & 255, (len >> 16) & 255, (len >> 8) & 255, len & 255]);
    final body = [...type.codeUnits, ...data];
    out.addAll(body);
    final crc = _crc32(body);
    out.addAll(
        [(crc >> 24) & 255, (crc >> 16) & 255, (crc >> 8) & 255, crc & 255]);
  }

  final ihdr = <int>[
    // width, height (square), bit depth 8, color type 6 (RGBA),
    // compression 0, filter 0, interlace 0.
    (c.size >> 24) & 255, (c.size >> 16) & 255, (c.size >> 8) & 255,
    c.size & 255,
    (c.size >> 24) & 255, (c.size >> 16) & 255, (c.size >> 8) & 255,
    c.size & 255,
    8, 6, 0, 0, 0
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
  c.fill((x, y) => sdRoundRect(0, 0, 1, 1, 230 / 1024, x, y), kBg);
  drawElements(c);
  return c;
}

Canvas foregroundIcon(int size, {bool monochrome = false}) {
  // Foreground: elements in the adaptive safe zone.
  final c = Canvas(size);
  drawElements(c, scale: 0.80, off: 0.10, mono: monochrome ? kWhite : null);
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
        encodePng(foregroundIcon((108 * e.value).round(), monochrome: true)));
  }
  stdout.writeln('icons generated under $root');
}
