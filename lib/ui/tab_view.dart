import 'package:flutter/material.dart';

import '../motion/motion.dart';

import '../theme/theme_settings.dart';
import 'springs.dart';

/// Tab content switcher honoring the design-center choice: a short
/// horizontal slide with a light cross-fade, or a pure 220 ms fade.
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

class _XushiTabViewState extends State<XushiTabView> {
  int _previous = 0;

  @override
  void didUpdateWidget(XushiTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) _previous = oldWidget.index;
  }

  @override
  Widget build(BuildContext context) {
    final forward = widget.index >= _previous;
    final style = widget.animation;
    return AnimatedSwitcher(
      duration: style == XushiTabAnimation.fade
          ? xushiTabFadeDuration
          : MotionTokens.tabSlide,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: [...previousChildren, if (currentChild != null) currentChild],
      ),
      transitionBuilder: (child, animation) {
        if (style == XushiTabAnimation.fade) {
          return FadeTransition(opacity: animation, child: child);
        }
        final offset = Tween<Offset>(
          begin: Offset(forward ? 0.06 : -0.06, 0),
          end: Offset.zero,
        ).animate(animation);
        return SlideTransition(
          position: offset,
          child: FadeTransition(
            opacity: Tween<double>(begin: 0.4, end: 1).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey(widget.index),
        child: widget.children[widget.index],
      ),
    );
  }
}
