import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';

import '../theme/theme_settings.dart';

/// Global liquid-glass plumbing.
///
/// Apple HIG puts Liquid Glass on the functional layer that floats
/// above content — tab bars, toolbars, buttons, sheets — never on the
/// content itself, and the material only reads when there is colour
/// and luminance variation behind it to refract. Sequetra therefore
/// has exactly one captured backdrop for the whole shell:
///
/// * [LiquidBackdropBundle.field] captures the animated colour field
///   ([LiquidBackground]) so in-page controls can refract it;
/// * [LiquidBackdropBundle.content] captures the scrolling pages so
///   the Dock, top bar and sheets refract real content sliding
///   underneath, combined over the field.
///
/// Every glass element samples one of these through
/// [LiquidGlassScope]; no element invents its own backdrop, and glass
/// is never stacked on glass (elements on a glass surface use tint
/// fills). At [XushiGlassLevel.none] nothing here mounts a backdrop
/// element: surfaces are clean solid fills and the background is the
/// plain grouped surface.
class LiquidBackdropBundle {
  LiquidBackdropBundle() : field = LayerBackdrop(), content = LayerBackdrop();

  /// Captured colour field (background only).
  final LayerBackdrop field;

  /// Captured scrolling page content (transparent where empty).
  final LayerBackdrop content;

  Backdrop? _combined;

  /// Field + content: what floating chrome (Dock, top bar, sheet)
  /// refracts.
  Backdrop get combined => _combined ??= CombinedBackdrop.of(field, content);

  void dispose() {
    field.dispose();
    content.dispose();
  }
}

/// Carries the shell's backdrop bundle and glass level to every
/// control, including routes above the Navigator (dialogs, editor
/// sheets) when provided at the app root.
class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({
    super.key,
    required this.backdrops,
    required this.level,
    required super.child,
  });

  final LiquidBackdropBundle backdrops;
  final XushiGlassLevel level;

  static LiquidGlassScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassScope>();

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) =>
      backdrops != oldWidget.backdrops || level != oldWidget.level;
}

/// Resolved optics for one global glass element, by level. Values
/// follow the Kyant catalog recipes: buttons vibrancy + blur 2 +
/// lens(12, 24); bars/sheets blur 8 + lens(24, 24) at Ultra, weaker
/// and dispersion-free at Standard.
@immutable
class LiquidGlassStyle {
  const LiquidGlassStyle({
    required this.level,
    required this.blur,
    required this.lensHeight,
    required this.lensAmount,
    required this.chromaticAberration,
    required this.surfaceColor,
  });

  factory LiquidGlassStyle.resolve({
    required XushiGlassLevel level,
    required ColorScheme scheme,
    required bool prominent,
    Color? tint,
    bool highContrast = false,
  }) {
    final dark = scheme.brightness == Brightness.dark;
    if (level == XushiGlassLevel.none) {
      return LiquidGlassStyle(
        level: level,
        blur: 0,
        lensHeight: 0,
        lensAmount: 0,
        chromaticAberration: false,
        surfaceColor: tint ?? scheme.surfaceContainerLow,
      );
    }
    final ultra = level == XushiGlassLevel.ultra;
    final base =
        tint ?? (dark ? const Color(0xFF1C1C1E) : const Color(0xFFF9F9FB));
    var alpha = prominent ? (ultra ? 0.62 : 0.74) : (ultra ? 0.55 : 0.68);
    if (highContrast) alpha = math.min(alpha + 0.22, 0.94);
    return LiquidGlassStyle(
      level: level,
      blur: prominent ? (ultra ? 8 : 6) : (ultra ? 2 : 2),
      lensHeight: prominent ? (ultra ? 24 : 14) : (ultra ? 12 : 8),
      lensAmount: prominent ? (ultra ? 24 : 14) : (ultra ? 24 : 14),
      chromaticAberration: ultra && !prominent,
      surfaceColor: base.withValues(alpha: alpha),
    );
  }

  final XushiGlassLevel level;
  final double blur;
  final double lensHeight;
  final double lensAmount;
  final bool chromaticAberration;
  final Color surfaceColor;

  bool get isGlass => level != XushiGlassLevel.none;
}

/// One true liquid-glass surface sampling the shared backdrop.
///
/// [prominent] is for bars and sheets (Kyant tab-bar optics);
/// otherwise the Kyant button optics apply. [overContent] samples
/// field + scrolling content (floating chrome); in-page controls
/// sample the colour field only, because they sit inside the captured
/// content layer and glass must not sample itself.
class LiquidGlassPanel extends StatelessWidget {
  const LiquidGlassPanel({
    super.key,
    required this.child,
    this.radius = 20,
    this.capsule = false,
    this.topOnly = false,
    this.prominent = false,
    this.overContent = false,
    this.tint,
  });

  final Widget child;
  final double radius;
  final bool capsule;

  /// Rounded top corners only (bottom sheets).
  final bool topOnly;
  final bool prominent;
  final bool overContent;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scope = LiquidGlassScope.maybeOf(context);
    final level = scope?.level ?? XushiGlassLevel.none;
    final style = LiquidGlassStyle.resolve(
      level: level,
      scheme: scheme,
      prominent: prominent,
      tint: tint,
      highContrast: MediaQuery.highContrastOf(context),
    );
    final borderRadius = topOnly
        ? BorderRadius.vertical(top: Radius.circular(radius))
        : BorderRadius.circular(capsule ? 999 : radius);
    if (!style.isGlass || scope == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: style.surfaceColor,
          borderRadius: borderRadius,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.6,
          ),
        ),
        child: child,
      );
    }
    return DrawBackdrop(
      backdrop: overContent ? scope.backdrops.combined : scope.backdrops.field,
      shape: () => topOnly
          ? UnevenRoundedRectangle.only(topStart: radius, topEnd: radius)
          : capsule
          ? const Capsule()
          : RoundedRectangle(radius),
      effects: (scope2) => scope2
        ..vibrancy()
        ..blur(style.blur)
        ..lens(
          style.lensHeight,
          style.lensAmount,
          chromaticAberration: style.chromaticAberration,
        ),
      highlight: () => Highlight.standard.copyWith(
        alpha: level == XushiGlassLevel.ultra ? 0.7 : 0.5,
      ),
      shadow: () => GlassShadow.standard.copyWith(alpha: 0.45),
      innerShadow: () => GlassInnerShadow(radius: 5, alpha: 0.3),
      quality: GlassQuality.liquid,
      onDrawSurface: (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = style.surfaceColor,
        );
      },
      isolateSurface: false,
      child: child,
    );
  }
}

/// The animated colour field behind everything.
///
/// Light: soft blue / violet / mint pools over a near-white blue-grey
/// base. Dark: deep blue-teal pools over a near-black blue base.
/// Colours are nudged toward the theme seed hue so the field belongs
/// to the chosen accent, but lightness is pinned so text contrast and
/// the grouped cards stay readable in both modes — this replaces both
/// the old flat grey/black background (nothing to refract) and the
/// earlier muddy lavender wash. Pools drift slowly; reduced-motion
/// and level-none render a static field / plain surface.
class LiquidBackground extends StatefulWidget {
  const LiquidBackground({super.key, required this.level});

  final XushiGlassLevel level;

  @override
  State<LiquidBackground> createState() => _LiquidBackgroundState();
}

class _LiquidBackgroundState extends State<LiquidBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 28),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        widget.level != XushiGlassLevel.none &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate && !_drift.isAnimating) {
      _drift.repeat(reverse: true);
    } else if (!animate && _drift.isAnimating) {
      _drift.stop();
    }
  }

  @override
  void didUpdateWidget(LiquidBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    didChangeDependencies();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.level == XushiGlassLevel.none) {
      return ColoredBox(color: scheme.surface);
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _drift,
        builder: (context, _) => CustomPaint(
          painter: LiquidFieldPainter(scheme: scheme, phase: _drift.value),
          size: Size.infinite,
        ),
      ),
    );
  }
}

/// Paints the colour field. Pure function of scheme + phase so tests
/// can assert the palette without a device.
class LiquidFieldPainter extends CustomPainter {
  const LiquidFieldPainter({required this.scheme, required this.phase});

  final ColorScheme scheme;

  /// 0..1 drift phase.
  final double phase;

  bool get dark => scheme.brightness == Brightness.dark;

  /// Base colour under the pools.
  Color get baseColor =>
      dark ? const Color(0xFF070B14) : const Color(0xFFEDF1F8);

  /// Pool colours, hue-nudged toward the seed primary.
  List<Color> get poolColors {
    final seedHue = HSLColor.fromColor(scheme.primary).hue;
    Color pool(double hueOffset, double saturation, double lightness) {
      final hue = (seedHue + hueOffset) % 360;
      return HSLColor.fromAHSL(1, hue, saturation, lightness).toColor();
    }

    if (dark) {
      return [
        pool(0, 0.72, 0.30), // deep seed blue
        pool(55, 0.65, 0.26), // teal
        pool(-55, 0.55, 0.30), // violet
        pool(120, 0.50, 0.22), // green-teal
      ];
    }
    return [
      pool(0, 0.78, 0.80), // soft blue
      pool(-50, 0.70, 0.84), // violet
      pool(70, 0.62, 0.82), // mint
      pool(150, 0.55, 0.85), // pale aqua
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = baseColor);
    final pools = poolColors;
    final t = phase * math.pi * 2;
    // Pool centres drift on small Lissajous paths; radii are large so
    // the field stays soft and never forms a hard edge behind text.
    final centres = <Offset>[
      Offset(
        size.width * (0.18 + 0.07 * math.sin(t)),
        size.height * (0.10 + 0.05 * math.cos(t * 0.8)),
      ),
      Offset(
        size.width * (0.88 + 0.06 * math.cos(t * 0.9)),
        size.height * (0.30 + 0.06 * math.sin(t * 0.7)),
      ),
      Offset(
        size.width * (0.22 + 0.08 * math.cos(t * 0.6)),
        size.height * (0.72 + 0.05 * math.sin(t)),
      ),
      Offset(
        size.width * (0.82 + 0.05 * math.sin(t * 0.75)),
        size.height * (0.94 + 0.04 * math.cos(t * 0.85)),
      ),
    ];
    final radii = <double>[
      size.width * 0.85,
      size.width * 0.75,
      size.width * 0.80,
      size.width * 0.90,
    ];
    final alphas = dark
        ? const [0.85, 0.75, 0.70, 0.65]
        : const [0.90, 0.85, 0.80, 0.75];
    for (var i = 0; i < pools.length; i++) {
      final paint = Paint()
        ..shader = ui.Gradient.radial(centres[i], radii[i], [
          pools[i].withValues(alpha: alphas[i]),
          pools[i].withValues(alpha: 0),
        ]);
      canvas.drawRect(Offset.zero & size, paint);
    }
  }

  @override
  bool shouldRepaint(covariant LiquidFieldPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.scheme != scheme;
}

/// A glass primary/tonal button (Kyant LiquidButton optics).
class LiquidGlassButton extends StatelessWidget {
  const LiquidGlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.tinted = false,
    this.minimumSize = const Size(0, 52),
  });

  final VoidCallback? onPressed;
  final Widget child;
  final IconData? icon;

  /// Accent-tinted glass for the primary action; plain glass otherwise.
  final bool tinted;
  final Size minimumSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final foreground = tinted ? scheme.onPrimaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: LiquidGlassPanel(
          capsule: true,
          tint: tinted ? scheme.primaryContainer : null,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              customBorder: const StadiumBorder(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: minimumSize.width,
                  minHeight: minimumSize.height,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 20, color: foreground),
                        const SizedBox(width: 8),
                      ],
                      DefaultTextStyle(
                        style:
                            (Theme.of(context).textTheme.labelLarge ??
                                    const TextStyle())
                                .copyWith(
                                  color: foreground,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                        child: child,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The circular glass add button used by the module headings.
class LiquidAddButton extends StatelessWidget {
  const LiquidAddButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: LiquidGlassPanel(
          capsule: true,
          tint: scheme.primaryContainer,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.add,
                  size: 24,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A selectable glass chip; the selected state is accent-tinted glass.
class LiquidChip extends StatelessWidget {
  const LiquidChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onSelected != null;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: LiquidGlassPanel(
          capsule: true,
          tint: selected ? scheme.primaryContainer : null,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: enabled ? () => onSelected!(!selected) : null,
              customBorder: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Content-layer grouped surface colour: translucent over the colour
/// field at glass levels, clean opaque at level none.
Color groupedSurfaceOf(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  final level = LiquidGlassScope.maybeOf(context)?.level;
  if (level == null || level == XushiGlassLevel.none) {
    return scheme.surfaceContainerLow;
  }
  return scheme.surfaceContainerLow.withValues(
    alpha: scheme.brightness == Brightness.dark ? 0.72 : 0.78,
  );
}
