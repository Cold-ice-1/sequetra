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

    // Both glass levels truly refract; Ultra is the full Kyant
    // LiquidBottomTabs recipe, Standard a weaker lens.
    expect(standard.isGlass, isTrue);
    expect(standard.panelLensHeight, greaterThan(0));
    expect(standard.chromaticAberration, isFalse);
    expect(ultra.panelBlur, 8);
    expect(ultra.panelLensHeight, 24);
    expect(ultra.panelLensAmount, 24);
    expect(ultra.pillLensHeight, 10);
    expect(ultra.pillLensAmount, 14);
    expect(ultra.chromaticAberration, isTrue);
    expect(ultra.panelLensHeight, greaterThan(standard.panelLensHeight));
    expect(ultra.glowPeak, greaterThan(standard.glowPeak));

    // Kyant container tint alpha 0.4; Standard more opaque.
    expect(ultra.containerColor.a, closeTo(0.4, 0.01));
    expect(standard.containerColor.a, greaterThan(ultra.containerColor.a));
    expect(ultraDark.containerColor, isNot(ultra.containerColor));

    // High contrast raises opacity but never disables refraction.
    expect(
      ultraHighContrast.containerColor.a,
      greaterThan(ultra.containerColor.a),
    );
    expect(ultraHighContrast.panelLensHeight, ultra.panelLensHeight);
    expect(ultraHighContrast.chromaticAberration, isTrue);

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
    expect(lens.left, 105);
    expect(lens.top, 6);
    expect(lens.width, 90);
    expect(lens.height, 52);
  });
}
