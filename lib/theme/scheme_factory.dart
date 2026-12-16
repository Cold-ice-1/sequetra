import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'theme_settings.dart';

/// Scheme factory: neutral HIG surfaces + a real user accent.
///
/// Surfaces stay on the blue-white-grey grouped ramp in both
/// brightnesses (dynamic/HCT surface generation was the source of
/// the grey-purple look), but since 1.2.1 the seed genuinely drives
/// the accent family — primary, primaryContainer,
/// onPrimaryContainer, inversePrimary — so 主题色 / 配色风格 visibly
/// re-tint buttons, switches, progress, icons and the dock pill:
///
/// * vivid 鲜明 — seed at full saturation.
/// * tinted 着色 — seed slightly softened.
/// * soft 柔淡 — desaturated, lighter accent and paler container.
/// * monochrome 单色 — greyscale accent (near-black / near-white).
///
/// Results are memoized per (seed, style, brightness, pureBlack).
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
    final key =
        '${seedArgb.toRadixString(16)}|${style.name}|${brightness.name}|$pureBlack';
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
    final accent = _Accent.derive(seedArgb, style, brightness);
    var scheme = ColorScheme(
      brightness: brightness,
      primary: accent.primary,
      onPrimary: accent.onPrimary,
      primaryContainer: accent.primaryContainer,
      onPrimaryContainer: accent.onPrimaryContainer,
      secondary: dark
          ? ApplePalette.secondaryDark
          : ApplePalette.secondaryLight,
      onSecondary: dark ? const Color(0xFF10202F) : Colors.white,
      secondaryContainer: dark
          ? ApplePalette.secondaryContainerDark
          : ApplePalette.secondaryContainerLight,
      onSecondaryContainer: dark
          ? const Color(0xFFD7E2EC)
          : const Color(0xFF344454),
      tertiary: dark ? ApplePalette.tertiaryDark : ApplePalette.tertiaryLight,
      onTertiary: dark ? const Color(0xFF16222C) : Colors.white,
      tertiaryContainer: dark
          ? ApplePalette.tertiaryContainerDark
          : ApplePalette.tertiaryContainerLight,
      onTertiaryContainer: dark
          ? const Color(0xFFDDE8F0)
          : const Color(0xFF3D4E5C),
      error: dark ? const Color(0xFFFF7A6B) : const Color(0xFFC62F2F),
      onError: dark ? const Color(0xFF3D0A06) : Colors.white,
      errorContainer: dark ? const Color(0xFF5C1F1A) : const Color(0xFFFFE5E2),
      onErrorContainer: dark
          ? const Color(0xFFFFDAD4)
          : const Color(0xFF7A1A12),
      // HIG grouped ramp: #F2F2F7 ground, white cells (light);
      // black ground, #1C1C1E cells (dark). No tinted surfaces.
      surface: dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7),
      onSurface: dark ? Colors.white : Colors.black,
      onSurfaceVariant: dark
          ? const Color(0xFF98989F)
          : const Color(0xFF6E6E73),
      surfaceDim: dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7),
      surfaceBright: dark ? const Color(0xFF2C2C2E) : Colors.white,
      surfaceContainerLowest: dark ? const Color(0xFF000000) : Colors.white,
      surfaceContainerLow: dark ? const Color(0xFF141A26) : Colors.white,
      surfaceContainer: dark
          ? const Color(0xFF141A26)
          : const Color(0xFFE5E5EA),
      surfaceContainerHigh: dark
          ? const Color(0xFF1D2536)
          : const Color(0xFFE5E5EA),
      surfaceContainerHighest: dark
          ? const Color(0xFF3A3A3C)
          : const Color(0xFFD1D1D6),
      outline: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
      outlineVariant: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
      inverseSurface: dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E),
      onInverseSurface: dark ? Colors.black : Colors.white,
      inversePrimary: accent.inversePrimary,
      shadow: Colors.black,
      scrim: Colors.black,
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
  static final Map<String, ThemeData> _themeCache = {};

  static ThemeData themeData(ColorScheme scheme, String? fontFamily) {
    // Memoized like generate(): the app root rebuilds on every
    // ThemeStore notification (including save-status flips), and a
    // fresh ThemeData identity would cascade a theme rebuild
    // through the whole tree even when nothing visual changed.
    final cacheKey =
        '${identityHashCode(scheme)}|${scheme.brightness.name}|$fontFamily';
    final hit = _themeCache.remove(cacheKey);
    if (hit != null && identical(hit.colorScheme, scheme)) {
      _themeCache[cacheKey] = hit;
      return hit;
    }
    final built = _buildThemeData(scheme, fontFamily);
    _themeCache[cacheKey] = built;
    if (_themeCache.length > 8) _themeCache.remove(_themeCache.keys.first);
    return built;
  }

  static ThemeData _buildThemeData(ColorScheme scheme, String? fontFamily) {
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
      borderRadius: BorderRadius.circular(DesignTokens.cardRadius),
    );
    // iOS 27 controls: every button is a capsule.
    const buttonShape = StadiumBorder();
    final buttonText = TextStyle(
      fontFamily: fontFamily,
      fontSize: 15,
      fontWeight: FontWeight.w600,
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
              fontSize: DesignTokens.pageTitleSize,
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
              fontSize: DesignTokens.sectionTitleSize,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
            titleMedium: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            bodyLarge: text.bodyLarge?.copyWith(fontSize: 16, height: 1.35),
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
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          elevation: 0,
          minimumSize: const Size(0, AppleControlTokens.buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppleControlTokens.buttonPaddingH,
          ),
          textStyle: buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: buttonShape,
          backgroundColor: dark ? const Color(0xFF2C2C2E) : Colors.white,
          foregroundColor: scheme.primary,
          elevation: 0,
          minimumSize: const Size(0, AppleControlTokens.buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppleControlTokens.buttonPaddingH,
          ),
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: buttonShape,
          foregroundColor: scheme.primary,
          minimumSize: const Size(0, AppleControlTokens.buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppleControlTokens.buttonPaddingH,
          ),
          side: BorderSide(color: scheme.outlineVariant),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: buttonShape,
          foregroundColor: scheme.primary,
          minimumSize: const Size(0, 44),
          textStyle: buttonText,
        ),
      ),
      // Segmented control: grey track, WHITE sliding thumb (dark:
      // #636366, the iOS dark thumb). The custom
      // AppleSegmentedControl in controls.dart animates the same
      // thumb; this theme keeps stock SegmentedButton identical.
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(
                AppleControlTokens.segmentedRadius,
              ),
            ),
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? (dark ? const Color(0xFF636366) : Colors.white)
                : scheme.surfaceContainer,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontFamily: fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          visualDensity: VisualDensity.compact,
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
        selectedColor: scheme.primaryContainer,
        side: BorderSide.none,
        shape: const StadiumBorder(),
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
      // Round check: blue filled circle, white tick.
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: BorderSide(color: scheme.outline, width: 1.6),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: Colors.white,
        overlayColor: scheme.primary.withValues(alpha: 0.12),
        trackHeight: 4,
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

/// Accent family derived from one seed colour + colour style.
/// Pure HSL arithmetic: hue is preserved, saturation/lightness are
/// shaped per style and brightness so every preset (and any custom
/// hex) stays legible on the neutral surfaces.
class _Accent {
  const _Accent({
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.inversePrimary,
  });

  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color inversePrimary;

  factory _Accent.derive(
    int seedArgb,
    XushiColorStyle style,
    Brightness brightness,
  ) {
    final dark = brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(Color(seedArgb));
    final hue = hsl.hue;
    // Saturation shaping per style; monochrome drops hue entirely.
    // 着色 keeps the picked colour exact in light mode; 鲜明 pushes
    // saturation to full, 柔淡 washes it out, 单色 drops hue.
    final sat = switch (style) {
      XushiColorStyle.vivid => 1.0,
      XushiColorStyle.tinted => hsl.saturation,
      XushiColorStyle.soft => (hsl.saturation * 0.5).clamp(0.18, 0.55),
      XushiColorStyle.monochrome => 0.0,
    };
    double clampL(double v, double lo, double hi) => v.clamp(lo, hi);
    final primaryLightness = style == XushiColorStyle.monochrome
        ? (dark ? 0.88 : 0.16)
        : dark
        ? clampL(hsl.lightness + 0.06, 0.52, 0.70)
        : clampL(
            hsl.lightness + (style == XushiColorStyle.soft ? 0.08 : 0.0),
            0.30,
            0.62,
          );
    final primary = HSLColor.fromAHSL(1, hue, sat, primaryLightness).toColor();
    final containerLightness = switch (style) {
      XushiColorStyle.vivid => dark ? 0.24 : 0.90,
      XushiColorStyle.tinted => dark ? 0.22 : 0.92,
      XushiColorStyle.soft => dark ? 0.20 : 0.94,
      XushiColorStyle.monochrome => dark ? 0.22 : 0.92,
    };
    final container = HSLColor.fromAHSL(
      1,
      hue,
      style == XushiColorStyle.monochrome ? 0 : (sat * 0.85).clamp(0.1, 0.9),
      containerLightness,
    ).toColor();
    final onContainer = HSLColor.fromAHSL(
      1,
      hue,
      style == XushiColorStyle.monochrome ? 0 : sat.clamp(0.3, 0.95),
      dark ? 0.88 : 0.30,
    ).toColor();
    final inverse = HSLColor.fromAHSL(
      1,
      hue,
      sat,
      dark
          ? clampL(primaryLightness - 0.14, 0.38, 0.58)
          : clampL(primaryLightness + 0.14, 0.55, 0.72),
    ).toColor();
    return _Accent(
      primary: primary,
      // White text unless the accent is too pale to carry it.
      onPrimary: primary.computeLuminance() > 0.55
          ? const Color(0xFF1C1C1E)
          : Colors.white,
      primaryContainer: container,
      onPrimaryContainer: onContainer,
      inversePrimary: inverse,
    );
  }
}
