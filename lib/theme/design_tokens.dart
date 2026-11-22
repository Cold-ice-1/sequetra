import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Shared logical-pixel layout values for module pages. Colors and typography
/// continue to come from ThemeData so all existing theme settings still apply.
abstract final class LayoutTokens {
  static const pageInset = 20.0;
  static const pageTopInset = 8.0;
  static const pageBottomInset = 24.0;

  /// Bottom clearance a scrolling module page reserves so its last item
  /// can scroll fully above the floating Dock (Dock height 64 + 28 gap).
  /// The shell no longer reserves this inset: content slides under the
  /// floating Dock, and the clearance lives in the scrollable instead
  /// (see ModulePage).
  static const floatingDockClearance = 92.0;
  static const pageContentMaxWidth = 720.0;

  static const compactGap = 6.0;
  static const relatedGap = 12.0;
  static const actionGap = 16.0;
  static const sectionGap = 24.0;
  static const controlMinHeight = 52.0;
  static const headingInlineMinWidth = 320.0;
  static const headingInlineMaxTextSize = 40.0;

  static const emptyStateMaxWidth = 360.0;
  static const emptyStateVerticalInset = 36.0;
  static const emptyStateIconSize = 40.0;

  static const cardRadius = 20.0;
  static const cardInset = 16.0;
  static const featuredCardRadius = 24.0;
  static const featuredCardInset = 20.0;
  static const wideMetricMinWidth = 480.0;

  static const timerDiameter = 280.0;
  static const timerStrokeWidth = 8.0;
}

/// Glass optics shared by the Dock, the lab page, the hero cards and
/// the theme-center diagnostics. One source of truth: the literals
/// that used to be copied between glass_adapter.dart, the lab page
/// and the theme center live here, so a later strengthening changes
/// one place instead of drifting across three.
///
/// FlClash values below are parameter numbers from the read-code report
/// (sequetra-redesign/flclash-research/code-study.md); they are facts
/// about the reference behaviour, not copied source. See spec §A/§D.
abstract final class GlassTokens {
  /// Ultra refraction band (logical px): the bending zone at the edge
  /// of a glass surface.
  static const dockRefractionHeight = 44.0;

  /// Ultra refraction amount (negative bends outward).
  static const dockRefractionAmount = -56.0;

  /// Edge highlight of a glass surface.
  static const dockHighlightStroke = 2.5;
  static const dockHighlightAlpha = 0.85;

  /// Accent tint alpha over the refracted backdrop.
  static const glassTintAlpha = 0.30;

  /// Cover alpha of the glass surface itself (theme surface container).
  static const coverAlphaLight = 0.45;
  static const coverAlphaDark = 0.68;

  /// Inner backdrop blur. Ultra keeps 6: stronger blur washes the
  /// 12px stripe detail the Dock visibility test measures, and on a
  /// flat solid background any blur value renders identically — the
  /// rim, tint, shadow and refraction band carry the visibility, not
  /// the blur. Standard keeps 18 (frosted).
  static const ultraBlurSigma = 6.0;
  static const standardBlurSigma = 18.0;

  /// Page wash: seed-color atmosphere behind the module pages, so the
  /// glass surfaces sample a tinted backdrop instead of a flat slab.
  /// Light theme reads with a faint veil; dark needs a touch more to
  /// register on the dark surface.
  static const pageWashTopAlphaLight = 0.08;
  static const pageWashBottomAlphaLight = 0.03;
  static const pageWashTopAlphaDark = 0.12;
  static const pageWashBottomAlphaDark = 0.04;

  // ── Dock chassis (FlClash-style, kept from 0.3.6) ──────────────────
  //
  /// Flat HCT chassis under the selected tab. Secondary hue/chroma
  /// from the scheme, light tone 90 / dark tone 4, alpha 0.85
  /// (code-study §3.2). Flat — never a gradient: a gradient chassis
  /// is the instant knockoff tell.
  static const dockChassisToneLight = 90.0;
  static const dockChassisToneDark = 4.0;
  static const dockChassisAlpha = 0.85;

  /// Dark saturation for the Dock glass (FlClash pill dark saturation);
  /// the library's ios27 dark preset ships 1.4.
  static const dockDarkSaturation = 1.925;

  /// Flat chassis color for [scheme]: secondary hue/chroma at the
  /// brightness-appropriate tone, alpha 0.85.
  static Color dockChassisColor(ColorScheme scheme) {
    final seed = Hct.fromInt(scheme.secondary.toARGB32());
    final tone = scheme.brightness == Brightness.dark
        ? dockChassisToneDark
        : dockChassisToneLight;
    return Color(Hct.from(seed.hue, seed.chroma, tone).toInt())
        .withValues(alpha: dockChassisAlpha);
  }

  // ── Custom Dock: pill (spec §A.1 / §D) ────────────────────────────
  /// Pill tint, light (alpha ~0.58). Dark tint is computed, not a
  /// constant: card colour +7 HCT tones, alpha 0.48 (see
  /// [dockDarkTint]).
  static const dockPillTintLight = Color(0x93F4F4F4);
  static const dockPillTintAlphaDark = 0.48;
  static const dockPillSaturationLight = 2.1;
  static const dockPillSaturationDark = 1.925;
  static const dockPillContrastLight = 0.4;
  static const dockPillContrastDark = -0.4;
  static const dockPillRimLight = 0.6;
  static const dockPillRimDark = 0.35;
  static const dockPillHairlineLight = 0.35;
  static const dockPillHairlineDark = 0.0;
  static const dockPillHairlineSideLight = 0.35;
  static const dockPillHairlineSideDark = 0.0;

  /// Dark pill tint: `surfaceContainer` shifted +7 HCT tones
  /// (spec §D rule 11), alpha [dockPillTintAlphaDark].
  static Color dockDarkTint(ColorScheme scheme) {
    final base = Hct.fromInt(scheme.surfaceContainer.toARGB32());
    final shifted =
        Hct.from(base.hue, base.chroma, (base.tone + 7).clamp(0, 100));
    return Color(shifted.toInt())
        .withValues(alpha: dockPillTintAlphaDark);
  }

  // ── Custom Dock: lens (spec §A.2) ─────────────────────────────────
  static const dockLensRefraction = -4.3;
  static const dockLensBevel = 5.5;
  static const dockLensDispersion = 6.5;
  static const dockLensRimBlur = 1.5;
  static const dockLensEndShade = 0.045;
  static const dockLensHairline = 0.42;
  static const dockLensRimWidth = 1.1;
  static const dockLensRimLight = 0.6;
  static const dockLensRimDark = 0.3;
  static const dockLensBrightnessDark = 1.33;
  static const dockLensGrowth = 8.0;
  static const dockLensMinWidth = 84.0;
  static const dockLensShadowAlpha = 0.055;

  /// Lens tint is transparent (spec §A.2) — the lens bends the
  /// backdrop, it does not grey it. The pill tint must never be fed
  /// to the lens shader (see IMPLEMENTATION_NOTES.md, fix record A).
  static const dockLensTintAlpha = 0.0;

  /// Lens saturation is 1 (spec §A.2) — the 2.1 pill saturation
  /// belongs to the pill only.
  static const dockLensSaturation = 1.0;

  /// No lens contrast value is given in the report (spec §A.2:
  /// "未在报告中找到 lens 专属值"), so the lens takes 0: no
  /// glow-clash thickening on the transparent lens.
  static const dockLensContrast = 0.0;

  // ── Custom Dock: lens content (spec §A.3) ─────────────────────────
  static const dockLensContentRefraction = 14.0;
  static const dockLensContentBevel = 11.2;
  static const dockLensContentDispersion = 3.6;
  static const dockLensContentRimBlur = 2.5;
  static const dockLensContentBrightnessDark = 1.33;

  /// Lens-content magnification: 1 + 0.16 * lift.
  static const dockLensMagnify = 0.16;

  // ── Custom Dock: haze (spec §A.1/§B.4) ───────────────────────────
  static const dockHaze = 0.72;
  static const dockHazeBlur = 15.6;

  // ── Custom Dock: touch glow (spec §A.7) ──────────────────────────
  static const dockGlowReach = 28.0;
  static const dockGlowSpread = 3.0;
  static const dockGlowPeak = 0.06;
  static const dockGlowWash = 0.7;

  // ── Custom Dock: springs (spec §A.8) ─────────────────────────────
  /// Follow spring: stiffness 1024, ratio 0.9 — near-critically
  /// damped, the lens barely lags the finger.
  static const dockFollowStiffness = 1024.0;
  static const dockFollowRatio = 0.9;
  static const dockPressStiffness = 311.0;
  static const dockPressRatio = 0.593;
  static const dockJellyStiffness = 100.0;
  static const dockJellyRatio = 0.4;
  static const dockTrackDurationMs = 120;
  static const dockLiftDurationMs = 250;
  static const dockTravelDurationMs = 400;
  static const dockTravelBounce = 0.15;
  static const dockSettleDurationMs = 500;
  static const dockSettleBounce = 0.32;
  static const dockHoverDurationMs = 260;
  static const dockHoverBounce = 0.18;
  static const dockFadeDurationMs = 200;
  static const dockGlowInDurationMs = 100;
  static const dockGlowOutDurationMs = 500;

  // ── Custom Dock: jelly (spec §A.9) ───────────────────────────────
  static const dockJellyMaxStretch = 0.20;
  static const dockJellyMaxCompression = -0.15;
  static const dockJellyAspect = 1.4;
  static const dockJellySettleTolerance = 0.003;

  // ── Custom Dock: lift discipline (spec §A.10) ────────────────────
  static const dockLiftMinForDrop = 0.975;
  static const dockLiftMaxDistanceForDrop = 0.04;

  // ── Custom Dock: shadows (spec §A.5) ────────────────────────────
  /// Dock shadows, light. Dark multiplies both alphas by 3.0.
  static List<BoxShadow> dockShadows(Brightness brightness) {
    final factor = brightness == Brightness.dark ? 3.0 : 1.0;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.08 * factor),
        blurRadius: 24,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.04 * factor),
        blurRadius: 3,
        offset: const Offset(0, 1),
      ),
    ];
  }

  static const dockLensShadowAlphaBase = 0.055;

  /// Lens shadow alpha for a given lift (dark x3).
  static double dockLensShadowAlpha(double lift, Brightness brightness) {
    final factor = brightness == Brightness.dark ? 3.0 : 1.0;
    return dockLensShadowAlphaBase * lift * factor;
  }

  // ── Custom Dock: shader constants (spec §A.12) ───────────────────
  // Only the constants the .frag files actually use are kept here.
  // kCornerGap / kSteadyFrost / kGoldenAngle / kFrostReach were
  // spec §A.12 values with no consumer (superellipse geometry and
  // steady-frost hold are disclosed non-implementations, and the
  // Vogel golden angle lives as a literal in dock_glass.frag), so
  // they were deleted rather than left to mislead (fix record K).
  static const dockShaderLineWidth = 0.67;
  static const dockShaderLineCap = 0.298;
  static const dockShaderEndShadeReach = 3.0;
  static const dockShaderPartReach = 10.0;
  static const dockShaderPartHold = 7.0;
  static const dockShaderRimTail = 4.5;

  /// Frost taps actually implemented: dock_glass.frag runs a fixed
  /// 16-tap Vogel disk. Spec §A.12's 64 is the per-sigma maximum
  /// (16/32/64 by sigma), which the shader does not implement — the
  /// token now states what the shader does, not the spec maximum.
  static const dockShaderFrostTaps = 16;
}

/// One uniform table per brightness for the custom Dock shader
/// (spec §D rule 12: one program, two tables — brightness switches
/// the table, never branches the shader).
@immutable
class DockGlassUniformTable {
  const DockGlassUniformTable({
    required this.brightness,
    required this.pillTint,
    required this.pillTintAlpha,
    required this.pillSaturation,
    required this.pillContrast,
    required this.pillRim,
    required this.pillHairline,
    required this.pillHairlineSide,
    required this.lensRim,
    required this.lensBrightness,
    required this.lensContentBrightness,
    required this.shadowAlphaFactor,
    required this.shineStrength,
  });

  factory DockGlassUniformTable.light(ColorScheme scheme) {
    return DockGlassUniformTable(
      brightness: Brightness.light,
      pillTint: GlassTokens.dockPillTintLight,
      pillTintAlpha: GlassTokens.dockPillTintLight.a,
      pillSaturation: GlassTokens.dockPillSaturationLight,
      pillContrast: GlassTokens.dockPillContrastLight,
      pillRim: GlassTokens.dockPillRimLight,
      pillHairline: GlassTokens.dockPillHairlineLight,
      pillHairlineSide: GlassTokens.dockPillHairlineSideLight,
      lensRim: GlassTokens.dockLensRimLight,
      lensBrightness: 1.0,
      lensContentBrightness: 1.0,
      shadowAlphaFactor: 1.0,
      shineStrength: 0.16,
    );
  }

  factory DockGlassUniformTable.dark(ColorScheme scheme) {
    return DockGlassUniformTable(
      brightness: Brightness.dark,
      pillTint: GlassTokens.dockDarkTint(scheme),
      pillTintAlpha: GlassTokens.dockPillTintAlphaDark,
      pillSaturation: GlassTokens.dockPillSaturationDark,
      pillContrast: GlassTokens.dockPillContrastDark,
      pillRim: GlassTokens.dockPillRimDark,
      pillHairline: GlassTokens.dockPillHairlineDark,
      pillHairlineSide: GlassTokens.dockPillHairlineSideDark,
      lensRim: GlassTokens.dockLensRimDark,
      lensBrightness: GlassTokens.dockLensBrightnessDark,
      lensContentBrightness: GlassTokens.dockLensContentBrightnessDark,
      shadowAlphaFactor: 3.0,
      shineStrength: 0.22,
    );
  }

  static DockGlassUniformTable forBrightness(
      Brightness brightness, ColorScheme scheme) {
    return brightness == Brightness.dark
        ? DockGlassUniformTable.dark(scheme)
        : DockGlassUniformTable.light(scheme);
  }

  final Brightness brightness;
  final Color pillTint;
  final double pillTintAlpha;
  final double pillSaturation;
  final double pillContrast;
  final double pillRim;
  final double pillHairline;
  final double pillHairlineSide;
  final double lensRim;
  final double lensBrightness;
  final double lensContentBrightness;
  final double shadowAlphaFactor;
  final double shineStrength;

  // Shared (brightness-independent) optics, kept here so the shader
  // writer and the tests read the same numbers.
  //
  // Lens optics (spec §A.2) are deliberately separate from the pill
  // fields above: the lens shader is fed ONLY these lens values
  // (transparent tint, saturation 1, contrast 0, hairline 0.42).
  // The pill fields (pillTint / pillSaturation / pillContrast /
  // pillHairline) belong to the pill recipe — DockGlassPill via
  // DockGlassMapping.dockPillOptics, the standard/frost fallback,
  // and the theme-center diagnostics — and must never be written
  // into the lens shader (fix record A).
  Color get lensTint => const Color(0x00000000);
  double get lensTintAlpha => GlassTokens.dockLensTintAlpha;
  double get lensSaturation => GlassTokens.dockLensSaturation;
  double get lensContrast => GlassTokens.dockLensContrast;
  double get lensHairline => GlassTokens.dockLensHairline;

  /// Lens side line: no lens-specific value in the report, so it
  /// defaults to the hairline itself (spec §A.2, hairlineSide).
  double get lensHairlineSide => GlassTokens.dockLensHairline;
  double get lensRefraction => GlassTokens.dockLensRefraction;
  double get lensBevel => GlassTokens.dockLensBevel;
  double get lensDispersion => GlassTokens.dockLensDispersion;
  double get lensContentRefraction =>
      GlassTokens.dockLensContentRefraction;
  double get lensContentBevel => GlassTokens.dockLensContentBevel;
  double get lensContentDispersion =>
      GlassTokens.dockLensContentDispersion;
  double get haze => GlassTokens.dockHaze;
  double get hazeBlur => GlassTokens.dockHazeBlur;
}
