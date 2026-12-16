import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/ui/global_glass.dart';
import 'package:xushi/theme/theme_settings.dart';

void main() {
  test('1.2.9 dark glass blue-tinted, not grey', () {
    final scheme = SchemeFactory.generate(
      seedArgb: 0xFF007AFF,
      brightness: Brightness.dark,
      style: XushiColorStyle.vivid,
      pureBlack: false,
    );
    final chrome = ChromeGlassStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: scheme,
    );
    expect(chrome.surfaceColor.b, greaterThan(chrome.surfaceColor.r));
    expect(
      scheme.surfaceContainerLow.b,
      greaterThan(scheme.surfaceContainerLow.r),
    );
  });
  test('1.2.9 light field pools are blue', () {
    final scheme = SchemeFactory.generate(
      seedArgb: 0xFF007AFF,
      brightness: Brightness.light,
      style: XushiColorStyle.vivid,
      pureBlack: false,
    );
    final p = LiquidFieldPainter(scheme: scheme, phase: 0.18);
    for (final c in p.poolColors) {
      expect(c.b, greaterThan(c.r));
    }
  });
}
