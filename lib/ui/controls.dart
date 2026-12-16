import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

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
    duration: const Duration(milliseconds: 280),
    value: widget.value ? 1 : 0,
  );

  @override
  void didUpdateWidget(XushiToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _cross.value = widget.value ? 1 : 0;
      } else {
        _cross.animateTo(widget.value ? 1 : 0, curve: MotionTokens.settle);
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

/// One segment of [AppleSegmentedControl].
class AppleSegment<T> {
  const AppleSegment(this.value, this.label);
  final T value;
  final String label;
}

/// iOS segmented control: grey track, white sliding thumb (dark:
/// #636366) with a soft shadow, concentric radii. The thumb animates
/// between segments with a plain [AnimatedPositioned] — cheap painted
/// material, no backdrop sample, still at rest. Matches the stock
/// SegmentedButton theme in scheme_factory.dart.
class AppleSegmentedControl<T> extends StatelessWidget {
  const AppleSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<AppleSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final index = segments.indexWhere((s) => s.value == selected);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Container(
      height: AppleControlTokens.segmentedHeight,
      padding: const EdgeInsets.all(AppleControlTokens.segmentedInset),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppleControlTokens.segmentedRadius),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cell = constraints.maxWidth / segments.length;
          return Stack(
            children: [
              if (index >= 0)
                AnimatedPositioned(
                  duration: reduceMotion
                      ? Duration.zero
                      : AppleControlTokens.sliderDuration,
                  curve: MotionTokens.settle,
                  left: index * cell,
                  width: cell,
                  top: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF636366) : Colors.white,
                      borderRadius: BorderRadius.circular(
                        AppleControlTokens.segmentedThumbRadius,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: dark ? 0.35 : 0.12,
                          ),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              Row(
                children: [
                  for (final segment in segments)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: segment.value == selected,
                        label: segment.label,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(segment.value),
                          child: Center(
                            child: Text(
                              segment.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: segment.value == selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: segment.value == selected
                                    ? scheme.onSurface
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// iOS round check: blue filled circle with a white tick when on,
/// hairline grey ring when off. Same language as the circular
/// CheckboxTheme in scheme_factory.dart.
class AppleCheckCircle extends StatelessWidget {
  const AppleCheckCircle({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = AppleControlTokens.checkSize,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      checked: value,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : MotionTokens.controlFade,
              curve: MotionTokens.fadeIn,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? scheme.primary : Colors.transparent,
                border: Border.all(
                  color: value ? scheme.primary : scheme.outline,
                  width: 1.6,
                ),
              ),
              child: value
                  ? Icon(
                      CupertinoIcons.checkmark,
                      size: size * 0.68,
                      color: Colors.white,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS stepper: pill track split by a hairline, minus / plus halves,
/// the unavailable direction dimmed at the bounds. Cheap painted
/// material only; long-press is intentionally not faked.
class AppleStepper extends StatelessWidget {
  const AppleStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 99,
    this.step = 1,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int step;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget half(IconData icon, bool enabled, VoidCallback onTap, String label) {
      return Expanded(
        child: Semantics(
          button: true,
          enabled: enabled,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTap : null,
            child: Icon(
              icon,
              size: 18,
              color: enabled
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
      );
    }

    return Container(
      width: AppleControlTokens.stepperWidth,
      height: AppleControlTokens.stepperHeight,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppleControlTokens.capsuleRadius),
      ),
      child: Row(
        children: [
          half(
            CupertinoIcons.minus,
            value > min,
            () => onChanged((value - step).clamp(min, max)),
            '减少',
          ),
          Container(width: 0.6, height: 20, color: scheme.outlineVariant),
          half(
            CupertinoIcons.plus,
            value < max,
            () => onChanged((value + step).clamp(min, max)),
            '增加',
          ),
        ],
      ),
    );
  }
}
