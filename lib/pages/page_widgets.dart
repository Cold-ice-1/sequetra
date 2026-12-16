import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/physics.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import '../ui/global_glass.dart';

/// iOS system blue — the default accent when the user has not
/// picked a 主题色. Live UI should use [accentOf] so a picked theme
/// colour actually shows up everywhere.
const Color kSystemBlue = Color(0xFF007AFF);

/// The live accent （主题色） for primary actions, progress, icons.
Color accentOf(BuildContext context) => Theme.of(context).colorScheme.primary;

/// Pale accent container for content surfaces (chips, hero/goal
/// fills) — derived from the picked seed by SchemeFactory, so it
/// follows 主题色 instead of staying blue.
Color lightBlueContainerOf(BuildContext context) =>
    Theme.of(context).colorScheme.primaryContainer;

/// Foreground paired with [lightBlueContainerOf].
Color onLightBlueContainerOf(BuildContext context) =>
    Theme.of(context).colorScheme.onPrimaryContainer;

/// The tick-ruler motif: fine vertical ticks, every fifth taller,
/// with a short system-blue lead segment. Static paint, zero cost
/// at rest. [leadFraction] is how much of the ruler reads blue.
class TickRuler extends StatelessWidget {
  const TickRuler({super.key, this.leadFraction = 0.12, this.height = 12});

  final double leadFraction;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) => SizedBox(
          width: constraints.hasBoundedWidth ? constraints.maxWidth : 160,
          height: height,
          child: CustomPaint(
            painter: _TickRulerPainter(
              tick: scheme.outlineVariant,
              lead: accentOf(context),
              leadFraction: leadFraction.clamp(0.0, 1.0),
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _TickRulerPainter extends CustomPainter {
  _TickRulerPainter({
    required this.tick,
    required this.lead,
    required this.leadFraction,
  });

  final Color tick;
  final Color lead;
  final double leadFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 1.4;
    var i = 0;
    for (var x = 0.0; x <= size.width; x += 7, i++) {
      final major = i % 5 == 0;
      paint.color = x <= size.width * leadFraction ? lead : tick;
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x, major ? 0 : size.height * 0.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TickRulerPainter old) =>
      old.tick != tick || old.lead != lead || old.leadFraction != leadFraction;
}

/// Three ascending tick bars: the small section/group marker that
/// carries the ruler motif into list headers.
class TickBars extends StatelessWidget {
  const TickBars({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, h) in const [(0, 6.0), (1, 10.0), (2, 14.0)]) ...[
            if (i > 0) const SizedBox(width: 2.5),
            Container(
              width: 2.5,
              height: h,
              decoration: BoxDecoration(
                color: i == 2
                    ? accentOf(context)
                    : accentOf(context).withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small blue-circle add button: 34px visual, 48px hit area.
/// Replaces the grey-purple glass add button on module headings.
class SmallBlueAddButton extends StatelessWidget {
  const SmallBlueAddButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accentOf(context),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  CupertinoIcons.plus,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Restrained row action: small grey glyph, compact footprint,
/// still a real button with tooltip/semantics for discoverability.
class QuietIconButton extends StatelessWidget {
  const QuietIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      tooltip: tooltip,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    );
  }
}

/// Shared form limits: titles stay scannable, notes stay bounded.
const int kTitleMaxLength = 60;
const int kNoteMaxLength = 200;

/// Validates a required title: empty (after trim) or over [maxLength].
/// Returns the error message to show, or null when valid.
String? validateTitle(
  String raw, {
  required String emptyMessage,
  required String tooLongMessage,
  int maxLength = kTitleMaxLength,
}) {
  final title = raw.trim();
  if (title.isEmpty) return emptyMessage;
  if (title.length > maxLength) return tooLongMessage;
  return null;
}

/// Counter that only appears near the limit, so forms stay quiet
/// until the cap actually matters.
Widget? lengthCounter(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) {
  if (maxLength == null || currentLength <= maxLength - 10) return null;
  return Text(
    '$currentLength/$maxLength',
    style: Theme.of(context).textTheme.bodySmall?.copyWith(
      color: currentLength > maxLength
          ? Theme.of(context).colorScheme.error
          : Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

/// Unified delete feedback: the item is already removed; offer a
/// 5-second undo above the Dock instead of a blocking confirm.
/// Capture [messenger] before the async delete, since the row that
/// owned the context leaves the tree once the item is gone.
void showDeleteUndoSnackBar(
  ScaffoldMessengerState messenger, {
  required String label,
  required Future<void> Function() onUndo,
}) {
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        '已删除「$label」',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      duration: const Duration(seconds: 5),
      // Action SnackBars persist by default; the undo window must
      // actually close after 5 seconds.
      persist: false,
      behavior: SnackBarBehavior.floating,
      // Float clear of the bottom Dock so the undo action stays tappable.
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 104),
      action: SnackBarAction(
        label: '撤销',
        textColor: const Color(0xFF7FB8FF),
        onPressed: () {
          unawaited(() async {
            try {
              await onUndo();
            } catch (_) {
              messenger.removeCurrentSnackBar();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('撤销失败，请重试。'),
                  behavior: SnackBarBehavior.floating,
                  margin: EdgeInsets.fromLTRB(16, 0, 16, 104),
                ),
              );
            }
          }());
        },
      ),
    ),
  );
}

/// One scrolling surface for each module. Content slides under the
/// floating Dock; this widget reserves the Dock clearance at the end of
/// the scrollable so the last item can still scroll fully clear of it.
/// The shell keeps only the system bottom inset. Also supplies content
/// spacing and a readable width on tablets.
class ModulePage extends StatelessWidget {
  const ModulePage({super.key, required this.children, this.storageId});

  final List<Widget> children;

  /// Distinct scroll-storage identity per page. Without it, sibling
  /// pages under one parent (计划： 学习/重要日） can inherit each
  /// other's scroll offset, leaving the first row half-clipped
  /// under the segmented control after switching.
  final String? storageId;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final maxWidth = constraints.maxWidth >= LayoutTokens.wideBreakpoint
          ? LayoutTokens.wideContentMaxWidth
          : LayoutTokens.pageContentMaxWidth;
      final inset = math.max(
        LayoutTokens.pageInset,
        (constraints.maxWidth - maxWidth) / 2,
      );
      return ListView(
        key: storageId == null ? null : PageStorageKey(storageId),
        padding: EdgeInsets.fromLTRB(
          inset,
          // The shell's fixed header is layout space above this
          // viewport (top padding zeroed there); standalone pages
          // still honour the system inset.
          MediaQuery.paddingOf(context).top + LayoutTokens.pageTopInset,
          inset,
          // Extra section gap on top of the Dock clearance: the last
          // item (e.g. focus settings) must scroll fully clear of the
          // floating Dock, not just touch its top edge.
          LayoutTokens.pageBottomInset +
              LayoutTokens.floatingDockClearance +
              LayoutTokens.sectionGap,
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
        // Entrance starts at 0; keep semantics (headers, actions)
        // present for assistive tech during the fade.
        alwaysIncludeSemantics: true,
        opacity: _fade.value.clamp(0.0, 1.0),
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
    final fill = featuredSurfaceOf(context, base: fallbackColor);
    return DecoratedBox(
      decoration: BoxDecoration(
        // Reference Card material: featured tint 0.85/0.62, light
        // separates by shadow with no stroke, dark gets a bright rim.
        // A top-lit gradient + static rim overlay give the frost
        // read at rest without sampling the backdrop.
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              Colors.white.withValues(
                alpha: dark
                    ? LiquidMaterialTokens.highlightAlphaDark
                    : LiquidMaterialTokens.highlightAlphaLight,
              ),
              fill,
            ),
            fill,
          ],
        ),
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
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Padding(padding: padding, child: child),
          Positioned.fill(child: LiquidRimOverlay(radius: radius)),
        ],
      ),
    );
  }
}

/// Circular glass icon button (reference layout): gear / add
/// beside the large title. Dark uses white-alpha glass, never
/// flat grey.
class GlassCircleButton extends StatelessWidget {
  const GlassCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: dark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.65),
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: dark ? 0.18 : 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.25 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        color: color ?? scheme.onSurfaceVariant,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
      ),
    );
  }
}

/// Shared page furniture for the four modules.
class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    this.eyebrow,
    required this.title,
    this.description = '',
    this.action,
  });

  /// Optional small label above the title. Module pages no longer
  /// pass one: the all-caps eyebrow was template decoration, the
  /// large title carries the identity on its own.
  final String? eyebrow;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          Text(
            eyebrow!,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
        ],
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineMedium),
        ),
        if (description.isNotEmpty) const SizedBox(height: 4),
        if (description.isNotEmpty)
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

/// One section language for every module: quiet header row with an
/// optional count/action, then one grouped surface. Replaces the
/// per-page ad-hoc titles that made features feel scattered.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          const TickBars(),
          const SizedBox(width: LayoutTokens.relatedGap),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// Inset-grouped surface: one solid container, hairline dividers
/// between rows. Content layer material — never glass.
class GroupedSurface extends StatelessWidget {
  const GroupedSurface({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: groupedSurfaceOf(context),
        borderRadius: BorderRadius.circular(LayoutTokens.cardRadius + 4),
        border: Border.all(color: scheme.outlineVariant, width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LayoutTokens.cardRadius + 4),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 0.5,
                  indent: LayoutTokens.cardInset,
                  color: scheme.outlineVariant,
                ),
              children[i],
            ],
          ],
        ),
      ),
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
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LayoutTokens.emptyStateMaxWidth,
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: lightBlueContainerOf(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 26, color: scheme.onSurfaceVariant),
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
              const SizedBox(height: LayoutTokens.relatedGap),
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

/// Scroll controller of the enclosing editor sheet, for
/// [showEditorSheet] children built with `fillHeight: true`:
/// the child owns its layout (scrollable body + sticky footer)
/// but must drive this controller so pull-down-to-dismiss can
/// tell whether the body is scrolled to its top.
class EditorSheetScrollScope extends InheritedWidget {
  const EditorSheetScrollScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ScrollController controller;

  static ScrollController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<EditorSheetScrollScope>()
      ?.controller;

  @override
  bool updateShouldNotify(EditorSheetScrollScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Opens a rounded editor sheet (visually consistent with the app's
/// physical sheet) and returns its result.
///
/// This is the only bottom sheet in this file; every editor in the
/// app goes through it, so the grabber / keyboard behaviour below is
/// the single sheet language.
///
/// With [fillHeight] the child receives the sheet's full content
/// height and provides its own scrolling + sticky footer (read the
/// sheet's controller via [EditorSheetScrollScope]); otherwise the
/// child is wrapped in the sheet's scroll view.
Future<T?> showEditorSheet<T>(
  BuildContext context,
  Widget child, {
  bool fillHeight = false,
}) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Reduced motion: the sheet itself appears/disappears instantly
    // (the morph transform below is already gated the same way).
    sheetAnimationStyle: reduceMotion
        ? const AnimationStyle(
            duration: Duration.zero,
            reverseDuration: Duration.zero,
          )
        : null,
    // No Material drag handle floating above the panel: the grabber
    // is embedded in the panel's own top edge (see [_SheetGrabber]),
    // so bar and sheet read as one surface, iOS-style.
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    // Unified add-window height: every editor sheet opens at the
    // same near-full height as the new-study-task sheet (92% of the
    // space above the keyboard), so short forms get the same room
    // and the save action sits in the same place. The height is
    // derived from viewInsets, which the system already animates;
    // the form subtree is the identical widget instance across
    // those frames (and repaint-isolated), so keyboard animation
    // only relayouts the panel instead of rebuilding/repainting
    // the whole form and its glass.
    builder: (context) {
      // Aspect-specific reads: keyboard frames rebuild only this
      // sizing wrapper; [child] is the identical widget instance,
      // so the form subtree is relaid out, never rebuilt.
      final available =
          MediaQuery.sizeOf(context).height -
          MediaQuery.paddingOf(context).top -
          MediaQuery.viewInsetsOf(context).bottom;
      final scheme = Theme.of(context).colorScheme;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _SheetMorph(
          child: SizedBox(
            height: available * 0.92,
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Near-opaque underlay: the glass panel alone is
                  // 0.92–0.94 alpha, enough for page text to ghost
                  // through. Over this 0.96 surface the combined
                  // alpha is ~0.998 — the sheet reads as a solid
                  // iOS sheet, no透字.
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
                    child: Column(
                      children: [
                        const _SheetGrabber(),
                        Expanded(
                          child: _DragDismissScroll(
                            fillHeight: fillHeight,
                            child: child,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Editor form layout for `fillHeight` sheets: the form body
/// scrolls in the space above a sticky footer, so 保存/取消 stay
/// visible above the keyboard and never cover form content
/// (the body viewport ends where the footer begins). The finite
/// form stays fully mounted so validation can reveal any field.
class EditorSheetLayout extends StatelessWidget {
  const EditorSheetLayout({
    super.key,
    required this.body,
    required this.footer,
  });

  final Widget body;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: EditorSheetScrollScope.maybeOf(context),
            primary: false,
            padding: const EdgeInsets.fromLTRB(
              24,
              4,
              24,
              LayoutTokens.relatedGap,
            ),
            children: [body],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: scheme.outlineVariant, width: 0.5),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                24,
                LayoutTokens.relatedGap,
                24,
                LayoutTokens.relatedGap,
              ),
              child: footer,
            ),
          ),
        ),
      ],
    );
  }
}

/// The grabber bar embedded in the sheet panel's top edge: a small
/// rounded capsule centred in a full-width strip. The strip itself
/// is outside the scroll view, so dragging it moves/dismisses the
/// sheet through the sheet's own drag handling.
class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        height: 22,
        child: Center(
          child: Container(
            width: 38,
            height: 5,
            decoration: BoxDecoration(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.38),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrollable editor content with pull-down-to-dismiss.
///
/// The inner [SingleChildScrollView] wins the vertical-drag arena,
/// which used to leave only the tiny drag handle able to close the
/// sheet ("下拉关不掉"). A [Listener] watches the raw pointer
/// stream beside the arena: once the content is scrolled to its
/// top, further downward travel past a threshold dismisses, as
/// does a fast downward fling from the top. Scrolling up and
/// ordinary content scrolling are untouched.
class _DragDismissScroll extends StatefulWidget {
  const _DragDismissScroll({required this.child, this.fillHeight = false});
  final Widget child;

  /// The child fills the content height and scrolls itself (via
  /// [EditorSheetScrollScope]) with a sticky footer; the sheet
  /// only watches the pointer stream for pull-down dismissal.
  final bool fillHeight;

  @override
  State<_DragDismissScroll> createState() => _DragDismissScrollState();
}

class _DragDismissScrollState extends State<_DragDismissScroll> {
  final ScrollController _scroll = ScrollController();
  int? _pointer;
  double _baselineY = 0;
  double _lastY = 0;
  Duration _lastStamp = Duration.zero;
  double _velocity = 0;
  bool _dismissed = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _atTop => !_scroll.hasClients || _scroll.offset <= 0.5;

  void _onDown(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    _baselineY = e.position.dy;
    _lastY = e.position.dy;
    _lastStamp = e.timeStamp;
    _velocity = 0;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || _dismissed) return;
    final dt = (e.timeStamp - _lastStamp).inMicroseconds / 1e6;
    if (dt > 0) {
      final v = (e.position.dy - _lastY) / dt;
      _velocity = _velocity * 0.7 + v * 0.3;
    }
    _lastY = e.position.dy;
    _lastStamp = e.timeStamp;
    if (!_atTop) {
      // Still draining content scroll: the dismiss baseline follows
      // the finger so only travel past the top counts.
      _baselineY = e.position.dy;
      return;
    }
    final travel = e.position.dy - _baselineY;
    if (travel > 96 || (travel > 48 && _velocity > 650)) {
      _dismissed = true;
      Navigator.of(context).maybePop();
    }
  }

  void _onEnd(PointerEvent e) {
    if (e.pointer == _pointer) _pointer = null;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onEnd,
      onPointerCancel: _onEnd,
      child: EditorSheetScrollScope(
        controller: _scroll,
        child: widget.fillHeight
            ? widget.child
            : SingleChildScrollView(
                controller: _scroll,
                primary: false,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                    child: widget.child,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Liquid morph entrance for editor sheets: the sheet grows from
/// the bottom edge (scale + rise on a spring, settling exactly at
/// rest) instead of only sliding — the reference system's
/// grow-out-of-the-control behaviour, faked with a cheap transform
/// so it never samples the backdrop. Reduced motion: no transform.
class _SheetMorph extends StatefulWidget {
  const _SheetMorph({required this.child});

  final Widget child;

  @override
  State<_SheetMorph> createState() => _SheetMorphState();
}

class _SheetMorphState extends State<_SheetMorph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.animateWith(
        SpringSimulation(MotionSprings.sheetMorph, 0, 1, 0),
      );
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
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: 0.4 + 0.6 * t,
          child: Transform.translate(
            offset: Offset(0, LiquidMaterialTokens.sheetMorphRise * (1 - t)),
            child: Transform.scale(
              scale:
                  LiquidMaterialTokens.sheetMorphFromScale +
                  (1 - LiquidMaterialTokens.sheetMorphFromScale) * t,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

String fmtDate(DateTime d) => '${d.year}年${d.month}月${d.day}日';
