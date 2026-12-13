import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme/theme_settings.dart';

enum GlassProgramState { idle, loading, ready, failed }

// Surfaces register, unregister and detect backend failures during builds and
// disposal. Update values immediately, but notify sibling widgets after the
// current build/layout/unmount pass. These notifiers are shared by all surfaces.
mixin _FrameSafeNotifications on ChangeNotifier {
  bool _notificationQueued = false;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      super.notifyListeners();
      return;
    }
    if (_notificationQueued) return;
    _notificationQueued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _notificationQueued = false;
      if (!_disposed) super.notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _GlassProgramNotifier extends ValueNotifier<GlassProgramState>
    with _FrameSafeNotifications {
  _GlassProgramNotifier() : super(GlassProgramState.idle);
}

/// Observable glass-rendering diagnostics. The previous implementation
/// fell back to plain blur *silently* when the shader program failed to
/// load, which made a broken Ultra level indistinguishable from a
/// working one. Every state transition is now recorded here and shown in
/// the theme center's performance section and the tour log.
class GlassDiagnostics extends ChangeNotifier with _FrameSafeNotifications {
  GlassDiagnostics._();
  static final GlassDiagnostics instance = GlassDiagnostics._();

  GlassProgramState programState = GlassProgramState.idle;
  String? failureReason;
  XushiGlassLevel requestedLevel = XushiGlassLevel.none;
  bool fallbackActive = false;
  String? fallbackReason;
  double devicePixelRatio = 1;

  /// Human-readable rendering-backend verdict, derived from whether the
  /// shader filter could actually be constructed and used.
  String backendLabel = 'unknown';

  void _changed() => notifyListeners();
}

/// Process-wide shader program loader. All glass surfaces share one
/// program and one state notifier, so every surface switches material in
/// the same frame when the program resolves — the old per-widget static
/// flags left already-mounted surfaces stuck on the fallback forever.
class GlassProgram {
  static ui.FragmentProgram? program;
  static final ValueNotifier<GlassProgramState> state = _GlassProgramNotifier();
  static int ultraSurfaces = 0;

  /// Set when the program loaded but *using* it threw (e.g. an engine
  /// without Impeller rejects ImageFilter.shader outright). The program
  /// being "ready" must never be mistaken for the effect working.
  static bool usageFailed = false;
  static String? usageFailureReason;

  static void recordUsageFailure(Object e) {
    if (usageFailed) return;
    usageFailed = true;
    usageFailureReason = e.toString();
    _syncFallback();
    GlassDiagnostics.instance._changed();
  }

  static void ensure() {
    final d = GlassDiagnostics.instance;
    if (state.value == GlassProgramState.loading ||
        state.value == GlassProgramState.ready) {
      return;
    }
    state.value = GlassProgramState.loading;
    d.programState = GlassProgramState.loading;
    d._changed();
    ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag')
        .then((p) {
          program = p;
          state.value = GlassProgramState.ready;
          d.programState = GlassProgramState.ready;
          d.failureReason = null;
          _syncFallback();
          d._changed();
        })
        .catchError((Object e) {
          state.value = GlassProgramState.failed;
          d.programState = GlassProgramState.failed;
          d.failureReason = e.toString();
          _syncFallback();
          d._changed();
        });
  }

  static void registerUltraSurface({required bool mounted}) {
    ultraSurfaces += mounted ? 1 : -1;
    if (mounted) ensure();
    _syncFallback();
    GlassDiagnostics.instance._changed();
  }

  static void _syncFallback() {
    final d = GlassDiagnostics.instance;
    d.backendLabel = state.value == GlassProgramState.ready && !usageFailed
        ? 'Impeller · Shader filter available'
        : usageFailed
        ? 'Shader filter unavailable on this engine'
        : 'Shader program ${state.value.name}';
    final active =
        ultraSurfaces > 0 &&
        (state.value != GlassProgramState.ready || usageFailed);
    d.fallbackActive = active;
    d.fallbackReason = !active
        ? null
        : usageFailed
        ? 'shader unusable on this engine: $usageFailureReason'
        : state.value == GlassProgramState.failed
        ? 'shader program failed: ${d.failureReason}'
        : 'shader program ${state.value.name}';
  }
}

// Flutter scales all rounded-rectangle radii together when they do not fit.
// The shader currently uses a single radius, matching the circular radii used
// by the application; use Flutter's normalized top-left value as input.
double _effectiveShaderRadius(BorderRadius radius, Size size) =>
    radius.toRRect(Offset.zero & size).scaleRadii().tlRadiusX;

/// A surface with three material levels:
///
/// * [XushiGlassLevel.none] — plain themed surface, no backdrop work.
/// * [XushiGlassLevel.standard] — backdrop blur + tint + rim (no shader).
/// * [XushiGlassLevel.ultra] — Sequetra's own fragment shader (rounded-
///   rect SDF edge refraction, chromatic split, rim light) over the
///   backdrop. If the program is unavailable the standard material is
///   used and the fallback is *recorded* in [GlassDiagnostics] — never
///   silent.
///
/// Spatial uniforms are passed in physical pixels. ImageFilter.shader
/// replaces the first vec2 with its input texture size, which can differ from
/// the surface size. Geometry is mapped at paint time into the current
/// backdrop input space, including an enclosing image-filter subpass.
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.level,
    required this.borderRadius,
    required this.child,
    this.tint,
    this.fallbackColor,
    this.blurSigma = 18,
  }) : assert(blurSigma >= 0);

  final XushiGlassLevel level;
  final BorderRadius borderRadius;
  final Widget child;
  final Color? tint;
  final Color? fallbackColor;

  /// Blur used for the standard surface and shader fallback.
  final double blurSigma;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  ui.FragmentShader? _shader;
  bool _registered = false;

  /// Creates a filter after uniforms are set. ImageFilter.shader snapshots
  /// uniforms when used, so reusing an old filter would freeze its parameters.
  ui.ImageFilter? _tryShaderFilter() {
    try {
      return ui.ImageFilter.shader(_shader!);
    } catch (e) {
      GlassProgram.recordUsageFailure(e);
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncRegistration();
  }

  @override
  void didUpdateWidget(LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRegistration();
  }

  @override
  void dispose() {
    if (_registered) {
      GlassProgram.registerUltraSurface(mounted: false);
      _registered = false;
    }
    _shader?.dispose();
    super.dispose();
  }

  void _syncRegistration() {
    final want = widget.level == XushiGlassLevel.ultra;
    if (want && !_registered) {
      _registered = true;
      GlassProgram.registerUltraSurface(mounted: true);
    } else if (!want && _registered) {
      _registered = false;
      GlassProgram.registerUltraSurface(mounted: false);
    }
    GlassDiagnostics.instance.requestedLevel = widget.level;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = widget.borderRadius;
    final tint = widget.tint ?? scheme.surface.withValues(alpha: 0.55);
    GlassDiagnostics.instance.devicePixelRatio = MediaQuery.devicePixelRatioOf(
      context,
    );

    if (widget.level == XushiGlassLevel.none) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: widget.fallbackColor ?? scheme.surfaceContainer,
          borderRadius: radius,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.5,
          ),
        ),
        child: widget.child,
      );
    }

    return ValueListenableBuilder<GlassProgramState>(
      valueListenable: GlassProgram.state,
      builder: (context, programState, _) {
        var useShader =
            widget.level == XushiGlassLevel.ultra &&
            programState == GlassProgramState.ready &&
            GlassProgram.program != null &&
            !GlassProgram.usageFailed;
        if (useShader) {
          _shader ??= GlassProgram.program!.fragmentShader();
        }
        return ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: useShader
                    ? LayoutBuilder(
                        builder: (context, constraints) {
                          final shader = _shader!;
                          final dpr = MediaQuery.devicePixelRatioOf(context);
                          final w = constraints.maxWidth;
                          final h = constraints.maxHeight;
                          final shaderRadius = _effectiveShaderRadius(
                            radius,
                            Size(w, h),
                          );
                          shader
                            ..setFloat(0, w * dpr)
                            ..setFloat(1, h * dpr)
                            ..setFloat(2, shaderRadius * dpr)
                            ..setFloat(3, tint.r)
                            ..setFloat(4, tint.g)
                            ..setFloat(5, tint.b)
                            ..setFloat(6, 0.28) // tint strength
                            ..setFloat(7, 22 * dpr) // refraction, physical px
                            ..setFloat(8, 0.35) // rim strength
                            ..setFloat(9, 0.5) // highlight center
                            ..setFloat(10, 0.6) // highlight strength
                            ..setFloat(11, 0)
                            ..setFloat(12, 0)
                            ..setFloat(13, 0)
                            ..setFloat(14, 0)
                            ..setFloat(15, 1)
                            ..setFloat(16, 0)
                            ..setFloat(17, 0)
                            ..setFloat(18, 1);
                          final filter = _tryShaderFilter();
                          if (filter == null) {
                            return BackdropFilter(
                              filter: ui.ImageFilter.blur(
                                sigmaX: widget.blurSigma,
                                sigmaY: widget.blurSigma,
                              ),
                              child: ColoredBox(
                                color: tint.withValues(alpha: 0.35),
                              ),
                            );
                          }
                          return _GlassGeometryFilter(
                            shader: shader,
                            devicePixelRatio: dpr,
                            child: const SizedBox.expand(),
                          );
                        },
                      )
                    : BackdropFilter(
                        filter: ui.ImageFilter.blur(
                          sigmaX: widget.blurSigma,
                          sigmaY: widget.blurSigma,
                        ),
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
      },
    );
  }
}

/// A compact liquid-glass pill (the dock's lens). Unlike the large
/// [LiquidGlassSurface], this element exists to refract *nearby UI*
/// (the dock's own glyph row beneath it) while it moves, which is where
/// the liquid effect is actually perceptible. Falls back to a blur pill
/// when the shader is unavailable; the fallback is recorded in
/// [GlassDiagnostics] like every other glass degradation.
class LiquidGlassLens extends StatefulWidget {
  const LiquidGlassLens({
    super.key,
    required this.level,
    required this.borderRadius,
    required this.tint,
    required this.highlightX,
    required this.highlightStrength,
  });

  final XushiGlassLevel level;
  final BorderRadius borderRadius;
  final Color tint;
  final double highlightX;
  final double highlightStrength;

  @override
  State<LiquidGlassLens> createState() => _LiquidGlassLensState();
}

class _LiquidGlassLensState extends State<LiquidGlassLens> {
  ui.FragmentShader? _shader;
  bool _registered = false;

  @override
  void initState() {
    super.initState();
    _syncRegistration();
  }

  @override
  void didUpdateWidget(LiquidGlassLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRegistration();
  }

  void _syncRegistration() {
    final want = widget.level == XushiGlassLevel.ultra;
    if (want && !_registered) {
      _registered = true;
      GlassProgram.registerUltraSurface(mounted: true);
    } else if (!want && _registered) {
      _registered = false;
      GlassProgram.registerUltraSurface(mounted: false);
    }
  }

  @override
  void dispose() {
    if (_registered) GlassProgram.registerUltraSurface(mounted: false);
    _shader?.dispose();
    super.dispose();
  }

  ui.ImageFilter? _tryFilter() {
    try {
      return ui.ImageFilter.shader(_shader!);
    } catch (e) {
      GlassProgram.recordUsageFailure(e);
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.level == XushiGlassLevel.none) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: widget.tint,
          borderRadius: widget.borderRadius,
        ),
      );
    }
    return ValueListenableBuilder<GlassProgramState>(
      valueListenable: GlassProgram.state,
      builder: (context, programState, _) {
        var useShader =
            widget.level == XushiGlassLevel.ultra &&
            programState == GlassProgramState.ready &&
            GlassProgram.program != null &&
            !GlassProgram.usageFailed;
        if (useShader) {
          _shader ??= GlassProgram.program!.fragmentShader();
        }
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: useShader
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final dpr = MediaQuery.devicePixelRatioOf(context);
                    final shader = _shader!;
                    final shaderRadius = _effectiveShaderRadius(
                      widget.borderRadius,
                      Size(constraints.maxWidth, constraints.maxHeight),
                    );
                    shader
                      ..setFloat(0, constraints.maxWidth * dpr)
                      ..setFloat(1, constraints.maxHeight * dpr)
                      ..setFloat(2, shaderRadius * dpr)
                      ..setFloat(3, widget.tint.r)
                      ..setFloat(4, widget.tint.g)
                      ..setFloat(5, widget.tint.b)
                      ..setFloat(6, 0.16)
                      ..setFloat(7, 26 * dpr)
                      ..setFloat(8, 0.5)
                      ..setFloat(9, widget.highlightX.clamp(0.0, 1.0))
                      ..setFloat(10, widget.highlightStrength)
                      ..setFloat(11, 0)
                      ..setFloat(12, 0)
                      ..setFloat(13, 0)
                      ..setFloat(14, 0)
                      ..setFloat(15, 1)
                      ..setFloat(16, 0)
                      ..setFloat(17, 0)
                      ..setFloat(18, 1);
                    final filter = _tryFilter();
                    if (filter == null) {
                      return BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: ColoredBox(
                          color: widget.tint.withValues(alpha: 0.45),
                        ),
                      );
                    }
                    return _GlassGeometryFilter(
                      shader: shader,
                      devicePixelRatio: dpr,
                      child: const SizedBox.expand(),
                    );
                  },
                )
              : BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: ColoredBox(color: widget.tint.withValues(alpha: 0.45)),
                ),
        );
      },
    );
  }
}

/// Builds a backdrop layer that resolves geometry during scene assembly.
/// An image filter ancestor creates a new input coordinate space, so the
/// nearest such render object is the transform target.
class _GlassGeometryFilter extends SingleChildRenderObjectWidget {
  const _GlassGeometryFilter({
    required this.shader,
    required this.devicePixelRatio,
    required super.child,
  });
  final ui.FragmentShader shader;
  final double devicePixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlassGeometryFilter(shader, devicePixelRatio);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGlassGeometryFilter renderObject,
  ) {
    renderObject.update(shader, devicePixelRatio);
  }
}

class _RenderGlassGeometryFilter extends RenderProxyBox {
  _RenderGlassGeometryFilter(this._shader, this._devicePixelRatio);
  ui.FragmentShader _shader;
  double _devicePixelRatio;

  void update(ui.FragmentShader shader, double devicePixelRatio) {
    _shader = shader;
    _devicePixelRatio = devicePixelRatio;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  _GlassBackdropLayer? get layer => super.layer as _GlassBackdropLayer?;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      layer = null;
      return;
    }
    layer ??= _GlassBackdropLayer(_currentFilter);
    context.pushLayer(layer!, super.paint, offset);
  }

  ui.ImageFilter _currentFilter() {
    RenderObject? subpass;
    var ancestor = parent;
    while (ancestor != null) {
      // Flutter does not expose a public way to identify an image-filter
      // subpass; the layer is assigned before its descendants are painted.
      // ignore: invalid_use_of_protected_member
      if (ancestor.layer is ImageFilterLayer) {
        subpass = ancestor;
        break;
      }
      ancestor = ancestor.parent;
    }
    final transform = getTransformTo(subpass).storage;
    final dpr = _devicePixelRatio;
    _shader
      ..setFloat(11, transform[12] * dpr)
      ..setFloat(12, transform[13] * dpr)
      ..setFloat(13, size.width * dpr)
      ..setFloat(14, size.height * dpr)
      ..setFloat(15, transform[0])
      ..setFloat(16, transform[4])
      ..setFloat(17, transform[1])
      ..setFloat(18, transform[5]);
    return ui.ImageFilter.shader(_shader);
  }
}

/// A retained ancestor can move this filter without repainting it. Resolve
/// the geometry while assembling each scene, so the shader snapshot always
/// uses the current transform, including on the first moved frame.
class _GlassBackdropLayer extends ContainerLayer {
  _GlassBackdropLayer(this.currentFilter);
  final ui.ImageFilter Function() currentFilter;

  @override
  bool get alwaysNeedsAddToScene => true;

  @override
  void addToScene(ui.SceneBuilder builder) {
    engineLayer = builder.pushBackdropFilter(
      currentFilter(),
      oldLayer: engineLayer as ui.BackdropFilterEngineLayer?,
    );
    addChildrenToScene(builder);
    builder.pop();
  }
}
