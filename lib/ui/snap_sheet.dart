import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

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
  double? _lastAvailable;
  double _lastKeyboard = 0;
  double _extentAtDown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final maxExtent = _availableHeight(context);
      _springTo(widget.detents.first * maxExtent, 0, strong: false);
    });
  }

  @override
  void dispose() {
    _extent.dispose();
    _scroll.dispose();
    super.dispose();
  }

  double _availableHeight(BuildContext context) {
    final mq = MediaQuery.of(context);
    return mq.size.height - mq.viewInsets.bottom - mq.padding.top;
  }

  void _springTo(double target, double velocity, {required bool strong}) {
    _extent.animateWith(
      SpringSimulation(
        XushiSprings.sheetSettle(strong: strong),
        _extent.value,
        target,
        velocity,
      ),
    );
  }

  void close() {
    _settlingToClose = true;
    _springTo(0, 0, strong: false);
    Future.delayed(const Duration(milliseconds: 420), () {
      if (mounted && _settlingToClose) widget.onClosed();
    });
  }

  void _onDown(PointerDownEvent e) {
    if (_activePointer != null) return; // first pointer owns the sheet
    _activePointer = e.pointer;
    _extentAtDown = _extent.value;
    _extent.stop();
    _lastY = e.position.dy;
    _lastStamp = e.timeStamp;
    _pointerVelocity = 0;
  }

  void _onMove(PointerMoveEvent e, double maxExtent) {
    if (e.pointer != _activePointer) return;
    final dt = (e.timeStamp - _lastStamp).inMicroseconds / 1e6;
    final dy = e.position.dy - _lastY;
    _lastY = e.position.dy;
    _lastStamp = e.timeStamp;
    if (dt > 0) {
      final v = dy / dt;
      _pointerVelocity = _pointerVelocity * 0.7 + v * 0.3;
    }
    var extent = _extent.value;
    if (dy < 0) {
      // Dragging up: grow first, leftover scrolls content.
      final room = (maxExtent - extent).clamp(0, double.infinity).toDouble();
      final grow = (-dy).clamp(0, room).toDouble();
      extent += grow;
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
      extent -= rest;
    }
    _extent.value = extent.clamp(0, maxExtent * 1.02).toDouble();
  }

  void _onUp(PointerUpEvent e, double maxExtent) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _settle(maxExtent);
  }

  void _onCancel(PointerCancelEvent e, double maxExtent) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _settle(maxExtent);
  }

  void _settle(double maxExtent) {
    final stops = widget.detents.map((f) => f * maxExtent).toList();
    // Pointer velocity is positive when moving down; extent velocity
    // is its negation. Project where the sheet is heading.
    final projected = _extent.value - _pointerVelocity * 0.099;
    // Dismiss when the projection falls clearly below the lowest
    // stop, or on a decisive downward fling from near it. The old
    // 0.55-of-stop threshold demanded an unrealistically long drag
    // (especially with the keyboard up) and read as "won't close".
    // Only a drag that started at (near) the lowest stop can
    // dismiss; from a higher stop the same pull settles back to
    // the lowest stop instead of closing under the finger.
    final fromLowest = _extentAtDown <= stops.first + 24;
    final dismiss =
        fromLowest &&
        (projected < stops.first - 110 ||
            (_pointerVelocity > 700 && _extent.value < stops.first + 24));
    // Directional snap: a deliberate pull past the starting stop
    // settles on the adjacent stop even if it never crossed the
    // midpoint, so short drags still expand/collapse the sheet
    // instead of springing back (which trapped the taller form's
    // save button below the fold).
    double target;
    if (dismiss) {
      target = 0;
    } else if (_extent.value > _extentAtDown + 24) {
      target = stops.firstWhere(
        (c) => c > _extentAtDown + 24,
        orElse: () => stops.last,
      );
    } else if (_extent.value < _extentAtDown - 24) {
      target = stops.lastWhere(
        (c) => c < _extentAtDown - 24,
        orElse: () => stops.first,
      );
    } else {
      target = stops.reduce(
        (a, b) => (projected - a).abs() <= (projected - b).abs() ? a : b,
      );
    }
    if (target == 0) {
      close();
    } else {
      _springTo(
        target,
        -_pointerVelocity,
        strong: _pointerVelocity.abs() >= 300,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final available = _availableHeight(context);
    // Keyboard opening/closing changes the available height. Rescale
    // the extent by the same ratio so the sheet keeps its detent
    // fraction instead of suddenly sitting above the top stop —
    // which used to swallow the whole dismiss drag.
    final last = _lastAvailable;
    if (last != null && last > 0 && (available - last).abs() > 1) {
      if (_activePointer == null && !_settlingToClose) {
        final scaled = _extent.value * available / last;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _activePointer == null) {
            _extent.value = scaled.clamp(0, available).toDouble();
          }
        });
      }
    }
    _lastAvailable = available;
    // Keyboard just opened: expand to the top detent so the form
    // and its actions clear the keyboard instead of being squeezed
    // into the lowest stop above it.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    if (keyboard > 0 && _lastKeyboard == 0 && !_settlingToClose) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _activePointer == null && !_settlingToClose) {
          _springTo(widget.detents.last * available, 0, strong: false);
        }
      });
    }
    _lastKeyboard = keyboard;
    return AnimatedBuilder(
      animation: _extent,
      builder: (context, _) {
        final height = _extent.value.clamp(0, available).toDouble();
        return Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Listener(
              onPointerDown: _onDown,
              onPointerMove: (e) => _onMove(e, available),
              onPointerUp: (e) => _onUp(e, available),
              onPointerCancel: (e) => _onCancel(e, available),
              child: LiquidGlassPanel(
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
                      Positioned.fill(
                        top: 18,
                        child: widget.builder(context, _scroll),
                      ),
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
            ),
          ),
        );
      },
    );
  }
}
