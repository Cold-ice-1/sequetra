import 'package:flutter/material.dart';

/// Sequetra's brand mark, drawn from the same measured geometry as the
/// launcher icon (blue timeline, three nodes, teal final node, three
/// rounded bars on a light rounded square) so the in-app brand and the
/// home-screen icon are one system.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28});

  final double size;

  static const Color blue = Color(0xFF2378ED);
  static const Color teal = Color(0xFF24C7C4);
  static const Color background = Color(0xFFF8F9FD);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _BrandMarkPainter(),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    double x(double u) => u * s;
    double y(double u) => u * s;

    // No background tile in-app: the glyph sits directly on the
    // bar material (the white square read as a sticker in dark).

    const nx = 0.295;
    const ys = [0.287, 0.500, 0.715];
    final bluePaint = Paint()..color = BrandMark.blue;
    final tealPaint = Paint()..color = BrandMark.teal;

    // Connecting line.
    canvas.drawRect(
      Rect.fromLTRB(x(nx - 0.014), y(ys.first), x(nx + 0.014), y(ys.last)),
      bluePaint,
    );
    // Bars.
    const rights = [0.731, 0.666, 0.774];
    for (var i = 0; i < 3; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            x(0.428),
            y(ys[i] - 0.030),
            x(rights[i]),
            y(ys[i] + 0.030),
          ),
          Radius.circular(0.030 * s),
        ),
        bluePaint,
      );
    }
    // Nodes.
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(x(nx), y(ys[i])),
        0.0525 * s,
        i == 2 ? tealPaint : bluePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
