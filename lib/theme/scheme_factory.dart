import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'theme_settings.dart';

/// iOS 27 scheme factory: the colour scheme is FORCED to the
/// blue-white-grey [ApplePalette] in both brightnesses.
///
/// [generate] still accepts a seed and a colour style so persisted
/// settings and existing callers keep working, but neither input —
/// nor any wallpaper dynamic colour fed through them — can tint the
/// scheme any more. That is deliberate: dynamic/HCT generation was
/// the source of the grey-purple surfaces. Primary is system blue
/// (#007AFF light / #0A84FF dark), primaryContainer pale blue
/// (#E8F2FF / #12365E), secondary/tertiary neutral blue-grey, and
/// surfaces are the HIG grouped ramp. Results are memoized.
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
    // Seed/style intentionally absent: they no longer affect output.
    final key = '${brightness.name}|$pureBlack';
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
    // seedArgb / style: retained in the signature for settings
    // compatibility; the iOS 27 palette below ignores both.
    final dark = brightness == Brightness.dark;
    var scheme = ColorScheme(
      brightness: brightness,
      primary: ApplePalette.primary(brightness),
      onPrimary: Colors.white,
      primaryContainer: ApplePalette.primaryContainer(brightness),
      onPrimaryContainer: dark
          ? ApplePalette.onPrimaryContainerDark
          : ApplePalette.onPrimaryContainerLight,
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
      surfaceContainerLow: dark ? const Color(0xFF1C1C1E) : Colors.white,
      surfaceContainer: dark
          ? const Color(0xFF1C1C1E)
          : const Color(0xFFE5E5EA),
      surfaceContainerHigh: dark
          ? const Color(0xFF2C2C2E)
          : const Color(0xFFE5E5EA),
      surfaceContainerHighest: dark
          ? const Color(0xFF3A3A3C)
          : const Color(0xFFD1D1D6),
      outline: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
      outlineVariant: dark ? const Color(0xFF3A3A3C) : const Color(0xFFD1D1D6),
      inverseSurface: dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E),
      onInverseSurface: dark ? Colors.black : Colors.white,
      inversePrimary: dark
          ? ApplePalette.primaryLight
          : ApplePalette.primaryDark,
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
