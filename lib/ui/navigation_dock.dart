import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/theme_settings.dart';
import 'liquid_glass.dart';
import 'springs.dart';

class DockItem {
  const DockItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// Xushi's dynamic navigation dock (original implementation).
///
/// Interaction model, written from the studied principles:
/// * Raw pointer events (no gesture arena): down/move/up/cancel.
/// * While dragging, a stiff spring is *retargeted every move event* with
///   its current velocity preserved, so the lens chases the finger instead
///   of being pinned to it.
/// * Release commits the nearest stop; cancel springs back to the current
///   selection without committing.
/// * The lens (selection pill) stretches slightly with travel velocity and
///   swells while pressed; item glyphs tint by proximity to the lens.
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
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    reverseDuration: const Duration(milliseconds: 220),
  );

  bool _dragging = false;
  double _dragTarget = 0;

  @override
  void didUpdateWidget(NavigationDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && widget.selectedIndex != oldWidget.selectedIndex) {
      _springTo(widget.selectedIndex.toDouble(), XushiSprings.travel);
    }
  }

  @override
  void dispose() {
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  void _springTo(double target, SpringDescription spring) {
    _position.animateWith(
      SpringSimulation(spring, _position.value, target, _position.velocity),
    );
  }

  double _targetFor(double dx, double itemWidth) =>
      (dx / itemWidth).clamp(0, widget.items.length - 1).toDouble();

  void _onDown(PointerDownEvent event, double itemWidth) {
    _dragging = true;
    _dragTarget = _targetFor(event.localPosition.dx, itemWidth);
    _press.forward();
    _springTo(_dragTarget, XushiSprings.follow);
  }

  void _onMove(PointerMoveEvent event, double itemWidth) {
    if (!_dragging) return;
    _dragTarget = _targetFor(event.localPosition.dx, itemWidth);
    // Retarget every move, carrying velocity: the chase never teleports.
    _springTo(_dragTarget, XushiSprings.follow);
  }

  void _onUp(PointerUpEvent event) {
    if (!_dragging) return;
    _dragging = false;
    _press.reverse();
    final commit = _dragTarget.round().clamp(0, widget.items.length - 1);
    _springTo(commit.toDouble(), XushiSprings.travel);
    if (commit != widget.selectedIndex) widget.onSelect(commit);
  }

  void _onCancel(PointerCancelEvent event) {
    if (!_dragging) return;
    _dragging = false;
    _press.reverse();
    _springTo(widget.selectedIndex.toDouble(), XushiSprings.travel);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.floating ? 32 : 0);
    return LayoutBuilder(builder: (context, constraints) {
      final itemWidth = constraints.maxWidth / widget.items.length;
      final content = SizedBox(
        height: widget.height,
        child: Listener(
          onPointerDown: (e) => _onDown(e, itemWidth),
          onPointerMove: (e) => _onMove(e, itemWidth),
          onPointerUp: _onUp,
          onPointerCancel: _onCancel,
          child: AnimatedBuilder(
            animation: Listenable.merge([_position, _press]),
            builder: (context, _) {
              final pos = _position.value;
              final velocity = _position.velocity;
              final press = Curves.easeOut.transform(_press.value);
              final stretch =
                  (velocity * 0.02).clamp(-0.10, 0.18).toDouble();
              final lensScaleX = (1 + stretch) * (1 + 0.06 * press);
              final lensScaleY = (1 - stretch * 0.35) * (1 + 0.10 * press);
              return Stack(
                children: [
                  // Sliding lens.
                  Positioned(
                    left: pos * itemWidth + 5,
                    top: 6,
                    width: itemWidth - 10,
                    height: widget.height - 12,
                    child: Transform.scale(
                      scaleX: lensScaleX,
                      scaleY: lensScaleY,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < widget.items.length; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == widget.selectedIndex,
                            label: widget.items[i].label,
                            onTap: () => widget.onSelect(i),
                            child: _DockGlyph(
                              item: widget.items[i],
                              proximity:
                                  (1 - (pos - i).abs()).clamp(0, 1).toDouble(),
                              scheme: scheme,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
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
              color: Colors.black.withValues(alpha: 0.10),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: LiquidGlassSurface(
          level: widget.glassLevel,
          borderRadius: radius,
          fallbackColor: scheme.surfaceContainer,
          child: content,
        ),
      );
    });
  }
}

class _DockGlyph extends StatelessWidget {
  const _DockGlyph({
    required this.item,
    required this.proximity,
    required this.scheme,
  });

  final DockItem item;
  final double proximity;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(
      scheme.onSurfaceVariant,
      scheme.onPrimaryContainer,
      proximity,
    )!;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(item.icon, size: 21, color: color),
        const SizedBox(height: 2),
        Text(
          item.label,
          style: textTheme.labelMedium?.copyWith(color: color, fontSize: 11),
          maxLines: 1,
        ),
      ],
    );
  }
}
