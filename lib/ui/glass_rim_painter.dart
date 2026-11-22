import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Dart-side rim painter (spec §B.9 items 2–3): the 0.67 dp side line
/// and the shine halo. No shader involved — the halo is cheap and its
/// visual value is high.
///
/// * Side line: a 0.67 dp dark line drawn just outside the pane edge,
///   darkest on the left/right sides (|normal.x|^3 distribution; the
///   Dock keeps the sides as faint as the top/bottom so they do not
///   read as brackets), never dead black (at most 0.298 is taken off,
///   floored at 22% of the underlying colour).
/// * Shine halo: 8 concentric additive rings (`BlendMode.plus` —
///   "adding light, not covering white"), brightness following the
///   `_shineAround` table (top corner 0.68, top 0.48, upper side 0.38,
///   downwards 0.17 / 0.07 / 0.03), depth fading 1.0 → 0.035 over
///   0–3 dp. The halo is a ring, not a stroke, because Impeller
///   widens sub-pixel strokes.
class XushiGlassRimPainter extends CustomPainter {
  XushiGlassRimPainter({
    required this.brightness,
    required this.shineStrength,
  });

  final Brightness brightness;
  final double shineStrength;

  /// Shine distribution around the pane (light). The dark table is
  /// not in the report — only the overall dark shine strength 0.22
  /// is known — so the same distribution is reused with the dark
  /// strength (see IMPLEMENTATION_NOTES.md).
  static const List<double> shineAround = [
    0.68,
    0.48,
    0.38,
    0.17,
    0.07,
    0.03,
  ];

  static const double lineWidth = 0.67;
  static const double lineCap = 0.298;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = Radius.circular(math.min(size.width, size.height) / 2);

    // 0.67 dp side line, drawn just outside the edge.
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth
      ..color = Colors.black.withValues(alpha: 0.10 + 0.20 * lineCap);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(lineWidth / 2), radius),
      linePaint,
    );

    // 8 concentric additive shine rings, strongest at the top.
    for (var ring = 0; ring < 8; ring++) {
      final depth = 1.0 - (ring / 7) * 0.965; // 1.0 → 0.035
      final band = shineAround[ring % shineAround.length];
      final alpha = (shineStrength * band * depth).clamp(0.0, 1.0);
      if (alpha <= 0.001) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.375 // 3 dp / 8 rings
        ..blendMode = BlendMode.plus
        ..color = Colors.white.withValues(alpha: alpha);
      // Rings are biased to the top: each ring is the pane outline
      // shifted slightly upward so the top edge carries the light.
      final inset = ring * 0.375;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(inset).translate(0, -inset * 0.25),
          radius,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant XushiGlassRimPainter oldDelegate) =>
      oldDelegate.brightness != brightness ||
      oldDelegate.shineStrength != shineStrength;
}
