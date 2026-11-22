import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../theme/design_tokens.dart';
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
    ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag').then((p) {
      program = p;
      state.value = GlassProgramState.ready;
      d.programState = GlassProgramState.ready;
      d.failureReason = null;
      _syncFallback();
      d._changed();
    }).catchError((Object e) {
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
    final active = ultraSurfaces > 0 &&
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
    GlassDiagnostics.instance.devicePixelRatio =
        MediaQuery.devicePixelRatioOf(context);

    if (widget.level == XushiGlassLevel.none) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: widget.fallbackColor ?? scheme.surfaceContainer,
          borderRadius: radius,
          border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5), width: 0.5),
        ),
        child: widget.child,
      );
    }

    return ValueListenableBuilder<GlassProgramState>(
      valueListenable: GlassProgram.state,
      builder: (context, programState, _) {
        var useShader = widget.level == XushiGlassLevel.ultra &&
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
                    ? LayoutBuilder(builder: (context, constraints) {
                        final shader = _shader!;
                        final dpr = MediaQuery.devicePixelRatioOf(context);
                        final w = constraints.maxWidth;
                        final h = constraints.maxHeight;
                        final shaderRadius =
                            _effectiveShaderRadius(radius, Size(w, h));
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
                                sigmaY: widget.blurSigma),
                            child:
                                ColoredBox(color: tint.withValues(alpha: 0.35)),
                          );
                        }
                        return _GlassGeometryFilter(
                          shader: shader,
                          devicePixelRatio: dpr,
                          child: const SizedBox.expand(),
                        );
                      })
                    : BackdropFilter(
                        filter: ui.ImageFilter.blur(
                            sigmaX: widget.blurSigma, sigmaY: widget.blurSigma),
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
        var useShader = widget.level == XushiGlassLevel.ultra &&
            programState == GlassProgramState.ready &&
            GlassProgram.program != null &&
            !GlassProgram.usageFailed;
        if (useShader) {
          _shader ??= GlassProgram.program!.fragmentShader();
        }
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: useShader
              ? LayoutBuilder(builder: (context, constraints) {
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
                })
              : BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: ColoredBox(
                    color: widget.tint.withValues(alpha: 0.45),
                  ),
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
  const _GlassGeometryFilter(
      {required this.shader,
      required this.devicePixelRatio,
      required super.child});
  final ui.FragmentShader shader;
  final double devicePixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlassGeometryFilter(shader, devicePixelRatio);

  @override
  void updateRenderObject(
      BuildContext context, _RenderGlassGeometryFilter renderObject) {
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

// ── Custom Dock glass (0.3.7, stage 2–3) ─────────────────────────────
//
// This section is ADDITIVE: everything above (GlassProgram,
// GlassDiagnostics, LiquidGlassSurface, LiquidGlassLens) is the
// pre-existing self-made shader glass for the theme-center proof card
// and is untouched. The Dock additions below use our own naming
// (XushiDock*), our own fragment programs
// (shaders/dock_glass.frag, shaders/dock_lens_content.frag), and the
// parameter numbers from the FlClash read-code report — no GPL
// source was copied.
//
// HONEST HOST SCOPE (spec §B.11): this is NOT a full FlClash capture
// host. There is no shared atlas, no levels, no hold reuse, no
// downsampled slot grid and no veil exclusion at the layer level.
// What exists here:
//   * one shared FragmentProgram per shader, loaded once at the root
//     host ([XushiDockGlassHost], mounted once in main.dart);
//   * per-pane ImageFilter.shader sampling the already-composited
//     backdrop (the engine's backdrop, like flutter_liquid_glasses);
//   * a frost-only fallback (blur + tint + a two-layer haze
//     approximation) whenever the program is missing or the engine
//     cannot run shader filters, reported through
//     [XushiDockGlassProgram] — never silent, never fake refraction.
// What is still missing vs FlClash: multi-pane layering (an upper
// pane cannot yet read a lower glass pane's rendered output),
// hold/steady-frost reuse (a sliding lens re-samples every frame),
// and a true second haze capture (haze is a 16-tap Vogel disk inside
// the shader instead). Those are recorded in IMPLEMENTATION_NOTES.md.


enum XushiDockGlassProgramState { idle, loading, ready, failed }

/// Process-wide loader for the two custom Dock fragment programs.
class XushiDockGlassProgram {
  XushiDockGlassProgram._();

  static const dockShaderAsset = 'shaders/dock_glass.frag';
  static const lensContentShaderAsset = 'shaders/dock_lens_content.frag';

  static ui.FragmentProgram? dockProgram;
  static ui.FragmentProgram? lensContentProgram;
  static final ValueNotifier<XushiDockGlassProgramState> state =
      ValueNotifier<XushiDockGlassProgramState>(
          XushiDockGlassProgramState.idle);
  static String? failureReason;
  static bool usageFailed = false;
  static String? usageFailureReason;
  static bool _loadStarted = false;

  static bool get ready =>
      state.value == XushiDockGlassProgramState.ready &&
      dockProgram != null &&
      !usageFailed;

  static bool get lensContentReady =>
      ready && lensContentProgram != null;

  /// Idempotent one-shot load. Safe to call from build.
  static void ensure() {
    if (_loadStarted) return;
    _loadStarted = true;
    state.value = XushiDockGlassProgramState.loading;
    ui.FragmentProgram.fromAsset(dockShaderAsset).then((program) {
      dockProgram = program;
      return ui.FragmentProgram.fromAsset(lensContentShaderAsset);
    }).then((program) {
      lensContentProgram = program;
      state.value = XushiDockGlassProgramState.ready;
      failureReason = null;
    }).catchError((Object e) {
      state.value = XushiDockGlassProgramState.failed;
      failureReason = e.toString();
    });
  }

  static void recordUsageFailure(Object e) {
    if (usageFailed) return;
    usageFailed = true;
    usageFailureReason = e.toString();
  }
}

/// Uniform writing for shaders/dock_glass.frag. The float order here
/// MUST match the uniform declaration order in the .frag file.
/// Index map (0-based float index):
///   0-1 uSize, 2 uRadius, 3-5 uTint, 6 uTintAlpha, 7 uRefraction,
///   8 uBevel, 9 uDispersion, 10 uHaze, 11 uHazeBlur, 12 uSaturation,
///   13 uBrightness, 14 uContrast, 15 uRim, 16 uRimWidth, 17 uRimBlur,
///   18 uHairline, 19 uHairlineSide, 20 uEndShade, 21 uGlowX,
///   22 uGlowY, 23 uGlowStrength, 24 uGlowReach, 25 uGlowWash,
///   26 uLift.
///
/// NOTE (fix record A): this shader is used ONLY by the lens
/// ([XushiDockGlassFilter] inside [DockGlassLens]), so it is fed the
/// LENS values from [DockGlassUniformTable] (transparent tint,
/// saturation 1, contrast 0, hairline 0.42) — never the pill tint /
/// saturation / contrast / hairline. There is no uVeilStrength: the
/// host has no veil source, so the uniform was deleted (fix record L)
/// instead of being written as a permanent 0.0.
abstract final class XushiDockUniforms {
  /// Number of floats written per shader instance.
  static const int uniformCount = 27;

  /// The uniform names in write order, for the shader-uniforms test.
  static const List<String> uniformNames = [
    'uSize.x', 'uSize.y', 'uRadius',
    'uTint.r', 'uTint.g', 'uTint.b', 'uTintAlpha',
    'uRefraction', 'uBevel', 'uDispersion', 'uHaze', 'uHazeBlur',
    'uSaturation', 'uBrightness', 'uContrast', 'uRim', 'uRimWidth',
    'uRimBlur', 'uHairline', 'uHairlineSide', 'uEndShade',
    'uGlowX', 'uGlowY', 'uGlowStrength', 'uGlowReach', 'uGlowWash',
    'uLift',
  ];

  /// `scale(t)` (spec §A.10): glass appears by bending, not by
  /// fading in. Tint alpha, contrast, blur, haze, refraction, rim,
  /// dispersion, rimBlur and hairline scale with t; saturation and
  /// brightness ease from 1 (1 + (v − 1) * t); bevel, rimWidth,
  /// rimTail, rimFocus, rimAdded, endShade and hazeBlur do NOT scale.
  static double scaled(double value, double t) => value * t;

  static double scaledFromOne(double value, double t) =>
      1 + (value - 1) * t;

  static void write(
    ui.FragmentShader shader, {
    required DockGlassUniformTable table,
    required Size size,
    required double devicePixelRatio,
    required double radius,
    required double refraction,
    required double bevel,
    required double lift,
    required double glowX,
    required double glowY,
    required double glowStrength,
    XushiDockUniformOverrides? overrides,
  }) {
    final t = lift.clamp(0.0, 1.0);
    // Lens recipe (fix record A): transparent tint, saturation 1,
    // contrast 0, hairline 0.42 — the pill values are NOT used here.
    // Overrides (lab preview, fix record C) replace individual
    // values; anything not overridden falls back to the lens table.
    final effRefraction = overrides?.refraction ?? refraction;
    final effBevel = overrides?.bevel ?? bevel;
    final effDispersion = overrides?.dispersion ?? table.lensDispersion;
    final effHaze = overrides?.haze ?? table.haze;
    final effHazeBlur = overrides?.hazeBlur ?? table.hazeBlur;
    final effSaturation = overrides?.saturation ?? table.lensSaturation;
    final effBrightness = overrides?.brightness ?? table.lensBrightness;
    final effContrast = overrides?.contrast ?? table.lensContrast;
    final effRim = overrides?.rim ?? table.lensRim;
    final effHairline = overrides?.hairline ?? table.lensHairline;
    shader
      ..setFloat(0, size.width * devicePixelRatio)
      ..setFloat(1, size.height * devicePixelRatio)
      ..setFloat(2, radius * devicePixelRatio)
      ..setFloat(3, table.lensTint.r)
      ..setFloat(4, table.lensTint.g)
      ..setFloat(5, table.lensTint.b)
      ..setFloat(6, scaled(table.lensTintAlpha, t))
      ..setFloat(7, scaled(effRefraction, t))
      ..setFloat(8, effBevel)
      ..setFloat(9, scaled(effDispersion, t))
      ..setFloat(10, scaled(effHaze, t))
      ..setFloat(11, effHazeBlur)
      ..setFloat(12, scaledFromOne(effSaturation, t))
      ..setFloat(13, scaledFromOne(effBrightness, t))
      ..setFloat(14, scaled(effContrast, t))
      ..setFloat(15, scaled(effRim, t))
      ..setFloat(16, GlassTokens.dockLensRimWidth)
      ..setFloat(17, scaled(GlassTokens.dockLensRimBlur, t))
      ..setFloat(18, scaled(effHairline, t))
      // Side line defaults to the hairline itself (spec §A.2), so
      // the slider-driven hairline drives both.
      ..setFloat(19, scaled(effHairline, t))
      ..setFloat(20, GlassTokens.dockLensEndShade)
      ..setFloat(21, glowX)
      ..setFloat(22, glowY)
      ..setFloat(23, glowStrength)
      // uGlowReach is the Gaussian denominator in physical px^2:
      // spec reach = 28 * (1 + 3 * spread) = 280 dp, scaled by dpr^2
      // because FlutterFragCoord() is in physical pixels.
      ..setFloat(
          24,
          GlassTokens.dockGlowReach *
              (1 + 3 * GlassTokens.dockGlowSpread) *
              devicePixelRatio *
              devicePixelRatio)
      ..setFloat(25, GlassTokens.dockGlowWash)
      ..setFloat(26, t);
  }
}

/// Per-value overrides for [XushiDockUniforms.write], used by the lab
/// page's live preview (fix record C): each slider replaces one lens
/// value; null means "use the table value". The Dock never passes
/// overrides — it always renders the table recipe.
@immutable
class XushiDockUniformOverrides {
  const XushiDockUniformOverrides({
    this.refraction,
    this.bevel,
    this.dispersion,
    this.haze,
    this.hazeBlur,
    this.saturation,
    this.brightness,
    this.contrast,
    this.rim,
    this.hairline,
  });

  final double? refraction;
  final double? bevel;
  final double? dispersion;
  final double? haze;
  final double? hazeBlur;
  final double? saturation;
  final double? brightness;
  final double? contrast;
  final double? rim;
  final double? hairline;
}

/// Uniform writing for shaders/dock_lens_content.frag.
/// Index map: 0-1 uSize, 2 uRadius, 3 uRefraction, 4 uBevel,
/// 5 uDispersion, 6 uRimBlur, 7 uBrightness, 8 uLift. Total 9 floats.
///
/// uBrightness carries the lens-content brightness (spec §A.3: 1
/// light / 1.33 dark) — previously the table value had no consumer
/// (fix record F). It eases from 1 with the lift, like the main
/// shader's brightness.
abstract final class XushiDockLensContentUniforms {
  static const int uniformCount = 9;

  static const List<String> uniformNames = [
    'uSize.x', 'uSize.y', 'uRadius',
    'uRefraction', 'uBevel', 'uDispersion', 'uRimBlur', 'uBrightness',
    'uLift',
  ];

  static void write(
    ui.FragmentShader shader, {
    required Size size,
    required double devicePixelRatio,
    required double radius,
    required double lift,
    double brightness = 1.0,
  }) {
    shader
      ..setFloat(0, size.width * devicePixelRatio)
      ..setFloat(1, size.height * devicePixelRatio)
      ..setFloat(2, radius * devicePixelRatio)
      ..setFloat(3, GlassTokens.dockLensContentRefraction)
      ..setFloat(4, GlassTokens.dockLensContentBevel)
      ..setFloat(5, GlassTokens.dockLensContentDispersion)
      ..setFloat(6, GlassTokens.dockLensContentRimBlur)
      ..setFloat(7, brightness)
      ..setFloat(8, lift.clamp(0.0, 1.0));
  }
}

/// Root host for the custom Dock glass. Mounted exactly once, at the
/// app root in main.dart — never per page. It only starts the
/// one-shot program load; it does not re-capture, re-layer or
/// re-sample anything (see the honest-scope note above).
class XushiDockGlassHost extends StatelessWidget {
  const XushiDockGlassHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    XushiDockGlassProgram.ensure();
    return child;
  }
}

/// One Dock glass pane: tries the own shader, falls back to
/// frost-only (blur + tint + a two-layer haze approximation) when the
/// program is not ready or the engine cannot run shader filters.
/// The fallback is labelled in the lab page and the theme center —
/// it is never presented as refraction.
class XushiDockGlassFilter extends StatelessWidget {
  const XushiDockGlassFilter({
    super.key,
    required this.level,
    required this.table,
    required this.lift,
    required this.glowX,
    required this.glowStrength,
    required this.child,
    this.overrides,
  });

  final XushiGlassLevel level;
  final DockGlassUniformTable table;
  final double lift;
  final double glowX;
  final double glowStrength;
  final Widget child;

  /// Lab-preview overrides (fix record C). Null in the Dock — the
  /// Dock always renders the table recipe.
  final XushiDockUniformOverrides? overrides;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (level == XushiGlassLevel.standard) {
      // Standard: whole-frost, no bending, no dispersion — the haze
      // blur (15.6) is the frost, not a refraction band. The frost
      // keeps the pill tint: a frosted pane needs tint to read as
      // glass. The transparent-lens rule (fix record A) governs the
      // ultra shader path below, not this frost approximation — and
      // the same holds for the frost-only fallback in the ultra path.
      return BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: table.hazeBlur,
          sigmaY: table.hazeBlur,
        ),
        child: ColoredBox(
          color: table.pillTint.withValues(alpha: table.pillTintAlpha),
        ),
      );
    }
    return ValueListenableBuilder<XushiDockGlassProgramState>(
      valueListenable: XushiDockGlassProgram.state,
      builder: (context, programState, _) {
        final useShader = programState ==
                XushiDockGlassProgramState.ready &&
            XushiDockGlassProgram.dockProgram != null &&
            !XushiDockGlassProgram.usageFailed &&
            ui.ImageFilter.isShaderFilterSupported;
        if (!useShader) {
          // Frost-only fallback: wide blur (haze layer, 72%) over a
          // clear layer (28%). This is a visual approximation of haze,
          // not a second capture — see IMPLEMENTATION_NOTES.md.
          return Stack(
            fit: StackFit.expand,
            children: [
              BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: table.hazeBlur,
                  sigmaY: table.hazeBlur,
                ),
                child: ColoredBox(
                  color: table.pillTint.withValues(
                      alpha: table.pillTintAlpha * table.haze),
                ),
              ),
              BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                child: ColoredBox(
                  color: table.pillTint.withValues(
                      alpha: table.pillTintAlpha * (1 - table.haze)),
                ),
              ),
            ],
          );
        }
        final shader =
            XushiDockGlassProgram.dockProgram!.fragmentShader();
        return LayoutBuilder(builder: (context, constraints) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          XushiDockUniforms.write(
            shader,
            table: table,
            size: size,
            devicePixelRatio: dpr,
            radius: 28,
            refraction: GlassTokens.dockLensRefraction,
            bevel: GlassTokens.dockLensBevel,
            lift: lift,
            glowX: glowX,
            glowY: 0.5,
            glowStrength: glowStrength * GlassTokens.dockGlowPeak,
            overrides: overrides,
          );
          ui.ImageFilter? filter;
          try {
            filter = ui.ImageFilter.shader(shader);
          } catch (e) {
            XushiDockGlassProgram.recordUsageFailure(e);
            filter = null;
          }
          if (filter == null) {
            return BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: ColoredBox(
                color: scheme.surfaceContainer.withValues(alpha: 0.45),
              ),
            );
          }
          return BackdropFilter(
            filter: filter,
            child: child,
          );
        });
      },
    );
  }
}

/// Lens-content bend (stage 3, spec §C.4): the offscreen glyph copy
/// through the lens-content shader via ImageFiltered. If the program
/// is not ready or the engine has no shader filter, the copy is
/// shown unbent — exactly the standard behaviour — never crashed,
/// never made opaque.
class XushiDockLensContentFilter extends StatelessWidget {
  const XushiDockLensContentFilter({
    super.key,
    required this.lift,
    required this.child,
    this.brightness = 1.0,
  });

  final double lift;
  final Widget child;

  /// Lens-content brightness (spec §A.3: 1 light / 1.33 dark,
  /// from the uniform table). The lab's verify cell leaves the
  /// default 1.0; the Dock passes the table value (fix record F).
  final double brightness;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<XushiDockGlassProgramState>(
      valueListenable: XushiDockGlassProgram.state,
      builder: (context, programState, _) {
        final useShader = XushiDockGlassProgram.lensContentReady &&
            ui.ImageFilter.isShaderFilterSupported;
        if (!useShader) return child;
        final shader = XushiDockGlassProgram.lensContentProgram!
            .fragmentShader();
        return LayoutBuilder(builder: (context, constraints) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          XushiDockLensContentUniforms.write(
            shader,
            size: Size(constraints.maxWidth, constraints.maxHeight),
            devicePixelRatio: dpr,
            radius: 28,
            lift: lift,
            brightness: brightness,
          );
          ui.ImageFilter? filter;
          try {
            filter = ui.ImageFilter.shader(shader);
          } catch (e) {
            XushiDockGlassProgram.recordUsageFailure(e);
            return child;
          }
          return ImageFiltered(imageFilter: filter, child: child);
        });
      },
    );
  }
}
