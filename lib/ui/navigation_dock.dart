import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import 'global_glass.dart';

class DockItem {
  const DockItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// The dock's single geometry source: layout, hit testing and the lens
/// all derive from these numbers, so what the user sees is exactly what
/// they can touch — by construction, not by calibration.
class DockGeometry {
  const DockGeometry({required this.width, required this.count, this.weights});

  final double width;
  final int count;

  /// Per-cell width weights; null means equal cells. The committed
  /// selected cell carries [DockTokens.selectedCellWeight] so the
  /// selection pill is the wide oval of the reference bar, and the
  /// weights animate between selections (see _LiquidDockBarState).
  final List<double>? weights;

  /// Mean cell width (velocity normalisation, legacy callers).
  double get cellWidth => width / count;

  List<double> get cellWidths {
    final w = weights;
    if (w == null || w.length != count) {
      return List.filled(count, cellWidth);
    }
    final total = w.fold<double>(0, (a, b) => a + b);
    return [for (final x in w) width * x / total];
  }

  double cellLeft(int i) {
    final widths = cellWidths;
    var left = 0.0;
    for (var j = 0; j < i; j++) {
      left += widths[j];
    }
    return left;
  }

  Rect cellRect(int i, double height) =>
      Rect.fromLTWH(cellLeft(i), 0, cellWidths[i], height);

  double cellCenter(int i) => cellLeft(i) + cellWidths[i] / 2;

  /// Index of the cell that *contains* [dx] — the same cell the glyph
  /// layout places at that position.
  int indexForDx(double dx) {
    final widths = cellWidths;
    var left = 0.0;
    for (var i = 0; i < count; i++) {
      if (dx < left + widths[i] || i == count - 1) return i;
      left += widths[i];
    }
    return count - 1;
  }

  /// Continuous lens position (in index space) whose centre sits
  /// exactly under [dx], piecewise between cell centres.
  double fractionalForDx(double dx) {
    if (dx <= cellCenter(0)) return 0;
    if (dx >= cellCenter(count - 1)) return (count - 1).toDouble();
    for (var i = 0; i < count - 1; i++) {
      final a = cellCenter(i);
      final b = cellCenter(i + 1);
      if (dx <= b) return i + (dx - a) / (b - a);
    }
    return (count - 1).toDouble();
  }

  /// Lens rect (visual) for a continuous position: centre and width
  /// interpolate between the neighbouring cells, inset by
  /// [DockTokens.pillInset] so the pill nearly fills the panel height.
  Rect lensRectFor(double pos, double height) {
    final clamped = pos.clamp(0.0, (count - 1).toDouble());
    final i = clamped.floor().clamp(0, count - 1);
    final j = math.min(i + 1, count - 1);
    final f = clamped - i;
    final widths = cellWidths;
    final center = cellCenter(i) + (cellCenter(j) - cellCenter(i)) * f;
    final w = widths[i] + (widths[j] - widths[i]) * f;
    return Rect.fromCenter(
      center: Offset(center, height / 2),
      width: w - 2 * DockTokens.pillInset,
      height: height - 2 * DockTokens.pillInset,
    );
  }

  /// Weights with [selected] expanded.
  static List<double> weightsFor(int count, int selected) => [
    for (var i = 0; i < count; i++)
      i == selected ? DockTokens.selectedCellWeight : 1.0,
  ];
}

enum _DockPhase { idle, pressed, dragging, cancelled, settling }

// Raw events drive the dock's lens; arena decisions only keep
// horizontal dragging separate from ancestor scrolling. Resolve each
// pointer independently so an ignored second finger cannot make an
// ancestor claim the owner's gesture.
//
// This recognizer is deliberately KEPT: only it consumes an ignored
// second contact — without it, a second finger dragging vertically on
// a dock that sits inside a scrollable (theme-center preview) would
// scroll the page under it (see dock_scroll_intent_test.dart,
// 'an ignored contact cannot scroll or inherit a released owner').
class _DockDragRecognizer extends OneSequenceGestureRecognizer {
  bool Function(int)? isOwner;
  _DockPhase Function()? phase;
  VoidCallback? onOwnerRejected;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (isOwner?.call(event.pointer) != true) {
      // Consume this ignored contact without accepting the owner's arena.
      resolvePointer(event.pointer, GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && isOwner?.call(event.pointer) == true) {
      if (phase?.call() == _DockPhase.cancelled) {
        resolvePointer(event.pointer, GestureDisposition.rejected);
      } else if (phase?.call() == _DockPhase.dragging) {
        resolvePointer(event.pointer, GestureDisposition.accepted);
      }
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      resolvePointer(event.pointer, GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (isOwner?.call(pointer) == true) onOwnerRejected?.call();
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'dock drag';

  @override
  void dispose() {
    onOwnerRejected = null;
    super.dispose();
  }
}

/// Small velocity deformation for the selected lens. The formula is
/// pure Dart so it can be unit-tested without a widget tree. Fast
/// movement stretches the lens a little; hard braking compresses it.
/// The deformation is deliberately restrained: the resting lens must
/// already look finished before any motion starts.
abstract final class DockJelly {
  static const double maxStretch = GlassTokens.dockJellyMaxStretch;
  static const double maxCompression = GlassTokens.dockJellyMaxCompression;
  static const double aspect = GlassTokens.dockJellyAspect;
  static const double settleTolerance = GlassTokens.dockJellySettleTolerance;

  static double saturate(double x) => 1 - 2 / (math.exp(2 * x) + 1);

  static double stretchTarget({
    required double velocityCellsPerSec,
    required double accelerationCellsPerSec2,
  }) {
    final velocity = velocityCellsPerSec;
    final braking = math.max(0.0, -accelerationCellsPerSec2 * velocity.sign);
    final target =
        0.14 * saturate(velocity.abs() / 3) - 0.10 * saturate(braking / 25);
    return target.clamp(maxCompression, maxStretch);
  }

  /// Applies deformation and press elevation growth around [base]'s
  /// centre. [elevation] is 0 at rest and 1 while pressed.
  static Rect lensRect(Rect base, double stretch, double elevation) {
    final width =
        base.width * (1 + stretch) + 2 * GlassTokens.dockLensGrowth * elevation;
    final height =
        base.height * (1 - stretch * aspect) +
        GlassTokens.dockLensGrowth * elevation;
    return Rect.fromCenter(
      center: base.center,
      width: math.max(width, 1),
      height: math.max(height, 1),
    );
  }
}

/// Rubber-band overshoot past the end cells (spec §E.2):
/// limit * (1 − 1 / (|x| · 0.55 / limit + 1)) * sign.
double dockRubberBand(double overshoot, double limit) {
  if (overshoot == 0 || limit <= 0) return 0;
  return limit *
      (1 - 1 / (overshoot.abs() * 0.55 / limit + 1)) *
      overshoot.sign;
}

/// Hand-written ticker spring (spec §A.8). The position settle still
/// uses the proven [MotionSprings.dockSettle]/[MotionSprings.dockTravel]
/// simulations; this spring drives the jelly stretch, whose velocity
/// and acceleration the jelly formula needs. `AnimationController.
/// animateWith` restarts its ticker on every redirect and pins the
/// value while the finger keeps moving, so the jelly spring is stepped
/// through this description instead.
class _DockSpring {
  const _DockSpring({required this.stiffness, required this.ratio});

  final double stiffness;
  final double ratio;

  SpringSimulation toSimulation(double from, double to, double velocity) {
    return SpringSimulation(
      SpringDescription(
        mass: 1,
        stiffness: stiffness,
        damping: 2 * math.sqrt(stiffness) * ratio,
      ),
      from,
      to,
      velocity,
    );
  }

  static const jelly = _DockSpring(
    stiffness: GlassTokens.dockJellyStiffness,
    ratio: GlassTokens.dockJellyRatio,
  );
}

@immutable
/// Resolved Kyant-style liquid-glass parameters for one Dock level.
///
/// The panel and the moving selection pill are both real
/// [DrawBackdrop] elements sampling a captured page backdrop: the
/// effect order is blur -> SDF lens refraction (no vibrancy, no
/// chromatic aberration at any level — quiet, even, fringe-free).
/// Ultra keeps Kyant-scale optics (panel blur 8, lens 20/18; pill
/// lens 10/14) but not its neutral-white container: on Sequetra's
/// tinted pages a #FAFAFA slab and a grey rest pill read as a
/// foreign object, so the container and pill surfaces are resolved
/// from the theme's primary-container hue and the pill keeps a
/// resident rest lens instead of appearing only while pressed.
/// Standard keeps true refraction at reduced strength, so the two
/// levels differ in optics, not in honesty:
/// neither is a plain blur pretending to bend content.
/// [XushiGlassLevel.none] mounts no backdrop element at all.
@immutable
class DockLiquidStyle {
  const DockLiquidStyle({
    required this.level,
    required this.panelBlur,
    required this.panelLensHeight,
    required this.panelLensAmount,
    required this.pillLensHeight,
    required this.pillLensAmount,
    required this.chromaticAberration,
    required this.containerColor,
    required this.pillSurfaceColor,
    required this.pillRestLensFactor,
    required this.accentColor,
    required this.glowPeak,
  });

  /// Selected-glyph colour: exactly the scheme primary (system blue
  /// #007AFF / #0A84FF). No saturation/lightness boosting — the thin
  /// outlined glyph reads blue by hue alone, iOS-style.
  static Color vividAccent(ColorScheme scheme) => scheme.primary;

  factory DockLiquidStyle.resolve({
    required XushiGlassLevel level,
    required ColorScheme scheme,
    bool highContrast = false,
  }) {
    if (level == XushiGlassLevel.none) {
      return DockLiquidStyle(
        level: level,
        panelBlur: 0,
        panelLensHeight: 0,
        panelLensAmount: 0,
        pillLensHeight: 0,
        pillLensAmount: 0,
        chromaticAberration: false,
        containerColor: scheme.surfaceContainer,
        pillSurfaceColor: scheme.primaryContainer,
        pillRestLensFactor: 0,
        accentColor: vividAccent(scheme),
        glowPeak: 0,
      );
    }
    final ultra = level == XushiGlassLevel.ultra;
    // Panel optics are the shared chrome recipe (see
    // [ChromeGlassStyle]): the Dock panel and the top bar resolve
    // blur, lens and surface tint through the same factory, so the
    // pair is identical glass in floating and edge style alike.
    // Clearer than 1.2.2 (ultra 0.42 -> 0.40, standard 0.68 ->
    // 0.60) with a stronger edge highlight and lighter shadow —
    // paint values only, no extra backdrop sample.
    final chrome = ChromeGlassStyle.resolve(
      level: level,
      scheme: scheme,
      highContrast: highContrast,
    );
    return DockLiquidStyle(
      level: level,
      // Quiet, even refraction: moderate lens, and chromatic
      // aberration is OFF at every level — no rainbow fringe.
      panelBlur: chrome.blur,
      panelLensHeight: chrome.lensHeight,
      panelLensAmount: chrome.lensAmount,
      // Pill lens at the perf-guard ceiling (height <= 10,
      // amount <= 14): lens values are shader uniforms, so the
      // stronger droplet bend costs no extra backdrop work.
      pillLensHeight: ultra ? 10 : 8,
      pillLensAmount: ultra ? 14 : 10,
      chromaticAberration: false,
      containerColor: chrome.surfaceColor,
      // Water-droplet pill: pale-blue translucent lens surface
      // (primaryContainer), clearer than 1.2.2 (ultra 0.45 ->
      // 0.38, standard 0.65 -> 0.55) so the resident lens is seen
      // bending the backdrop through a soft blue tint, never
      // hidden under an opaque fill or Kyant's flat grey.
      pillSurfaceColor: scheme.primaryContainer.withValues(
        alpha: ultra ? 0.38 : 0.55,
      ),
      // Resident rest lens: the pill refracts before any press, then
      // grows to full strength while pressed/travelling.
      pillRestLensFactor: ultra ? 1.0 : 0.65,
      accentColor: vividAccent(scheme),
      glowPeak: ultra
          ? GlassTokens.dockGlowPeakUltra
          : GlassTokens.dockGlowPeakStandard,
    );
  }

  final XushiGlassLevel level;
  final double panelBlur;
  final double panelLensHeight;
  final double panelLensAmount;
  final double pillLensHeight;
  final double pillLensAmount;
  final bool chromaticAberration;
  final Color containerColor;
  final Color pillSurfaceColor;

  /// Fraction of the pill lens that is always on at rest (0..1).
  final double pillRestLensFactor;
  final Color accentColor;
  final double glowPeak;

  bool get isGlass => level != XushiGlassLevel.none;
}

/// The Dock glass panel: one [DrawBackdrop] over the captured page.
///
/// At glass levels the panel refracts the real page content sliding
/// underneath (blur -> lens, colour-neutral). Quality is pinned to
/// [GlassQuality.liquid] so device-tier classification or a high
/// contrast signal cannot silently veto the level the user picked;
/// on a backend without Impeller runtime shaders the package itself
/// degrades to blur + tint, which is a capability limit, not a
/// setting override. At [XushiGlassLevel.none] this is a clean solid
/// themed surface with no backdrop work.
///
/// Floating/edge treatment is the shared chrome treatment (see
/// [ChromeGlassTokens]), identical to the top bar's: corner radius,
/// shadow and the inner-edge hairline all interpolate on the morph
/// value [floatingT] (1 floating capsule, 0 edge bar) instead of
/// popping when the style flips, and the glass recipe itself is
/// [ChromeGlassStyle] in both styles.
class DockLiquidSurface extends StatelessWidget {
  const DockLiquidSurface({
    super.key,
    required this.level,
    required this.floating,
    required this.backdrop,
    required this.child,
    this.floatingT,
    this.height = ChromeGlassTokens.height,
  });

  final XushiGlassLevel level;
  final bool floating;
  final Backdrop backdrop;
  final Widget child;

  /// Morph value 1 floating / 0 edge; defaults to the [floating]
  /// endpoint for callers that do not animate the switch.
  final double? floatingT;

  /// Bar height the capsule radius derives from.
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = (floatingT ?? (floating ? 1.0 : 0.0)).clamp(0.0, 1.0);
    final radius = ChromeGlassTokens.radiusFor(height, t);
    final chrome = ChromeGlassStyle.resolve(
      level: level,
      scheme: scheme,
      highContrast: MediaQuery.highContrastOf(context),
    );
    final Widget surface;
    if (!chrome.isGlass) {
      surface = DecoratedBox(
        decoration: BoxDecoration(
          color: chrome.surfaceColor,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: scheme.outlineVariant.withValues(
              alpha: ChromeGlassTokens.solidBorderAlpha * t,
            ),
            width: ChromeGlassTokens.hairlineWidth,
          ),
          boxShadow: ChromeGlassTokens.solidShadows(
            scheme.brightness,
            scale: t,
          ),
        ),
        child: child,
      );
    } else {
      surface = DrawBackdrop(
        backdrop: backdrop,
        // Radius morphs capsule -> rectangle on the same t as the
        // margins; at t=1 the radius is half the height, i.e. a
        // true capsule — the top bar's exact treatment.
        shape: () => RoundedRectangle(radius),
        // No vibrancy(): its saturation lift coloured the fringe.
        // Blur + lens only — quiet, even, colour-neutral refraction.
        effects: (scope) => scope
          ..blur(chrome.blur)
          ..lens(chrome.lensHeight, chrome.lensAmount),
        highlight: () =>
            Highlight.standard.copyWith(alpha: chrome.highlightAlpha),
        // Floating capsule casts the light chrome shadow; the edge
        // bar sits flush and casts none.
        shadow: () =>
            GlassShadow.standard.copyWith(alpha: chrome.shadowAlpha * t),
        innerShadow: () => GlassInnerShadow(
          radius: chrome.innerShadowRadius,
          alpha: chrome.innerShadowAlpha,
        ),
        quality: GlassQuality.liquid,
        onDrawSurface: (canvas, size) {
          canvas.drawRect(
            Offset.zero & size,
            Paint()..color = chrome.surfaceColor,
          );
        },
        isolateSurface: false,
        child: child,
      );
    }
    if (t >= 0.99) return surface;
    // Edge bar hairline along the top (inner edge), fading in as
    // the capsule expands to meet the edges — mirror of the top
    // bar's bottom hairline, same width and alpha.
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(
              alpha: ChromeGlassTokens.hairlineAlpha * (1 - t),
            ),
            width: ChromeGlassTokens.hairlineWidth,
          ),
        ),
      ),
      child: surface,
    );
  }
}

/// The always-present selection pill.
///
/// At glass levels it is a second [DrawBackdrop] whose backdrop is the
/// page combined with the accent-tinted tab row, so pressing it bends
/// and magnifies the selected glyph through the lens, as in the
/// Kyant recipe but without chromatic aberration. Unlike Kyant, the
/// lens never drops to zero: a resident rest fraction plus an
/// accent-tinted translucent surface and a standing highlight keep
/// the pill reading as glass while idle instead of a grey slab.
/// At [XushiGlassLevel.none] it is a solid
/// primary-container pill.
class DockLiquidLens extends StatelessWidget {
  const DockLiquidLens({
    super.key,
    required this.level,
    required this.backdrop,
    required this.elevation,
    this.clarity = 0,
  });

  /// Tint alpha factor for a clarity in 0..1 (pure, for tests):
  /// full accent tint at rest, clearing as the lens travels.
  static double tintAlphaFactor(double clarity) =>
      1 - 0.85 * clarity.clamp(0.0, 1.0);

  /// Travel clarity for a fractional pill position (pure): 0 on a
  /// cell, 1 midway between cells, so the travelling lens reads as
  /// clear glass bending the tabs it passes and settles back to
  /// the flat tinted pill.
  static double travelClarity(double position) {
    final frac = (position - position.floorToDouble()).abs();
    return (1 - (2 * frac - 1).abs()).clamp(0.0, 1.0);
  }

  final XushiGlassLevel level;

  /// Combined page + accent-row backdrop for the pill.
  final Backdrop backdrop;

  /// 0 at rest, 1 while pressed; scales the pill lens.
  final double elevation;

  /// 0 at rest, 1 while travelling between tabs; clears the tint
  /// and strengthens the lens/highlight without any extra backdrop
  /// sample (same single DrawBackdrop, different paint values).
  final double clarity;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = DockLiquidStyle.resolve(
      level: level,
      scheme: scheme,
      highContrast: MediaQuery.highContrastOf(context),
    );
    if (!style.isGlass) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: scheme.brightness == Brightness.dark ? 0.28 : 0.10,
              ),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      );
    }
    // Travelling reaches full lens strength, not 90% of it: the moving pill is where the liquid
    // read matters most.
    final progress = math.max(
      elevation.clamp(0.0, 1.0),
      clarity.clamp(0.0, 1.0),
    );
    final lensFactor =
        style.pillRestLensFactor + (1 - style.pillRestLensFactor) * progress;
    return DrawBackdrop(
      backdrop: backdrop,
      shape: () => const Capsule(),
      effects: (scope) {
        // No vibrancy, no chromatic aberration: clear droplet lens.
        scope.lens(
          style.pillLensHeight * lensFactor,
          style.pillLensAmount * lensFactor,
          chromaticAberration: style.chromaticAberration,
        );
        if (scope.padding < style.panelBlur) {
          scope.padding = style.panelBlur;
        }
      },
      // Standing highlight rim: visible at rest, full while pressed
      // or travelling. Stronger rim + lighter shadow than 1.2.2 —
      // the iOS 27 pill reads by its edge light, not by a drop
      // shadow. Paint values only — no extra backdrop sample.
      highlight: () =>
          Highlight.standard.copyWith(alpha: 0.65 + 0.25 * progress),
      shadow: () =>
          GlassShadow.standard.copyWith(alpha: 0.22 + 0.28 * progress),
      innerShadow: () => GlassInnerShadow(
        radius: 5 + 3 * progress,
        alpha: 0.28 + 0.24 * progress,
      ),
      quality: GlassQuality.liquid,
      receivesLight: false,
      onDrawSurface: (canvas, size) {
        final rect = Offset.zero & size;
        // Accent glass tint at rest, clearing as the press lens takes
        // over so the magnified glyph stays legible.
        canvas.drawRect(
          rect,
          Paint()
            ..color = style.pillSurfaceColor.withValues(
              alpha:
                  style.pillSurfaceColor.a *
                  DockLiquidLens.tintAlphaFactor(progress),
            ),
        );
        canvas.drawRect(
          rect,
          Paint()
            ..color = style.accentColor.withValues(
              alpha: 0.07 - 0.04 * progress,
            ),
        );
        // Painted rim light inside the capsule edge, so the lens
        // contour reads even over a plain backdrop where refraction
        // alone has nothing to bend. Whiter and stronger than
        // 1.2.2: a soft blue-white edge over the pale-blue tint.
        final rimRect = rect.deflate(0.75);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rimRect, Radius.circular(rimRect.height / 2)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Color.lerp(
              Colors.white,
              style.accentColor,
              0.22,
            )!.withValues(alpha: 0.55 + 0.30 * progress),
        );
      },
      isolateSurface: false,
    );
  }
}

class _HoverHighlight extends StatelessWidget {
  const _HoverHighlight({required this.opacity});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.onSurface.withValues(alpha: 0.08 * opacity),
        ),
      ),
    );
  }
}

/// Touch glow: a soft radial light centred on the finger. It is a
/// painted highlight only and is disabled at glass level none.
class _TouchGlow extends StatelessWidget {
  const _TouchGlow({
    required this.center,
    required this.strength,
    required this.peakAlpha,
    required this.size,
  });

  final Offset center;
  final double strength;
  final double peakAlpha;
  final Size size;

  @override
  Widget build(BuildContext context) {
    if (strength <= 0.001 || peakAlpha <= 0) {
      return const SizedBox.shrink();
    }
    final peak = peakAlpha * strength * strength;
    return IgnorePointer(
      child: CustomPaint(
        painter: _DockGlowPainter(
          center: center,
          reach: GlassTokens.dockGlowReach,
          peak: peak,
        ),
        size: size,
      ),
    );
  }
}

class _DockGlowPainter extends CustomPainter {
  _DockGlowPainter({
    required this.center,
    required this.reach,
    required this.peak,
  });

  final Offset center;
  final double reach;
  final double peak;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        reach,
        [
          Colors.white.withValues(alpha: peak),
          Colors.white.withValues(alpha: peak * 0.35),
          Colors.white.withValues(alpha: 0),
        ],
        const [0.0, 0.35, 1.0],
      );
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _DockGlowPainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.peak != peak ||
      oldDelegate.reach != reach;
}

/// Sequetra's navigation dock: Kyant-style liquid glass with true
/// SDF lens refraction over a captured page backdrop.
///
/// The motion core is unchanged: one pointer at a time, explicit
/// state machine, press feedback in the same frame the finger lands,
/// direct-follow lens while dragging, release commits the cell under
/// the release position, and cancel never commits.
///
/// [backdrop] is the page content the glass refracts, captured by a
/// sibling [BackdropLayer] in the shell. When it is omitted (theme
/// thumbnails, tests) the panel refracts the solid surface colour —
/// still a real lens over a plain source, never a fake background.
/// Standard and Ultra both refract with chromatic aberration OFF;
/// Ultra is the stronger lens, Standard the weaker. None is a clean
/// solid surface with no backdrop work. True-refraction budget:
/// this panel + pill are 2 of the at-most-3 backdrop surfaces in
/// the shell, and both are still at rest (no ticker, no repaint).
class NavigationDock extends StatelessWidget {
  const NavigationDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    this.backdrop,
    this.floating = true,
    this.floatingT,
    this.height = DockTokens.height,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;

  /// Captured page backdrop the glass refracts. Null falls back to
  /// the solid surface colour as the lens source.
  final Backdrop? backdrop;
  final bool floating;

  /// Style-switch morph value (1 floating, 0 edge) driving corner
  /// radius, shadow and hairline, mirroring the top bar. Null
  /// snaps to the [floating] endpoint (previews, tests).
  final double? floatingT;
  final double height;

  @override
  Widget build(BuildContext context) {
    return _LiquidDockBar(
      items: items,
      selectedIndex: selectedIndex,
      onSelect: onSelect,
      glassLevel: glassLevel,
      backdrop: backdrop,
      floating: floating,
      floatingT: floatingT,
      height: height,
    );
  }
}

class _LiquidDockBar extends StatefulWidget {
  const _LiquidDockBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    required this.backdrop,
    required this.floating,
    required this.floatingT,
    required this.height,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;
  final Backdrop? backdrop;
  final bool floating;
  final double? floatingT;
  final double height;

  @override
  State<_LiquidDockBar> createState() => _LiquidDockBarState();
}

class _LiquidDockBarState extends State<_LiquidDockBar>
    with TickerProviderStateMixin {
  // A single fast pointer sample can imply hundreds of cells per second.
  // Bound spring input, not pointer tracking, to reduce extreme overshoot
  // while preserving a spring return.
  static const double _maxSpringVelocity = 12;

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: MotionTokens.pressIn,
    reverseDuration: MotionTokens.pressOut,
  );
  late final AnimationController _elevation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final AnimationController _jelly = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  /// Cell-width layout animation: the committed selected cell is
  /// expanded (reference-bar proportion); weights interpolate from
  /// the snapshot taken when the selection last changed.
  late final AnimationController _layout = AnimationController(
    vsync: this,
    duration: DockTokens.layoutDuration,
  );
  late List<double> _weightsFrom = DockGeometry.weightsFor(
    widget.items.length,
    widget.selectedIndex,
  );
  late List<double> _weightsTo = _weightsFrom;

  List<double>? _weightsCache;
  double _weightsCacheT = -1;
  List<double>? _weightsCacheFrom;
  List<double>? _weightsCacheTo;

  List<double> get _weights {
    // Cached: build + event geometry read this several times per
    // frame, and the interpolation only changes with layout value.
    if (_weightsCache != null &&
        _weightsCacheT == _layout.value &&
        identical(_weightsCacheFrom, _weightsFrom) &&
        identical(_weightsCacheTo, _weightsTo)) {
      return _weightsCache!;
    }
    final t = Curves.easeOutCubic.transform(_layout.value);
    final result = [
      for (var i = 0; i < _weightsTo.length; i++)
        _weightsFrom[i] + (_weightsTo[i] - _weightsFrom[i]) * t,
    ];
    _weightsCache = result;
    _weightsCacheT = _layout.value;
    _weightsCacheFrom = _weightsFrom;
    _weightsCacheTo = _weightsTo;
    return result;
  }

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  static bool _weightsEqual(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.0001) return false;
    }
    return true;
  }

  void _animateLayoutTo(int selected) {
    final target = DockGeometry.weightsFor(widget.items.length, selected);
    if (_reduceMotion) {
      // Reduced motion: cell widths land instantly with selection.
      _layout.stop();
      _weightsFrom = target;
      _weightsTo = target;
      _layout.value = 0;
      return;
    }
    // Already heading to (or resting at) this layout: restarting the
    // controller would stall cell widths for a frame and re-run the
    // full duration for the remaining delta — the double-tap stall.
    if (_weightsEqual(_weightsTo, target)) return;
    _weightsFrom = _weights;
    _weightsTo = target;
    var delta = 0.0;
    for (var i = 0; i < target.length; i++) {
      delta = math.max(delta, (_weightsTo[i] - _weightsFrom[i]).abs());
    }
    if (delta < 0.001) {
      _layout.stop();
      _weightsFrom = target;
      _layout.value = 0;
      return;
    }
    // Duration scales with the remaining expansion so a mid-flight
    // retarget keeps roughly the same layout speed instead of
    // stretching a small remainder over the full duration.
    final scale = (delta / (DockTokens.selectedCellWeight - 1)).clamp(
      0.35,
      1.0,
    );
    _layout.stop();
    _layout.value = 0;
    _layout.animateTo(1, duration: DockTokens.layoutDuration * scale);
  }

  /// Freeze the cell layout under a grabbing finger, but only when it
  /// is actually moving; touching an idle controller just notifies.
  void _freezeLayout() {
    if (!_layout.isAnimating) return;
    _weightsFrom = _weights;
    _weightsTo = _weightsFrom;
    _layout.stop();
    _layout.value = 0;
  }

  // Press/elevation direction changes are continuous in value, but
  // re-forwarding a controller that is already heading that way
  // restarts its ticker for nothing. Only turn controllers around.
  void _forward(AnimationController c) {
    // Reduced motion: no press swell/elevation travel at all.
    if (_reduceMotion) return;
    if (c.status == AnimationStatus.forward ||
        c.status == AnimationStatus.completed) {
      return;
    }
    c.forward();
  }

  static void _reverse(AnimationController c) {
    if (c.status == AnimationStatus.reverse ||
        c.status == AnimationStatus.dismissed) {
      return;
    }
    c.reverse();
  }

  /// Target of the in-flight position settle, so a parent rebuild
  /// echoing our own commit does not restart the spring (the
  /// double-tap jump), and the phase can return to idle.
  double? _settleTarget;

  /// Last commit not yet echoed back through [widget.selectedIndex];
  /// a second tap before the parent rebuilds must not re-commit.
  int? _pendingCommit;

  // Position spring, stepped by hand instead of
  // AnimationController.animateWith: animateWith restarts its ticker
  // on every redirect, so the first frame after a retarget shows no
  // movement at all and the spring velocity is whatever the caller
  // seeds (previously zero on tap release). Stepping the simulation
  // through a persistent ticker keeps travel continuous and
  // interruptible: a redirect swaps the simulation, seeded with the
  // live velocity, and the next frame advances a full step. The
  // ticker also runs as a pure clock while a finger holds the lens,
  // so releasing a quick tap retargets without a dead frame; it
  // stops at rest, so a settled dock schedules no frames.
  late final Ticker _positionTicker = createTicker(_tickPosition);
  SpringSimulation? _positionSim;
  double _positionVelocity = 0;
  Duration? _tickerElapsed;
  Duration? _simStartElapsed;
  Duration? _clockKeeperSince;

  /// Velocity of the travel a grabbing finger interrupted, kept so a
  /// quick tap on another tab resumes with it instead of from zero.
  double _grabbedVelocity = 0;

  /// A press on the cell the lens is already committed to, while
  /// position/layout/press are still animating: absorbed without
  /// stopping or restarting anything (double-tap). It becomes a real
  /// grab only if the finger drags past the touch slop.
  bool _passivePress = false;
  Duration _downStamp = Duration.zero;

  /// Target of the in-flight jelly spring, so repeated relax/drive
  /// calls toward the same target do not restart its ticker.
  double? _jellyTarget;

  _DockPhase _phase = _DockPhase.idle;
  int? _activePointer;
  int _hitIndex = 0;
  Offset _downPosition = Offset.zero;
  double _lastDx = 0;
  Duration _lastStamp = Duration.zero;
  double _velocityCells = 0; // index-space velocity, cells per second
  double _accelerationCells = 0;
  double _previousVelocityCells = 0;

  // Touch glow + desktop hover.
  Offset? _glowCenter;
  Offset? _hoverPosition;
  double _hoverOpacity = 0;

  bool get _isPressed =>
      _activePointer != null && _phase != _DockPhase.cancelled;

  bool _isVerticalIntent(Offset position) {
    final delta = position - _downPosition;
    return delta.dy.abs() > kTouchSlop && delta.dy.abs() >= delta.dx.abs();
  }

  void _cancelSelection() {
    if (_activePointer == null || _phase == _DockPhase.cancelled) return;
    final seed = _phase == _DockPhase.dragging
        ? _velocityCells
        : (_passivePress ? _positionVelocity : _grabbedVelocity);
    _reverse(_press);
    _reverse(_elevation);
    _velocityCells = 0;
    _accelerationCells = 0;
    _relaxJelly();
    _glowCenter = null;
    _settleTo(widget.selectedIndex.toDouble(), velocity: seed);
    // Keep the owner until Up/Cancel; a second finger cannot revive selection.
    _phase = _DockPhase.cancelled;
    setState(() {});
  }

  @override
  void didUpdateWidget(_LiquidDockBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex == _pendingCommit) _pendingCommit = null;
    if (widget.selectedIndex == oldWidget.selectedIndex) return;
    _animateLayoutTo(widget.selectedIndex);
    // Our own commit already started a settle to this target; do not
    // restart it with the travel spring (double-tap jump). Only an
    // external change to a different target travels.
    if (_activePointer == null &&
        _settleTarget != widget.selectedIndex.toDouble()) {
      if (_reduceMotion) {
        _positionSim = null;
        _positionVelocity = 0;
        _settleTarget = null;
        _phase = _DockPhase.idle;
        _position.value = widget.selectedIndex.toDouble();
        _stopPositionTicker();
      } else {
        _phase = _DockPhase.settling;
        _settleTarget = widget.selectedIndex.toDouble();
        _startPositionSpring(
          MotionSprings.dockTravel,
          widget.selectedIndex.toDouble(),
          _positionVelocity,
        );
      }
    }
  }

  @override
  void dispose() {
    // An in-flight pointer retains its old hit-test path after unmounting.
    _activePointer = null;
    _positionTicker.dispose();
    _position.dispose();
    _press.dispose();
    _elevation.dispose();
    _jelly.dispose();
    _layout.dispose();
    super.dispose();
  }

  void _startPositionSpring(
    SpringDescription spring,
    double target,
    double velocity,
  ) {
    final seed = velocity.clamp(-_maxSpringVelocity, _maxSpringVelocity);
    _positionSim = SpringSimulation(spring, _position.value, target, seed);
    _positionVelocity = seed.toDouble();
    if (_positionTicker.isActive) {
      // Redirect of a running travel (or release after a held grab):
      // the simulation clock starts at the last tick, so the next
      // frame advances a full step with the seeded velocity.
      _simStartElapsed = _tickerElapsed;
    } else {
      _tickerElapsed = null;
      _simStartElapsed = null;
      _positionTicker.start();
    }
  }

  void _stopPositionTicker() {
    if (_positionTicker.isActive) _positionTicker.stop();
    _tickerElapsed = null;
    _simStartElapsed = null;
    _clockKeeperSince = null;
  }

  void _tickPosition(Duration elapsed) {
    _tickerElapsed = elapsed;
    final sim = _positionSim;
    if (sim == null) {
      // Clock keeper while a finger holds, so a quick release
      // retargets without a dead frame. Past the hold-decay window
      // the grabbed velocity is gone anyway; stop scheduling frames
      // for a deliberate long hold.
      _clockKeeperSince ??= elapsed;
      if (elapsed - _clockKeeperSince! > const Duration(milliseconds: 700)) {
        _stopPositionTicker();
      }
      return;
    }
    _clockKeeperSince = null;
    _simStartElapsed ??= elapsed;
    final t = (elapsed - _simStartElapsed!).inMicroseconds / 1e6;
    if (sim.isDone(t)) {
      final target = _settleTarget;
      _positionSim = null;
      _positionVelocity = 0;
      if (target != null && _position.value != target) {
        _position.value = target;
      }
      if (_activePointer == null) {
        _stopPositionTicker();
        if (_phase == _DockPhase.settling) {
          _phase = _DockPhase.idle;
          _settleTarget = null;
        }
      }
      return;
    }
    _positionVelocity = sim.dx(t);
    _position.value = sim.x(t);
  }

  void _settleTo(double target, {double? velocity}) {
    if (_reduceMotion) {
      // Reduced motion: the lens lands on the committed cell
      // instantly; drag direct-follow (finger-driven) is unaffected.
      _positionSim = null;
      _positionVelocity = 0;
      _settleTarget = null;
      _position.value = target;
      if (_activePointer == null) {
        _phase = _DockPhase.idle;
        _stopPositionTicker();
      }
      return;
    }
    // Already travelling to this target: a second tap on the
    // committed cell must not restart the spring (double-tap stall).
    if (_settleTarget == target && _positionSim != null) {
      if (_activePointer == null) _phase = _DockPhase.settling;
      return;
    }
    final seed = (velocity ?? _velocityCells).clamp(
      -_maxSpringVelocity,
      _maxSpringVelocity,
    );
    if ((_position.value - target).abs() < 0.001 && seed.abs() < 0.01) {
      // Already there: starting a spring would only schedule frames
      // (and backdrop re-samples) to stay in place.
      _positionSim = null;
      _positionVelocity = 0;
      _settleTarget = null;
      if (_position.value != target) _position.value = target;
      if (_activePointer == null) {
        _phase = _DockPhase.idle;
        _stopPositionTicker();
      }
      return;
    }
    _phase = _DockPhase.settling;
    _settleTarget = target;
    _startPositionSpring(MotionSprings.dockSettle, target, seed.toDouble());
  }

  /// A grabbed travel velocity is only fresh for a quick tap; after a
  /// deliberate hold the lens must not fling on release.
  double _holdDecay(Duration upStamp) {
    final holdMs = (upStamp - _downStamp).inMilliseconds;
    if (holdMs <= 250) return 1;
    if (holdMs >= 600) return 0;
    return 1 - (holdMs - 250) / 350;
  }

  /// Jelly deformation must always relax to zero at rest. Previously
  /// the stretch spring kept its last drag target forever, so after a
  /// fast drag (or a double tap following one) the lens stayed
  /// stretched/compressed until the next drag.
  void _relaxJelly() {
    if (_reduceMotion) {
      _jellyTarget = 0;
      if (_jelly.isAnimating) _jelly.stop();
      _jelly.value = 0;
      return;
    }
    if (_jellyTarget == 0 && _jelly.isAnimating) return;
    if (_jelly.value.abs() < DockJelly.settleTolerance) {
      _jellyTarget = 0;
      if (_jelly.isAnimating) _jelly.stop();
      _jelly.value = 0;
      return;
    }
    _jellyTarget = 0;
    _jelly.animateWith(_DockSpring.jelly.toSimulation(_jelly.value, 0, 0));
  }

  void _driveJelly() {
    if (_reduceMotion) return;
    final target = DockJelly.stretchTarget(
      velocityCellsPerSec: _velocityCells,
      accelerationCellsPerSec2: _accelerationCells,
    );
    if ((target - _jelly.value).abs() < DockJelly.settleTolerance) return;
    // Move events arrive per sample; restarting the jelly spring for
    // the same target each time only churns its ticker.
    if (_jelly.isAnimating &&
        _jellyTarget != null &&
        (target - _jellyTarget!).abs() < DockJelly.settleTolerance) {
      return;
    }
    _jellyTarget = target;
    _jelly.animateWith(
      _DockSpring.jelly.toSimulation(
        _jelly.value,
        target,
        _velocityCells * 0.1,
      ),
    );
  }

  double _dockWidth = 0;

  /// Geometry at event time. The Listener closures are built once per
  /// layout, but cell weights animate between selections; capturing
  /// the build-time geometry made hit testing use stale cell widths
  /// after a selection change.
  DockGeometry get _eventGeometry => DockGeometry(
    width: _dockWidth,
    count: widget.items.length,
    weights: _weights,
  );

  void _onDown(PointerDownEvent e) {
    final g = _eventGeometry;
    if (_activePointer != null) return; // one owner pointer only
    final hit = g.indexForDx(e.localPosition.dx);
    final committed = _pendingCommit ?? widget.selectedIndex;
    final busy =
        _positionSim != null ||
        _layout.isAnimating ||
        _press.isAnimating ||
        _elevation.isAnimating;
    final layoutHeadingHit =
        !_layout.isAnimating ||
        _weightsEqual(
          _weightsTo,
          DockGeometry.weightsFor(widget.items.length, hit),
        );
    final positionHeadingHit =
        _settleTarget == null || _settleTarget == hit.toDouble();
    // Double-tap absorption: pressing the cell the lens is already
    // committed to, while travel/layout/press are still animating,
    // must not stop the spring, freeze the layout, or re-forward
    // press/elevation — that restart stack was the double-tap
    // stutter. The press is tracked passively and only becomes a
    // real grab if it drags (see _onMove). At complete rest the same
    // press is a fresh tap and keeps its press feedback below.
    _passivePress =
        hit == committed && busy && layoutHeadingHit && positionHeadingHit;
    _activePointer = e.pointer;
    _phase = _DockPhase.pressed;
    _downPosition = e.position;
    _downStamp = e.timeStamp;
    _lastDx = e.localPosition.dx;
    _lastStamp = e.timeStamp;
    _velocityCells = 0;
    _accelerationCells = 0;
    _previousVelocityCells = 0;
    _hitIndex = hit;
    if (_passivePress) {
      setState(() {});
      return;
    }
    // Real grab: keep the interrupted travel velocity for the
    // release, freeze the lens and the cell layout under the finger
    // (expanding cells would drift the lens without finger motion),
    // and keep the position ticker running as a clock so the release
    // retarget has no dead first frame.
    _grabbedVelocity = _positionSim != null
        ? _positionVelocity
              .clamp(-_maxSpringVelocity, _maxSpringVelocity)
              .toDouble()
        : 0;
    _positionSim = null;
    _positionVelocity = 0;
    _settleTarget = null;
    if (!_positionTicker.isActive) {
      _tickerElapsed = null;
      _simStartElapsed = null;
      _positionTicker.start();
    }
    _freezeLayout();
    _forward(_press);
    // The lens is already present; pressing only elevates it and
    // ignites the touch glow at the finger.
    _forward(_elevation);
    _glowCenter = e.localPosition;
    setState(() {});
  }

  void _onMove(PointerMoveEvent e) {
    final g = _eventGeometry;
    if (e.pointer != _activePointer || _phase == _DockPhase.cancelled) return;
    if (_phase == _DockPhase.pressed && _isVerticalIntent(e.position)) {
      _cancelSelection();
      return;
    }
    final dx = e.localPosition.dx;
    final dt = (e.timeStamp - _lastStamp).inMicroseconds / 1e6;
    if (dt > 0) {
      final v = (dx - _lastDx) / dt / g.cellWidth;
      _accelerationCells =
          _accelerationCells * 0.6 + ((v - _previousVelocityCells) / dt) * 0.4;
      _previousVelocityCells = _velocityCells;
      _velocityCells = _velocityCells * 0.6 + v * 0.4;
    }
    _lastDx = dx;
    _lastStamp = e.timeStamp;
    if (!_passivePress) _glowCenter = e.localPosition;
    if (_phase == _DockPhase.pressed &&
        (e.position.dx - _downPosition.dx).abs() > kTouchSlop) {
      _phase = _DockPhase.dragging;
      if (_passivePress) {
        // The absorbed press turned into a drag: grab now, with the
        // same freeze/press semantics as a direct grab.
        _passivePress = false;
        _grabbedVelocity = _positionSim != null
            ? _positionVelocity
                  .clamp(-_maxSpringVelocity, _maxSpringVelocity)
                  .toDouble()
            : 0;
        _positionSim = null;
        _positionVelocity = 0;
        _settleTarget = null;
        if (!_positionTicker.isActive) {
          _tickerElapsed = null;
          _simStartElapsed = null;
          _positionTicker.start();
        }
        _freezeLayout();
        _forward(_press);
        _forward(_elevation);
        _glowCenter = e.localPosition;
      }
    }
    if (_phase == _DockPhase.dragging && dt > 0) _driveJelly();
    if (_phase == _DockPhase.dragging) {
      // Direct follow: the lens center is the finger. No simulation here.
      // Past the end cells the position rubber-bands instead of clamping
      // hard; the hit index itself stays clamped to the end cell.
      var fractional = g.fractionalForDx(dx);
      if (dx < 0) {
        fractional = -dockRubberBand(-dx, g.cellWidth * 0.35) / g.cellWidth;
      } else if (dx > g.width) {
        fractional =
            (widget.items.length - 1) +
            dockRubberBand(dx - g.width, g.cellWidth * 0.35) / g.cellWidth;
      }
      _position.value = fractional;
      final hit = g.indexForDx(dx);
      if (hit != _hitIndex) {
        _hitIndex = hit;
        // No haptic here: only a changed COMMITTED selection clicks
        // (see _onUp). Clicking on every cell crossed mid-drag fires
        // even when the finger returns to the original cell and the
        // selection never changed (CI #124).
        setState(() {});
      }
    }
  }

  void _onUp(PointerUpEvent e) {
    final g = _eventGeometry;
    if (e.pointer != _activePointer) return;
    if (_phase == _DockPhase.pressed && _isVerticalIntent(e.position)) {
      _cancelSelection();
    }
    if (_phase == _DockPhase.cancelled) {
      _onCancel(e);
      return;
    }
    final commit = g.indexForDx(e.localPosition.dx);
    if (_passivePress &&
        _phase == _DockPhase.pressed &&
        (commit == widget.selectedIndex || commit == _pendingCommit)) {
      // Absorbed double-tap released on the committed cell: travel,
      // layout and press-reverse simply continue; nothing restarts,
      // nothing recommits.
      _activePointer = null;
      _passivePress = false;
      _grabbedVelocity = 0;
      _phase = _positionSim != null ? _DockPhase.settling : _DockPhase.idle;
      if (_phase == _DockPhase.idle) {
        _settleTarget = null;
        _stopPositionTicker();
      }
      setState(() {});
      return;
    }
    _activePointer = null;
    _reverse(_press);
    _reverse(_elevation);
    _glowCenter = null;
    // Up may have a newer position than the last move; the dock may also
    // have resized. Resolve the final hit and lens using the current geometry.
    // Commit is the cell under the release position — the fling velocity
    // only seeds the settle spring, it never moves the commit cell
    // (release-hit contract, INVENTORY §5.2 item 8, wins over the
    // spec §E.2 fling projection).
    if (_phase == _DockPhase.dragging) {
      _position.value = g.fractionalForDx(e.localPosition.dx);
    }
    // Seed the settle with the velocity the lens actually has: the
    // fling while dragging, the live travel velocity for a press
    // that never grabbed, or the interrupted travel velocity for a
    // quick tap on another tab — never a hard zero restart.
    final seed = _phase == _DockPhase.dragging
        ? _velocityCells
        : (_passivePress
              ? _positionVelocity
              : _grabbedVelocity * _holdDecay(e.timeStamp));
    _passivePress = false;
    _relaxJelly();
    _animateLayoutTo(commit);
    _settleTo(commit.toDouble(), velocity: seed);
    _velocityCells = 0;
    _accelerationCells = 0;
    _grabbedVelocity = 0;
    if (commit == widget.selectedIndex) _pendingCommit = null;
    setState(() {});
    if (commit != widget.selectedIndex && commit != _pendingCommit) {
      _pendingCommit = commit;
      HapticFeedback.selectionClick();
      widget.onSelect(commit);
    }
  }

  void _onCancel(PointerEvent e) {
    if (e.pointer != _activePointer) return;
    final alreadyCancelled = _phase == _DockPhase.cancelled;
    final seed = _phase == _DockPhase.dragging
        ? _velocityCells
        : (_passivePress ? _positionVelocity : _grabbedVelocity);
    _activePointer = null;
    _passivePress = false;
    _reverse(_press);
    _reverse(_elevation);
    _glowCenter = null;
    _velocityCells = 0;
    _accelerationCells = 0;
    _relaxJelly();
    _animateLayoutTo(widget.selectedIndex);
    // _cancelSelection already started this settle; restarting it on
    // the Up/Cancel that follows was a visible double-settle. The
    // guards in _settleTo/_animateLayoutTo also absorb a passive
    // press cancelling onto the target it was already heading to.
    if (!alreadyCancelled) {
      _settleTo(widget.selectedIndex.toDouble(), velocity: seed);
    } else if (_positionSim == null) {
      _phase = _DockPhase.idle;
      _settleTarget = null;
      _stopPositionTicker();
    } else {
      _phase = _DockPhase.settling;
    }
    _grabbedVelocity = 0;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = DockLiquidStyle.resolve(
      level: widget.glassLevel,
      scheme: scheme,
      highContrast: MediaQuery.highContrastOf(context),
    );
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _dockWidth = constraints.maxWidth;
        final content = SizedBox(
          height: widget.height,
          child: RawGestureDetector(
            gestures: {
              _DockDragRecognizer:
                  GestureRecognizerFactoryWithHandlers<_DockDragRecognizer>(
                    _DockDragRecognizer.new,
                    (recognizer) {
                      recognizer.isOwner = (pointer) =>
                          pointer == _activePointer;
                      recognizer.phase = () => _phase;
                      recognizer.onOwnerRejected = _cancelSelection;
                    },
                  ),
            },
            child: MouseRegion(
              onEnter: (e) {
                if (e.kind == ui.PointerDeviceKind.touch) return;
                _hoverOpacity = 1;
                _hoverPosition = e.localPosition;
                setState(() {});
              },
              onHover: (e) {
                if (e.kind == ui.PointerDeviceKind.touch) return;
                _hoverPosition = e.localPosition;
                setState(() {});
              },
              onExit: (e) {
                _hoverOpacity = 0;
                _hoverPosition = null;
                setState(() {});
              },
              child: Listener(
                // Opaque: the whole dock rectangle must hit-test. With the
                // default deferToChild behavior, taps landing between glyphs
                // (most of each cell's area) were swallowed entirely — a real
                // cause of "I tapped it and nothing happened".
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onCancel,
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _position,
                      _press,
                      _elevation,
                      _jelly,
                      _layout,
                    ]),
                    builder: (context, _) {
                      final g = DockGeometry(
                        width: constraints.maxWidth,
                        count: widget.items.length,
                        weights: _weights,
                      );
                      final pos = _position.value;
                      final press = Curves.easeOut.transform(_press.value);
                      final elevation = Curves.easeOut.transform(
                        _elevation.value,
                      );
                      // Live spring velocity; while a grab holds the
                      // lens, the interrupted velocity stands in so
                      // stretch/clarity do not snap off at the grab
                      // and back on at the release.
                      final effectiveVelocity = _positionSim != null
                          ? _positionVelocity
                          : ((_isPressed &&
                                    !_passivePress &&
                                    _phase == _DockPhase.pressed)
                                ? _grabbedVelocity
                                : 0.0);
                      final velocityStretch = disableAnimations
                          ? 0.0
                          : 0.08 *
                                DockJelly.saturate(effectiveVelocity.abs() / 4);
                      final stretch = disableAnimations
                          ? 0.0
                          : (_jelly.value + velocityStretch).clamp(
                              DockJelly.maxCompression,
                              DockJelly.maxStretch,
                            );
                      final baseLensRect = g.lensRectFor(pos, widget.height);
                      final rawLensRect = DockJelly.lensRect(
                        baseLensRect,
                        stretch,
                        elevation,
                      );
                      // The floating surface has rounded corners; a small inset
                      // keeps the scaled lens inside that contour as it settles.
                      final edgeInset = widget.floating
                          ? DockTokens.pillInset
                          : 0.0;
                      // Preserve the lens centre, including spring
                      // overshoot past the end cell, and shrink the
                      // deformed width near an edge instead of shifting
                      // the centre back. The press scale below is only
                      // a visual Transform; the measured rect is the
                      // layout rect.
                      final targetCenter = rawLensRect.center.dx
                          .clamp(0.0, g.width)
                          .toDouble();
                      final availableHalf = math.min(
                        targetCenter,
                        g.width - targetCenter,
                      );
                      final fitWidth = math.max(
                        2 * (availableHalf - edgeInset),
                        1.0,
                      );
                      final lensRect = rawLensRect.width > fitWidth
                          ? Rect.fromCenter(
                              center: Offset(
                                targetCenter,
                                rawLensRect.center.dy,
                              ),
                              width: fitWidth,
                              height: rawLensRect.height,
                            )
                          : rawLensRect;
                      final scaleX = (1 + 0.035 * press).clamp(
                        0.0,
                        2 * (availableHalf - edgeInset) / lensRect.width,
                      );
                      final scaleY = (1 + 0.05 * press).clamp(
                        0.0,
                        widget.height / lensRect.height,
                      );
                      // The spring can overshoot the end cell while the pressed
                      // lens is stretched. Keep the entire transformed lens in
                      // the dock without changing pointer or spring state.
                      final halfWidth = lensRect.width * scaleX / 2;
                      final centerX = lensRect.center.dx
                          .clamp(
                            halfWidth + edgeInset,
                            g.width - halfWidth - edgeInset,
                          )
                          .toDouble();
                      final clampedLensRect = lensRect.shift(
                        Offset(centerX - lensRect.center.dx, 0),
                      );
                      final pageBackdrop =
                          widget.backdrop ?? ColorBackdrop(scheme.surface);
                      // Pill refracts the page backdrop directly. The
                      // old three-layer combined backdrop (surface +
                      // page + captured accent tab row) re-captured
                      // the tab row and re-composited every animation
                      // frame — double-tap stutter. The accent glyph
                      // row above the pill keeps the selected state
                      // vivid without being magnified through it.
                      final pillBackdrop = pageBackdrop;
                      final stack = Stack(
                        // The pressed pill grows past the panel by
                        // design; clipping would shear its corners.
                        clipBehavior: Clip.none,
                        children: [
                          // Desktop hover wash.
                          if (_hoverPosition != null && _hoverOpacity > 0)
                            Positioned.fromRect(
                              rect: g.cellRect(
                                g.indexForDx(_hoverPosition!.dx),
                                widget.height,
                              ),
                              child: _HoverHighlight(opacity: _hoverOpacity),
                            ),
                          // Always-present selected lens. It follows the
                          // finger while dragging and settles on the
                          // committed cell; pressing only elevates it.
                          Positioned.fromRect(
                            rect: clampedLensRect,
                            child: RepaintBoundary(
                              child: Transform.scale(
                                key: const ValueKey('dock-lens'),
                                scaleX: scaleX,
                                scaleY: scaleY,
                                child: DockLiquidLens(
                                  level: widget.glassLevel,
                                  backdrop: pillBackdrop,
                                  elevation: elevation,
                                  // Travelling lens clears and bends
                                  // what it passes; at rest clarity is
                                  // exactly 0 and the tinted pill is
                                  // back. Derived from the existing
                                  // position animation — no new ticker,
                                  // no extra backdrop sample.
                                  clarity: disableAnimations
                                      ? 0
                                      : math.max(
                                          DockLiquidLens.travelClarity(pos),
                                          DockJelly.saturate(
                                            effectiveVelocity.abs() / 3,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                          // Glyph row owns semantics and hit geometry.
                          _glyphRow(g, pos, press, scheme, interactive: true),
                          // Painted touch glow above the lens/glyphs.
                          if (!disableAnimations &&
                              _glowCenter != null &&
                              press > 0)
                            Positioned.fill(
                              child: _TouchGlow(
                                center: _glowCenter!,
                                strength: press,
                                peakAlpha: style.glowPeak,
                                size: Size(g.width, widget.height),
                              ),
                            ),
                        ],
                      );
                      return DockLiquidSurface(
                        level: widget.glassLevel,
                        floating: widget.floating,
                        floatingT: widget.floatingT,
                        height: widget.height,
                        backdrop: pageBackdrop,
                        child: stack,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        return content;
      },
    );
  }

  Widget _glyphRow(
    DockGeometry g,
    double pos,
    double press,
    ColorScheme scheme, {
    bool interactive = false,
  }) {
    return Stack(
      children: [
        for (var i = 0; i < widget.items.length; i++)
          Positioned.fromRect(
            rect: g.cellRect(i, widget.height),
            child: Semantics(
              excludeSemantics: true,
              button: true,
              selected: i == widget.selectedIndex,
              label: widget.items[i].label,
              onTap: interactive ? () => widget.onSelect(i) : null,
              child: Container(
                key: interactive ? ValueKey('dock-item-$i') : null,
                child: _DockGlyph(
                  item: widget.items[i],
                  proximity: _proximityFor(i, pos, press),
                  pressed: _isPressed && i == _hitIndex,
                  pressValue: press,
                  scheme: scheme,
                ),
              ),
            ),
          ),
      ],
    );
  }

  double _proximityFor(int i, double pos, double press) {
    final base = (1 - (pos - i).abs()).clamp(0, 1).toDouble();
    if (_isPressed && i == _hitIndex) {
      // The cell under the finger lights fully while touched, even before
      // the lens travels — press feedback must not wait for motion.
      return base > press ? base : press;
    }
    return base;
  }
}

class _DockGlyph extends StatelessWidget {
  const _DockGlyph({
    required this.item,
    required this.proximity,
    required this.pressed,
    required this.pressValue,
    required this.scheme,
  });

  final DockItem item;
  final double proximity;
  final bool pressed;
  final double pressValue;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(
      scheme.onSurfaceVariant,
      DockLiquidStyle.vividAccent(scheme),
      proximity,
    )!;
    final textTheme = Theme.of(context).textTheme;
    final scale = 1 + 0.08 * proximity + (pressed ? 0.07 * pressValue : 0);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.scale(
          scale: scale,
          child: Icon(item.icon, size: DockTokens.iconSize, color: color),
        ),
        const SizedBox(height: DockTokens.glyphGap),
        Text(
          item.label,
          style: textTheme.labelMedium?.copyWith(
            color: color,
            fontSize: DockTokens.labelSize,
            fontWeight: proximity > 0.5 ? FontWeight.w600 : FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
