import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';

/// Small building blocks for the design center and module pages.
/// no stock Material list tiles / radio buttons.

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(
        top: LayoutTokens.sectionGap,
        bottom: LayoutTokens.relatedGap,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (trailing == null) return heading;
          final enlarged =
              MediaQuery.textScalerOf(context)
                  .scale(theme.textTheme.titleMedium?.fontSize ?? 16) >
              24;
          if (constraints.maxWidth < LayoutTokens.headingInlineMinWidth ||
              enlarged) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: LayoutTokens.compactGap),
                trailing!,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: LayoutTokens.relatedGap),
              trailing!,
            ],
          );
        },
      ),
    );
  }
}

/// A selectable option card with a thumbnail area and a label.
class XushiToggle extends StatelessWidget {
  const XushiToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: GestureDetector(
        onTap: enabled ? () => onChanged(!value) : null,
        child: AnimatedContainer(
          duration: MotionTokens.controlFade,
          curve: MotionTokens.fadeIn,
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: value ? scheme.primary : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: AnimatedAlign(
            duration: MotionTokens.controlFade,
            curve: MotionTokens.fadeIn,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? scheme.onPrimary : scheme.surface,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled row with a control on the right (settings rows).
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyLarge),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

/// Hairline divider in the current outline tone.
class Hairline extends StatelessWidget {
  const Hairline({super.key});

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    thickness: 0.6,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.7),
  );
}
