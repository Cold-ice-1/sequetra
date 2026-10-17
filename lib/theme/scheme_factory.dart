import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import 'theme_settings.dart';

/// Generates a Material [ColorScheme] from a seed color using HCT schemes
/// from material_color_utilities (the same public algorithm family the
/// reference app uses), with Xushi's own style mapping and pure-black
/// transform. Results are memoized in a small LRU cache (cap 64), so theme
/// tweaks do not regenerate schemes on every frame.
class SchemeFactory {
  SchemeFactory._();

  static final Map<String, ColorScheme> _cache = {};
  static const int _cap = 64;

  static ColorScheme generate({
    required int seedArgb,
    required Brightness brightness,
    required XushiColorStyle style,
    required bool pureBlack,
  }) {
    final key = '$seedArgb|${brightness.name}|${style.name}|$pureBlack';
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return hit;
    }
    final scheme = _build(seedArgb, brightness, style, pureBlack);
    _cache[key] = scheme;
    if (_cache.length > _cap) _cache.remove(_cache.keys.first);
    return scheme;
  }

  static ColorScheme _build(
    int seedArgb,
    Brightness brightness,
    XushiColorStyle style,
    bool pureBlack,
  ) {
    final dark = brightness == Brightness.dark;
    final source = Hct.fromInt(seedArgb);
    final DynamicScheme dynamic = switch (style) {
      XushiColorStyle.vivid =>
        SchemeVibrant(sourceColorHct: source, isDark: dark, contrastLevel: 0),
      XushiColorStyle.tinted =>
        SchemeTonalSpot(sourceColorHct: source, isDark: dark, contrastLevel: 0),
      XushiColorStyle.soft =>
        SchemeNeutral(sourceColorHct: source, isDark: dark, contrastLevel: 0),
      XushiColorStyle.monochrome => SchemeMonochrome(
          sourceColorHct: source, isDark: dark, contrastLevel: 0),
    };
    Color c(int argb) => Color(argb);
    var scheme = ColorScheme(
      brightness: brightness,
      primary: c(dynamic.primary),
      onPrimary: c(dynamic.onPrimary),
      primaryContainer: c(dynamic.primaryContainer),
      onPrimaryContainer: c(dynamic.onPrimaryContainer),
      secondary: c(dynamic.secondary),
      onSecondary: c(dynamic.onSecondary),
      secondaryContainer: c(dynamic.secondaryContainer),
      onSecondaryContainer: c(dynamic.onSecondaryContainer),
      tertiary: c(dynamic.tertiary),
      onTertiary: c(dynamic.onTertiary),
      tertiaryContainer: c(dynamic.tertiaryContainer),
      onTertiaryContainer: c(dynamic.onTertiaryContainer),
      error: c(dynamic.error),
      onError: c(dynamic.onError),
      errorContainer: c(dynamic.errorContainer),
      onErrorContainer: c(dynamic.onErrorContainer),
      surface: c(dynamic.surface),
      onSurface: c(dynamic.onSurface),
      onSurfaceVariant: c(dynamic.onSurfaceVariant),
      surfaceDim: c(dynamic.surfaceDim),
      surfaceBright: c(dynamic.surfaceBright),
      surfaceContainerLowest: c(dynamic.surfaceContainerLowest),
      surfaceContainerLow: c(dynamic.surfaceContainerLow),
      surfaceContainer: c(dynamic.surfaceContainer),
      surfaceContainerHigh: c(dynamic.surfaceContainerHigh),
      surfaceContainerHighest: c(dynamic.surfaceContainerHighest),
      outline: c(dynamic.outline),
      outlineVariant: c(dynamic.outlineVariant),
      inverseSurface: c(dynamic.inverseSurface),
      onInverseSurface: c(dynamic.inverseOnSurface),
      inversePrimary: c(dynamic.inversePrimary),
      shadow: c(dynamic.shadow),
      scrim: c(dynamic.scrim),
      surfaceTint: c(dynamic.primary),
    );
    if (dark && pureBlack) {
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceDim: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF0A0A0C),
        surfaceContainer: const Color(0xFF121214),
        surfaceContainerHigh: const Color(0xFF1A1A1D),
        surfaceContainerHighest: const Color(0xFF222226),
        surfaceBright: const Color(0xFF1A1A1D),
      );
    }
    return scheme;
  }

  /// Builds a full [ThemeData] around a generated scheme.
  static ThemeData themeData(ColorScheme scheme, String? fontFamily) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),
    );
  }
}
