import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

void main() {
  test('liquid style values follow the Kyant recipe by level', () {
    final light = ThemeData.light().colorScheme;
    final dark = ThemeData.dark().colorScheme;
    final none = DockLiquidStyle.resolve(
      level: XushiGlassLevel.none,
      scheme: light,
    );
    final standard = DockLiquidStyle.resolve(
      level: XushiGlassLevel.standard,
      scheme: light,
    );
    final ultra = DockLiquidStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: light,
    );
    final ultraDark = DockLiquidStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: dark,
    );
    final ultraHighContrast = DockLiquidStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: light,
      highContrast: true,
    );

    expect(none.isGlass, isFalse);
    expect(none.panelBlur, 0);
    expect(none.panelLensHeight, 0);
    expect(none.chromaticAberration, isFalse);
    expect(none.glowPeak, 0);

    // Both glass levels truly refract. Optics are the quiet,
    // even iOS 27 values: moderate lens, dispersion off — no
    // rainbow fringe, and the full Kyant recipe stuttered on device.
    expect(standard.isGlass, isTrue);
    expect(standard.panelLensHeight, greaterThan(0));
    expect(standard.chromaticAberration, isFalse);
    expect(ultra.panelBlur, 8);
    expect(ultra.panelLensHeight, 20);
    expect(ultra.panelLensAmount, 18);
    expect(ultra.pillLensHeight, 10);
    // 1.2.3: pill lens amount at the perf-guard ceiling (was 12).
    expect(ultra.pillLensAmount, 14);
    expect(ultra.chromaticAberration, isFalse);
    expect(ultra.panelLensHeight, greaterThan(standard.panelLensHeight));
    expect(ultra.glowPeak, greaterThan(standard.glowPeak));

    // Themed container (primary-container hue, not Kyant neutral
    // white); Standard more opaque.
    // 1.2.3 iOS 27 tuning: clearer than 1.2.2's 0.42.
    expect(ultra.containerColor.a, closeTo(0.14, 0.01));
    expect(ultra.containerColor, isNot(const Color(0xFFFAFAFA)));
    // Neutral system material: no colour cast.
    final hueDistance = (ultra.containerColor.b - ultra.containerColor.r).abs();
    expect(hueDistance, lessThan(0.02));
    expect(standard.containerColor.a, greaterThan(ultra.containerColor.a));
    expect(ultraDark.containerColor, isNot(ultra.containerColor));

    // High contrast raises opacity but never disables refraction.
    expect(
      ultraHighContrast.containerColor.a,
      greaterThan(ultra.containerColor.a),
    );
    expect(ultraHighContrast.panelLensHeight, ultra.panelLensHeight);
    expect(ultraHighContrast.chromaticAberration, isFalse);

    // Resident rest lens + accent pill surface: the pill must read
    // as glass while idle, not a grey slab that only lenses on press.
    expect(none.pillRestLensFactor, 0);
    expect(standard.pillRestLensFactor, greaterThanOrEqualTo(0.25));
    expect(ultra.pillRestLensFactor, greaterThan(standard.pillRestLensFactor));
    expect(ultra.pillRestLensFactor, 1.0);
    expect(ultra.pillSurfaceColor.a, inInclusiveRange(0.2, 0.9));
    expect(
      (ultra.pillSurfaceColor.b - ultra.pillSurfaceColor.r).abs(),
      greaterThan(0.02),
    );

    final lightShadows = GlassTokens.dockShadows(Brightness.light);
    final darkShadows = GlassTokens.dockShadows(Brightness.dark);
    expect(lightShadows, hasLength(2));
    expect(darkShadows, hasLength(2));
    expect(darkShadows.first.color.a, greaterThan(lightShadows.first.color.a));
  });

  test('dock geometry keeps the established hit cells', () {
    const g = DockGeometry(width: 400, count: 4);
    expect(g.cellWidth, 100);
    expect(g.indexForDx(0), 0);
    expect(g.indexForDx(99), 0);
    expect(g.indexForDx(101), 1);
    expect(g.indexForDx(399), 3);
    expect(g.fractionalForDx(50), 0);
    expect(g.fractionalForDx(150), 1);
    final lens = g.lensRectFor(1, 64);
    expect(lens.left, 104);
    expect(lens.top, 4);
    expect(lens.width, 92);
    expect(lens.height, 56);
  });
}
