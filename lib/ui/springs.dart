import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// Xushi's shared spring vocabulary (own implementation; parameters chosen
/// from the interaction principles studied in the reference app: fast
/// follow, soft travel, gentle settle).
class XushiSprings {
  XushiSprings._();

  /// Pointer-follow spring: stiff, slightly under-damped so the target
  /// tracks the finger with life but no wobble.
  static const SpringDescription follow =
      SpringDescription(mass: 1, stiffness: 900, damping: 27);

  /// Committed travel between dock stops.
  static const SpringDescription travel =
      SpringDescription(mass: 1, stiffness: 320, damping: 26);

  /// Sheet settle: strong flings may overshoot a touch, weak ones land
  /// critically damped.
  static SpringDescription sheetSettle({required bool strong}) =>
      SpringDescription(
        mass: 1,
        stiffness: 333,
        damping: 2 * 18.26 * (strong ? 0.8 : 1.0),
      );

  /// Soft value changes (progress, lens size).
  static const SpringDescription gentle =
      SpringDescription(mass: 1, stiffness: 180, damping: 20);
}

/// A curve that plays a [SpringSimulation] over the first [seconds] of the
/// animation, then eases the residual out linearly so the curve still lands
/// exactly on 1 — used for page pushes, where a route must finish cleanly.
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

/// Tab cross-fade duration shared by the tab switcher and its settings
/// preview.
const Duration xushiTabFadeDuration = Duration(milliseconds: 220);
