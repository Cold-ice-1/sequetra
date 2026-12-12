import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart' as pkg;

import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';

/// Thin adapter over `flutter_liquid_glasses` (0.1.3) — the single import
/// site for that package in the app, so the optics can be swapped later
/// without touching the Dock or the lab page.
///
/// What it maps:
/// * [XushiGlassLevel.none] — plain themed surface, no backdrop work.
/// * [XushiGlassLevel.standard] — the package's navigation-tier optics with
///   refraction zeroed: blur + tint + rim, no bending. An honest frosted
///   surface, never fake refraction.
/// * [XushiGlassLevel.ultra] — the package's navigation-tier optics,
///   strengthened (band / amount from [GlassTokens], depthEffect 1),
///   chromatic dispersion OFF and saturation neutral (iOS 27 quiet
///   glass): real SDF refraction on Impeller, no rainbow fringe.
///   On a non-Impeller backend the package itself degrades to blur + tint
///   and the fallback is reported, not hidden.
///
/// The navigation Dock does not use this adapter: it is a
/// fluid_glass liquid-glass surface owned by navigation_dock.dart.
/// This adapter
/// serves the lab page and hero cards ([GlassCard] in
/// page_widgets.dart), which keep their flutter_liquid_glasses
/// surfaces. The lab page keeps a draggable refractive lens to prove
/// those optics work.
///
/// The package loads its fragment program silently: if it fails, the
/// surfaces degrade to blur with only a debugPrint. [PackageGlassDiagnostics]
/// probes the same shader asset from the adapter and records the
/// outcome, so the theme center and the lab page can show which
/// material each surface is actually rendering.
///
/// Why not `liquid_glass_renderer`: it requires
/// `io.flutter.embedding.android.EnableFlutterGPU` in AndroidManifest
/// (Flutter GPU preview API), and the workflow change that would carry
/// that configuration cannot be written from this environment (writing
/// `.github/workflows/ci.yml` returns 403). Without the flag the package
/// degrades to `FakeGlass` — a plain `BackdropFilter` blur — and plain
/// blur must not be presented as real refraction. `flutter_liquid_glasses`
/// needs no manifest flag: it refracts through Impeller's
/// `ImageFilter.shader` and degrades to blur + tint only on non-Impeller
/// backends, saying so.
///
/// Sequetra's own shader glass (`lib/ui/liquid_glass.dart`,
/// `shaders/liquid_glass.frag`) is retained for the theme center's
/// glass proof card; the Dock does not use it.

/// Runtime verdict for the package backend, derived from whether the
/// engine can actually run `ImageFilter.shader` (Impeller-only).
abstract final class PackageGlassBackend {
  static bool get refractionAvailable => ui.ImageFilter.isShaderFilterSupported;

  static String get backendLabel =>
      refractionAvailable ? 'Impeller · 真实折射可用' : '非 Impeller · 磨砂降级（无折射，不伪装）';
}

/// Which material a package glass surface is actually rendering right now.
///
/// * [shader] — the package program loaded and Impeller runs
///   `ImageFilter.shader`: real refraction (Ultra with bending optics).
/// * [blurFallback] — refraction zeroed by level (Standard), the program
///   still loading or failed to load, or a non-Impeller backend: honest
///   blur + tint, never fake refraction.
/// * [opaqueSlab] — no transparency at all: level none (a plain themed
///   surface) or the package's reduced-transparency slab. The adapter
///   forces `reduceTransparency: false`, so our surfaces only take this
///   path at level none.
enum GlassRenderPath { shader, blurFallback, opaqueSlab }

extension GlassRenderPathLabel on GlassRenderPath {
  String get label => switch (this) {
    GlassRenderPath.shader => 'shader',
    GlassRenderPath.blurFallback => 'blur-fallback',
    GlassRenderPath.opaqueSlab => 'opaque-slab',
  };
}

/// Load state of the package's fragment program. The package loads its
/// program silently — a failure only degrades to blur with a debugPrint —
/// so without a probe no UI anywhere could say whether the program was
/// up. The adapter probes the very asset the package loads and records
/// the outcome in [PackageGlassDiagnostics].
enum PackageGlassProgramState { loading, ready, failed }

/// Observable package-glass diagnostics: whether the package shader
/// program loaded, why it failed, and which material each package
/// surface is actually rendering. Surfaces report their level here
/// during build (the diagnostics object cannot read their widgets);
/// listeners are notified when the one-shot program probe resolves.
class PackageGlassDiagnostics extends ChangeNotifier {
  PackageGlassDiagnostics._();
  static final PackageGlassDiagnostics instance = PackageGlassDiagnostics._();

  /// The fragment program asset the package itself loads
  /// (`flutter_liquid_glasses/shaders/liquid_glass.frag`). The probe
  /// loads the same asset through the adapter so a failure is recorded
  /// here instead of vanishing into the package's silent fallback.
  static const packageShaderAsset =
      'packages/flutter_liquid_glasses/shaders/liquid_glass.frag';

  PackageGlassProgramState packageProgramState =
      PackageGlassProgramState.loading;
  String? packageProgramFailureReason;

  bool _probeStarted = false;
  bool _notificationQueued = false;

  /// Whether the lab page's lens currently has refraction switched on,
  /// written by GlassLabPage during build.
  bool labLensRefractionOn = true;

  /// Actual render path of the lab page's draggable lens.
  GlassRenderPath get labLensPath =>
      pathFor(XushiGlassLevel.ultra, refractionEnabled: labLensRefractionOn);

  /// Actual render path of the lab page's standard pill (always frosted).
  GlassRenderPath get labPillPath => pathFor(XushiGlassLevel.standard);

  GlassRenderPath pathFor(
    XushiGlassLevel level, {
    bool refractionEnabled = true,
  }) {
    if (level == XushiGlassLevel.none) return GlassRenderPath.opaqueSlab;
    if (!PackageGlassBackend.refractionAvailable) {
      return GlassRenderPath.blurFallback;
    }
    if (level == XushiGlassLevel.standard || !refractionEnabled) {
      return GlassRenderPath.blurFallback;
    }
    return switch (packageProgramState) {
      PackageGlassProgramState.ready => GlassRenderPath.shader,
      PackageGlassProgramState.loading ||
      PackageGlassProgramState.failed => GlassRenderPath.blurFallback,
    };
  }

  /// Start the one-shot probe of the package shader asset. Safe to call
  /// from build: it only starts once, never notifies synchronously, and
  /// a failure is recorded here rather than thrown.
  void ensureProbed() {
    if (_probeStarted) return;
    _probeStarted = true;
    ui.FragmentProgram.fromAsset(packageShaderAsset)
        .then((_) {
          packageProgramState = PackageGlassProgramState.ready;
          packageProgramFailureReason = null;
          _notifyFrameSafe();
        })
        .catchError((Object e) {
          packageProgramState = PackageGlassProgramState.failed;
          packageProgramFailureReason = e.toString();
          _notifyFrameSafe();
        });
  }

  void _notifyFrameSafe() {
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      notifyListeners();
      return;
    }
    if (_notificationQueued) return;
    _notificationQueued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _notificationQueued = false;
      notifyListeners();
    });
  }
}

/// Optical knobs for one package glass surface. Lengths are logical pixels;
/// the package converts them to physical pixels at the shader boundary.
/// These are the values the lab page drives with its sliders.
@immutable
class XushiGlassOptics {
  const XushiGlassOptics({
    this.refractionHeight = GlassTokens.glassRefractionHeight,
    this.refractionAmount = GlassTokens.glassRefractionAmount,
    this.depthEffect = 1,
    this.chromatic = 0,
    this.saturation = 1.0,
    this.blurSigma = 2,
  });

  /// No bending at all: tint + blur + rim only. This is what the standard
  /// level renders, and what the lab page's "refraction off" comparison
  /// switches to — a frosted surface shown next to the refractive one so
  /// the difference is visible instead of claimed.
  static const XushiGlassOptics flat = XushiGlassOptics(
    refractionHeight: 0,
    refractionAmount: 0,
    depthEffect: 0,
    chromatic: 0,
    saturation: 1.0,
    blurSigma: GlassTokens.standardBlurSigma,
  );

  final double refractionHeight;
  final double refractionAmount;
  final double depthEffect;
  final double chromatic;
  final double saturation;
  final double blurSigma;

  XushiGlassOptics copyWith({
    double? refractionHeight,
    double? refractionAmount,
    double? depthEffect,
    double? chromatic,
    double? saturation,
    double? blurSigma,
  }) {
    return XushiGlassOptics(
      refractionHeight: refractionHeight ?? this.refractionHeight,
      refractionAmount: refractionAmount ?? this.refractionAmount,
      depthEffect: depthEffect ?? this.depthEffect,
      chromatic: 0, // pinned off (iOS 27), see toParams
      saturation: saturation ?? this.saturation,
      blurSigma: blurSigma ?? this.blurSigma,
    );
  }

  pkg.GlassParams toParams({
    required double cornerRadius,
    required Color surface,
    required Color tint,
  }) {
    return pkg.GlassParams(
      cornerRadius: cornerRadius,
      refractionHeight: refractionHeight,
      refractionAmount: refractionAmount,
      depthEffect: depthEffect,
      // iOS 27: chromatic dispersion is OFF and saturation neutral,
      // pinned here so no caller (lab sliders included) can re-enable
      // the rainbow fringe.
      chromatic: 0,
      saturation: 1.0,
      // Subtle accent hue over the refracted backdrop; the cover color
      // below carries the theme's surface tone.
      tintColor: [tint.r, tint.g, tint.b, 0.18],
      surfaceColor: [surface.r, surface.g, surface.b, surface.a],
      highlightStroke: 1,
      highlightAlpha: 0.35,
    );
  }
}

/// One package glass surface, themed from the app's own [ColorScheme] so
/// light and dark themes both read as glass over their own background
/// (the package's built-in material tokens ship dark covers only).
class XushiGlassSurface extends StatelessWidget {
  const XushiGlassSurface({
    super.key,
    required this.level,
    required this.cornerRadius,
    required this.child,
    this.tint,
    this.fallbackColor,
    this.optics,
    this.blurSigma,
  });

  final XushiGlassLevel level;

  /// Single uniform radius — the package has no per-corner radii (its
  /// roadmap item). Callers pass the circular radius they already use.
  final double cornerRadius;
  final Widget child;

  /// Accent color used as the hue-blend tint (at a fixed subtle alpha).
  /// Defaults to the scheme's primary container.
  final Color? tint;

  /// Opaque color for the reduced-transparency / non-Impeller fallback.
  /// Defaults to the scheme's surface container.
  final Color? fallbackColor;

  /// Explicit optics (the lab page). When null, the level decides:
  /// Ultra uses the package's navigation-tier recipe, Standard the same
  /// recipe with refraction zeroed.
  final XushiGlassOptics? optics;

  /// Inner backdrop blur. When null, Ultra uses the token blur and
  /// Standard the frosted token blur — the optics' own blurSigma when
  /// [optics] is given.
  final double? blurSigma;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (level == XushiGlassLevel.none) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: fallbackColor ?? scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(cornerRadius),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.5,
          ),
        ),
        child: child,
      );
    }

    final cover = scheme.surfaceContainer.withValues(
      alpha: scheme.brightness == Brightness.dark
          ? GlassTokens.coverAlphaDark
          : GlassTokens.coverAlphaLight,
    );
    // Any real package surface needs the program probe running so the
    // diagnostics can report shader vs blur-fallback for this surface.
    PackageGlassDiagnostics.instance.ensureProbed();
    final tint = this.tint ?? scheme.primaryContainer;
    final pkg.GlassParams params;
    final double blur;
    if (optics != null) {
      params = optics!
          .toParams(cornerRadius: cornerRadius, surface: cover, tint: tint)
          .copyWith(
            // Stronger rim (strengthened 2026-11-18, same as the
            // recipe branch below): on a flat light backdrop blur cannot
            // show and a faint rim vanishes, so the edge highlight is
            // what makes the glass read as glass. Applies to every
            // package surface, Dock pill and lab lens alike.
            highlightStroke: GlassTokens.glassHighlightStroke,
            highlightAlpha: GlassTokens.glassHighlightAlpha,
          );
      blur = blurSigma ?? optics!.blurSigma;
    } else {
      // The package's own navigation-tier recipe, strengthened for
      // Ultra (band / amount from GlassTokens, depthEffect 1,
      // chromatic 0): the stock band 14 / amount -24 read as no
      // liquid effect at all on-device (2026-11-14), and the 28 / -48
      // strengthening still read as nothing on the flat light home
      // pages (2026-11-18). Standard keeps the recipe's tint and rim
      // but zeroes the bending; both pin chromatic 0 / saturation 1.
      final token = pkg.GlassMaterials.navigation(
        const pkg.GlassThemeData(),
        surface: cover,
      );
      final base = level == XushiGlassLevel.ultra
          ? token.params.copyWith(
              refractionHeight: GlassTokens.glassRefractionHeight,
              refractionAmount: GlassTokens.glassRefractionAmount,
              chromatic: 0,
              saturation: 1.0,
            )
          : token.params.copyWith(
              refractionHeight: 0,
              refractionAmount: 0,
              depthEffect: 0,
              chromatic: 0,
              saturation: 1.0,
            );
      params = base.copyWith(
        cornerRadius: cornerRadius,
        tintColor: [tint.r, tint.g, tint.b, GlassTokens.glassTintAlpha],
        // Stronger rim and tint (strengthened 2026-11-18): on the
        // flat light backdrop blur cannot show and a faint rim
        // vanishes, so the edge highlight and the tint are what make
        // the glass read as glass. Applies to Standard too — frosted,
        // still no bending.
        highlightStroke: GlassTokens.glassHighlightStroke,
        highlightAlpha: GlassTokens.glassHighlightAlpha,
      );
      // Ultra blur stays at the token value (2026-11-18): on a flat
      // solid background any blur value renders identically — the rim,
      // tint, shadow and refraction band carry the visibility, not
      // the blur. Standard keeps the frosted token blur.
      blur =
          blurSigma ??
          (level == XushiGlassLevel.ultra
              ? GlassTokens.ultraBlurSigma
              : GlassTokens.standardBlurSigma);
    }
    // The package defaults `reduceTransparency` to
    // `MediaQuery.highContrast || MediaQuery.accessibleNavigation` when no
    // scope ancestor is present, and when that default fires it hard-kills
    // every surface to a fully opaque slab — silently vetoing the user's
    // explicit glass choice on phones with those accessibility flags on
    // (verified on-device 2026-11-12: opaque lens/pills, shader assets
    // present in the APK, engine proven working by the proof card). The
    // app's own glass level is the explicit choice and wins here; `none`
    // above remains the real off-switch for anyone who wants no
    // transparency.
    return pkg.GlassSurface(
      params: params,
      blurSigma: blur,
      fallbackColor: fallbackColor ?? scheme.surfaceContainer,
      reduceTransparency: false,
      child: child,
    );
  }
}
