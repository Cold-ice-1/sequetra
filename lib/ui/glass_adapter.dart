import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart' as pkg;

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
/// * [XushiGlassLevel.ultra] — the package's navigation-tier optics
///   (refraction band 14 / amount -24, depthEffect 1, chromatic 2.0):
///   real SDF refraction + 7-path chromatic dispersion on Impeller.
///   On a non-Impeller backend the package itself degrades to blur + tint
///   and the fallback is reported, not hidden.
///
/// The Dock is exactly ONE glass layer: its floating body is a single
/// [XushiGlassSurface]. The moving lens is a tint + rim highlight
/// ([XushiLensHighlight]), not a second backdrop filter — and never one
/// filter per icon. A second filter for the lens would double the
/// backdrop-filter cost on every Dock frame for an effect that is only
/// visible while the lens moves; the lab page keeps a draggable refractive
/// lens to prove the optics work.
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
/// `shaders/liquid_glass.frag`) is retained untouched: the Dock no longer
/// uses it, but the theme center's glass proof card still does.

/// Runtime verdict for the package backend, derived from whether the
/// engine can actually run `ImageFilter.shader` (Impeller-only).
abstract final class PackageGlassBackend {
  static bool get refractionAvailable =>
      ui.ImageFilter.isShaderFilterSupported;

  static String get backendLabel => refractionAvailable
      ? 'Impeller · 真实折射可用'
      : '非 Impeller · 磨砂降级（无折射，不伪装）';
}

/// Optical knobs for one package glass surface. Lengths are logical pixels;
/// the package converts them to physical pixels at the shader boundary.
/// These are the values the lab page drives with its sliders; the Dock
/// uses the package's navigation-tier recipe instead (see
/// [XushiGlassSurface]).
@immutable
class XushiGlassOptics {
  const XushiGlassOptics({
    this.refractionHeight = 14,
    this.refractionAmount = -24,
    this.depthEffect = 1,
    this.chromatic = 2.0,
    this.saturation = 1.5,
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
    saturation: 1.5,
    blurSigma: 18,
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
      chromatic: chromatic ?? this.chromatic,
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
      chromatic: chromatic,
      saturation: saturation,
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

  /// Inner backdrop blur. When null, Ultra uses 2 (crisp refraction) and
  /// Standard 18 (frosted) — the optics' own blurSigma when [optics] is
  /// given.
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
      alpha: scheme.brightness == Brightness.dark ? 0.68 : 0.55,
    );
    final tint = this.tint ?? scheme.primaryContainer;
    final pkg.GlassParams params;
    final double blur;
    if (optics != null) {
      params = optics!.toParams(
        cornerRadius: cornerRadius,
        surface: cover,
        tint: tint,
      );
      blur = blurSigma ?? optics!.blurSigma;
    } else {
      // The package's own navigation-tier recipe (band 14 / amount -24,
      // depthEffect 1, chromatic 2.0); Standard keeps the recipe's tint,
      // rim and saturation but zeroes the bending.
      final token = pkg.GlassMaterials.navigation(
        const pkg.GlassThemeData(),
        surface: cover,
      );
      final base = level == XushiGlassLevel.ultra
          ? token.params
          : token.params.copyWith(
              refractionHeight: 0,
              refractionAmount: 0,
              depthEffect: 0,
              chromatic: 0,
            );
      params = base.copyWith(
        cornerRadius: cornerRadius,
        tintColor: [tint.r, tint.g, tint.b, 0.18],
        highlightStroke: 1,
        highlightAlpha: 0.35,
      );
      blur = blurSigma ?? (level == XushiGlassLevel.ultra ? 2 : 18);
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

/// The Dock's moving lens, deliberately NOT a glass surface: a tint + rim
/// highlight pill with no backdrop filter. Its geometry, press scale and
/// spring stretch are driven by the Dock exactly as before — only the
/// rendering changed, from a second shader filter to a cheap highlight,
/// so the Dock keeps exactly one glass layer (its body surface).
class XushiLensHighlight extends StatelessWidget {
  const XushiLensHighlight({
    super.key,
    required this.borderRadius,
    required this.tint,
    required this.highlightX,
    required this.highlightStrength,
  });

  final BorderRadius borderRadius;
  final Color tint;

  /// Horizontal position of the sheen (0 = left edge, 1 = right edge),
  /// driven by the lens velocity as before.
  final double highlightX;

  /// Press glow strength, 0..1 (0.55 idle, up to 1.0 while pressed).
  final double highlightStrength;

  @override
  Widget build(BuildContext context) {
    final x = highlightX.clamp(0.0, 1.0);
    final strength = highlightStrength.clamp(0.0, 1.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.55),
        borderRadius: borderRadius,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10 + 0.25 * strength),
          width: 0.8,
        ),
        gradient: LinearGradient(
          begin: Alignment(x * 2 - 1, -1),
          end: Alignment(x * 2 - 1, 1),
          colors: [
            Colors.white.withValues(alpha: 0.06 + 0.16 * strength),
            Colors.white.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}
