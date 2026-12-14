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

  test('fresh installs default to #007AFF, 鲜明 style, 跟随系统 mode', () {
    const fresh = ThemeSettings();
    // Explicit #007AFF, not null: null is the 跟随系统 pick and
    // seedFor would let wallpaper dynamic colour win over the blue.
    expect(fresh.seedColor, 0xFF007AFF);
    expect(fresh.seedColor, xushiDefaultSeed);
    expect(fresh.colorStyle, XushiColorStyle.vivid);
    expect(fresh.themeMode, ThemeMode.system);
  });

  test('stored choices are never overwritten by the fresh defaults', () {
    // An existing user who picked 跟随系统 accent, 着色 style and a
    // fixed appearance keeps all three after the default change.
    final decoded = ThemeSettings.fromJson({
      'themeMode': 'light',
      'seedColor': null, // explicit 跟随系统
      'colorStyle': 'tinted',
    });
    expect(decoded.seedColor, isNull);
    expect(decoded.colorStyle, XushiColorStyle.tinted);
    expect(decoded.themeMode, ThemeMode.light);

    // Round-tripping a stored document is likewise lossless here.
    final stored = ThemeSettings.tryDecode(
      const ThemeSettings(
        themeMode: ThemeMode.dark,
        seedColor: null,
        colorStyle: XushiColorStyle.soft,
      ).encode(),
    )!;
    expect(stored.seedColor, isNull);
    expect(stored.colorStyle, XushiColorStyle.soft);
    expect(stored.themeMode, ThemeMode.dark);
  });

  test('old documents missing keys get defaults per-field only', () {
    // No seed/style/mode keys at all: the fresh defaults fill in.
    final empty = ThemeSettings.fromJson(<String, dynamic>{});
    expect(empty.seedColor, xushiDefaultSeed);
    expect(empty.colorStyle, XushiColorStyle.vivid);
    expect(empty.themeMode, ThemeMode.system);

    // A missing key must not disturb the choices that are stored.
    final partial = ThemeSettings.fromJson({
      'themeMode': 'dark',
      'seedColor': 0xFF34C759,
      // no 'colorStyle' key (pre-style document)
    });
    expect(partial.themeMode, ThemeMode.dark);
    expect(partial.seedColor, 0xFF34C759);
    expect(partial.colorStyle, XushiColorStyle.vivid);
  });

  test('accent palette spans distinct hues with parallel names', () {
    expect(xushiPresetColorNames, hasLength(xushiPresetColors.length));
    expect(xushiPresetColors.first, xushiDefaultSeed);
    expect(xushiPresetColors.toSet().length, xushiPresetColors.length);
    // 蓝/紫/粉/红/橙/绿/青/灰 — hues must be far apart, not shades
    // of one colour (the old all-blue palette read as no choice).
    final hues = [
      for (final argb in xushiPresetColors) HSLColor.fromColor(Color(argb)),
    ];
    for (var i = 0; i < hues.length; i++) {
      for (var j = i + 1; j < hues.length; j++) {
        if (hues[i].saturation < 0.1 || hues[j].saturation < 0.1) continue;
        var diff = (hues[i].hue - hues[j].hue).abs();
        if (diff > 180) diff = 360 - diff;
        expect(
          diff,
          greaterThan(12),
          reason: '${xushiPresetColorNames[i]} vs ${xushiPresetColorNames[j]}',
        );
      }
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
      'colorStyle': 'neon', // unknown enum name
      'customColors': ['red', 0xFF007AFF],
      'glassLevel': 42,
      'fontFamily': 7,
      'textScale': 99, // clamped
    });
    expect(decoded.themeMode, ThemeMode.system);
    expect(decoded.pureBlack, isFalse);
    // A corrupt (non-null) seed falls back to the default #007AFF,
    // like every other corrupt field; only an explicit stored null
    // means 跟随系统.
    expect(decoded.seedColor, xushiDefaultSeed);
    expect(decoded.colorStyle, XushiColorStyle.vivid);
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
