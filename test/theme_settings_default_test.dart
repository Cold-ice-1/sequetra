import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';

void main() {
  test(
    'fresh installs default to Ultra glass so the Beta shows Liquid Glass',
    () {
      expect(const ThemeSettings().glassLevel, XushiGlassLevel.ultra);
      expect(
        ThemeSettings.fromJson(<String, dynamic>{}).glassLevel,
        XushiGlassLevel.ultra,
      );
    },
  );

  test('accent palette is a blue family with parallel names', () {
    expect(xushiPresetColorNames, hasLength(xushiPresetColors.length));
    expect(xushiPresetColors.first, xushiDefaultSeed);
    for (final argb in xushiPresetColors) {
      final color = Color(argb);
      expect(
        color.b,
        greaterThan(color.r),
        reason: '${xushiSeedHex(argb)} should read blue',
      );
      expect(color.b, greaterThanOrEqualTo(color.g));
    }
    expect(XushiGlassLevel.ultra.label, '极致');
    expect(ThemeMode.system.label, '跟随系统');
  });

  test('legacy stored theme survives: non-blue seed and old fields kept', () {
    // A document as saved by an older build: warm preset seed, custom
    // colours, every field present.
    final decoded = ThemeSettings.fromJson({
      'themeMode': 'dark',
      'pureBlack': true,
      'seedColor': 0xFFB07D4F, // old 暖杏 preset, no longer in palette
      'customColors': [0xFFB3546E, 0xFFB3546E],
      'colorStyle': 'vivid',
      'navStyle': 'fixed',
      'tabAnimation': 'fade',
      'glassLevel': 'standard',
      'fontFamily': 'serif',
      'textScaleEnabled': true,
      'textScale': 1.2,
    });
    expect(
      decoded.seedColor,
      0xFFB07D4F,
      reason: 'decoding must not rewrite a stored legacy seed',
    );
    expect(decoded.customColors, [0xFFB3546E], reason: 'deduped');
    expect(decoded.themeMode, ThemeMode.dark);
    expect(decoded.pureBlack, isTrue);
    // Glass quality is fixed at ultra; legacy tiers migrate up.
    expect(decoded.glassLevel, XushiGlassLevel.ultra);
    expect(decoded.textScale, 1.2);
  });

  test('corrupt fields fall back per-field, valid neighbours survive', () {
    final decoded = ThemeSettings.fromJson({
      'themeMode': 'neon', // unknown enum name
      'pureBlack': 'yes', // wrong type
      'seedColor': 'blue', // wrong type
      'customColors': ['red', 0xFF007AFF],
      'glassLevel': 42,
      'fontFamily': 7,
      'textScale': 99, // clamped
    });
    expect(decoded.themeMode, ThemeMode.system);
    expect(decoded.pureBlack, isFalse);
    expect(decoded.seedColor, isNull);
    expect(decoded.customColors, [0xFF007AFF]);
    expect(decoded.glassLevel, XushiGlassLevel.ultra);
    expect(decoded.fontFamily, isNull);
    expect(decoded.textScale, 1.4);

    expect(ThemeSettings.tryDecode('not json'), isNull);
    expect(ThemeSettings.tryDecode('[1,2]'), isNull);
    // Alpha-less legacy seed gains an opaque alpha byte.
    expect(
      ThemeSettings.fromJson({'seedColor': 0x007AFF}).seedColor,
      0xFF007AFF,
    );
  });
}
