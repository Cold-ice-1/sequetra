// Generates Sequetra's launcher icon assets from the approved vector
// geometry — pure Dart, no dependencies, so the release build can
// reproduce the exact assets anywhere (CI runs this before packaging:
// `dart run tool/generate_icons.dart`, then copies android-res/ into
// android/app/src/main/res/).
//
// Design (2026 liquid-glass redesign, replaces the flat light tile /
// saturated-blue bars): a deep mist-blue glass tile whose vertical
// gradient is anchored on the theme design centre's default seed
// (#4A6FA5 雾蓝), a diagonal sheen, and three glass beads growing along
// a frosted vertical track — time moving forward, ending in the teal
// bead. Coordinates below mirror assets/icon/icon.svg's 1024px viewBox
// exactly. Rasterize at each output density so edges retain
// antialiasing instead of nearest-neighbor downsampling.
//
// Colors: mist top #6E9CC4, seed #4A6FA5, deep #2A4A6B, pale core
// #8FB4D2, teal #24C7C4, adaptive background #4A6FA5.
//
// Usage: dart run tool/generate_icons.dart
import 'dart:io';
import 'dart:math' as math;

const int kTop = 0xFF6E9CC4;
const int kSeed = 0xFF4A6FA5;
const int kBottom = 0xFF2A4A6B;
const int kCorePale = 0xFF8FB4D2;
const int kTeal = 0xFF24C7C4;
const int kWhite = 0xFFFFFFFF;
const int kAdaptiveBg = 0xFF4A6FA5;

// Translucent whites for the frosted track, glow and gloss.
const int kTrackWhite = 0x61FFFFFF; // white, alpha 0.38
const int kGlowTeal = 0x4D24C7C4; // teal, alpha 0.30
const int kGlowWhite = 0x4DFFFFFF; // white, alpha 0.30 (monochrome)
const int kGlossWhite = 0xE6FFFFFF; // white, alpha 0.90
const int kSheenWide = 0x1AFFFFFF; // white, alpha 0.10
const int kSheenThin = 0x24FFFFFF; // white, alpha 0.14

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

int _lerpChannel(int a, int b, double t) =>
    (a + (b - a) * t).round().clamp(0, 255);

int _lerpColor(int a, int b, double t) =>
    0xFF000000 |
    (_lerpChannel((a >> 16) & 0xff, (b >> 16) & 0xff, t) << 16) |
    (_lerpChannel((a >> 8) & 0xff, (b >> 8) & 0xff, t) << 8) |
    _lerpChannel(a & 0xff, b & 0xff, t);

/// The glass tile: vertical gradient (top #6E9CC4 -> seed #4A6FA5 at 45%
/// -> deep #2A4A6B) with a soft radial light from the top centre.
int tileColor(double ux, double uy) {
  final base = uy < 0.45
      ? _lerpColor(kTop, kSeed, uy / 0.45)
      : _lerpColor(kSeed, kBottom, (uy - 0.45) / 0.55);
  final dx = ux - 0.5, dy = uy - 0.12;
  final d = math.sqrt(dx * dx + dy * dy);
  final light = math.max(0.0, 1 - d / 0.55) * 0.22;
  if (light <= 0) return base;
  return _lerpColor(base, kWhite, light);
}

/// Diagonal sheen bands, matching the SVG's rotate(-32) rects: the wide
/// band and the thin bright band, clipped to the rounded tile.
double _sheenSdf(double mid, double half, double x, double y) {
  final dx = x - 0.5, dy = y - 0.5;
  // Rotated-frame vertical coordinate for a -32 degree rotation.
  final yp = -0.5299 * dx + 0.8480 * dy;
  final band = (yp - mid).abs() - half;
  final tile = sdRoundRect(0, 0, 1, 1, 230 / 1024, x, y);
  return math.max(band, tile);
}

// Bead geometry in the 1024 viewBox. Beads grow along the track:
// the past is small and pale, the present is the seed blue, the
// future is the teal bead with a soft glow.
const _beadX = 320.0;
const _beadYs = [316.0, 512.0, 708.0];
const _beadRs = [74.0, 90.0, 106.0];
const _coreRs = [46.0, 56.0, 66.0];
const _coreColors = [kCorePale, kSeed, kTeal];

void drawElements(Canvas c, {double scale = 1, double off = 0, int? mono}) {
  // In monochrome mode the glow keeps its translucency, only its hue
  // becomes white, so the themed silhouette matches the foreground
  // alpha pixel for pixel.
  final glow = mono == null ? kGlowTeal : kGlowWhite;
  // Frosted track.
  c.fill(
    (x, y) => sdRoundRect(288, 300, 352, 724, 32, x * 1024, y * 1024),
    kTrackWhite,
    scale: scale,
    off: off,
  );
  // Soft glow behind the final (teal) bead.
  c.fill(
    (x, y) => sdCircle(_beadX, 708, 104, x * 1024, y * 1024),
    glow,
    scale: scale,
    off: off,
  );
  // Glass beads: white shell, coloured core, gloss dot.
  for (var i = 0; i < 3; i++) {
    final cy = _beadYs[i];
    c.fill(
      (x, y) => sdCircle(_beadX, cy, _beadRs[i], x * 1024, y * 1024),
      kWhite,
      scale: scale,
      off: off,
    );
    c.fill(
      (x, y) => sdCircle(_beadX, cy, _coreRs[i], x * 1024, y * 1024),
      mono ?? _coreColors[i],
      scale: scale,
      off: off,
    );
    c.fill(
      (x, y) => sdCircle(
        _beadX - 0.30 * _coreRs[i],
        cy - 0.32 * _coreRs[i],
        0.30 * _coreRs[i],
        x * 1024,
        y * 1024,
      ),
      kGlossWhite,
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
  c.fillColor((x, y) => sdRoundRect(0, 0, 1, 1, 230 / 1024, x, y), tileColor);
  c.fill((x, y) => _sheenSdf(-0.1045, 0.0735, x, y), kSheenWide);
  c.fill((x, y) => _sheenSdf(0.0295, 0.0215, x, y), kSheenThin);
  drawElements(c);
  return c;
}

Canvas foregroundIcon(int size, {bool monochrome = false}) {
  // Foreground: elements in the adaptive safe zone. The glow is kept
  // small (r 104) so the whole silhouette stays inside the circular
  // 66dp safe zone; the sheen and gradient live on the background.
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
    <color name="ic_launcher_background">#4A6FA5</color>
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
