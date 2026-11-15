import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';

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
              LayoutTokens.pageBottomInset +
                  LayoutTokens.floatingDockClearance,
            ),
            children: children,
          );
        },
      );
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
          style: theme.textTheme.labelMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: LayoutTokens.compactGap),
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineMedium),
        ),
        const SizedBox(height: LayoutTokens.compactGap),
        Text(
          description,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
    if (action == null) return heading;

    return LayoutBuilder(builder: (context, constraints) {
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
    });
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
          vertical: LayoutTokens.emptyStateVerticalInset),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: LayoutTokens.emptyStateMaxWidth),
          child: Column(
            children: [
              Icon(icon,
                  size: LayoutTokens.emptyStateIconSize,
                  color: scheme.onSurfaceVariant),
              const SizedBox(height: LayoutTokens.relatedGap),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: LayoutTokens.compactGap),
              Text(hint,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: LayoutTokens.actionGap),
              FilledButton.tonal(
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
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => Padding(
      // Keep the scroll viewport above the keyboard, so the last field and
      // save action remain reachable without dismissing it.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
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
  );
}

String fmtDate(DateTime d) => '${d.year}年${d.month}月${d.day}日';
