import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/physics.dart';

import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';

/// Global liquid-glass plumbing.
///
/// Apple HIG puts Liquid Glass on the functional layer that floats
/// above content — tab bars, toolbars, buttons, sheets — never on the
/// content itself, and the material only reads when there is colour
/// and luminance variation behind it to refract. Sequetra therefore
/// has exactly one captured backdrop for the whole shell:
///
/// * [LiquidBackdropBundle.field] captures the animated colour field
///   ([LiquidBackground]) so in-page controls can refract it;
/// * [LiquidBackdropBundle.content] captures the scrolling pages so
///   the Dock, top bar and sheets refract real content sliding
///   underneath, combined over the field.
///
/// Every glass element samples one of these through
/// [LiquidGlassScope]; no element invents its own backdrop, and glass
/// is never stacked on glass (elements on a glass surface use tint
/// fills). At [XushiGlassLevel.none] nothing here mounts a backdrop
/// element: surfaces are clean solid fills and the background is the
/// plain grouped surface.
class LiquidBackdropBundle {
  LiquidBackdropBundle() : field = LayerBackdrop(), content = LayerBackdrop();

  /// Captured colour field (background only).
  final LayerBackdrop field;

  /// Captured scrolling page content (transparent where empty).
  final LayerBackdrop content;

  Backdrop? _combined;

  /// Field + content: what floating chrome (Dock, top bar, sheet)
  /// refracts.
  Backdrop get combined => _combined ??= CombinedBackdrop.of(field, content);

  void dispose() {
    field.dispose();
    content.dispose();
  }
}

/// Carries the shell's backdrop bundle and glass level to every
/// control, including routes above the Navigator (dialogs, editor
/// sheets) when provided at the app root.
class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({
    super.key,
    required this.backdrops,
    required this.level,
    required super.child,
  });

  final LiquidBackdropBundle backdrops;
  final XushiGlassLevel level;

  static LiquidGlassScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassScope>();

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) =>
      backdrops != oldWidget.backdrops || level != oldWidget.level;
}

/// Resolved optics for one global glass element, by level. Values
/// follow the Kyant catalog recipes minus colour effects: blur +
/// lens only, chromatic aberration off at every level.
@immutable
class LiquidGlassStyle {
  const LiquidGlassStyle({
    required this.level,
    required this.blur,
    required this.lensHeight,
    required this.lensAmount,
    required this.chromaticAberration,
    required this.surfaceColor,
  });

  factory LiquidGlassStyle.resolve({
    required XushiGlassLevel level,
    required ColorScheme scheme,
    required bool prominent,
    Color? tint,
    bool highContrast = false,
  }) {
    final dark = scheme.brightness == Brightness.dark;
    if (level == XushiGlassLevel.none) {
      return LiquidGlassStyle(
        level: level,
        blur: 0,
        lensHeight: 0,
        lensAmount: 0,
        chromaticAberration: false,
        surfaceColor: tint ?? scheme.surfaceContainerLow,
      );
    }
    final ultra = level == XushiGlassLevel.ultra;
    final base =
        tint ?? (dark ? const Color(0xFF1C1C1E) : const Color(0xFFF9F9FB));
    // Prominent surfaces (sheets/bars) float over real text: keep
    // them near-opaque so underlying content never reads through
    // (dark sheets at 0.62 showed overlapping text). In-page glass
    // keeps the lighter alpha.
    var alpha = prominent ? (dark ? 0.92 : 0.94) : (ultra ? 0.55 : 0.68);
    if (highContrast) alpha = math.min(alpha + 0.22, 0.94);
    return LiquidGlassStyle(
      level: level,
      blur: prominent ? (ultra ? 5 : 4) : (ultra ? 2 : 2),
      lensHeight: prominent ? (ultra ? 16 : 10) : (ultra ? 12 : 8),
      lensAmount: prominent ? (ultra ? 16 : 10) : (ultra ? 24 : 14),
      chromaticAberration: false,
      surfaceColor: base.withValues(alpha: alpha),
    );
  }

  final XushiGlassLevel level;
  final double blur;
  final double lensHeight;
  final double lensAmount;
  final bool chromaticAberration;
  final Color surfaceColor;

  bool get isGlass => level != XushiGlassLevel.none;
}

/// Shared chrome geometry + material for the two shell bars: the
/// top bar and the navigation Dock are one symmetric pair (iOS 27
/// toolbar / tab bar), so every number that defines how they sit
/// and how their glass reads lives here exactly once. Neither bar
/// may keep a private copy — that drift (top 56 high / 8 from the
/// safe area / blur 10, Dock 62 / 14 / blur 8) is what made the
/// pair look unrelated in both styles.
///
/// Floating: both capsules share [height], [sideMargin],
/// [safeAreaGap] from their safe-area edge, capsule radius
/// (height / 2) and the [ChromeGlassStyle] recipe. Edge （贴边）:
/// both flush to the sides, square corners, no floating shadow,
/// and a hairline on the inner edge only (bottom of the top bar,
/// top of the Dock). The one deliberate asymmetry is the system
/// inset: the edge top bar paints behind the status bar (inset
/// inside the bar), while the edge Dock stays above the gesture
/// inset (inset below it) so its glyphs never sit in the system
/// navigation area.
abstract final class ChromeGlassTokens {
  /// Bar height, both bars (= the Dock's measured reference height).
  static const double height = DockTokens.height;

  /// Floating side margin, both bars.
  static const double sideMargin = DockTokens.sideMargin;

  /// Floating distance from the safe-area edge, both bars
  /// (= the Dock's measured bottom margin).
  static const double safeAreaGap = DockTokens.bottomMargin;

  /// Floating capsule radius at [height]; edge radius is 0.
  static const double capsuleRadius = height / 2;

  /// Corner radius for a bar of [barHeight] at morph value [t]
  /// (1 floating capsule, 0 edge bar). One formula for both bars,
  /// so the style switch morphs corners identically top and bottom.
  static double radiusFor(double barHeight, double t) =>
      barHeight / 2 * t.clamp(0.0, 1.0);

  /// Edge-style hairline on the inner edge, both bars, glass and
  /// solid levels alike.
  static const double hairlineWidth = 0.8;
  static const double hairlineAlpha = 0.8;

  /// Floating outline alpha at glass level none, both bars.
  static const double solidBorderAlpha = 0.65;

  /// Solid-level (no glass) floating shadows, both bars. Lighter
  /// than the old Dock shadows: iOS 27 chrome separates by a soft,
  /// short shadow, not a deep drop. [scale] is the morph value, so
  /// the shadow fades out as the bar expands to the edge.
  static List<BoxShadow> solidShadows(
    Brightness brightness, {
    double scale = 1,
  }) {
    final dark = brightness == Brightness.dark;
    final s = scale.clamp(0.0, 1.0);
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: (dark ? 0.34 : 0.12) * s),
        blurRadius: 24,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: (dark ? 0.22 : 0.06) * s),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];
  }

  // --- Floating top-bar separation (1.2.4) -----------------------
  // The Dock reads as an independent glass block because its
  // glyphs and selection pill fill the capsule. The top bar is
  // mostly empty glass over a near-white field, so at the shared
  // 0.40 surface alpha it dissolved into the background — a
  // transparent film, not a floating bar. The floating top bar
  // therefore keeps the Dock's blur/lens/highlight recipe but
  // separates harder: a more solid surface, a defined outline
  // and an explicit painted shadow. Every value interpolates on
  // the morph value, so the edge bar is byte-identical to 1.2.3.

  /// Floating top-bar surface alpha by level (edge keeps the
  /// shared 0.40 / 0.60). Still translucent — content refracts
  /// through — but solid enough to read as one glass block.
  static const double topFloatingAlphaUltra = 0.74;
  static const double topFloatingAlphaStandard = 0.84;

  /// Floating top-bar glass shadow strength (shared is 0.30).
  static const double topFloatingShadowAlpha = 0.48;

  /// Floating top-bar outline: a full 1px rim, dark on light
  /// surfaces / bright on dark, so the capsule boundary is
  /// unambiguous against the field. Fades out to the edge
  /// hairline on the morph.
  static const double topOutlineWidth = 1.0;
  static const double topOutlineAlphaLight = 0.14;
  static const double topOutlineAlphaDark = 0.22;

  static Color topOutlineColor(Brightness brightness) =>
      brightness == Brightness.dark ? Colors.white : Colors.black;

  static double topOutlineAlpha(Brightness brightness) =>
      brightness == Brightness.dark
      ? topOutlineAlphaDark
      : topOutlineAlphaLight;

  /// Painted shadows under the floating top capsule, stronger
  /// and lower than [solidShadows] so the bar visibly floats
  /// above the page. [scale] is the morph value.
  static List<BoxShadow> topFloatingShadows(
    Brightness brightness, {
    double scale = 1,
  }) {
    final dark = brightness == Brightness.dark;
    final s = scale.clamp(0.0, 1.0);
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: (dark ? 0.45 : 0.16) * s),
        blurRadius: 28,
        offset: const Offset(0, 10),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: (dark ? 0.30 : 0.08) * s),
        blurRadius: 8,
        offset: const Offset(0, 3),
      ),
    ];
  }
}

/// Resolved glass recipe for one shell bar at one level. The top
/// bar and the Dock panel resolve through this single factory, so
/// blur, lens, surface tint, edge highlight, shadow and inner
/// shadow are identical by construction — in floating and edge
/// style alike (edge only zeroes the shadow via the morph value
/// and squares the corners; the glass itself does not change).
///
/// iOS 27 tuning (1.2.3): clearer surface than 1.2.2 (ultra
/// 0.42 -> 0.40, standard 0.68 -> 0.60 for the Dock; the top bar
/// drops from 0.58 / 0.72 to the same values), a stronger edge
/// highlight so the refraction rim reads at rest, and a lighter
/// floating shadow. Blur and lens stay inside the perf budget
/// (blur <= 8, lens <= 20 / 18, no chromatic aberration, no extra
/// backdrop sample): the clarity comes from paint values, not
/// from more backdrop work.
@immutable
class ChromeGlassStyle {
  const ChromeGlassStyle({
    required this.level,
    required this.blur,
    required this.lensHeight,
    required this.lensAmount,
    required this.highlightAlpha,
    required this.shadowAlpha,
    required this.innerShadowRadius,
    required this.innerShadowAlpha,
    required this.surfaceColor,
  });

  factory ChromeGlassStyle.resolve({
    required XushiGlassLevel level,
    required ColorScheme scheme,
    bool highContrast = false,
  }) {
    final dark = scheme.brightness == Brightness.dark;
    if (level == XushiGlassLevel.none) {
      return ChromeGlassStyle(
        level: level,
        blur: 0,
        lensHeight: 0,
        lensAmount: 0,
        highlightAlpha: 0,
        shadowAlpha: 0,
        innerShadowRadius: 0,
        innerShadowAlpha: 0,
        surfaceColor: scheme.surfaceContainer,
      );
    }
    final ultra = level == XushiGlassLevel.ultra;
    // Clear system material: near-neutral base, low alpha, so real
    // content shows through the refraction. High contrast raises
    // opacity for legibility but never disables the refraction.
    var alpha = ultra ? 0.40 : 0.60;
    if (highContrast) alpha = math.min(alpha + 0.20, 0.92);
    final base = dark ? const Color(0xFF1C1C1E) : const Color(0xFFF9F9FB);
    return ChromeGlassStyle(
      level: level,
      blur: ultra ? 8 : 5,
      lensHeight: ultra ? 20 : 12,
      lensAmount: ultra ? 18 : 10,
      // Edge refraction highlight: the bright rim is what reads as
      // liquid glass at rest, so it carries more of the effect
      // than the (now lighter) shadow.
      highlightAlpha: ultra ? 0.80 : 0.62,
      shadowAlpha: 0.30,
      innerShadowRadius: 6,
      innerShadowAlpha: 0.18,
      surfaceColor: base.withValues(alpha: alpha),
    );
  }

  final XushiGlassLevel level;
  final double blur;
  final double lensHeight;
  final double lensAmount;
  final double highlightAlpha;

  /// Floating shadow strength; callers scale it by the morph
  /// value so the edge bar casts none.
  final double shadowAlpha;
  final double innerShadowRadius;
  final double innerShadowAlpha;
  final Color surfaceColor;

  bool get isGlass => level != XushiGlassLevel.none;

  /// This recipe adjusted for the floating top bar at morph
  /// value [t] (1 floating capsule, 0 edge bar). Blur, lens and
  /// inner shadow stay exactly the Dock's; the surface solidifies
  /// toward a brighter base (white / #2C2C2E) at
  /// [ChromeGlassTokens.topFloatingAlphaUltra] /
  /// [ChromeGlassTokens.topFloatingAlphaStandard], the edge
  /// highlight strengthens, and the glass shadow deepens — the
  /// separation cues the mostly-empty top capsule needs to read
  /// as an independent block. At t = 0 this returns the shared
  /// recipe unchanged, so the edge bar does not move.
  ChromeGlassStyle topBarFloating(double t, Brightness brightness) {
    if (!isGlass) return this;
    final m = t.clamp(0.0, 1.0);
    if (m == 0) return this;
    final dark = brightness == Brightness.dark;
    final ultra = level == XushiGlassLevel.ultra;
    final targetAlpha = ultra
        ? ChromeGlassTokens.topFloatingAlphaUltra
        : ChromeGlassTokens.topFloatingAlphaStandard;
    final targetBase = dark ? const Color(0xFF2C2C2E) : const Color(0xFFFFFFFF);
    final base = Color.lerp(surfaceColor.withValues(alpha: 1), targetBase, m)!;
    // High contrast may already exceed the floating target; never
    // make the bar clearer than the resolved recipe.
    final alpha = math.max(
      surfaceColor.a,
      ui.lerpDouble(surfaceColor.a, targetAlpha, m)!,
    );
    return ChromeGlassStyle(
      level: level,
      blur: blur,
      lensHeight: lensHeight,
      lensAmount: lensAmount,
      highlightAlpha: ui.lerpDouble(highlightAlpha, ultra ? 0.95 : 0.80, m)!,
      shadowAlpha: ui.lerpDouble(
        shadowAlpha,
        ChromeGlassTokens.topFloatingShadowAlpha,
        m,
      )!,
      innerShadowRadius: innerShadowRadius,
      innerShadowAlpha: innerShadowAlpha,
      surfaceColor: base.withValues(alpha: alpha),
    );
  }
}

/// One true liquid-glass surface sampling the shared backdrop.
///
/// [prominent] is for bars and sheets (Kyant tab-bar optics);
/// otherwise the Kyant button optics apply. [overContent] samples
/// field + scrolling content (floating chrome); in-page controls
/// sample the colour field only, because they sit inside the captured
/// content layer and glass must not sample itself.
class LiquidGlassPanel extends StatelessWidget {
  const LiquidGlassPanel({
    super.key,
    required this.child,
    this.radius = 20,
    this.capsule = false,
    this.topOnly = false,
    this.prominent = false,
    this.overContent = false,
    this.refract = false,
    this.tint,
  });

  final Widget child;
  final double radius;
  final bool capsule;

  /// Rounded top corners only (bottom sheets).
  final bool topOnly;
  final bool prominent;
  final bool overContent;

  /// True backdrop refraction is reserved for the few large chrome
  /// surfaces (brand bar; the Dock has its own). Small controls and
  /// sheets use the cheap translucent material below: sampling the
  /// backdrop per chip/button/sheet was the 0.4.2 frame cost that
  /// made the whole app stutter, for an effect invisible at that size.
  final bool refract;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scope = LiquidGlassScope.maybeOf(context);
    final level = scope?.level ?? XushiGlassLevel.none;
    final style = LiquidGlassStyle.resolve(
      level: level,
      scheme: scheme,
      prominent: prominent,
      tint: tint,
      highContrast: MediaQuery.highContrastOf(context),
    );
    final borderRadius = topOnly
        ? BorderRadius.vertical(top: Radius.circular(radius))
        : BorderRadius.circular(capsule ? 999 : radius);
    if (!style.isGlass || scope == null || !refract) {
      final cheap = style.isGlass;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: cheap ? null : style.surfaceColor,
          gradient: cheap
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.alphaBlend(
                      Colors.white.withValues(
                        alpha: scheme.brightness == Brightness.dark
                            ? LiquidMaterialTokens.highlightAlphaDark
                            : LiquidMaterialTokens.highlightAlphaLight,
                      ),
                      style.surfaceColor,
                    ),
                    style.surfaceColor,
                  ],
                )
              : null,
          borderRadius: borderRadius,
          // Reference material rule: light surfaces separate by
          // shadow, no stroke; dark surfaces carry a bright rim.
          border: Border.all(
            color: Colors.white.withValues(
              alpha: scheme.brightness == Brightness.dark
                  ? LiquidMaterialTokens.rimAlphaDark
                  : LiquidMaterialTokens.rimAlphaLight,
            ),
            width: LiquidMaterialTokens.rimWidth,
          ),
          boxShadow: cheap
              ? LiquidMaterialTokens.cardShadows(scheme.brightness)
              : null,
        ),
        child: cheap
            ? Stack(
                fit: StackFit.passthrough,
                children: [
                  child,
                  Positioned.fill(
                    child: LiquidRimOverlay(
                      radius: capsule ? 999 : radius,
                      topOnly: topOnly,
                    ),
                  ),
                ],
              )
            : child,
      );
    }
    return DrawBackdrop(
      backdrop: overContent ? scope.backdrops.combined : scope.backdrops.field,
      shape: () => topOnly
          ? UnevenRoundedRectangle.only(topStart: radius, topEnd: radius)
          : capsule
          ? const Capsule()
          : RoundedRectangle(radius),
      // No vibrancy(): colour-neutral refraction, no rainbow fringe.
      effects: (scope2) => scope2
        ..blur(style.blur)
        ..lens(
          style.lensHeight,
          style.lensAmount,
          chromaticAberration: style.chromaticAberration,
        ),
      highlight: () => Highlight.standard.copyWith(
        alpha: level == XushiGlassLevel.ultra ? 0.7 : 0.5,
      ),
      shadow: () => GlassShadow.standard.copyWith(alpha: 0.45),
      innerShadow: () => GlassInnerShadow(radius: 5, alpha: 0.3),
      quality: GlassQuality.liquid,
      onDrawSurface: (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = style.surfaceColor,
        );
      },
      isolateSurface: false,
      child: child,
    );
  }
}

/// Static rim light for cheap material: bright top edge, faint
/// bottom shade, painted once — the at-rest glass cue that costs
/// no backdrop sample and no per-frame work.
class LiquidRimOverlay extends StatelessWidget {
  const LiquidRimOverlay({
    super.key,
    required this.radius,
    this.topOnly = false,
  });

  final double radius;
  final bool topOnly;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: CustomPaint(
        painter: LiquidRimPainter(radius: radius, topOnly: topOnly, dark: dark),
        size: Size.infinite,
      ),
    );
  }
}

class LiquidRimPainter extends CustomPainter {
  const LiquidRimPainter({
    required this.radius,
    required this.topOnly,
    required this.dark,
  });

  final double radius;
  final bool topOnly;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = topOnly
        ? RRect.fromRectAndCorners(
            rect,
            topLeft: Radius.circular(radius),
            topRight: Radius.circular(radius),
          )
        : RRect.fromRectAndRadius(rect, Radius.circular(radius));
    // Edge gradient: highlight at the top rim fading down, shade
    // gathering at the bottom rim — one stroked pass.
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = ui.Gradient.linear(
        rect.topCenter,
        rect.bottomCenter,
        [
          Colors.white.withValues(
            alpha: dark
                ? LiquidMaterialTokens.topRimAlphaDark
                : LiquidMaterialTokens.topRimAlphaLight,
          ),
          Colors.white.withValues(alpha: 0),
          Colors.black.withValues(
            alpha: dark
                ? LiquidMaterialTokens.bottomShadeAlphaDark
                : LiquidMaterialTokens.bottomShadeAlphaLight,
          ),
        ],
        const [0.0, 0.45, 1.0],
      );
    canvas.drawRRect(rrect.deflate(0.6), paint);
  }

  @override
  bool shouldRepaint(covariant LiquidRimPainter old) =>
      old.radius != radius || old.topOnly != topOnly || old.dark != dark;
}

/// The animated colour field behind everything.
///
/// Light: restrained system-blue pools over a near-neutral base —
/// one hue family, not a pastel rainbow. Dark: deep blue-grey pools
/// over a near-black base. Lightness is pinned so text contrast and
/// the grouped cards stay readable in both modes — this replaces both
/// the old flat grey/black background (nothing to refract) and the
/// earlier muddy lavender wash. The field is static (see
/// [LiquidBackground.phase]); level-none renders the plain surface.
class LiquidBackground extends StatelessWidget {
  const LiquidBackground({super.key, required this.level});

  final XushiGlassLevel level;

  /// Fixed pool arrangement. The field used to drift on a 28s
  /// controller: every frame repainted four full-screen radial
  /// gradients, invalidated the captured field backdrop and forced
  /// every glass surface to re-sample — the main 0.4.2 stutter.
  /// A static field is captured once and costs nothing per frame;
  /// the colour variation the glass refracts is unchanged.
  static const double phase = 0.18;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (level == XushiGlassLevel.none) {
      return ColoredBox(color: scheme.surface);
    }
    return RepaintBoundary(
      child: CustomPaint(
        painter: LiquidFieldPainter(scheme: scheme, phase: phase),
        size: Size.infinite,
      ),
    );
  }
}

/// Paints the colour field. Pure function of scheme + phase so tests
/// can assert the palette without a device.
class LiquidFieldPainter extends CustomPainter {
  const LiquidFieldPainter({required this.scheme, required this.phase});

  final ColorScheme scheme;

  /// 0..1 drift phase.
  final double phase;

  bool get dark => scheme.brightness == Brightness.dark;

  /// Base colour under the pools.
  Color get baseColor =>
      dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);

  /// Pool colours: hue pinned to system blue (~210°) with low
  /// saturation — a quiet blue-grey field for the glass to refract,
  /// never a seed/dynamic-colour wash.
  List<Color> get poolColors {
    Color pool(double hueOffset, double saturation, double lightness) {
      return HSLColor.fromAHSL(
        1,
        210 + hueOffset,
        saturation,
        lightness,
      ).toColor();
    }

    if (dark) {
      return [
        pool(0, 0.34, 0.20),
        pool(8, 0.30, 0.18),
        pool(-8, 0.28, 0.19),
        pool(14, 0.27, 0.16),
      ];
    }
    return [
      pool(0, 0.22, 0.93),
      pool(8, 0.16, 0.94),
      pool(-8, 0.13, 0.95),
      pool(14, 0.11, 0.96),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = baseColor);
    final pools = poolColors;
    final t = phase * math.pi * 2;
    // Pool centres drift on small Lissajous paths; radii are large so
    // the field stays soft and never forms a hard edge behind text.
    final centres = <Offset>[
      Offset(
        size.width * (0.18 + 0.07 * math.sin(t)),
        size.height * (0.10 + 0.05 * math.cos(t * 0.8)),
      ),
      Offset(
        size.width * (0.88 + 0.06 * math.cos(t * 0.9)),
        size.height * (0.30 + 0.06 * math.sin(t * 0.7)),
      ),
      Offset(
        size.width * (0.22 + 0.08 * math.cos(t * 0.6)),
        size.height * (0.72 + 0.05 * math.sin(t)),
      ),
      Offset(
        size.width * (0.82 + 0.05 * math.sin(t * 0.75)),
        size.height * (0.94 + 0.04 * math.cos(t * 0.85)),
      ),
    ];
    final radii = <double>[
      size.width * 0.85,
      size.width * 0.75,
      size.width * 0.80,
      size.width * 0.90,
    ];
    final alphas = dark
        ? const [0.38, 0.30, 0.27, 0.20]
        : const [0.30, 0.24, 0.20, 0.15];
    for (var i = 0; i < pools.length; i++) {
      final paint = Paint()
        ..shader = ui.Gradient.radial(centres[i], radii[i], [
          pools[i].withValues(alpha: alphas[i]),
          pools[i].withValues(alpha: 0),
        ]);
      canvas.drawCircle(centres[i], radii[i], paint);
    }
  }

  @override
  bool shouldRepaint(covariant LiquidFieldPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.scheme != scheme;
}

/// Press swell for cheap-material controls: the control grows a
/// little under the pointer with a highlight that follows the
/// touch point, then springs back on release — the reference
/// Button behaviour, faked with scale + a painted gradient so it
/// never samples the backdrop. The spring runs only while moving
/// and stops completely at rest; reduced motion disables it.
class LiquidPressable extends StatefulWidget {
  const LiquidPressable({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  /// Scale for a swell progress in 0..1 (pure, for tests).
  static double scaleFor(double progress) =>
      1 + LiquidMaterialTokens.pressSwellScale * progress.clamp(0.0, 1.0);

  @override
  State<LiquidPressable> createState() => _LiquidPressableState();
}

class _LiquidPressableState extends State<LiquidPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _swell = AnimationController.unbounded(
    vsync: this,
  );
  Alignment _highlight = Alignment.center;

  @override
  void dispose() {
    _swell.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _swell.value = 0;
      return;
    }
    _swell.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 340, damping: 21),
        _swell.value,
        target,
        _swell.velocity,
      ),
    );
  }

  void _down(PointerDownEvent e) {
    if (!widget.enabled) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.size.width > 0) {
      final local = box.globalToLocal(e.position);
      _highlight = Alignment(
        (local.dx / box.size.width * 2 - 1).clamp(-1.0, 1.0),
        (local.dy / box.size.height * 2 - 1).clamp(-1.0, 1.0),
      );
    }
    _springTo(1);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerUp: (_) => _springTo(0),
      onPointerCancel: (_) => _springTo(0),
      child: AnimatedBuilder(
        animation: _swell,
        builder: (context, child) {
          final progress = _swell.value.clamp(0.0, 1.0);
          return Transform.scale(
            scale: LiquidPressable.scaleFor(_swell.value),
            child: Stack(
              // Passthrough keeps the child's own sizing (a button
              // in a list still fills the row); a loose Stack would
              // shrink it to content at the top-left.
              fit: StackFit.passthrough,
              clipBehavior: Clip.none,
              children: [
                child!,
                if (progress > 0.01)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: RadialGradient(
                            center: _highlight,
                            radius: 1.1,
                            colors: [
                              Colors.white.withValues(
                                alpha:
                                    LiquidMaterialTokens.pressHighlightAlpha *
                                    progress,
                              ),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// A glass primary/tonal button (Kyant LiquidButton optics).
class LiquidGlassButton extends StatelessWidget {
  const LiquidGlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.tinted = false,
    this.minimumSize = const Size(0, 52),
  });

  final VoidCallback? onPressed;
  final Widget child;
  final IconData? icon;

  /// Accent-tinted glass for the primary action; plain glass otherwise.
  final bool tinted;
  final Size minimumSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final foreground = tinted ? scheme.onPrimary : scheme.primary;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: LiquidPressable(
          enabled: enabled,
          // Capsule button: tinted is solid system blue with white
          // text; plain is a white (dark: #2C2C2E) capsule with blue
          // text. Cheap painted material — no backdrop sample.
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tinted
                  ? scheme.primary
                  : (scheme.brightness == Brightness.dark
                        ? const Color(0xFF2C2C2E)
                        : Colors.white),
              borderRadius: BorderRadius.circular(
                AppleControlTokens.capsuleRadius,
              ),
              boxShadow: LiquidMaterialTokens.cardShadows(scheme.brightness),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                customBorder: const StadiumBorder(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: minimumSize.width,
                    minHeight: minimumSize.height,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 20, color: foreground),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: DefaultTextStyle(
                            style:
                                (Theme.of(context).textTheme.labelLarge ??
                                        const TextStyle())
                                    .copyWith(
                                      color: foreground,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                            child: child,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The circular glass add button used by the module headings.
class LiquidAddButton extends StatelessWidget {
  const LiquidAddButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: LiquidPressable(
          child: LiquidGlassPanel(
            capsule: true,
            tint: scheme.primaryContainer,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    CupertinoIcons.plus,
                    size: 24,
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A selectable glass chip; the selected state is accent-tinted glass.
class LiquidChip extends StatelessWidget {
  const LiquidChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onSelected != null;
    final foreground = selected ? scheme.primary : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: LiquidPressable(
          enabled: enabled,
          child: LiquidGlassPanel(
            capsule: true,
            tint: selected ? scheme.primaryContainer : null,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: enabled ? () => onSelected!(!selected) : null,
                customBorder: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Content-layer grouped surface colour: translucent over the colour
/// field at glass levels, clean opaque at level none.
Color groupedSurfaceOf(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final level = LiquidGlassScope.maybeOf(context)?.level;
  if (level == null || level == XushiGlassLevel.none) {
    return scheme.surfaceContainerLow;
  }
  return scheme.surfaceContainerLow.withValues(
    alpha: scheme.brightness == Brightness.dark
        ? LiquidMaterialTokens.groupedAlphaDark
        : LiquidMaterialTokens.groupedAlphaLight,
  );
}

/// Featured (hero) card surface: the reference Card tint — white
/// 0.85 in light, deep grey 0.62 in dark. For one or two small
/// cards per page only; long-form surfaces use [groupedSurfaceOf].
Color featuredSurfaceOf(BuildContext context, {Color? base}) {
  final scheme = Theme.of(context).colorScheme;
  final level = LiquidGlassScope.maybeOf(context)?.level;
  final fill = base ?? scheme.surfaceContainerLow;
  if (level == null || level == XushiGlassLevel.none) return fill;
  return fill.withValues(
    alpha: scheme.brightness == Brightness.dark
        ? LiquidMaterialTokens.featuredTintAlphaDark
        : LiquidMaterialTokens.featuredTintAlphaLight,
  );
}
