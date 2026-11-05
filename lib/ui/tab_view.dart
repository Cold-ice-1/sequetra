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
/// * Fade mode: an [IndexedStack] (paints exactly one page, keeps all
///   states) with a short whole-stack opacity settle on change.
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
  late PageController _controller =
      PageController(initialPage: widget.index, keepPage: false);
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: MotionTokens.tabFade,
    value: 1,
  );

  @override
  void didUpdateWidget(XushiTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != XushiTabAnimation.slide &&
        widget.animation == XushiTabAnimation.slide) {
      // The previous PageView is detached in fade mode. Start the new one at
      // the current selection rather than restoring its stale page position.
      _controller.dispose();
      _controller = PageController(initialPage: widget.index, keepPage: false);
      return;
    }
    if (widget.index == oldWidget.index) return;
    if (widget.animation == XushiTabAnimation.slide) {
      if (_controller.hasClients) {
        // Retarget even if the current fractional page rounds to the new
        // index: an earlier animation may still be travelling away from it.
        _controller.animateToPage(
          widget.index,
          duration: MotionTokens.tabSlide,
          curve: MotionTokens.pageSlide,
        );
      }
    } else {
      _fade.forward(from: 0.35);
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
    if (widget.animation == XushiTabAnimation.slide) {
      return PageView(
        controller: _controller,
        physics: const NeverScrollableScrollPhysics(),
        allowImplicitScrolling: true,
        children: [
          for (final child in widget.children) _KeepAlive(child: child),
        ],
      );
    }
    return FadeTransition(
      opacity: _fade,
      child: IndexedStack(index: widget.index, children: widget.children),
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
