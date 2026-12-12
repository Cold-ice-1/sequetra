import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import '../ui/global_glass.dart';

/// One scrolling surface for each module. Content slides under the
/// floating Dock; this widget reserves the Dock clearance at the end of
/// the scrollable so the last item can still scroll fully clear of it.
/// The shell keeps only the system bottom inset. Also supplies content
/// spacing and a readable width on tablets.
class ModulePage extends StatelessWidget {
  const ModulePage({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final inset = math.max(
        LayoutTokens.pageInset,
        (constraints.maxWidth - LayoutTokens.pageContentMaxWidth) / 2,
      );
      return ListView(
        padding: EdgeInsets.fromLTRB(
          inset,
          LayoutTokens.pageTopInset,
          inset,
          LayoutTokens.pageBottomInset + LayoutTokens.floatingDockClearance,
        ),
        children: [
          for (var i = 0; i < children.length; i++)
            _EntranceItem(index: i, child: children[i]),
        ],
      );
    },
  );
}

/// Staggered fade-and-rise entrance for page sections. Runs once on
/// mount, capped delay so long lists never queue; reduced-motion
/// users get the content immediately with no transform.
class _EntranceItem extends StatefulWidget {
  const _EntranceItem({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_EntranceItem> createState() => _EntranceItemState();
}

class _EntranceItemState extends State<_EntranceItem>
    with SingleTickerProviderStateMixin {
  // Stagger is baked into the controller timeline (an Interval), not
  // a delayed future, so disposal never leaves a pending timer.
  late final Duration _delay =
      MotionTokens.entranceStagger * (widget.index > 6 ? 6 : widget.index);
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MotionTokens.entrance + _delay,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _delay.inMilliseconds / (MotionTokens.entrance + _delay).inMilliseconds,
      1,
      curve: MotionTokens.fadeIn,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, child) => Opacity(
        opacity: 0.25 + 0.75 * _fade.value,
        child: Transform.translate(
          offset: Offset(0, MotionTokens.entranceRise * (1 - _fade.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

/// Carries the shell's glass level down to the module pages, which
/// do not own the ThemeStore. The shell (via the app root) provides
/// it above the Navigator so it also reaches bottom-sheet heroes.
/// Falls back to ultra (the settings default) when no scope ancestor
/// is present, so pages pumped standalone in tests keep rendering.
class XushiGlassLevelScope extends InheritedWidget {
  const XushiGlassLevelScope({
    super.key,
    required this.level,
    required super.child,
  });

  final XushiGlassLevel level;

  static XushiGlassLevel of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<XushiGlassLevelScope>()
          ?.level ??
      XushiGlassLevel.ultra;

  @override
  bool updateShouldNotify(XushiGlassLevelScope oldWidget) =>
      level != oldWidget.level;
}

/// A hero / featured card rendered on real glass: the package surface
/// samples the scrolling content behind it, so the card reads as
/// glass instead of a flat accent tile. At level none it degrades to
/// the card's old fill ([fallbackColor]) with the adapter's plain
/// border, so switching glass off restores the pre-glass look.
/// Only hero / featured cards use this; ordinary list rows stay flat
/// on purpose, and each card is one more backdrop pass — keep the
/// count to one or two per page.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.fallbackColor,
    this.radius = LayoutTokens.featuredCardRadius,
    this.padding = const EdgeInsets.all(LayoutTokens.featuredCardInset),
  });

  final Widget child;

  /// Fill used at level none (and as the non-Impeller fallback):
  /// pass the card's old background so the off state looks unchanged.
  /// Defaults to the standard card fill.
  final Color? fallbackColor;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Content-layer grouped surface: translucent so the colour field
    // shows through and coordinates with the glass chrome, but not
    // itself glass (HIG: glass is the control layer only).
    final dark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        // Reference Card material: featured tint 0.85/0.62, light
        // separates by shadow with no stroke, dark gets a bright rim.
        color: featuredSurfaceOf(context, base: fallbackColor),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withValues(
            alpha: dark
                ? LiquidMaterialTokens.rimAlphaDark
                : LiquidMaterialTokens.rimAlphaLight,
          ),
          width: LiquidMaterialTokens.rimWidth,
        ),
        boxShadow: LiquidMaterialTokens.cardShadows(scheme.brightness),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Shared page furniture for the four modules.
class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    this.action,
  });

  final String eyebrow;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineMedium),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    if (action == null) return heading;

    return LayoutBuilder(
      builder: (context, constraints) {
        final titleSize = MediaQuery.textScalerOf(context)
            .scale(theme.textTheme.headlineMedium?.fontSize ?? 28);
        final stacked =
            constraints.maxWidth < LayoutTokens.headingInlineMinWidth ||
            titleSize > LayoutTokens.headingInlineMaxTextSize;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: LayoutTokens.actionGap),
              action!,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: heading),
            const SizedBox(width: LayoutTokens.actionGap),
            action!,
          ],
        );
      },
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String hint;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: LayoutTokens.emptyStateVerticalInset,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LayoutTokens.emptyStateMaxWidth,
          ),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: LayoutTokens.emptyStateIconSize,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: LayoutTokens.compactGap),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: LayoutTokens.actionGap),
              LiquidGlassButton(
                tinted: true,
                onPressed: onAction,
                child: Text(actionLabel, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a rounded editor sheet (visually consistent with the app's
/// physical sheet) and returns its result.
Future<T?> showEditorSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => LiquidGlassPanel(
      radius: 28,
      topOnly: true,
      prominent: true,
      overContent: true,
      child: Padding(
        // Keep the scroll viewport above the keyboard, so the last field and
        // save action remain reachable without dismissing it.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          primary: false,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

String fmtDate(DateTime d) => '${d.year}年${d.month}月${d.day}日';
