import 'package:flutter/material.dart';

import 'springs.dart';

/// One pushed layer in the shell's page stack.
class PageLayer {
  PageLayer({required this.builder, this.onSheetDrag});

  final WidgetBuilder builder;

  /// While a layer is up, a left-edge drag drives the same controller that
  /// runs the push transition — one motion for animation and gesture.
  final VoidCallback? onSheetDrag;
}

/// A minimal two-level page stack with a shared-motion transition:
///
/// * Push: 450 ms, incoming page slides in from 25% of the width with the
///   emphasized cubic, tinted by a surface-color overlay that lifts as it
///   arrives (no opacity pass over the whole page); the page beneath slides
///   out to -25% and is tinted as it gets covered — both driven by the one
///   controller value.
/// * Drag back: a left-edge drag writes the controller value directly
///   (clamped away from the exact ends so the layer never flickers);
///   release past half the width, or a fast rightward flick, completes the
///   pop with a 350 ms settle; otherwise the page springs back.
/// * Everything is interruptible: a drag can grab the page mid-push.
class PageStack extends StatefulWidget {
  const PageStack({super.key, required this.base, required this.controller});

  final Widget base;
  final PageStackController controller;

  @override
  State<PageStack> createState() => _PageStackState();
}

class PageStackController extends ChangeNotifier {
  PageLayer? _layer;
  PageLayer? get layer => _layer;

  final AnimationController animation;
  PageStackController(TickerProvider vsync)
      : animation = AnimationController(
          vsync: vsync,
          duration: const Duration(milliseconds: 450),
          reverseDuration: const Duration(milliseconds: 350),
        );

  bool get isUp => _layer != null;

  void dispose() {
    animation.dispose();
    super.dispose();
  }

  void push(PageLayer layer) {
    _layer = layer;
    notifyListeners();
    animation.animateTo(
      1,
      duration: const Duration(milliseconds: 450),
      curve: SpringTailCurve(
        const SpringDescription(mass: 1, stiffness: 170, damping: 24),
        seconds: 0.45,
      ),
    );
  }

  Future<void> pop() async {
    if (_layer == null) return;
    await animation.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.fastEaseInToSlowEaseOut,
    );
    _layer = null;
    notifyListeners();
  }

  void dragTo(double progress) {
    // progress: 0 = fully shown, 1 = fully dragged away.
    animation.value = (1 - progress).clamp(0.001, 0.999).toDouble();
  }

  Future<void> settleDrag({required bool complete}) async {
    if (complete) {
      await animation.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.fastEaseInToSlowEaseOut,
      );
      _layer = null;
      notifyListeners();
    } else {
      animation.animateTo(
        1,
        duration: const Duration(milliseconds: 350),
        curve: SpringTailCurve(
          const SpringDescription(mass: 1, stiffness: 260, damping: 26),
          seconds: 0.35,
        ),
      );
    }
  }
}

class _PageStackState extends State<PageStack> {
  PageStackController get _ctrl => widget.controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: Listenable.merge([_ctrl, _ctrl.animation]),
      builder: (context, _) {
        final layer = _ctrl.layer;
        final t = _ctrl.animation.value;
        final width = MediaQuery.sizeOf(context).width;
        const slideCurve = Curves.easeInOutCubicEmphasized;
        final slideT = slideCurve.transform(t);
        // Incoming fade: overlay of pure surface color that lifts between
        // 10% and 60% of the travel (color laid over, not widget opacity).
        final inOverlay =
            1 - const Interval(0.1, 0.6, curve: Curves.easeOutCubic).transform(t);
        final outOverlay =
            const Interval(0, 0.45, curve: Curves.easeIn).transform(t) * 0.9;
        return Stack(
          children: [
            // Base page: slides out a quarter width and tints over.
            Transform.translate(
              offset: Offset(-0.25 * width * slideT, 0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  widget.base,
                  if (layer != null && outOverlay > 0)
                    IgnorePointer(
                      child: ColoredBox(
                        color: scheme.surface.withValues(alpha: outOverlay),
                      ),
                    ),
                ],
              ),
            ),
            if (layer != null)
              Transform.translate(
                offset: Offset(0.25 * width * (1 - slideT), 0),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    layer.builder(context),
                    if (inOverlay > 0.01)
                      IgnorePointer(
                        child: ColoredBox(
                          color: scheme.surface.withValues(alpha: inOverlay),
                        ),
                      ),
                    // Left-edge drag-back strip.
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 28,
                      child: _DragBackStrip(controller: _ctrl),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DragBackStrip extends StatelessWidget {
  const _DragBackStrip({required this.controller});

  final PageStackController controller;

  @override
  Widget build(BuildContext context) {
    double startX = 0;
    double lastX = 0;
    DateTime lastT = DateTime.fromMillisecondsSinceEpoch(0);
    double velocityX = 0; // px per second
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        startX = e.position.dx;
        lastX = startX;
        lastT = DateTime.now();
        velocityX = 0;
      },
      onPointerMove: (e) {
        final now = DateTime.now();
        final dt = now.difference(lastT).inMicroseconds / 1e6;
        if (dt > 0) {
          velocityX = (e.position.dx - lastX) / dt;
          lastX = e.position.dx;
          lastT = now;
        }
        final width = MediaQuery.sizeOf(context).width;
        controller.dragTo(((e.position.dx - startX) / width).clamp(0, 1));
      },
      onPointerUp: (e) {
        final width = MediaQuery.sizeOf(context).width;
        final progress = (e.position.dx - startX) / width;
        controller.settleDrag(
          complete: progress > 0.5 || velocityX > width, // > 1 screen / s
        );
      },
      onPointerCancel: (_) => controller.settleDrag(complete: false),
      child: const SizedBox.expand(),
    );
  }
}
