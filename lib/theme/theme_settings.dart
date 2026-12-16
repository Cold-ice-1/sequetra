import 'dart:convert';

import 'package:flutter/material.dart';

/// Color-style families, mirroring the reference app's four styles.
enum XushiColorStyle { vivid, tinted, soft, monochrome }

extension XushiColorStyleLabel on XushiColorStyle {
  String get label => switch (this) {
    XushiColorStyle.vivid => '鲜明',
    XushiColorStyle.tinted => '着色',
    XushiColorStyle.soft => '柔淡',
    XushiColorStyle.monochrome => '单色',
  };
}

enum XushiNavStyle { floating, fixed }

extension XushiNavStyleLabel on XushiNavStyle {
  String get label => switch (this) {
    XushiNavStyle.floating => '悬浮',
    XushiNavStyle.fixed => '贴边',
  };
}

/// Top navigation bar style: a floating liquid-glass capsule inset
/// from the screen edges, or a full-width bar flush with the top
/// edge. Independent of the Dock's [XushiNavStyle].
enum XushiTopBarStyle { floating, edge }

extension XushiTopBarStyleLabel on XushiTopBarStyle {
  String get label => switch (this) {
    XushiTopBarStyle.floating => '悬浮',
    XushiTopBarStyle.edge => '贴边',
  };
}

enum XushiTabAnimation { slide, fade }

extension XushiTabAnimationLabel on XushiTabAnimation {
  String get label => switch (this) {
    XushiTabAnimation.slide => '滑动',
    XushiTabAnimation.fade => '淡入',
  };
}

/// Glass quality tiers. Persisted names are unchanged (`none` /
/// `standard` / `ultra`) so settings saved by older builds keep
/// loading; only the user-facing label for `ultra` is now Chinese.
enum XushiGlassLevel { none, standard, ultra }

extension XushiGlassLabel on XushiGlassLevel {
  String get label => switch (this) {
    XushiGlassLevel.none => '关闭',
    XushiGlassLevel.standard => '标准',
    XushiGlassLevel.ultra => '极致',
  };

  String get detail => switch (this) {
    XushiGlassLevel.none => '纯色材质，不做折射，最省电',
    XushiGlassLevel.standard => '真折射（弱透镜，无色散）',
    XushiGlassLevel.ultra => '真折射（清透透镜，无色散）',
  };
}

extension XushiThemeModeLabel on ThemeMode {
  String get label => switch (this) {
    ThemeMode.system => '跟随系统',
    ThemeMode.light => '浅色',
    ThemeMode.dark => '深色',
  };
}

/// Font choices that resolve to real Android font families.
const Map<String, String?> xushiFontOptions = {
  '系统默认': null,
  '衬线 Serif': 'serif',
  '等宽 Mono': 'monospace',
  '紧凑 Condensed': 'sans-serif-condensed',
};

/// The curated accent palette. Since 1.2.1 the seed really drives
/// the scheme accent (primary / primaryContainer / onPrimaryContainer)
/// while surfaces stay on the neutral HIG ramp, so the palette spans
/// hues — picking one visibly re-tints buttons, switches, the dock
/// pill and progress. Seeds saved by older builds remain valid
/// [ThemeSettings.seedColor] values; decoding never rewrites them.
const List<int> xushiPresetColors = [
  0xFF007AFF, // 蓝
  0xFFAF52DE, // 紫
  0xFFFF2D55, // 粉
  0xFFFF3B30, // 红
  0xFFFF9500, // 橙
  0xFF34C759, // 绿
  0xFF00C7BE, // 青
  0xFF8E8E93, // 灰
];

/// Display names parallel to [xushiPresetColors].
const List<String> xushiPresetColorNames = [
  '蓝',
  '紫',
  '粉',
  '红',
  '橙',
  '绿',
  '青',
  '灰',
];

const int xushiDefaultSeed = 0xFF007AFF; // 系统蓝 accent

/// `#RRGGBB` readout for an ARGB seed.
String xushiSeedHex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Immutable theme settings. Field set mirrors the reference design center:
/// mode, pure black, accent management, color style, dock style, top bar
/// style, tab animation, liquid glass, font family and text scaling.
///
/// Decoding is deliberately forgiving, field by field: a value saved
/// by an older build, a missing field, an unknown enum name or a
/// field of the wrong type falls back to that field's default instead
/// of discarding the whole document. Valid stored values — including
/// legacy non-blue seeds — are preserved exactly.
///
/// The constructor defaults are the fresh-install defaults only
/// (accent #007AFF, 鲜明 style, 跟随系统 appearance): they apply when
/// no theme document is stored at all, or per-field when an old
/// document simply has no such key. A stored document is never
/// rewritten to these defaults — see [ThemeSettings.fromJson].
@immutable
class ThemeSettings {
  const ThemeSettings({
    this.themeMode = ThemeMode.system,
    this.pureBlack = false,
    this.seedColor = xushiDefaultSeed,
    this.customColors = const [],
    this.colorStyle = XushiColorStyle.vivid,
    this.navStyle = XushiNavStyle.floating,
    this.topBarStyle = XushiTopBarStyle.floating,
    this.tabAnimation = XushiTabAnimation.slide,
    this.glassLevel = XushiGlassLevel.ultra,
    this.fontFamily,
    this.textScaleEnabled = false,
    this.textScale = 1.0,
  });

  final ThemeMode themeMode;
  final bool pureBlack;

  /// Accent choice. The fresh-install default is the explicit
  /// [xushiDefaultSeed] (#007AFF), not null: null means the user
  /// picked 跟随系统 (wallpaper dynamic colour when available, else
  /// system blue), and `ThemeStore.seedFor` would let a dynamic
  /// wallpaper seed win over #007AFF. Drives the scheme accent only;
  /// surfaces stay neutral.
  final int? seedColor;
  final List<int> customColors;
  final XushiColorStyle colorStyle;
  final XushiNavStyle navStyle;
  final XushiTopBarStyle topBarStyle;
  final XushiTabAnimation tabAnimation;
  final XushiGlassLevel glassLevel;
  final String? fontFamily;
  final bool textScaleEnabled;
  final double textScale;

  ThemeSettings copyWith({
    ThemeMode? themeMode,
    bool? pureBlack,
    int? seedColor,
    bool clearSeed = false,
    List<int>? customColors,
    XushiColorStyle? colorStyle,
    XushiNavStyle? navStyle,
    XushiTopBarStyle? topBarStyle,
    XushiTabAnimation? tabAnimation,
    XushiGlassLevel? glassLevel,
    String? fontFamily,
    bool clearFont = false,
    bool? textScaleEnabled,
    double? textScale,
  }) {
    return ThemeSettings(
      themeMode: themeMode ?? this.themeMode,
      pureBlack: pureBlack ?? this.pureBlack,
      seedColor: clearSeed ? null : (seedColor ?? this.seedColor),
      customColors: customColors ?? this.customColors,
      colorStyle: colorStyle ?? this.colorStyle,
      navStyle: navStyle ?? this.navStyle,
      topBarStyle: topBarStyle ?? this.topBarStyle,
      tabAnimation: tabAnimation ?? this.tabAnimation,
      glassLevel: glassLevel ?? this.glassLevel,
      fontFamily: clearFont ? null : (fontFamily ?? this.fontFamily),
      textScaleEnabled: textScaleEnabled ?? this.textScaleEnabled,
      textScale: textScale ?? this.textScale,
    );
  }

  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name,
    'pureBlack': pureBlack,
    'seedColor': seedColor,
    'customColors': customColors,
    'colorStyle': colorStyle.name,
    'navStyle': navStyle.name,
    'topBarStyle': topBarStyle.name,
    'tabAnimation': tabAnimation.name,
    'glassLevel': glassLevel.name,
    'fontFamily': fontFamily,
    'textScaleEnabled': textScaleEnabled,
    'textScale': textScale,
  };

  factory ThemeSettings.fromJson(Map<String, dynamic> json) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.firstWhere((v) => v.name == name, orElse: () => fallback);

    // A stored seed may predate the alpha byte (0xRRGGBB) or arrive as
    // a double from another writer; normalise to opaque ARGB. Anything
    // non-numeric yields null here; the caller decides whether that
    // means 跟随系统 (explicit stored null) or the default seed
    // (corrupt value), and custom colours just skip such entries.
    int? seed(Object? value) {
      if (value is! num) return null;
      final argb = value.toInt() & 0xFFFFFFFF;
      return (argb & 0xFF000000) == 0 ? 0xFF000000 | argb : argb;
    }

    final rawCustom = json['customColors'];
    final custom = <int>[];
    if (rawCustom is List) {
      // Cap + set membership: a crafted document with tens of
      // thousands of colours must not turn decode into O(n^2) work
      // or leave the palette row unusable. The UI keeps a handful.
      final seen = <int>{};
      for (final entry in rawCustom) {
        if (custom.length >= 64) break;
        final color = seed(entry);
        if (color != null && seen.add(color)) custom.add(color);
      }
    }

    final rawScale = json['textScale'];
    final font = json['fontFamily'];
    // Stored choices are never overwritten by the fresh-install
    // defaults: a present 'seedColor': null is the user's explicit
    // 跟随系统 pick and stays null, and any stored colour/style/mode
    // is kept as-is. Only a key an old document never wrote (or a
    // corrupt non-null seed, like every other corrupt field) falls
    // back to that field's default; neighbouring stored fields are
    // untouched either way.
    final storedSeed = json['seedColor'];
    return ThemeSettings(
      themeMode: pick(ThemeMode.values, json['themeMode'], ThemeMode.system),
      pureBlack: json['pureBlack'] == true,
      seedColor: !json.containsKey('seedColor')
          ? xushiDefaultSeed
          : storedSeed == null
          ? null
          : seed(storedSeed) ?? xushiDefaultSeed,
      customColors: custom,
      colorStyle: pick(
        XushiColorStyle.values,
        json['colorStyle'],
        XushiColorStyle.vivid,
      ),
      navStyle: pick(
        XushiNavStyle.values,
        json['navStyle'],
        XushiNavStyle.floating,
      ),
      // Added in 1.2.2: documents saved by older builds have no
      // 'topBarStyle' key and land on the floating capsule default.
      topBarStyle: pick(
        XushiTopBarStyle.values,
        json['topBarStyle'],
        XushiTopBarStyle.floating,
      ),
      tabAnimation: pick(
        XushiTabAnimation.values,
        json['tabAnimation'],
        XushiTabAnimation.slide,
      ),
      // Glass quality is fixed at the highest tier; legacy lower
      // tiers migrate to ultra and there is no switching entry.
      glassLevel: XushiGlassLevel.ultra,
      // Only families the settings UI can actually pick; anything
      // else (crafted backup, stale writer) falls back to system.
      fontFamily: font is String && xushiFontOptions.values.contains(font)
          ? font
          : null,
      textScaleEnabled: json['textScaleEnabled'] == true,
      textScale: rawScale is num ? rawScale.toDouble().clamp(0.8, 1.4) : 1.0,
    );
  }

  String encode() => jsonEncode(toJson());

  static ThemeSettings? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return ThemeSettings.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeSettings &&
      other.themeMode == themeMode &&
      other.pureBlack == pureBlack &&
      other.seedColor == seedColor &&
      _listEquals(other.customColors, customColors) &&
      other.colorStyle == colorStyle &&
      other.navStyle == navStyle &&
      other.topBarStyle == topBarStyle &&
      other.tabAnimation == tabAnimation &&
      other.glassLevel == glassLevel &&
      other.fontFamily == fontFamily &&
      other.textScaleEnabled == textScaleEnabled &&
      other.textScale == textScale;

  @override
  int get hashCode => Object.hash(
    themeMode,
    pureBlack,
    seedColor,
    Object.hashAll(customColors),
    colorStyle,
    navStyle,
    topBarStyle,
    tabAnimation,
    glassLevel,
    fontFamily,
    textScaleEnabled,
    textScale,
  );

  static bool _listEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
