import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';

class DockItem {
  const DockItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// The dock's single geometry source: layout, hit testing and the lens
/// all derive from these numbers, so what the user sees is exactly what
/// they can touch — by construction, not by calibration.
class DockGeometry {
  const DockGeometry({required this.width, required this.count});

  final double width;
  final int count;

  double get cellWidth => width / count;

  /// Index of the cell that *contains* [dx] — the same cell the Row lays
  /// out at that position.
  int indexForDx(double dx) =>
      (dx / cellWidth).floor().clamp(0, count - 1).toInt();

  /// Continuous lens position (in index space) whose center sits exactly
  /// under [dx].
  double fractionalForDx(double dx) =>
      ((dx - cellWidth / 2) / cellWidth).clamp(0.0, (count - 1).toDouble());

  /// Lens rect (visual) for a continuous position: the cell inset by the
  /// lens margins, inside the Kyant-style panel.
  Rect lensRectFor(double pos, double height) =>
      Rect.fromLTWH(pos * cellWidth + 5, 6, cellWidth - 10, height - 12);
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
/// effect order is vibrancy (saturation 1.5) -> blur -> SDF lens
/// refraction. Ultra uses the Kyant LiquidBottomTabs recipe
/// (panel blur 8, lens 24/24; pill lens 10/14 x press progress with
/// chromatic aberration). Standard keeps true refraction at reduced
/// strength and without dispersion, so the two levels differ in
/// optics, not in honesty: neither is a plain blur pretending to bend
/// content. [XushiGlassLevel.none] mounts no backdrop element at all.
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
    required this.accentColor,
    required this.glowPeak,
  });

  factory DockLiquidStyle.resolve({
    required XushiGlassLevel level,
    required ColorScheme scheme,
    bool highContrast = false,
  }) {
    final dark = scheme.brightness == Brightness.dark;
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
        accentColor: scheme.primary,
        glowPeak: 0,
      );
    }
    final ultra = level == XushiGlassLevel.ultra;
    // Kyant container tint (#FAFAFA / #121212 at alpha 0.4) for Ultra;
    // Standard is more opaque so its weaker lens still reads. High
    // contrast raises opacity for legibility but never disables the
    // refraction the user explicitly selected.
    final baseAlpha = ultra ? 0.40 : 0.58;
    final alpha = highContrast ? math.min(baseAlpha + 0.30, 0.92) : baseAlpha;
    return DockLiquidStyle(
      level: level,
      panelBlur: ultra ? 8 : 6,
      panelLensHeight: ultra ? 24 : 14,
      panelLensAmount: ultra ? 24 : 14,
      pillLensHeight: ultra ? 10 : 7,
      pillLensAmount: ultra ? 14 : 10,
      chromaticAberration: ultra,
      containerColor: (dark ? const Color(0xFF121212) : const Color(0xFFFAFAFA))
          .withValues(alpha: alpha),
      accentColor: scheme.primary,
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
  final Color accentColor;
  final double glowPeak;

  bool get isGlass => level != XushiGlassLevel.none;
}

/// The Dock glass panel: one [DrawBackdrop] over the captured page.
///
/// At glass levels the panel refracts the real page content sliding
/// underneath (vibrancy -> blur -> lens). Quality is pinned to
/// [GlassQuality.liquid] so device-tier classification or a high
/// contrast signal cannot silently veto the level the user picked;
/// on a backend without Impeller runtime shaders the package itself
/// degrades to blur + tint, which is a capability limit, not a
/// setting override. At [XushiGlassLevel.none] this is a clean solid
/// themed surface with no backdrop work.
class DockLiquidSurface extends StatelessWidget {
  const DockLiquidSurface({
    super.key,
    required this.level,
    required this.floating,
    required this.backdrop,
    required this.child,
  });

  final XushiGlassLevel level;
  final bool floating;
  final Backdrop backdrop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = DockLiquidStyle.resolve(
      level: level,
      scheme: scheme,
      highContrast: MediaQuery.highContrastOf(context),
    );
    if (!style.isGlass) {
      final radius = BorderRadius.circular(floating ? 32 : 0);
      return DecoratedBox(
        decoration: BoxDecoration(
          color: style.containerColor,
          borderRadius: radius,
          border: floating
              ? Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.65),
                  width: 0.8,
                )
              : Border(
                  top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                    width: 0.8,
                  ),
                ),
          boxShadow: floating
              ? GlassTokens.dockShadows(scheme.brightness)
              : null,
        ),
        child: child,
      );
    }
    return DrawBackdrop(
      backdrop: backdrop,
      shape: () => floating ? const Capsule() : const Rectangle(),
      effects: (scope) => scope
        ..vibrancy()
        ..blur(style.panelBlur)
        ..lens(style.panelLensHeight, style.panelLensAmount),
      quality: GlassQuality.liquid,
      onDrawSurface: (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = style.containerColor,
        );
      },
      isolateSurface: false,
      child: child,
    );
  }
}

/// The always-present selection pill.
///
/// At glass levels it is a second [DrawBackdrop] whose backdrop is the
/// page combined with the accent-tinted tab row, so pressing it bends
/// and magnifies the selected glyph through the lens (Ultra adds
/// chromatic aberration), exactly as in the Kyant recipe. At rest the
/// lens strength is zero and the pill reads through its surface tint
/// plus the accent glyph copy. At [XushiGlassLevel.none] it is a solid
/// primary-container pill.
class DockLiquidLens extends StatelessWidget {
  const DockLiquidLens({
    super.key,
    required this.level,
    required this.backdrop,
    required this.elevation,
  });

  final XushiGlassLevel level;

  /// Combined page + accent-row backdrop for the pill.
  final Backdrop backdrop;

  /// 0 at rest, 1 while pressed; scales the pill lens.
  final double elevation;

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
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: scheme.brightness == Brightness.dark ? 0.34 : 0.14,
              ),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      );
    }
    final progress = elevation.clamp(0.0, 1.0);
    final dark = scheme.brightness == Brightness.dark;
    return DrawBackdrop(
      backdrop: backdrop,
      shape: () => const Capsule(),
      effects: (scope) {
        scope.lens(
          style.pillLensHeight * progress,
          style.pillLensAmount * progress,
          chromaticAberration: style.chromaticAberration,
        );
        if (scope.padding < style.panelBlur) {
          scope.padding = style.panelBlur;
        }
      },
      highlight: () => Highlight.standard.copyWith(alpha: progress),
      shadow: () => GlassShadow.standard.copyWith(alpha: progress),
      innerShadow: () =>
          GlassInnerShadow(radius: 8 * progress, alpha: progress),
      quality: GlassQuality.liquid,
      receivesLight: false,
      onDrawSurface: (canvas, size) {
        final rect = Offset.zero & size;
        canvas.drawRect(
          rect,
          Paint()
            ..color = (dark ? Colors.white : Colors.black).withValues(
              alpha: 0.10 * (1 - progress),
            ),
        );
        canvas.drawRect(
          rect,
          Paint()..color = Colors.black.withValues(alpha: 0.03 * progress),
        );
      },
      isolateSurface: false,
    );
  }
}

/// Paints one accent-tinted glyph for the captured copy row.
///
/// The copy is drawn with [CustomPaint] instead of Icon/Text widgets
/// so it never duplicates semantics or finder-visible glyphs; it only
/// exists as pixels for the pill lens to magnify.
class _AccentGlyphPainter extends CustomPainter {
  _AccentGlyphPainter({
    required this.item,
    required this.color,
    required this.textDirection,
  });

  final DockItem item;
  final Color color;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(item.icon.codePoint),
        style: TextStyle(
          fontSize: 21,
          fontFamily: item.icon.fontFamily,
          package: item.icon.fontPackage,
          color: color,
        ),
      ),
      textDirection: textDirection,
    )..layout();
    final labelPainter = TextPainter(
      text: TextSpan(
        text: item.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      textDirection: textDirection,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: size.width);
    final totalHeight = iconPainter.height + 2 + labelPainter.height;
    final top = (size.height - totalHeight) / 2;
    iconPainter.paint(
      canvas,
      Offset((size.width - iconPainter.width) / 2, top),
    );
    labelPainter.paint(
      canvas,
      Offset(
        (size.width - labelPainter.width) / 2,
        top + iconPainter.height + 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _AccentGlyphPainter oldDelegate) =>
      oldDelegate.item != item ||
      oldDelegate.color != color ||
      oldDelegate.textDirection != textDirection;
}

/// Clips its child to nothing on screen while leaving it capturable
/// by a [BackdropLayer] — the accent row must exist as pixels for the
/// pill, never as visible UI.
class _Invisible extends StatelessWidget {
  const _Invisible({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(clipper: const _ClipToNothing(), child: child);
  }
}

class _ClipToNothing extends CustomClipper<Rect> {
  const _ClipToNothing();

  @override
  Rect getClip(Size size) => Rect.zero;

  @override
  bool shouldReclip(covariant CustomClipper<Rect> oldClipper) => false;
}

/// Desktop hover wash: `onSurface` at alpha 0.08 × opacity,
/// following the cursor. Touch-synthesized hover events are ignored
/// by the caller.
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
/// Standard and Ultra both refract; Ultra uses the full Kyant recipe
/// with chromatic aberration, Standard a weaker lens without
/// dispersion. None is a clean solid surface with no backdrop work.
class NavigationDock extends StatelessWidget {
  const NavigationDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    this.backdrop,
    this.floating = true,
    this.height = 64,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;

  /// Captured page backdrop the glass refracts. Null falls back to
  /// the solid surface colour as the lens source.
  final Backdrop? backdrop;
  final bool floating;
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
    required this.height,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;
  final Backdrop? backdrop;
  final bool floating;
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

  /// Captured accent-tinted tab row the selection pill magnifies.
  /// Its content only changes with theme/labels, so the capture is
  /// taken once and held, never per frame.
  final LayerBackdrop _tabsBackdrop = LayerBackdrop();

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
    _press.reverse();
    _elevation.reverse();
    _velocityCells = 0;
    _accelerationCells = 0;
    _settleTo(widget.selectedIndex.toDouble());
    // Keep the owner until Up/Cancel; a second finger cannot revive selection.
    _phase = _DockPhase.cancelled;
    setState(() {});
  }

  @override
  void didUpdateWidget(_LiquidDockBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activePointer == null &&
        widget.selectedIndex != oldWidget.selectedIndex) {
      _phase = _DockPhase.settling;
      _position.animateWith(
        SpringSimulation(
          MotionSprings.dockTravel,
          _position.value,
          widget.selectedIndex.toDouble(),
          _position.velocity.clamp(-_maxSpringVelocity, _maxSpringVelocity),
        ),
      );
    }
  }

  @override
  void dispose() {
    // An in-flight pointer retains its old hit-test path after unmounting.
    _activePointer = null;
    _position.dispose();
    _press.dispose();
    _elevation.dispose();
    _jelly.dispose();
    _tabsBackdrop.dispose();
    super.dispose();
  }

  void _settleTo(double target) {
    _phase = _DockPhase.settling;
    _position.animateWith(
      SpringSimulation(
        MotionSprings.dockSettle,
        _position.value,
        target,
        _velocityCells.clamp(-_maxSpringVelocity, _maxSpringVelocity),
      ),
    );
  }

  void _driveJelly() {
    final target = DockJelly.stretchTarget(
      velocityCellsPerSec: _velocityCells,
      accelerationCellsPerSec2: _accelerationCells,
    );
    if ((target - _jelly.value).abs() < DockJelly.settleTolerance) return;
    _jelly.animateWith(
      _DockSpring.jelly.toSimulation(
        _jelly.value,
        target,
        _velocityCells * 0.1,
      ),
    );
  }

  void _onDown(PointerDownEvent e, DockGeometry g) {
    if (_activePointer != null) return; // one owner pointer only
    _activePointer = e.pointer;
    _position.stop();
    _phase = _DockPhase.pressed;
    _downPosition = e.position;
    _lastDx = e.localPosition.dx;
    _lastStamp = e.timeStamp;
    _velocityCells = 0;
    _accelerationCells = 0;
    _previousVelocityCells = 0;
    _hitIndex = g.indexForDx(e.localPosition.dx);
    _press.forward();
    // The lens is already present; pressing only elevates it and
    // ignites the touch glow at the finger.
    _elevation.forward();
    _glowCenter = e.localPosition;
    setState(() {});
  }

  void _onMove(PointerMoveEvent e, DockGeometry g) {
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
      _driveJelly();
    }
    _lastDx = dx;
    _lastStamp = e.timeStamp;
    _glowCenter = e.localPosition;
    if (_phase == _DockPhase.pressed &&
        (e.position.dx - _downPosition.dx).abs() > kTouchSlop) {
      _phase = _DockPhase.dragging;
    }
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

  void _onUp(PointerUpEvent e, DockGeometry g) {
    if (e.pointer != _activePointer) return;
    if (_phase == _DockPhase.pressed && _isVerticalIntent(e.position)) {
      _cancelSelection();
    }
    if (_phase == _DockPhase.cancelled) {
      _onCancel(e);
      return;
    }
    _activePointer = null;
    _press.reverse();
    _elevation.reverse();
    // Up may have a newer position than the last move; the dock may also
    // have resized. Resolve the final hit and lens using the current geometry.
    // Commit is the cell under the release position — the fling velocity
    // only seeds the settle spring, it never moves the commit cell
    // (release-hit contract, INVENTORY §5.2 item 8, wins over the
    // spec §E.2 fling projection).
    if (_phase == _DockPhase.dragging) {
      _position.value = g.fractionalForDx(e.localPosition.dx);
    }
    final commit = g.indexForDx(e.localPosition.dx);
    _settleTo(commit.toDouble());
    setState(() {});
    if (commit != widget.selectedIndex) {
      HapticFeedback.selectionClick();
      widget.onSelect(commit);
    }
  }

  void _onCancel(PointerEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _press.reverse();
    _elevation.reverse();
    _velocityCells = 0;
    _accelerationCells = 0;
    _settleTo(widget.selectedIndex.toDouble());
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
        final g = DockGeometry(
          width: constraints.maxWidth,
          count: widget.items.length,
        );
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
                onPointerDown: (e) => _onDown(e, g),
                onPointerMove: (e) => _onMove(e, g),
                onPointerUp: (e) => _onUp(e, g),
                onPointerCancel: _onCancel,
                child: RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _position,
                      _press,
                      _elevation,
                      _jelly,
                    ]),
                    builder: (context, _) {
                      final pos = _position.value;
                      final press = Curves.easeOut.transform(_press.value);
                      final elevation = Curves.easeOut.transform(
                        _elevation.value,
                      );
                      final velocityStretch = disableAnimations
                          ? 0.0
                          : 0.08 *
                                DockJelly.saturate(
                                  _position.velocity.abs() / 4,
                                );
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
                      final edgeInset = widget.floating ? 5.0 : 0.0;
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
                      final pillBackdrop = style.isGlass
                          ? CombinedBackdrop.of(
                              ColorBackdrop(scheme.surface),
                              pageBackdrop,
                              _tabsBackdrop,
                            )
                          : pageBackdrop;
                      final stack = Stack(
                        // The pressed pill grows past the panel by
                        // design; clipping would shear its corners.
                        clipBehavior: Clip.none,
                        children: [
                          // Accent-tinted tab copy: invisible on
                          // screen, captured for the pill lens.
                          if (style.isGlass)
                            Positioned.fill(
                              child: ExcludeSemantics(
                                child: IgnorePointer(
                                  child: _Invisible(
                                    child: BackdropLayer(
                                      backdrop: _tabsBackdrop,
                                      child: Row(
                                        children: [
                                          for (final item in widget.items)
                                            Expanded(
                                              child: CustomPaint(
                                                painter: _AccentGlyphPainter(
                                                  item: item,
                                                  color: style.accentColor,
                                                  textDirection:
                                                      Directionality.of(
                                                        context,
                                                      ),
                                                ),
                                                size: Size.infinite,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          // Desktop hover wash.
                          if (_hoverPosition != null && _hoverOpacity > 0)
                            Positioned(
                              left: (_hoverPosition!.dx - g.cellWidth / 2)
                                  .clamp(0.0, g.width - g.cellWidth),
                              top: 0,
                              width: g.cellWidth,
                              height: widget.height,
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
                                ),
                              ),
                            ),
                          ),
                          // Glyph row owns semantics and hit geometry.
                          _glyphRow(pos, press, scheme, interactive: true),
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
    double pos,
    double press,
    ColorScheme scheme, {
    bool interactive = false,
  }) {
    return Row(
      children: [
        for (var i = 0; i < widget.items.length; i++)
          Expanded(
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
      scheme.primary,
      proximity,
    )!;
    final textTheme = Theme.of(context).textTheme;
    final scale = 1 + 0.08 * proximity + (pressed ? 0.07 * pressValue : 0);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.scale(
          scale: scale,
          child: Icon(item.icon, size: 21, color: color),
        ),
        const SizedBox(height: 2),
        Text(
          item.label,
          style: textTheme.labelMedium?.copyWith(
            color: color,
            fontSize: 11,
            fontWeight: proximity > 0.5 ? FontWeight.w600 : FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
