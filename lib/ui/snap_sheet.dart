import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../motion/motion.dart';
import 'global_glass.dart';
import 'springs.dart';

/// A physical bottom sheet with proportional detents (original
/// implementation, following the studied arbitration principles):
///
/// * Detents are fractions of the available height (keyboard inset
///   subtracted), recomputed every frame.
/// * One pointer stream is arbitrated by hand: dragging up grows the sheet
///   first, leftover scrolls the content; dragging down drains the content
///   scroll first, leftover shrinks the sheet. Overshoot below the lowest
///   detent is allowed and decides dismissal.
/// * Release projects the extent with the fling velocity (iOS-style fast
///   projection) and picks the nearest detent; a strong fling settles on a
///   slightly under-damped spring, a weak one critically damped.
///
/// The extent controller holds a *fraction* of the available
/// height, not pixels (1.2.3). Keyboard animation then needs no
/// rescaling pass: height = fraction × available is computed in
/// the same frame the inset changes, so the sheet tracks the
/// keyboard exactly instead of lagging one post-frame correction
/// behind it, and a settle spring is never fought by a rescale.
/// The content widget is built once per parent rebuild and passed
/// through the extent animation as an identical instance, so
/// drag/spring/keyboard frames relayout the panel without
/// rebuilding (or repainting) the form inside it.
class SnapSheet extends StatefulWidget {
  const SnapSheet({
    super.key,
    required this.detents,
    required this.onClosed,
    required this.builder,
  });

  /// Ascending height fractions; the first is the opening stop.
  final List<double> detents;
  final VoidCallback onClosed;

  /// Builds the scrollable content; drive scrolling through the given
  /// controller (the sheet owns and arbitrates it).
  final Widget Function(BuildContext context, ScrollController scroll) builder;

  @override
  State<SnapSheet> createState() => SnapSheetState();
}

class SnapSheetState extends State<SnapSheet>
    with SingleTickerProviderStateMixin {
  /// Sheet height as a fraction of the available height.
  late final AnimationController _extent = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  final ScrollController _scroll = ScrollController();

  double _pointerVelocity = 0; // px/s, smoothed
  double _lastY = 0;
  Duration _lastStamp = Duration.zero;
  int? _activePointer;
  bool _settlingToClose = false;
  double _extentAtDownPx = 0;
  Timer? _closeTimer;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _springTo(widget.detents.first, 0, strong: false);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _extent.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _springTo(
    double targetFraction,
    double velocityFraction, {
    required bool strong,
  }) {
    if (_reduceMotion) {
      // Reduced motion: land on the detent instantly, no spring.
      _extent.stop();
      _extent.value = targetFraction;
      return;
    }
    _extent.animateWith(
      SpringSimulation(
        XushiSprings.sheetSettle(strong: strong),
        _extent.value,
        targetFraction,
        velocityFraction,
      ),
    );
  }

  void close({double velocityFraction = 0}) {
    if (_settlingToClose) return;
    _settlingToClose = true;
    // Keep the fling velocity: zeroing it made a fast downward
    // throw visibly brake before closing.
    _springTo(0, velocityFraction, strong: velocityFraction.abs() > 0.5);
    if (_reduceMotion) {
      widget.onClosed();
      return;
    }
    // Matches the sheetSettle spring's visible settle time; the
    // timer is cancelled if the user grabs the sheet mid-close.
    _closeTimer?.cancel();
    _closeTimer = Timer(MotionTokens.sheetClose, () {
      if (mounted && _settlingToClose) widget.onClosed();
    });
  }

  /// Keyboard just opened: expand to the top detent so the form
  /// and its actions clear the keyboard instead of being squeezed
  /// into the lowest stop above it. Already there (the common
  /// single-detent case) is a no-op — the fraction model keeps
  /// the sheet at its detent through the inset animation.
  void _onKeyboardOpened() {
    if (_settlingToClose || _activePointer != null) return;
    if (_extent.value < widget.detents.last - 0.01) {
      _springTo(widget.detents.last, 0, strong: false);
    }
  }

  void _onDown(PointerDownEvent e, double available) {
    if (_activePointer != null) return; // first pointer owns the sheet
    // Grabbing the sheet during its close animation cancels the
    // close: previously the pending timer still fired onClosed
    // under the user's finger and the sheet vanished mid-drag.
    if (_settlingToClose) {
      _settlingToClose = false;
      _closeTimer?.cancel();
      _closeTimer = null;
    }
    _activePointer = e.pointer;
    _extentAtDownPx = _extent.value * available;
    _extent.stop();
    _lastY = e.position.dy;
    _lastStamp = e.timeStamp;
    _pointerVelocity = 0;
  }

  void _onMove(PointerMoveEvent e, double available) {
    if (e.pointer != _activePointer || available <= 0) return;
    final dt = (e.timeStamp - _lastStamp).inMicroseconds / 1e6;
    final dy = e.position.dy - _lastY;
    _lastY = e.position.dy;
    _lastStamp = e.timeStamp;
    if (dt > 0) {
      final v = dy / dt;
      _pointerVelocity = _pointerVelocity * 0.7 + v * 0.3;
    }
    var extentPx = _extent.value * available;
    if (dy < 0) {
      // Dragging up: grow first, leftover scrolls content.
      final room = (available - extentPx).clamp(0, double.infinity).toDouble();
      final grow = (-dy).clamp(0, room).toDouble();
      extentPx += grow;
      final leftover = -dy - grow;
      if (leftover > 0 && _scroll.hasClients) {
        final next = (_scroll.offset + leftover)
            .clamp(0, _scroll.position.maxScrollExtent)
            .toDouble();
        _scroll.jumpTo(next);
      }
    } else if (dy > 0) {
      // Dragging down: drain content scroll first, leftover shrinks sheet.
      var rest = dy;
      if (_scroll.hasClients && _scroll.offset > 0) {
        final consume = _scroll.offset.clamp(0, rest).toDouble();
        _scroll.jumpTo(_scroll.offset - consume);
        rest -= consume;
      }
      extentPx -= rest;
    }
    _extent.value = (extentPx / available).clamp(0, 1.02).toDouble();
  }

  void _onUp(PointerUpEvent e, double available) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _settle(available);
  }

  void _onCancel(PointerCancelEvent e, double available) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _settle(available);
  }

  void _settle(double available) {
    if (available <= 0) return;
    final stops = widget.detents.map((f) => f * available).toList();
    final extentPx = _extent.value * available;
    // Pointer velocity is positive when moving down; extent velocity
    // is its negation. Project where the sheet is heading.
    final projected = extentPx - _pointerVelocity * 0.099;
    // Dismiss when the projection falls clearly below the lowest
    // stop, or on a decisive downward fling from near it. The old
    // 0.55-of-stop threshold demanded an unrealistically long drag
    // (especially with the keyboard up) and read as "won't close".
    // Only a drag that started at (near) the lowest stop can
    // dismiss; from a higher stop the same pull settles back to
    // the lowest stop instead of closing under the finger.
    final fromLowest = _extentAtDownPx <= stops.first + 24;
    final dismiss =
        fromLowest &&
        (projected < stops.first - 110 ||
            (_pointerVelocity > 700 && extentPx < stops.first + 24));
    // Directional snap: a deliberate pull past the starting stop
    // settles on the adjacent stop even if it never crossed the
    // midpoint, so short drags still expand/collapse the sheet
    // instead of springing back (which trapped the taller form's
    // save button below the fold).
    double targetPx;
    if (dismiss) {
      targetPx = 0;
    } else if (extentPx > _extentAtDownPx + 24) {
      targetPx = stops.firstWhere(
        (c) => c > _extentAtDownPx + 24,
        orElse: () => stops.last,
      );
    } else if (extentPx < _extentAtDownPx - 24) {
      targetPx = stops.lastWhere(
        (c) => c < _extentAtDownPx - 24,
        orElse: () => stops.first,
      );
    } else {
      targetPx = stops.reduce(
        (a, b) => (projected - a).abs() <= (projected - b).abs() ? a : b,
      );
    }
    if (targetPx == 0) {
      close(velocityFraction: -_pointerVelocity / available);
    } else {
      _springTo(
        targetPx / available,
        -_pointerVelocity / available,
        strong: _pointerVelocity.abs() >= 300,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Deliberately reads no MediaQuery here: keyboard frames must
    // not rebuild the content. [_SnapSheetSurface] owns the inset
    // reads and receives the content as an identical instance.
    return _SnapSheetSurface(
      extent: _extent,
      onDown: _onDown,
      onMove: _onMove,
      onUp: _onUp,
      onCancel: _onCancel,
      onKeyboardOpened: _onKeyboardOpened,
      child: widget.builder(context, _scroll),
    );
  }
}

/// The sheet surface: sizes itself from the extent fraction and
/// the live available height, and paints the near-opaque panel.
/// Rebuilds on keyboard/extent frames; [child] (the form) is an
/// identical instance across those frames.
class _SnapSheetSurface extends StatefulWidget {
  const _SnapSheetSurface({
    required this.extent,
    required this.onDown,
    required this.onMove,
    required this.onUp,
    required this.onCancel,
    required this.onKeyboardOpened,
    required this.child,
  });

  final AnimationController extent;
  final void Function(PointerDownEvent, double available) onDown;
  final void Function(PointerMoveEvent, double available) onMove;
  final void Function(PointerUpEvent, double available) onUp;
  final void Function(PointerCancelEvent, double available) onCancel;
  final VoidCallback onKeyboardOpened;
  final Widget child;

  @override
  State<_SnapSheetSurface> createState() => _SnapSheetSurfaceState();
}

class _SnapSheetSurfaceState extends State<_SnapSheetSurface> {
  double _lastKeyboard = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final available =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).top;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    if (keyboard > 0 && _lastKeyboard == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onKeyboardOpened();
      });
    }
    _lastKeyboard = keyboard;
    return AnimatedBuilder(
      animation: widget.extent,
      builder: (context, child) {
        final height = (widget.extent.value * available)
            .clamp(0, available)
            .toDouble();
        return Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Listener(
              onPointerDown: (e) => widget.onDown(e, available),
              onPointerMove: (e) => widget.onMove(e, available),
              onPointerUp: (e) => widget.onUp(e, available),
              onPointerCancel: (e) => widget.onCancel(e, available),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Near-opaque underlay (see showEditorSheet):
                  // the glass panel alone lets page text ghost
                  // through; combined alpha here is ~0.998.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(alpha: 0.96),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                  ),
                  LiquidGlassPanel(
                    radius: 28,
                    topOnly: true,
                    prominent: true,
                    overContent: true,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(top: 18, child: child!),
                          Positioned(
                            top: 10,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                width: 36,
                                height: 4.5,
                                decoration: BoxDecoration(
                                  color: scheme.onSurfaceVariant.withValues(
                                    alpha: 0.35,
                                  ),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}
