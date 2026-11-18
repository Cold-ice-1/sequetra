import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../motion/motion.dart';
import '../theme/theme_settings.dart';
import 'glass_adapter.dart';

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

// Raw events drive the lens; arena decisions only keep horizontal dragging
// separate from ancestor scrolling. Resolve each pointer independently so an
// ignored second finger cannot make an ancestor claim the owner's gesture.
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

/// Sequetra's navigation dock, rebuilt for input correctness:
///
/// * One pointer at a time: the first pointer down owns the gesture;
///   every other pointer is ignored until it ends.
/// * Explicit state machine: idle -> pressed -> dragging -> settling.
/// * Press feedback is immediate: the pressed glyph scales and lights in
///   the same frame the finger lands.
/// * While dragging, the lens position is written *directly* from the
///   finger position (center-based mapping) — no simulation in the loop,
///   so follow latency is zero and fast direction changes cannot desync.
/// * Release commits the cell under the *release* position, then a
///   spring settle runs, seeded with
///   the tracked release velocity. Cancel never commits.
///
/// Glass: the Dock is two package glass layers. Its floating body is one
/// [XushiGlassSurface] (flutter_liquid_glasses — real Impeller refraction
/// at Ultra, frosted blur at Standard, plain surface at None); the moving
/// lens is a second [XushiGlassSurface] at the same level, sitting above
/// the body surface and below the glyph row so the glyphs are never
/// sampled into the refraction. At level none the lens stays a tint + rim
/// highlight ([XushiLensHighlight]) and no filter is mounted. The old
/// self-made shader lens is retired from the Dock; its code stays in
/// lib/ui/liquid_glass.dart, still used by the theme center's proof card.
///
/// Why the lens is glass now: the old highlight was a pure DecoratedBox
/// (tint + white gradient + rim) with no BackdropFilter, so it could
/// never bend anything — and the body surface's shader uniforms only
/// cover the body's own bounds, so moving the lens changed no uniform.
/// Cost: one more backdrop pass per Dock frame; the lens keeps its own
/// RepaintBoundary and only repaints while it moves. On a flat solid
/// background the refraction is still invisible — that is a background
/// problem, not a rendering-path problem. The refraction bends within
/// 44px of an edge at Ultra, and the page content slides under the
/// Dock (see shell.dart), so the backdrop is no longer a flat solid.
class NavigationDock extends StatefulWidget {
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
  State<NavigationDock> createState() => _NavigationDockState();
}

class _NavigationDockState extends State<NavigationDock>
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

  _DockPhase _phase = _DockPhase.idle;
  int? _activePointer;
  int _hitIndex = 0;
  Offset _downPosition = Offset.zero;
  double _lastDx = 0;
  Duration _lastStamp = Duration.zero;
  double _velocityCells = 0; // index-space velocity, cells per second

  bool get _isPressed =>
      _activePointer != null && _phase != _DockPhase.cancelled;

  bool _isVerticalIntent(Offset position) {
    final delta = position - _downPosition;
    return delta.dy.abs() > kTouchSlop && delta.dy.abs() >= delta.dx.abs();
  }

  void _cancelSelection() {
    if (_activePointer == null || _phase == _DockPhase.cancelled) return;
    _press.reverse();
    _velocityCells = 0;
    _settleTo(widget.selectedIndex.toDouble());
    // Keep the owner until Up/Cancel; a second finger cannot revive selection.
    _phase = _DockPhase.cancelled;
    setState(() {});
  }

  @override
  void didUpdateWidget(NavigationDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activePointer == null &&
        widget.selectedIndex != oldWidget.selectedIndex) {
      _phase = _DockPhase.settling;
      _position.animateWith(SpringSimulation(
          MotionSprings.dockTravel,
          _position.value,
          widget.selectedIndex.toDouble(),
          _position.velocity.clamp(-_maxSpringVelocity, _maxSpringVelocity)));
    }
  }

  @override
  void dispose() {
    // An in-flight pointer retains its old hit-test path after unmounting.
    _activePointer = null;
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  void _settleTo(double target) {
    _phase = _DockPhase.settling;
    _position.animateWith(SpringSimulation(
        MotionSprings.dockSettle,
        _position.value,
        target,
        _velocityCells.clamp(-_maxSpringVelocity, _maxSpringVelocity)));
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
    _hitIndex = g.indexForDx(e.localPosition.dx);
    _press.forward();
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
      _velocityCells = _velocityCells * 0.6 + v * 0.4;
    }
    _lastDx = dx;
    _lastStamp = e.timeStamp;
    if (_phase == _DockPhase.pressed &&
        (e.position.dx - _downPosition.dx).abs() > kTouchSlop) {
      _phase = _DockPhase.dragging;
    }
    if (_phase == _DockPhase.dragging) {
      // Direct follow: the lens center is the finger. No simulation here.
      _position.value = g.fractionalForDx(dx);
      final hit = g.indexForDx(dx);
      if (hit != _hitIndex) {
        _hitIndex = hit;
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
    // Up may have a newer position than the last move; the dock may also
    // have resized. Resolve the final hit and lens using the current geometry.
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
    _settleTo(widget.selectedIndex.toDouble());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.floating ? 32 : 0);
    // Report the Dock's level for the package-glass diagnostics (the
    // body and the lens share it, so they share a render path).
    PackageGlassDiagnostics.instance.dockLevel = widget.glassLevel;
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
            child: AnimatedBuilder(
              animation: Listenable.merge([_position, _press]),
              builder: (context, _) {
                final pos = _position.value;
                final press = Curves.easeOut.transform(_press.value);
                final stretch =
                    (_position.velocity * 0.02).clamp(-0.10, 0.18).toDouble();
                final baseLensRect = g.lensRectFor(pos, widget.height);
                // The floating surface has rounded corners; a small inset
                // keeps the scaled lens inside that contour as it settles.
                final edgeInset = widget.floating ? 5.0 : 0.0;
                // Preserve the exact cell center while pressed: reduce the
                // horizontal stretch near an edge before shifting the lens.
                final targetCenter = baseLensRect.center.dx
                    .clamp(g.cellWidth / 2, g.width - g.cellWidth / 2);
                final availableHalf = targetCenter < g.width / 2
                    ? targetCenter
                    : g.width - targetCenter;
                final scaleX = ((1 + stretch) * (1 + 0.05 * press)).clamp(
                    0.0, 2 * (availableHalf - edgeInset) / baseLensRect.width);
                final scaleY = ((1 - stretch * 0.35) * (1 + 0.08 * press))
                    .clamp(0.0, widget.height / baseLensRect.height);
                // The spring can overshoot the end cell while the pressed
                // lens is stretched. Keep the entire transformed lens in
                // the dock without changing pointer or spring state.
                final halfWidth = baseLensRect.width * scaleX / 2;
                final centerX = baseLensRect.center.dx
                    .clamp(
                        halfWidth + edgeInset, g.width - halfWidth - edgeInset)
                    .toDouble();
                final lensRect = baseLensRect
                    .shift(Offset(centerX - baseLensRect.center.dx, 0));
                return Stack(
                  children: [
                    Positioned.fromRect(
                      rect: lensRect,
                      child: RepaintBoundary(
                        child: Transform.scale(
                          key: const ValueKey('dock-lens'),
                          scaleX: scaleX,
                          scaleY: scaleY,
                          // Two glass layers now: the lens is a real
                          // package surface at the Dock's level (refracts
                          // at Ultra, frosted at Standard), above the
                          // body surface and below the glyph row. At
                          // level none it stays a cheap tint + rim
                          // highlight with no filter mounted. Position,
                          // press scale and spring stretch are unchanged.
                          // The velocity-driven sheen of the old
                          // highlight is gone with it; press feedback
                          // now comes from the glyph proximity lighting.
                          child: widget.glassLevel == XushiGlassLevel.none
                              ? XushiLensHighlight(
                                  borderRadius: BorderRadius.circular(26),
                                  tint: scheme.primaryContainer,
                                  highlightX:
                                      (0.5 + _position.velocity * 0.05)
                                          .clamp(0.15, 0.85),
                                  highlightStrength: 0.55 + 0.45 * press,
                                )
                              : XushiGlassSurface(
                                  key: const ValueKey('dock-lens-surface'),
                                  level: widget.glassLevel,
                                  cornerRadius: 26,
                                  child: const SizedBox.expand(),
                                ),
                        ),
                      ),
                    ),
                    // Background-independent edge cues for the floating
                    // Dock (2026-11-18): on a flat light page the
                    // refraction bend and the package rim are invisible,
                    // so the Dock reads as nothing at all. A 0.5px
                    // outline and a top-weighted specular sheen sit
                    // above the body + lens glass and below the glyphs.
                    // 高光 ≠ 折射: the sheen is pure decoration — it
                    // bends nothing and must never be presented as
                    // refraction; it only keeps the glass edge readable
                    // where the backdrop is a flat solid. Geometry,
                    // gestures and springs are untouched.
                    if (widget.floating)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            border: Border.all(
                              color: scheme.outlineVariant,
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    if (widget.floating)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.12),
                                Colors.white.withValues(alpha: 0),
                              ],
                              stops: const [0.0, 0.5],
                            ),
                          ),
                        ),
                      ),
                    _glyphRow(pos, press, scheme, interactive: true),
                  ],
                );
              },
            ),
          ),
        ),
      );
      if (!widget.floating) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(
              top: BorderSide(color: scheme.outlineVariant, width: 0.5),
            ),
          ),
          child: content,
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 28,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        // The Dock's first glass layer: the body surface refracts the
        // page content beneath the Dock (real refraction at Ultra,
        // frosted blur at Standard, plain surface at None). The moving
        // lens above it is the second layer; level mapping lives in
        // glass_adapter.dart.
        child: RepaintBoundary(
          child: XushiGlassSurface(
            level: widget.glassLevel,
            cornerRadius: 32,
            fallbackColor: scheme.surfaceContainer,
            child: content,
          ),
        ),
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
