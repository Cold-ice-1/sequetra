import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import 'design_tokens.dart';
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
      XushiColorStyle.vivid => SchemeVibrant(
        sourceColorHct: source,
        isDark: dark,
        contrastLevel: 0,
      ),
      XushiColorStyle.tinted => SchemeTonalSpot(
        sourceColorHct: source,
        isDark: dark,
        contrastLevel: 0,
      ),
      XushiColorStyle.soft => SchemeNeutral(
        sourceColorHct: source,
        isDark: dark,
        contrastLevel: 0,
      ),
      XushiColorStyle.monochrome => SchemeMonochrome(
        sourceColorHct: source,
        isDark: dark,
        contrastLevel: 0,
      ),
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
    // Apple system neutrals: the seed drives the accent only. Page
    // background is systemGroupedBackground, grouped cells sit one
    // step above it, labels and separators use the HIG grey ramp —
    // no blue-grey tinted surfaces.
    // Blue-white Apple style: iOS grouped ground #F2F2F7, white cards,
    // one accent (seed-driven, default indigo). Content surfaces are
    // solid; glass lives only in the navigation layer.
    scheme = scheme.copyWith(
      surface: dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7),
      surfaceDim: dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7),
      surfaceBright: dark ? const Color(0xFF2C2C2E) : Colors.white,
      surfaceContainerLowest: dark ? const Color(0xFF000000) : Colors.white,
      surfaceContainerLow: dark
          ? const Color(0xFF1C1C1E)
          : Colors.white,
      surfaceContainer: dark
          ? const Color(0xFF1C1C1E)
          : const Color(0xFFE5E5EA),
      surfaceContainerHigh: dark
          ? const Color(0xFF2C2C2E)
          : const Color(0xFFE5E5EA),
      surfaceContainerHighest: dark
          ? const Color(0xFF3A3A3C)
          : const Color(0xFFD1D1D6),
      onSurface: dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000),
      onSurfaceVariant: dark
          ? const Color(0xFF98989F)
          : const Color(0xFF6E6E73),
      outline: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
      outlineVariant: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
      error: dark ? const Color(0xFFFF7A6B) : const Color(0xFFC62F2F),
      surfaceTint: Colors.transparent,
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
  ///
  /// Component themes are resolved here, once, so every page shares
  /// one material language — same card fill and hairline, same button
  /// radius and height, same input fill, same type scale — instead
  /// of each surface falling back to stock Material defaults that
  /// clash with the tinted shell. Colours always come from the
  /// generated scheme; nothing is hard-coded per page.
  static ThemeData themeData(ColorScheme scheme, String? fontFamily) {
    final dark = scheme.brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
    );
    final text = base.textTheme;
    // Inset-grouped cells: flat fill, no border, modest radius.
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return base.copyWith(
      textTheme: text
          .copyWith(
            displayLarge: text.displayLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -1.2,
              height: 1.05,
            ),
            displaySmall: text.displaySmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              height: 1.08,
            ),
            headlineMedium: text.headlineMedium?.copyWith(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
              height: 1.12,
            ),
            headlineSmall: text.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              height: 1.2,
            ),
            titleLarge: text.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
            titleMedium: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            bodyLarge: text.bodyLarge?.copyWith(fontSize: 17, height: 1.35),
            bodyMedium: text.bodyMedium?.copyWith(fontSize: 15, height: 1.35),
            bodySmall: text.bodySmall?.copyWith(fontSize: 13, height: 1.35),
            labelMedium: text.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          )
          .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface),
      cardTheme: CardThemeData(
        // Translucent grouped surface over the colour field.
        color: scheme.surfaceContainerLow.withValues(
          alpha: dark
              ? LiquidMaterialTokens.groupedAlphaDark
              : LiquidMaterialTokens.groupedAlphaLight,
        ),
        // Light cards separate by shadow, not a stroke.
        elevation: dark ? 0 : 1.5,
        shadowColor: Colors.black.withValues(alpha: dark ? 0 : 0.10),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: cardShape,
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: buttonShape,
          minimumSize: const Size(0, 48),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: buttonShape,
          minimumSize: const Size(0, 48),
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: buttonShape,
          minimumSize: const Size(0, 44),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: scheme.surfaceContainerLow.withValues(alpha: 0.7),
        selectedColor: scheme.primaryContainer.withValues(alpha: 0.85),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          height: 1.4,
          color: scheme.onSurfaceVariant,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF2C2C2E) : const Color(0x1F767680),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.outline, width: 1.6),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 0.5,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow.withValues(
          alpha: dark ? 0.82 : 0.86,
        ),
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow.withValues(
          alpha: dark ? 0.85 : 0.9,
        ),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        circularTrackColor: scheme.surfaceContainerHighest,
      ),
    );
  }
}
