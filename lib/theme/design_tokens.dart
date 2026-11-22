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

  // ── Dock chassis (liquid_glass_widgets, FlClash-style) ──────────────
  //
  /// Flat HCT chassis under the selected tab: the Dock's
  /// `indicatorColor`. Secondary hue/chroma from the scheme, light
  /// tone 90 / dark tone 4, alpha 0.85 (code-study.md §3.2). Flat —
  /// never a gradient: a gradient chassis is the instant knockoff tell.
  static const dockChassisToneLight = 90.0;
  static const dockChassisToneDark = 4.0;
  static const dockChassisAlpha = 0.85;

  /// Indicator-lens dispersion on the library's scale. FlClash's lens
  /// edge dispersion is 6.5 and its lens-content dispersion 3.6 on its
  /// own scale; the library scale differs, so 0.5 is a starting value
  /// to tune on a real device.
  static const dockIndicatorChromaticAberration = 0.5;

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
}

