import 'package:flutter/material.dart';

/// Shared logical-pixel layout values for module pages. Colors and typography
/// continue to come from ThemeData so all existing theme settings still apply.
abstract final class LayoutTokens {
  static const pageInset = 16.0;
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
  static const sectionGap = 28.0;
  static const controlMinHeight = 52.0;
  static const headingInlineMinWidth = 320.0;
  static const headingInlineMaxTextSize = 40.0;

  static const emptyStateMaxWidth = 360.0;
  static const emptyStateVerticalInset = 36.0;
  static const emptyStateIconSize = 40.0;

  static const cardRadius = 12.0;
  static const cardInset = 16.0;
  static const featuredCardRadius = 16.0;
  static const featuredCardInset = 20.0;
  static const wideMetricMinWidth = 480.0;

  static const timerDiameter = 280.0;
  static const timerStrokeWidth = 8.0;
}

/// Shared glass values for the liquid-glass Dock, the lab page,
/// hero cards and theme-center diagnostics.
///
/// The Dock refracts through fluid_glass DrawBackdrop primitives
/// (Kyant recipe: vibrancy -> blur -> SDF lens). Its optical
/// parameters live in DockLiquidStyle; the tokens here are the
/// motion/glow/shadow values shared with the rest of the app.
abstract final class GlassTokens {
  /// Package/lab glass refraction band (logical px).
  static const glassRefractionHeight = 44.0;

  /// Package/lab glass refraction amount (negative bends outward).
  static const glassRefractionAmount = -56.0;

  /// Edge highlight of a package/lab glass surface.
  static const glassHighlightStroke = 2.5;
  static const glassHighlightAlpha = 0.85;

  /// Accent tint alpha over a package/lab glass backdrop.
  static const glassTintAlpha = 0.30;

  /// Cover alpha of a package/lab glass surface.
  static const coverAlphaLight = 0.45;
  static const coverAlphaDark = 0.68;

  /// Inner backdrop blur for package/lab glass surfaces.
  static const ultraBlurSigma = 6.0;
  static const standardBlurSigma = 18.0;

  /// Page wash alphas behind module pages.
  static const pageWashTopAlphaLight = 0.10;
  static const pageWashMidAlphaLight = 0.05;
  static const pageWashBottomAlphaLight = 0.20;
  static const pageWashTopAlphaDark = 0.14;
  static const pageWashMidAlphaDark = 0.08;
  static const pageWashBottomAlphaDark = 0.26;

  // ── Liquid-glass Dock ─────────────────────────────────────────────
  /// Touch glow is a soft radial light, strongest at Ultra. It is a
  /// painted highlight only; it never samples or bends the backdrop.
  static const dockGlowReach = 112.0;
  static const dockGlowPeakStandard = 0.10;
  static const dockGlowPeakUltra = 0.18;

  /// Lens deformation while dragging: visible while moving, calm at
  /// rest.
  static const dockJellyStiffness = 180.0;
  static const dockJellyRatio = 0.72;
  static const dockJellyMaxStretch = 0.14;
  static const dockJellyMaxCompression = -0.10;
  static const dockJellyAspect = 1.25;
  static const dockJellySettleTolerance = 0.003;
  static const dockLensGrowth = 4.0;

  /// Dock shadows. Dark mode needs stronger separation, not weaker.
  static List<BoxShadow> dockShadows(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.42 : 0.16),
        blurRadius: 28,
        offset: const Offset(0, 10),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.28 : 0.08),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];
  }
}

/// Dock geometry, measured against the user's reference bar: a 62-high
/// capsule inset 16 from the screen edges and 14 above the bottom
/// inset, the selected cell expanded so the selection pill is a wide
/// oval (about 2.2:1) instead of a near-circle, pill inset 4 inside
/// its cell, 24px glyph over an 11px label.
abstract final class DockTokens {
  static const height = 62.0;
  static const sideMargin = 16.0;
  static const bottomMargin = 14.0;
  static const pillInset = 4.0;

  /// Width weight of the selected cell relative to an unselected one.
  static const selectedCellWeight = 1.42;
  static const iconSize = 24.0;
  static const labelSize = 11.0;
  static const glyphGap = 2.0;

  /// Layout expansion animation when the committed selection changes.
  static const layoutDuration = Duration(milliseconds: 300);
}
