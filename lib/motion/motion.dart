import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// Sequetra's single motion vocabulary (stage-2 motion system).
///
/// Every animated component in the app takes its durations, curves and
/// spring parameters from here — no component invents its own timing.
/// Interaction rules encoded by the design:
/// * While a finger is down, controlled values follow the finger directly
///   (no simulation in the loop), so input latency is zero by construction.
/// * Springs run only after release (settle) or for programmatic changes,
///   always seeded with the current value and velocity, so an animation
///   can be interrupted and re-taken-over without a jump.
class MotionTokens {
  MotionTokens._();

  // Durations
  static const Duration pagePush = Duration(milliseconds: 420);
  static const Duration pagePop = Duration(milliseconds: 350);
  static const Duration dragSettle = Duration(milliseconds: 300);

  /// Sheet close: how long the settle spring needs to visually land
  /// before the sheet leaves the tree.
  static const Duration sheetClose = Duration(milliseconds: 400);
  static const Duration tabFade = Duration(milliseconds: 300);
  static const Duration tabSlide = Duration(milliseconds: 300);
  static const Duration pressIn = Duration(milliseconds: 110);
  static const Duration pressOut = Duration(milliseconds: 190);

  /// Small control state fades (chips, swatches, icon buttons).
  static const Duration controlFade = Duration(milliseconds: 180);

  /// Quick content cross-fades inside a page.
  static const Duration quickFade = Duration(milliseconds: 160);

  /// List/section entrance: fade + small rise, staggered per item.
  static const Duration entrance = Duration(milliseconds: 380);
  static const Duration entranceStagger = Duration(milliseconds: 45);
  static const double entranceRise = 18;

  /// Press feedback scale for tappable cards and controls.
  static const double pressScale = 0.97;

  // Curves
  static const Curve pageSlide = Curves.easeInOutCubicEmphasized;

  /// Tab travel: fast start, soft landing. The emphasized page
  /// curve's slow start reads as input lag over a one-tab hop.
  static const Curve tabCurve = Curves.fastEaseInToSlowEaseOut;
  static const Curve settle = Curves.fastEaseInToSlowEaseOut;
  static const Curve fadeIn = Curves.easeOutCubic;
  static const Curve fadeOut = Curves.easeInCubic;
}

/// Spring presets, all in the caller's value space.
class MotionSprings {
  MotionSprings._();

  /// Dock settle after a release: snappy with a barely-there overshoot.
  static const SpringDescription dockSettle = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 34,
  );

  /// Dock travel for programmatic selection changes (settings preview,
  /// external state changes) — slightly softer than a finger settle.
  static const SpringDescription dockTravel = SpringDescription(
    mass: 1,
    stiffness: 340,
    damping: 30,
  );

  /// Page push spring tail (see [SpringTailCurve]).
  static const SpringDescription pagePush = SpringDescription(
    mass: 1,
    stiffness: 170,
    damping: 24,
  );

  /// Page spring-back after an aborted edge drag.
  static const SpringDescription pageSpringBack = SpringDescription(
    mass: 1,
    stiffness: 280,
    damping: 27.5,
  );

  /// Sheet settle: strong flings may overshoot a touch, weak ones land
  /// critically damped.
  static SpringDescription sheetSettle({required bool strong}) =>
      SpringDescription(
        mass: 1,
        stiffness: 360,
        damping: 2 * 18.97 * (strong ? 0.82 : 1.0),
      );

  /// Soft value changes (progress, lens size).
  static const SpringDescription gentle = SpringDescription(
    mass: 1,
    stiffness: 190,
    damping: 21.5,
  );

  /// Press swell for cheap-material controls (LiquidPressable).
  static const SpringDescription pressSwell = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 26,
  );

  /// Editor-sheet morph entrance spring.
  static const SpringDescription sheetMorph = SpringDescription(
    mass: 1,
    stiffness: 300,
    damping: 28,
  );
}

/// Backward-compatible names used by the original lab code.
typedef XushiSprings = MotionSprings;
const Duration xushiTabFadeDuration = MotionTokens.tabFade;

/// A curve that plays a [SpringSimulation] over the first [seconds] of the
/// animation, then eases the residual out linearly so the curve still
/// lands exactly on 1 — used for page pushes, where a route must finish
/// cleanly.
class SpringTailCurve extends Curve {
  SpringTailCurve(SpringDescription spring, {required this.seconds})
    : _simulation = SpringSimulation(spring, 0, 1, 0);

  final double seconds;
  final SpringSimulation _simulation;
  late final double _residual = 1 - _simulation.x(seconds);

  @override
  double transformInternal(double t) =>
      _simulation.x(t * seconds) + _residual * t;
}
