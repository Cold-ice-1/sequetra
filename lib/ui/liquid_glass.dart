import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/theme_settings.dart';

/// A surface with three material levels:
///
/// * [XushiGlassLevel.none] — plain themed surface, no backdrop work.
/// * [XushiGlassLevel.standard] — backdrop blur + tint + rim (no shader).
/// * [XushiGlassLevel.ultra] — Xushi's own fragment shader (edge refraction
///   via a rounded-rect SDF, chromatic split, rim light) over the backdrop;
///   silently falls back to standard while the program loads or if the
///   platform cannot compile it.
///
/// No backdrop sampling happens at the `none` level, and the shader path is
/// only built for widgets actually on screen.
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.level,
    required this.borderRadius,
    required this.child,
    this.tint,
    this.fallbackColor,
  });

  final XushiGlassLevel level;
  final BorderRadius borderRadius;
  final Widget child;

  /// Glass tint; defaults to the scheme surface at low alpha.
  final Color? tint;

  /// Solid color used at level none; defaults to surfaceContainer.
  final Color? fallbackColor;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  static ui.FragmentProgram? _program;
  static bool _programFailed = false;
  static bool _programLoading = false;

  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    if (widget.level == XushiGlassLevel.ultra) _ensureProgram();
  }

  @override
  void didUpdateWidget(LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.level == XushiGlassLevel.ultra) _ensureProgram();
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  void _ensureProgram() {
    if (_program != null || _programFailed || _programLoading) return;
    _programLoading = true;
    ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag').then((p) {
      _program = p;
      _programLoading = false;
      if (mounted) setState(() {});
    }).catchError((_) {
      _programFailed = true;
      _programLoading = false;
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = widget.borderRadius;
    final tint = widget.tint ?? scheme.surface.withValues(alpha: 0.55);

    if (widget.level == XushiGlassLevel.none) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: widget.fallbackColor ?? scheme.surfaceContainer,
          borderRadius: radius,
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5), width: 0.5),
        ),
        child: widget.child,
      );
    }

    final useShader =
        widget.level == XushiGlassLevel.ultra && _program != null;
    if (useShader) _shader ??= _program!.fragmentShader();
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: useShader
                ? LayoutBuilder(builder: (context, constraints) {
                    final shader = _shader!;
                    final size = Size(constraints.maxWidth, constraints.maxHeight);
                    shader
                      ..setFloat(0, size.width)
                      ..setFloat(1, size.height)
                      ..setFloat(2, radius.topLeft.x)
                      ..setFloat(3, tint.r)
                      ..setFloat(4, tint.g)
                      ..setFloat(5, tint.b)
                      ..setFloat(6, 0.28) // tint strength
                      ..setFloat(7, 14) // refraction px
                      ..setFloat(8, 0.35); // rim strength
                    return BackdropFilter(
                      filter: ui.ImageFilter.shader(shader),
                      child: const SizedBox.expand(),
                    );
                  })
                : BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: ColoredBox(color: tint.withValues(alpha: 0.35)),
                  ),
          ),
          // Rim + top sheen, shared by both glass levels.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                    width: 0.8,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.center,
                    colors: [
                      Colors.white.withValues(alpha: 0.10),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}
