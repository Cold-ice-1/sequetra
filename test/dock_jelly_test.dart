import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Jelly formula contract (spec §A.9), pure Dart:
/// target = 0.2 * saturate(|velocity| / 3) − 0.15 * saturate(braking / 25),
/// braking = max(0, −acceleration · sign(velocity)),
/// saturate(x) = 1 − 2 / (e^(2x) + 1).
/// Fast moves stretch up to +20%, hard braking compresses to −15%;
/// the rect deforms width × (1 + stretch), height × (1 − stretch * 1.4).
void main() {
  test('saturate maps 0 to 0 and saturates toward 1', () {
    expect(DockJelly.saturate(0), closeTo(0, 1e-9));
    expect(DockJelly.saturate(3), greaterThan(0.99));
    expect(DockJelly.saturate(0.5), greaterThan(0));
    expect(DockJelly.saturate(0.5), lessThan(0.5));
  });

  test('still finger means no stretch', () {
    expect(
        DockJelly.stretchTarget(
            velocityCellsPerSec: 0, accelerationCellsPerSec2: 0),
        closeTo(0, 1e-9));
  });

  test('fast move stretches toward +20% and never past it', () {
    final fast = DockJelly.stretchTarget(
        velocityCellsPerSec: 100, accelerationCellsPerSec2: 0);
    expect(fast, greaterThan(0.19));
    expect(fast, lessThanOrEqualTo(DockJelly.maxStretch));
    expect(
        DockJelly.stretchTarget(
            velocityCellsPerSec: 1000, accelerationCellsPerSec2: 0),
        closeTo(0.20, 0.001));
  });

  test('hard braking compresses toward -15%', () {
    // Moving right, then decelerating hard: velocity +2,
    // acceleration −250 (braking = 250). Velocity 2, not 3: at
    // velocity 3 the stretch term (0.2 * saturate(1) ≈ 0.152) already
    // exceeds the largest possible braking term (0.15), so no braking
    // could ever compress — the formula (spec §A.9) only compresses
    // below v ≈ 2.92. At velocity 2 the braking term wins.
    final braking = DockJelly.stretchTarget(
        velocityCellsPerSec: 2, accelerationCellsPerSec2: -250);
    expect(braking, lessThan(0));
    expect(braking, greaterThanOrEqualTo(DockJelly.maxCompression));
    // Accelerating in the direction of travel is not braking.
    final speeding = DockJelly.stretchTarget(
        velocityCellsPerSec: 2, accelerationCellsPerSec2: 250);
    expect(speeding, greaterThan(braking));
  });

  test('rect deforms wider and flatter, centred on the base centre', () {
    const base = Rect.fromLTWH(100, 6, 90, 52);
    final stretched = DockJelly.lensRect(base, 0.2, 0);
    expect(stretched.width, closeTo(90 * 1.2, 0.01));
    expect(stretched.height, closeTo(52 * (1 - 0.2 * 1.4), 0.01));
    expect(stretched.center, base.center);
    final compressed = DockJelly.lensRect(base, -0.15, 0);
    expect(compressed.width, closeTo(90 * 0.85, 0.01));
    expect(compressed.height, closeTo(52 * (1 + 0.15 * 1.4), 0.01));
  });

  test('lift grows the lens 8 dp per side and respects the minimum width',
      () {
    const base = Rect.fromLTWH(100, 6, 90, 52);
    final lifted = DockJelly.lensRect(base, 0, 1);
    expect(lifted.width, closeTo(90 + 16, 0.01));
    expect(lifted.width, greaterThanOrEqualTo(84));
    final narrow = DockJelly.lensRect(
        const Rect.fromLTWH(100, 6, 40, 52), 0, 1);
    expect(narrow.width, greaterThanOrEqualTo(84));
  });

  test('rubber band grows sub-linearly and keeps its sign', () {
    expect(dockRubberBand(0, 35), 0);
    expect(dockRubberBand(10, 35), greaterThan(0));
    expect(dockRubberBand(10, 35), lessThan(10));
    expect(dockRubberBand(-10, 35), lessThan(0));
    expect(dockRubberBand(1000, 35), lessThan(35));
    expect(dockRubberBand(1000, 35), greaterThan(30));
  });
}
