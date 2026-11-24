import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import 'glass_adapter.dart';
import 'glass_rim_painter.dart';
import 'liquid_glass.dart';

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
  /// lens margins.
  Rect lensRectFor(double pos, double height) => Rect.fromLTWH(
        pos * cellWidth + 5,
        6,
        cellWidth - 10,
        height - 12,
      );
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

/// Jelly stretch (spec §A.9), pure Dart so the formula is unit-testable
/// without a widget tree.
///
/// target = 0.2 * saturate(|velocity| / 3) − 0.15 * saturate(braking / 25),
/// braking = max(0, −acceleration · sign(velocity)),
/// saturate(x) = 1 − 2 / (e^(2x) + 1).
/// Fast moves stretch up to +20%, hard braking compresses to −15%.
/// The lens rect deforms: width × (1 + stretch), height ×
/// (1 − stretch * 1.4) — the lens gets wider and flatter, it is not a
/// painted stretch.
abstract final class DockJelly {
  static const double maxStretch = GlassTokens.dockJellyMaxStretch;
  static const double maxCompression = GlassTokens.dockJellyMaxCompression;
  static const double aspect = GlassTokens.dockJellyAspect;
  static const double settleTolerance =
      GlassTokens.dockJellySettleTolerance;

  static double saturate(double x) => 1 - 2 / (math.exp(2 * x) + 1);

  static double stretchTarget({
    required double velocityCellsPerSec,
    required double accelerationCellsPerSec2,
  }) {
    final velocity = velocityCellsPerSec;
    final braking = math.max(
        0.0, -accelerationCellsPerSec2 * velocity.sign);
    final target = 0.2 * saturate(velocity.abs() / 3) -
        0.15 * saturate(braking / 25);
    return target.clamp(maxCompression, maxStretch);
  }

  /// Applies the jelly deformation (plus the lift growth) to [base],
  /// keeping the rect centered on the base center.
  static Rect lensRect(Rect base, double stretch, double lift) {
    final width = math.max(
        base.width * (1 + stretch) + 2 * GlassTokens.dockLensGrowth * lift,
        GlassTokens.dockLensMinWidth * lift +
            base.width * (1 + stretch) * (1 - lift));
    final height =
        base.height * (1 - stretch * aspect) + 2 * GlassTokens.dockLensGrowth * lift * 0.5;
    final center = base.center;
    return Rect.fromCenter(
      center: center,
      width: math.max(width, 1),
      height: math.max(height, 1),
    );
  }
}

/// Lift discipline (spec §A.10): the lens only drops once it is fully
/// raised AND has arrived — lift ≥ 0.975 and distance to target ≤ 0.04.
/// A single tap therefore always shows one complete lift, never a
/// half-raised flicker.
abstract final class DockLiftDiscipline {
  static const double minLift = GlassTokens.dockLiftMinForDrop;
  static const double maxDistance = GlassTokens.dockLiftMaxDistanceForDrop;

  static bool shouldDrop({
    required double lift,
    required double distanceToTarget,
  }) {
    return lift >= minLift && distanceToTarget <= maxDistance;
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

/// Flat HCT chassis under the selected tab (spec §A.4): a single flat
/// colour, never a gradient. Colour comes from the scheme's secondary
/// hue/chroma at tone 90 (light) / 4 (dark), alpha 0.85; it fades out
/// as the lens lifts: alpha × (1 − lift).
class DockChassis extends StatelessWidget {
  const DockChassis({
    super.key,
    required this.color,
    required this.borderRadius,
    required this.lift,
  });

  /// Base chassis colour at lift 0 (alpha 0.85).
  final Color color;
  final BorderRadius borderRadius;

  /// Current lens lift, 0..1.
  final double lift;

  /// The colour actually painted: alpha x (1 - lift).
  Color get effectiveColor => color.withValues(
      alpha: (color.a * (1 - lift.clamp(0.0, 1.0))).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: effectiveColor,
        borderRadius: borderRadius,
      ),
    );
  }
}

/// The Dock's own glass pill (stage 1): the `flutter_liquid_glasses`
/// surface as a transition pill — frosted at standard (refraction
/// zeroed), refractive at ultra — until the own shader (stage 2) takes
/// over and this becomes the fallback. The pill itself has zero
/// dispersion: the rainbow lives only on the lens edge.
class DockGlassPill extends StatelessWidget {
  const DockGlassPill({
    super.key,
    required this.glassLevel,
    required this.cornerRadius,
    required this.tint,
    required this.child,
  });

  final XushiGlassLevel glassLevel;
  final double cornerRadius;
  final Color tint;
  final Widget child;

  /// True at standard: the pill is whole-frost (blur = hazeBlur),
  /// no bending, no dispersion.
  bool get isStandardFrost => glassLevel == XushiGlassLevel.standard;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return XushiGlassSurface(
      level: glassLevel,
      cornerRadius: cornerRadius,
      tint: tint,
      // The pill renders the Dock pill recipe (zero dispersion,
      // per-brightness saturation, standard whole-frost) — see
      // DockGlassMapping.dockPillOptics (fix record B). Without this
      // the surface falls back to the package navigation recipe and
      // the claimed pill values never take effect.
      optics: DockGlassMapping.dockPillOptics(
        glassLevel,
        brightness: scheme.brightness,
      ),
      child: child,
    );
  }
}

/// The raised transparent lens (spec §A.2): negative refraction −4.3,
/// bevel 5.5, dispersion 6.5, rim, endShade, 0.67dp side line. Built
/// only while lift > 0. The own shader renders it when available;
/// otherwise [XushiDockGlassFilter] falls back to frost-only (blur +
/// tint + haze approximation) and says so — never fake refraction.
class DockGlassLens extends StatelessWidget {
  const DockGlassLens({
    super.key,
    required this.level,
    required this.borderRadius,
    required this.lift,
    required this.highlightX,
    required this.highlightStrength,
  });

  final XushiGlassLevel level;
  final BorderRadius borderRadius;
  final double lift;
  final double highlightX;
  final double highlightStrength;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final table =
        DockGlassUniformTable.forBrightness(scheme.brightness, scheme);
    // Lens shadow (spec §A.5): alpha 0.055 * lift, dark x3, blur 5,
    // offset (0, 8). The shadow sits outside the clip, so the
    // DecoratedBox wraps the ClipRRect (fix record G).
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: GlassTokens.dockLensShadowAlpha(
                  lift, scheme.brightness),
            ),
            blurRadius: 5,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          XushiDockGlassFilter(
            level: level,
            table: table,
            lift: lift,
            glowX: highlightX,
            glowStrength: highlightStrength,
            child: const SizedBox.expand(),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: XushiGlassRimPainter(
                brightness: scheme.brightness,
                shineStrength: table.shineStrength,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Second pass of the selected glyph, drawn inside the lens and bent
/// (spec §A.3): magnified 1 + 0.16 * lift, tinted with
/// `ColorFilter.srcIn`, clipped to the lens rect. Ultra bends it
/// through the lens-content shader (stage 3, ImageFiltered proof);
/// standard only clips, never bends. Semantics are excluded: the row
/// below already owns the item's node.
class DockLensContent extends StatelessWidget {
  const DockLensContent({
    super.key,
    required this.item,
    required this.lift,
    required this.bend,
    required this.scheme,
  });

  final DockItem item;
  final double lift;
  final bool bend;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final scale = 1 + GlassTokens.dockLensMagnify * lift;
    final glyph = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(item.icon, size: 21, color: Colors.white),
        const SizedBox(height: 2),
        Text(
          item.label,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: Colors.white, fontSize: 11),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    final tinted = ColorFiltered(
      colorFilter: ColorFilter.mode(
          scheme.onPrimaryContainer, BlendMode.srcIn),
      child: Transform.scale(scale: scale, child: glyph),
    );
    if (!bend) return tinted;
    // Lens-content brightness (spec §A.3: 1 light / 1.33 dark) is
    // fed to the bend shader so the copy brightens in dark mode
    // (fix record F).
    final lensContentBrightness =
        DockGlassUniformTable.forBrightness(scheme.brightness, scheme)
            .lensContentBrightness;
    return XushiDockLensContentFilter(
      lift: lift,
      brightness: lensContentBrightness,
      child: tinted,
    );
  }
}

/// Desktop hover wash (spec §A.11/§E.3): `onSurface` at alpha
/// 0.08 × opacity, following the cursor. Touch-synthesized hover
/// events are ignored by the caller.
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

/// Touch glow (spec §A.7): radial light centered on the finger,
/// reach 28 × (1 + 3 × spread), peak 0.06, wash 0.7. The gradient
/// radius is the reach; the peak is the centre alpha.
class _TouchGlow extends StatelessWidget {
  const _TouchGlow({
    required this.center,
    required this.strength,
    required this.size,
  });

  final Offset center;
  final double strength;
  final Size size;

  @override
  Widget build(BuildContext context) {
    if (strength <= 0.001) return const SizedBox.shrink();
    final reach = GlassTokens.dockGlowReach *
        (1 + 3 * GlassTokens.dockGlowSpread);
    final peak = GlassTokens.dockGlowPeak * strength * strength;
    return IgnorePointer(
      child: CustomPaint(
        painter: _DockGlowPainter(
          center: center,
          reach: reach,
          peak: peak,
          wash: GlassTokens.dockGlowWash,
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
    required this.wash,
  });

  final Offset center;
  final double reach;
  final double peak;
  final double wash;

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
    // Whole-pane wash mixed in at 0.7 of the peak.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Colors.white.withValues(alpha: peak * wash * 0.3),
    );
  }

  @override
  bool shouldRepaint(covariant _DockGlowPainter oldDelegate) =>
      oldDelegate.center != center ||
      oldDelegate.peak != peak ||
      oldDelegate.reach != reach;
}

/// Sequetra's navigation dock, rebuilt on our own glass.
///
/// One renderer behind the public API, so the shell and the theme
/// center need no changes. The motion core is the old plain bar's,
/// unchanged — one pointer at a time, explicit state machine, press
/// feedback in the same frame the finger lands, direct-follow lens
/// while dragging, release commits the cell under the release
/// position, cancel never commits.
///
/// Stack order, bottom to top (code-study §1.5):
/// chassis → hover wash → raised glass lens (lift > 0 only) → glyph
/// row → lens content (lifted + glass only). The bar itself is the
/// own pill ([DockGlassPill], stage-1 transition) at standard/ultra,
/// and the plain themed surface at none. The whole Dock sits in one
/// [RepaintBoundary]: the bar rebuilds only while the lens or the
/// press is moving.
///
/// The old dock glass is gone: no `flutter_liquid_glasses` body or
/// lens surface in this file beyond the transition pill, no
/// the 0.3.6 library bar, no outline/sheens pretending
/// to be refraction. Cancel behaviour is the plain bar's everywhere:
/// a cancelled drag never commits (the library's "settle on the
/// nearest tab" is gone with the library).
class NavigationDock extends StatelessWidget {
  const NavigationDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    this.floating = true,
    this.height = 64,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;
  final bool floating;
  final double height;

  @override
  Widget build(BuildContext context) {
    return _CustomDockBar(
      items: items,
      selectedIndex: selectedIndex,
      onSelect: onSelect,
      glassLevel: glassLevel,
      floating: floating,
      height: height,
    );
  }
}

class _CustomDockBar extends StatefulWidget {
  const _CustomDockBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    required this.floating,
    required this.height,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;
  final bool floating;
  final double height;

  @override
  State<_CustomDockBar> createState() => _CustomDockBarState();
}

class _CustomDockBarState extends State<_CustomDockBar>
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
  late final AnimationController _lift = AnimationController(
    vsync: this,
    duration:
        const Duration(milliseconds: GlassTokens.dockLiftDurationMs),
  );
  late final AnimationController _jelly = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  _DockPhase _phase = _DockPhase.idle;
  int? _activePointer;
  int _hitIndex = 0;
  Offset _downPosition = Offset.zero;
  double _lastDx = 0;
  Duration _lastStamp = Duration.zero;
  double _velocityCells = 0; // index-space velocity, cells per second
  double _accelerationCells = 0;
  double _previousVelocityCells = 0;

  // Lift discipline state.
  bool _pendingDrop = false;
  double _dropTarget = 0;
  bool _dropping = false;

  // Touch glow + desktop hover.
  Offset? _glowCenter;
  double _glowStrength = 0;
  Offset? _hoverPosition;
  double _hoverOpacity = 0;

  bool get _isGlass => widget.glassLevel != XushiGlassLevel.none;

  bool get _isPressed =>
      _activePointer != null && _phase != _DockPhase.cancelled;

  bool _isVerticalIntent(Offset position) {
    final delta = position - _downPosition;
    return delta.dy.abs() > kTouchSlop && delta.dy.abs() >= delta.dx.abs();
  }

  @override
  void initState() {
    super.initState();
    _dropTarget = widget.selectedIndex.toDouble();
    _position.addListener(_checkDropLift);
    _lift.addListener(_checkDropLift);
  }

  void _checkDropLift() {
    if (!_pendingDrop || _dropping) return;
    if (!DockLiftDiscipline.shouldDrop(
      lift: _lift.value,
      distanceToTarget: (_position.value - _dropTarget).abs(),
    )) {
      return;
    }
    _dropping = true;
    _pendingDrop = false;
    _lift.reverse().whenComplete(() {
      _dropping = false;
      if (mounted) setState(() {});
    });
    if (mounted) setState(() {});
  }

  void _cancelSelection() {
    if (_activePointer == null || _phase == _DockPhase.cancelled) return;
    _press.reverse();
    _velocityCells = 0;
    _accelerationCells = 0;
    _glowStrength = 0;
    _settleTo(widget.selectedIndex.toDouble());
    // Keep the owner until Up/Cancel; a second finger cannot revive selection.
    _phase = _DockPhase.cancelled;
    setState(() {});
  }

  @override
  void didUpdateWidget(_CustomDockBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activePointer == null &&
        widget.selectedIndex != oldWidget.selectedIndex) {
      _phase = _DockPhase.settling;
      _position.animateWith(SpringSimulation(
          MotionSprings.dockTravel,
          _position.value,
          widget.selectedIndex.toDouble(),
          _position.velocity.clamp(-_maxSpringVelocity, _maxSpringVelocity)));
      _dropTarget = widget.selectedIndex.toDouble();
      _pendingDrop = true;
    }
    if (oldWidget.glassLevel == XushiGlassLevel.none &&
        widget.glassLevel != XushiGlassLevel.none) {
      _lift.value = 0;
      _pendingDrop = false;
    }
  }

  @override
  void dispose() {
    // An in-flight pointer retains its old hit-test path after unmounting.
    _activePointer = null;
    _position.dispose();
    _press.dispose();
    _lift.dispose();
    _jelly.dispose();
    super.dispose();
  }

  void _settleTo(double target) {
    _phase = _DockPhase.settling;
    _dropTarget = target;
    _pendingDrop = true;
    _position.animateWith(SpringSimulation(
        MotionSprings.dockSettle,
        _position.value,
        target,
        _velocityCells.clamp(-_maxSpringVelocity, _maxSpringVelocity)));
  }

  void _driveJelly() {
    final target = DockJelly.stretchTarget(
      velocityCellsPerSec: _velocityCells,
      accelerationCellsPerSec2: _accelerationCells,
    );
    if ((target - _jelly.value).abs() < DockJelly.settleTolerance) return;
    _jelly.animateWith(_DockSpring.jelly.toSimulation(
      _jelly.value,
      target,
      _velocityCells * 0.1,
    ));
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
    // Pressed: the lens rises (250 ms) and the touch glow ignites at
    // the finger. The drop is deferred to _checkDropLift.
    _pendingDrop = false;
    _lift.forward();
    _glowCenter = e.localPosition;
    _glowStrength = 1;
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
        fractional = (widget.items.length - 1) +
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
    _glowStrength = 0;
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
    _velocityCells = 0;
    _accelerationCells = 0;
    _glowStrength = 0;
    _settleTo(widget.selectedIndex.toDouble());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.floating ? 32 : 0);
    final table =
        DockGlassUniformTable.forBrightness(scheme.brightness, scheme);
    return LayoutBuilder(builder: (context, constraints) {
      final g =
          DockGeometry(width: constraints.maxWidth, count: widget.items.length);
      final content = SizedBox(
        height: widget.height,
        child: RawGestureDetector(
          gestures: {
            _DockDragRecognizer:
                GestureRecognizerFactoryWithHandlers<_DockDragRecognizer>(
              _DockDragRecognizer.new,
              (recognizer) {
                recognizer.isOwner = (pointer) => pointer == _activePointer;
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
                  animation: Listenable.merge(
                      [_position, _press, _lift, _jelly]),
                  builder: (context, _) {
                    final pos = _position.value;
                    final press = Curves.easeOut.transform(_press.value);
                    final lift = _lift.value;
                    final stretch = _jelly.value
                        .clamp(DockJelly.maxCompression, DockJelly.maxStretch);
                    final baseLensRect = g.lensRectFor(pos, widget.height);
                    final rawLensRect = DockJelly.lensRect(
                        baseLensRect, stretch, _isGlass ? lift : 0);
                    // The floating surface has rounded corners; a small inset
                    // keeps the scaled lens inside that contour as it settles.
                    final edgeInset = widget.floating ? 5.0 : 0.0;
                    // Preserve the exact cell center while pressed: reduce the
                    // horizontal stretch near an edge before shifting the lens.
                    final targetCenter = rawLensRect.center.dx
                        .clamp(g.cellWidth / 2, g.width - g.cellWidth / 2);
                    final availableHalf = targetCenter < g.width / 2
                        ? targetCenter
                        : g.width - targetCenter;
                    // Fit the layout rect itself to the space around the
                    // target center. The press scale below is only a visual
                    // Transform — the measured rect is the layout rect, so
                    // a lifted lens wider than the edge cell would otherwise
                    // stick out past the dock edge (CI #124: 3.16 dp at a
                    // 240 dp dock). Shrinking the rect keeps the center
                    // under the finger; the center clamp below then has
                    // nothing left to shift.
                    final fitWidth = math.max(
                      2 * (availableHalf - edgeInset),
                      1.0,
                    );
                    final lensRect = rawLensRect.width > fitWidth
                        ? Rect.fromCenter(
                            center: Offset(
                              targetCenter.toDouble(),
                              rawLensRect.center.dy,
                            ),
                            width: fitWidth,
                            height: rawLensRect.height,
                          )
                        : rawLensRect;
                    final scaleX = (1 + 0.05 * press).clamp(
                        0.0,
                        2 * (availableHalf - edgeInset) / lensRect.width);
                    final scaleY = (1 + 0.08 * press)
                        .clamp(0.0, widget.height / lensRect.height);
                    // The spring can overshoot the end cell while the pressed
                    // lens is stretched. Keep the entire transformed lens in
                    // the dock without changing pointer or spring state.
                    final halfWidth = lensRect.width * scaleX / 2;
                    final centerX = lensRect.center.dx
                        .clamp(halfWidth + edgeInset,
                            g.width - halfWidth - edgeInset)
                        .toDouble();
                    final clampedLensRect = lensRect.shift(
                        Offset(centerX - lensRect.center.dx, 0));
                    final chassisRect = g.lensRectFor(
                        widget.selectedIndex.toDouble(), widget.height);
                    final lensIndex =
                        pos.round().clamp(0, widget.items.length - 1);
                    final stack = Stack(
                      children: [
                        // 1. Flat HCT chassis under the selected tab.
                        if (_isGlass)
                          Positioned.fromRect(
                            rect: chassisRect,
                            child: DockChassis(
                              color: GlassTokens.dockChassisColor(scheme),
                              borderRadius: BorderRadius.circular(28),
                              lift: lift,
                            ),
                          ),
                        // 2. Desktop hover wash.
                        if (_hoverPosition != null && _hoverOpacity > 0)
                          Positioned(
                            left: (_hoverPosition!.dx - g.cellWidth / 2)
                                .clamp(0.0, g.width - g.cellWidth),
                            top: 0,
                            width: g.cellWidth,
                            height: widget.height,
                            child: _HoverHighlight(opacity: _hoverOpacity),
                          ),
                        // 3. Raised glass lens — only while lift > 0.
                        // At level none the resting lens is the tint +
                        // rim highlight, always present (old behaviour).
                        if (_isGlass && lift > 0)
                          Positioned.fromRect(
                            rect: clampedLensRect,
                            child: RepaintBoundary(
                              child: Transform.scale(
                                key: const ValueKey('dock-lens'),
                                scaleX: scaleX,
                                scaleY: scaleY,
                                child: DockGlassLens(
                                  level: widget.glassLevel,
                                  borderRadius: BorderRadius.circular(28),
                                  lift: lift,
                                  highlightX:
                                      (0.5 + _position.velocity * 0.05)
                                          .clamp(0.15, 0.85),
                                  highlightStrength: 0.55 + 0.45 * press,
                                ),
                              ),
                            ),
                          )
                        else if (!_isGlass)
                          Positioned.fromRect(
                            rect: clampedLensRect,
                            child: RepaintBoundary(
                              child: Transform.scale(
                                key: const ValueKey('dock-lens'),
                                scaleX: scaleX,
                                scaleY: scaleY,
                                child: XushiLensHighlight(
                                  borderRadius: BorderRadius.circular(26),
                                  tint: scheme.primaryContainer,
                                  highlightX:
                                      (0.5 + _position.velocity * 0.05)
                                          .clamp(0.15, 0.85),
                                  highlightStrength: 0.55 + 0.45 * press,
                                ),
                              ),
                            ),
                          ),
                        // 4. Glyph row.
                        _glyphRow(pos, press, scheme, interactive: true),
                        // 5. Lens content: the selected glyph drawn a
                        // second time, bent inside the lens (ultra only
                        // bends; standard only clips). Lifted + glass only.
                        // The copy hides below half lift so the row
                        // owns the icon again during the drop tail.
                        if (_isGlass && lift > 0.5)
                          Positioned.fromRect(
                            rect: clampedLensRect,
                            child: ExcludeSemantics(
                              child: ClipRRect(
                                key: const ValueKey('dock-lens-content'),
                                borderRadius: BorderRadius.circular(28),
                                child: DockLensContent(
                                  item: widget.items[lensIndex],
                                  lift: lift,
                                  bend: widget.glassLevel ==
                                      XushiGlassLevel.ultra,
                                  scheme: scheme,
                                ),
                              ),
                            ),
                          ),
                        // Touch glow, above the pill, below nothing else
                        // that needs the finger.
                        if (_glowCenter != null && _glowStrength > 0)
                          Positioned.fill(
                            child: _TouchGlow(
                              center: _glowCenter!,
                              strength: _glowStrength,
                              size: Size(g.width, widget.height),
                            ),
                          ),
                      ],
                    );
                    if (!_isGlass) return stack;
                    return DockGlassPill(
                      glassLevel: widget.glassLevel,
                      cornerRadius: widget.floating ? 32 : 0,
                      tint: table.pillTint,
                      child: stack,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      if (!widget.floating) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: _isGlass ? null : scheme.surface,
            border: Border(
              top: BorderSide(color: scheme.outlineVariant, width: 0.5),
            ),
          ),
          child: content,
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          color: _isGlass ? null : scheme.surfaceContainer,
          borderRadius: radius,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.5,
          ),
          // FlClash dock shadows (dark x3). At glass levels the pill
          // carries its own tint + haze; the shadow is what separates
          // the bar from a flat light page.
          boxShadow: _isGlass
              ? GlassTokens.dockShadows(scheme.brightness)
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 28,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        child: content,
      );
    });
  }

  Widget _glyphRow(double pos, double press, ColorScheme scheme,
      {bool interactive = false}) {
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
      scheme.onPrimaryContainer,
      proximity,
    )!;
    final textTheme = Theme.of(context).textTheme;
    final scale = pressed ? 1 + 0.13 * pressValue : 1.0;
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
          style: textTheme.labelMedium?.copyWith(color: color, fontSize: 11),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
