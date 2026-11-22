import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/liquid_glass.dart';

/// Uniform mapping for the own Dock shader (stage 2, spec §F.12):
/// contrast goes to the glow-clash slot, the side line to the rim
/// slot, the two tables (light/dark) carry the §A values, and
/// `scale(t)` eases saturation/brightness from 1 while the other
/// optics scale linearly with t.
void main() {
  test('uniform names match the .frag declaration order and count', () {
    // shaders/dock_glass.frag declares 27 floats in this order;
    // XushiDockUniforms.write must set exactly those indices.
    // (Was 28: uVeilStrength was deleted — the host has no veil
    // source, fix record L.)
    expect(XushiDockUniforms.uniformCount, 27);
    expect(XushiDockUniforms.uniformNames, hasLength(27));
    expect(XushiDockUniforms.uniformNames.first, 'uSize.x');
    expect(XushiDockUniforms.uniformNames[2], 'uRadius');
    expect(XushiDockUniforms.uniformNames[6], 'uTintAlpha');
    expect(XushiDockUniforms.uniformNames[7], 'uRefraction');
    expect(XushiDockUniforms.uniformNames[9], 'uDispersion');
    expect(XushiDockUniforms.uniformNames[10], 'uHaze');
    expect(XushiDockUniforms.uniformNames[12], 'uSaturation');
    expect(XushiDockUniforms.uniformNames[14], 'uContrast');
    expect(XushiDockUniforms.uniformNames[19], 'uHairlineSide');
    expect(XushiDockUniforms.uniformNames.last, 'uLift');
    expect(XushiDockUniforms.uniformNames.toSet(),
        hasLength(XushiDockUniforms.uniformNames.length),
        reason: 'no uniform may be written twice');
  });

  test('lens-content uniform names match dock_lens_content.frag', () {
    // 9 floats: uBrightness was added so the dark 1.33 actually
    // reaches the shader (fix record F).
    expect(XushiDockLensContentUniforms.uniformCount, 9);
    expect(XushiDockLensContentUniforms.uniformNames, [
      'uSize.x',
      'uSize.y',
      'uRadius',
      'uRefraction',
      'uBevel',
      'uDispersion',
      'uRimBlur',
      'uBrightness',
      'uLift',
    ]);
  });

  test('light and dark tables carry the section-A values', () {
    final light = DockGlassUniformTable.light(ThemeData.light().colorScheme);
    final dark = DockGlassUniformTable.dark(ThemeData.dark().colorScheme);
    expect(light.lensRefraction, -4.3);
    expect(light.lensBevel, 5.5);
    expect(light.lensDispersion, 6.5);
    expect(light.lensContentRefraction, 14.0);
    expect(light.lensContentBevel, 11.2);
    expect(light.lensContentDispersion, 3.6);
    expect(light.haze, 0.72);
    expect(light.hazeBlur, 15.6);
    expect(dark.lensBrightness, 1.33);
    expect(dark.lensContentBrightness, 1.33);
    expect(light.pillTintAlpha, closeTo(0.58, 0.01));
    expect(dark.pillTintAlpha, 0.48);
    // Lens recipe (fix record A): transparent tint, saturation 1,
    // contrast 0, hairline 0.42 — the pill values above must never
    // be written into the lens shader.
    expect(light.lensTintAlpha, 0.0);
    expect(light.lensTint.a, 0.0);
    expect(light.lensSaturation, 1.0);
    expect(light.lensContrast, 0.0);
    expect(light.lensHairline, 0.42);
    expect(light.lensHairlineSide, 0.42);
  });

  test('scale(t): optics scale linearly, saturation/brightness ease from 1',
      () {
    // At t = 0 the glass is bare air: everything refractive is 0,
    // saturation and brightness are 1.
    expect(XushiDockUniforms.scaled(6.5, 0), 0);
    expect(XushiDockUniforms.scaled(0.72, 0), 0);
    expect(XushiDockUniforms.scaledFromOne(2.1, 0), 1);
    expect(XushiDockUniforms.scaledFromOne(1.33, 0), 1);
    // At t = 1 the full values are in force.
    expect(XushiDockUniforms.scaled(6.5, 1), 6.5);
    expect(XushiDockUniforms.scaledFromOne(2.1, 1), 2.1);
    // Halfway: linear optics at half, saturation/brightness halfway
    // from 1.
    expect(XushiDockUniforms.scaled(6.5, 0.5), 3.25);
    expect(XushiDockUniforms.scaledFromOne(2.1, 0.5), closeTo(1.55, 1e-9));
    expect(XushiDockUniforms.scaledFromOne(1.33, 0.5), closeTo(1.165, 1e-9));
  });

  test('dockPillOptics carries the pill recipe (fix record B)', () {
    final standard =
        DockGlassMapping.dockPillOptics(XushiGlassLevel.standard);
    expect(standard.chromatic, 0);
    expect(standard.refractionAmount, 0);
    expect(standard.refractionHeight, 0);
    expect(standard.blurSigma, GlassTokens.dockHazeBlur);
    expect(standard.saturation, 2.1);
    final ultra =
        DockGlassMapping.dockPillOptics(XushiGlassLevel.ultra);
    expect(ultra.chromatic, 0);
    expect(ultra.refractionAmount, GlassTokens.dockRefractionAmount);
    expect(ultra.saturation, 2.1);
    final ultraDark = DockGlassMapping.dockPillOptics(
      XushiGlassLevel.ultra,
      brightness: Brightness.dark,
    );
    expect(ultraDark.saturation, 1.925);
  });

  test('shader constants match section A.12', () {
    expect(GlassTokens.dockShaderLineWidth, 0.67);
    expect(GlassTokens.dockShaderLineCap, 0.298);
    expect(GlassTokens.dockShaderPartReach, 10.0);
    expect(GlassTokens.dockShaderPartHold, 7.0);
    expect(GlassTokens.dockShaderRimTail, 4.5);
    expect(GlassTokens.dockShaderEndShadeReach, 3.0);
    // Frost taps state what the shader implements (fixed 16-tap
    // Vogel disk), not the spec §A.12 per-sigma maximum of 64
    // (fix record K). The unused spec constants (corner gap,
    // steady frost, golden angle, frost reach) were deleted.
    expect(GlassTokens.dockShaderFrostTaps, 16);
  });
}
