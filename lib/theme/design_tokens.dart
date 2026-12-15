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
  static const sectionGap = 24.0;
  static const controlMinHeight = 48.0;
  static const headingInlineMinWidth = 320.0;
  static const headingInlineMaxTextSize = 40.0;

  static const emptyStateMaxWidth = 360.0;
  static const emptyStateVerticalInset = 20.0;
  static const emptyStateIconSize = 32.0;

  static const cardRadius = 20.0;
  static const cardInset = 16.0;
  static const featuredCardRadius = 24.0;
  static const featuredCardInset = 16.0;
  static const wideMetricMinWidth = 480.0;

  /// Wide-screen breakpoint: content stays a readable column but
  /// headings/heroes reorganise into two zones instead of stretching.
  static const wideBreakpoint = 840.0;
  static const wideContentMaxWidth = 760.0;

  static const timerDiameter = 300.0;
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
  static const dockGlowPeakStandard = 0.06;
  static const dockGlowPeakUltra = 0.10;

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
/// Unified liquid material tokens (design-system pass, 0.4.4).
///
/// One material language for every glass-adjacent surface, aligned
/// with the reference Liquid Glass design system the user pointed
/// at (liquidglass.onemorethink.dev/docs): featured cards are a
/// high-tint frost (white 0.85 light / deep grey 0.62 dark, frost
/// blur ~3 where a real blur is affordable), light surfaces separate
/// by shadow instead of a stroke, dark surfaces carry a brighter
/// rim line, and radii stay concentric (inner = outer - inset).
/// Long-form grouped surfaces keep a higher dark alpha than the
/// featured card: the reference card is for one or two small cards,
/// never long text, and readability wins there.
///
/// Perf contract (0.4.3 guardrails, unchanged): these tokens drive
/// cheap translucent material only. True backdrop refraction stays
/// reserved for the top bar, Dock panel and Dock pill; nothing here
/// adds a backdrop sample, and every animation below is a spring
/// that stops completely at rest.
abstract final class LiquidMaterialTokens {
  /// Featured-card tint alpha (reference Card values).
  static const featuredTintAlphaLight = 0.85;
  static const featuredTintAlphaDark = 0.62;

  /// Long-form grouped surface alpha: light matches the card,
  /// dark stays more opaque so body text remains readable.
  static const groupedAlphaLight = 0.94;
  static const groupedAlphaDark = 0.88;

  /// Frost blur of the reference card. Only the three true
  /// refraction surfaces blur a backdrop (inside their existing
  /// budgets); cheap surfaces fake frost with the gradient below.
  static const frostBlur = 3.0;

  /// Rim: light surfaces have no stroke (shadow separates them);
  /// dark surfaces get a bright rim line.
  static const rimAlphaLight = 0.0;
  static const rimAlphaDark = 0.22;
  static const rimWidth = 0.7;

  /// Top highlight strength of the cheap material gradient.
  static const highlightAlphaLight = 0.35;
  static const highlightAlphaDark = 0.10;

  /// Static rim light painted on cheap material (no backdrop
  /// sample): a bright top edge and a faint bottom shade are what
  /// make the surface read as glass at rest.
  static const topRimAlphaLight = 0.55;
  static const topRimAlphaDark = 0.38;
  static const bottomShadeAlphaLight = 0.07;
  static const bottomShadeAlphaDark = 0.20;

  /// Sheet morph entrance: the sheet grows from the bottom edge
  /// (scale + rise, spring-settled), cheap transform only.
  static const sheetMorphFromScale = 0.92;
  static const sheetMorphRise = 40.0;

  /// Press swell: controls grow under the pointer and spring back.
  static const pressSwellScale = 0.045;
  static const pressHighlightAlpha = 0.20;

  /// Switch knob swell while crossing (cheap clear-glass fake:
  /// scale + translucency + rim, settling back to solid white).
  static const knobSwellScale = 0.38;
  static const knobTransitAlpha = 0.55;

  /// Concentric inner radius for a surface inset inside another.
  static double concentricRadius(double outer, double inset) =>
      (outer - inset).clamp(0.0, outer);

  static List<BoxShadow> cardShadows(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.30 : 0.08),
        blurRadius: dark ? 18 : 16,
        offset: const Offset(0, 6),
      ),
    ];
  }
}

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

/// iOS 27 blue-white-grey palette — the ONLY colour family the scheme
/// may use. Seed / wallpaper dynamic colour / colour-style inputs are
/// accepted for settings compatibility but never reach the scheme, so
/// no grey-purple dynamic tint can leak into surfaces or glass.
abstract final class ApplePalette {
  static const primaryLight = Color(0xFF007AFF); // systemBlue
  static const primaryDark = Color(0xFF0A84FF); // systemBlue (dark)
  static const primaryContainerLight = Color(0xFFE8F2FF);
  static const primaryContainerDark = Color(0xFF12365E);
  static const onPrimaryContainerLight = Color(0xFF0057B8);
  static const onPrimaryContainerDark = Color(0xFFD6E8FF);

  /// Neutral blue-grey secondary / tertiary (never hue-shifted).
  static const secondaryLight = Color(0xFF5B6B7C);
  static const secondaryDark = Color(0xFF9FB0C1);
  static const secondaryContainerLight = Color(0xFFE5EAF0);
  static const secondaryContainerDark = Color(0xFF2C3947);
  static const tertiaryLight = Color(0xFF6E7F8D);
  static const tertiaryDark = Color(0xFFA8B8C6);
  static const tertiaryContainerLight = Color(0xFFEAF0F5);
  static const tertiaryContainerDark = Color(0xFF2E3B47);

  static Color primary(Brightness b) =>
      b == Brightness.dark ? primaryDark : primaryLight;
  static Color primaryContainer(Brightness b) =>
      b == Brightness.dark ? primaryContainerDark : primaryContainerLight;
}

/// Apple control metrics shared by ThemeData component themes and the
/// custom controls in lib/ui/controls.dart, so stock and custom
/// controls are one language: blue capsule buttons, segmented control
/// with a white sliding thumb, round check, pill stepper.
abstract final class AppleControlTokens {
  static const capsuleRadius = 999.0;
  static const buttonHeight = 48.0;
  static const buttonPaddingH = 20.0;
  static const segmentedHeight = 38.0;
  static const segmentedRadius = 10.0;
  static const segmentedThumbRadius = 8.0; // concentric: 10 - 2 inset
  static const segmentedInset = 2.0;
  static const checkSize = 24.0;
  static const stepperHeight = 36.0;
  static const stepperWidth = 104.0;
  static const sliderDuration = Duration(milliseconds: 280);
}

/// 1.2.8 global Design Token baseline (user-approved spec):
/// one scale for every page instead of per-page values.
abstract final class DesignTokens {
  static const pageTitleSize = 33.0; // 32-34
  static const sectionTitleSize = 19.0; // 18-20
  static const bodySize = 15.5; // 15-16
  static const captionSize = 13.0; // 12-14
  static const pageMargin = 16.0;
  static const moduleGap = 20.0; // 16-24
  static const cardInset = 16.0;
  static const cardRadius = 22.0; // 20-24
  static const buttonHeight = 46.0; // 44-48
  static const primaryButtonHeight = 50.0; // 48-52
  static const minTouch = 48.0;
  static const dockHeight = 62.0; // 60-64
  static const segmentedHeight = 38.0; // 36-40
}
