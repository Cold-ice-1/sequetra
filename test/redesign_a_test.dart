import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/shell.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';

double _lum(Color c) => c.computeLuminance();
double _contrast(Color a, Color b) {
  final l1 = _lum(a), l2 = _lum(b);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('dock is 今天/计划/日程/专注', () {
    expect(xushiDockItems.map((e) => e.label).toList(),
        ['今天', '计划', '日程', '专注']);
  });

  test('blue-white palette and AA contrast, light and dark', () {
    for (final brightness in Brightness.values) {
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: brightness,
        style: XushiColorStyle.tinted,
        pureBlack: false,
      );
      final dark = brightness == Brightness.dark;
      expect(scheme.surface,
          dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7));
      expect(scheme.surfaceContainerLow,
          dark ? const Color(0xFF1C1C1E) : Colors.white);
      expect(_contrast(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(scheme.onSurfaceVariant, scheme.surface),
          greaterThanOrEqualTo(4.5));
      expect(_contrast(scheme.onSurfaceVariant, scheme.surfaceContainerLow),
          greaterThanOrEqualTo(4.5));
    }
  });
}
