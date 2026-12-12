import 'package:flutter/material.dart';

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

/// Liquid switch: the knob swells into a clear-glass lens while it
/// crosses (scale + translucency + bright rim, cheap material — no
/// backdrop sample) and settles back to solid white at rest.
class XushiToggle extends StatefulWidget {
  const XushiToggle({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  /// Knob scale for a crossing progress in 0..1 (pure, for tests):
  /// 1 at both ends, swollen mid-crossing.
  static double knobScaleFor(double progress) {
    final p = progress.clamp(0.0, 1.0);
    final swell = 1 - (2 * p - 1) * (2 * p - 1);
    return 1 + LiquidMaterialTokens.knobSwellScale * swell;
  }

  @override
  State<XushiToggle> createState() => _XushiToggleState();
}

class _XushiToggleState extends State<XushiToggle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cross = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    value: widget.value ? 1 : 0,
  );

  @override
  void didUpdateWidget(XushiToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _cross.value = widget.value ? 1 : 0;
      } else {
        _cross.animateTo(widget.value ? 1 : 0, curve: Curves.easeOutBack);
      }
    }
  }

  @override
  void dispose() {
    _cross.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Opacity(
      opacity: widget.enabled ? 1 : 0.4,
      child: GestureDetector(
        onTap: widget.enabled ? () => widget.onChanged(!widget.value) : null,
        child: AnimatedBuilder(
          animation: _cross,
          builder: (context, _) {
            final p = _cross.value.clamp(0.0, 1.0);
            final transit = 1 - (2 * p - 1) * (2 * p - 1);
            return Container(
              width: 50,
              height: 30,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Color.lerp(
                  scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                  scheme.primary.withValues(alpha: 0.85),
                  p,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Align(
                alignment: Alignment(p * 2 - 1, 0),
                child: Transform.scale(
                  scale: XushiToggle.knobScaleFor(p),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(
                        alpha:
                            1 -
                            (1 - LiquidMaterialTokens.knobTransitAlpha) *
                                transit,
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: 0.25 + 0.55 * transit,
                        ),
                        width: LiquidMaterialTokens.rimWidth,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const SizedBox(width: 24, height: 24),
                  ),
                ),
              ),
            );
          },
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
