import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/theme_settings.dart';

/// Tab content container, rebuilt (beta.3) around a single position
/// source per mode instead of AnimatedSwitcher's dual-child crossfade,
/// which painted exiting + entering pages simultaneously, dropped page
/// state, and queued competing animations on rapid switches.
///
/// * Slide mode: a [PageView] whose controller is the one animation
///   owner. User swiping is disabled (the dock drives), page state is
///   kept alive across switches, and a new selection simply retargets
///   the in-flight animation — no queue, no jump.
/// * Fade mode: the same [PageView] jumps to the selected page, with a
///   short opacity settle. Keeping one container preserves visited page state
///   when the animation mode changes.
class XushiTabView extends StatefulWidget {
  const XushiTabView({
    super.key,
    required this.index,
    required this.animation,
    required this.children,
  });

  final int index;
  final XushiTabAnimation animation;
  final List<Widget> children;

  @override
  State<XushiTabView> createState() => _XushiTabViewState();
}

class _XushiTabViewState extends State<XushiTabView>
    with SingleTickerProviderStateMixin {
  late final PageController _controller = PageController(
    initialPage: widget.index,
    keepPage: false,
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: MotionTokens.tabFade,
    value: 1,
  );

  @override
  void didUpdateWidget(XushiTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final modeChanged = widget.animation != oldWidget.animation;
    final indexChanged = widget.index != oldWidget.index;
    // Reduced motion: every mode lands instantly, no slide/fade
    // travel at all (previously slide mode still animated).
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_controller.hasClients && (modeChanged || indexChanged)) {
      if (modeChanged ||
          reduceMotion ||
          widget.animation == XushiTabAnimation.fade) {
        // Snap on mode changes and fade selections, cancelling any old slide.
        _controller.jumpToPage(widget.index);
      } else {
        // Even if the fractional page rounds to the new index, an earlier
        // animation may still be travelling away from it.
        _controller.animateToPage(
          widget.index,
          duration: MotionTokens.tabSlide,
          curve: MotionTokens.tabCurve,
        );
      }
    }
    if (indexChanged &&
        !reduceMotion &&
        widget.animation == XushiTabAnimation.fade) {
      // Full fade + rise (was 0.35 opacity only — read as no effect).
      _fade.forward(from: 0);
    } else if (reduceMotion) {
      _fade.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return FadeTransition(
      opacity: widget.animation == XushiTabAnimation.fade && !reduceMotion
          ? _fade
          : const AlwaysStoppedAnimation<double>(1),
      child: AnimatedBuilder(
        animation: _fade,
        builder: (context, child) => Transform.translate(
          offset: Offset(
            0,
            widget.animation == XushiTabAnimation.fade && !reduceMotion
                ? 14 * (1 - _fade.value)
                : 0,
          ),
          child: child,
        ),
        // Builder + no implicit scrolling: only the visible page
        // builds at startup (the old children list with
        // allowImplicitScrolling pre-built the neighbouring page —
        // the heavy study list — before first frame). A page builds
        // on first selection and is then kept alive, so state and
        // scroll position survive switches exactly as before.
        child: PageView.builder(
          controller: _controller,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.children.length,
          itemBuilder: (context, i) => _KeepAlive(child: widget.children[i]),
        ),
      ),
    );
  }
}

/// Keeps a PageView page's state (scroll position, local state) alive
/// after it scrolls out of the viewport.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
