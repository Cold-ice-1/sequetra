import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';

/// Dark-table contract (spec §D): contrast flips sign, saturation
/// is per-style, the hairline disappears, shadows are x3, the lens
/// is brighter (1.33) while its rim halves (0.3), and the dark tint
/// is the card colour shifted +7 HCT tones.
void main() {
  test('dark table: contrast flips, saturation is per-style', () {
    final lightScheme = ThemeData.light().colorScheme;
    final darkScheme = ThemeData.dark().colorScheme;
    final light = DockGlassUniformTable.light(lightScheme);
    final dark = DockGlassUniformTable.dark(darkScheme);
    expect(light.pillContrast, 0.4);
    expect(dark.pillContrast, -0.4);
    expect(light.pillSaturation, 2.1);
    expect(dark.pillSaturation, 1.925);
    expect(light.pillSaturation, isNot(dark.pillSaturation),
        reason: 'there is no single dark saturation — each style tunes its own');
  });

  test('dark table: hairline goes to zero, side line is kept', () {
    final light = DockGlassUniformTable.light(ThemeData.light().colorScheme);
    final dark = DockGlassUniformTable.dark(ThemeData.dark().colorScheme);
    expect(light.pillHairline, 0.35);
    expect(dark.pillHairline, 0.0);
    expect(light.pillHairlineSide, 0.35);
    expect(dark.pillHairlineSide, 0.0,
        reason: 'the pill side line follows the pill hairline to zero');
  });

  test('dark table: shadows are x3, lens is brighter with a weaker rim',
      () {
    final lightShadows = GlassTokens.dockShadows(Brightness.light);
    final darkShadows = GlassTokens.dockShadows(Brightness.dark);
    expect(darkShadows[0].color.a,
        closeTo(lightShadows[0].color.a * 3, 0.01));
    expect(darkShadows[1].color.a,
        closeTo(lightShadows[1].color.a * 3, 0.01));
    final light = DockGlassUniformTable.light(ThemeData.light().colorScheme);
    final dark = DockGlassUniformTable.dark(ThemeData.dark().colorScheme);
    expect(dark.lensBrightness, 1.33);
    expect(light.lensBrightness, 1.0);
    expect(dark.lensRim, 0.3);
    expect(light.lensRim, 0.6);
    expect(dark.lensContentBrightness, 1.33);
    expect(dark.shadowAlphaFactor, 3.0);
    expect(light.shadowAlphaFactor, 1.0);
    expect(dark.shineStrength, 0.22);
    expect(light.shineStrength, 0.16);
  });

  test('dark tint is card +7 HCT tones at alpha 0.48', () {
    final darkScheme = ThemeData.dark().colorScheme;
    final tint = GlassTokens.dockDarkTint(darkScheme);
    expect(tint.a, closeTo(GlassTokens.dockPillTintAlphaDark, 0.01));
    expect(tint, isNot(GlassTokens.dockPillTintLight),
        reason: 'the dark tint is computed from the scheme, not a constant');
    final table = DockGlassUniformTable.dark(darkScheme);
    expect(table.pillTint, tint);
    expect(table.pillTintAlpha, 0.48);
  });

  test('lens and lens-content optics are brightness-independent', () {
    final light = DockGlassUniformTable.light(ThemeData.light().colorScheme);
    final dark = DockGlassUniformTable.dark(ThemeData.dark().colorScheme);
    expect(light.lensRefraction, -4.3);
    expect(dark.lensRefraction, -4.3);
    expect(light.lensDispersion, 6.5);
    expect(dark.lensDispersion, 6.5);
    expect(light.lensContentRefraction, 14.0);
    expect(light.lensContentDispersion, 3.6);
    expect(light.haze, 0.72);
    expect(light.hazeBlur, 15.6);
  });
}
