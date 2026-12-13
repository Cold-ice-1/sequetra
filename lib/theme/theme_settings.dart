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
    XushiNavStyle.fixed => '固定',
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

/// The curated accent palette: a blue family on the blue-white Apple
/// base (grouped #F2F2F7 ground, white cells). Seeds saved by older
/// builds (warm / green / pink presets, custom hex) are NOT in this
/// list any more but remain valid [ThemeSettings.seedColor] values —
/// decoding never rewrites a stored seed, and the settings page shows
/// such a seed as the current colour so it can be kept or replaced.
// Blue family only — indigo/teal presets were removed with the
// forced blue-white-grey scheme (they read as grey-purple on glass).
const List<int> xushiPresetColors = [
  0xFF007AFF, // 系统蓝
  0xFF0057D9, // 深海蓝
  0xFF0A84FF, // 亮蓝（深色外观系统蓝）
  0xFF32ADE6, // 天空蓝
  0xFF64D2FF, // 浅空蓝
  0xFF5AC8FA, // 浅蓝
];

/// Display names parallel to [xushiPresetColors].
const List<String> xushiPresetColorNames = [
  '系统蓝',
  '深海蓝',
  '亮蓝',
  '天空蓝',
  '浅空蓝',
  '浅蓝',
];

const int xushiDefaultSeed = 0xFF007AFF; // 系统蓝 accent

/// `#RRGGBB` readout for an ARGB seed.
String xushiSeedHex(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Immutable theme settings. Field set mirrors the reference design center:
/// mode, pure black, accent management, color style, dock style, tab
/// animation, liquid glass, font family and text scaling.
///
/// Decoding is deliberately forgiving, field by field: a value saved
/// by an older build, a missing field, an unknown enum name or a
/// field of the wrong type falls back to that field's default instead
/// of discarding the whole document. Valid stored values — including
/// legacy non-blue seeds — are preserved exactly.
@immutable
class ThemeSettings {
  const ThemeSettings({
    this.themeMode = ThemeMode.system,
    this.pureBlack = false,
    this.seedColor,
    this.customColors = const [],
    this.colorStyle = XushiColorStyle.tinted,
    this.navStyle = XushiNavStyle.floating,
    this.tabAnimation = XushiTabAnimation.slide,
    this.glassLevel = XushiGlassLevel.ultra,
    this.fontFamily,
    this.textScaleEnabled = false,
    this.textScale = 1.0,
  });

  final ThemeMode themeMode;
  final bool pureBlack;

  /// Legacy accent choice. Persisted for compatibility; the forced
  /// iOS 27 scheme ignores it (and dynamic colour) entirely.
  final int? seedColor;
  final List<int> customColors;
  final XushiColorStyle colorStyle;
  final XushiNavStyle navStyle;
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
    // non-numeric means "no seed" rather than a failed decode.
    int? seed(Object? value) {
      if (value is! num) return null;
      final argb = value.toInt() & 0xFFFFFFFF;
      return (argb & 0xFF000000) == 0 ? 0xFF000000 | argb : argb;
    }

    final rawCustom = json['customColors'];
    final custom = <int>[];
    if (rawCustom is List) {
      for (final entry in rawCustom) {
        final color = seed(entry);
        if (color != null && !custom.contains(color)) custom.add(color);
      }
    }

    final rawScale = json['textScale'];
    final font = json['fontFamily'];
    return ThemeSettings(
      themeMode: pick(ThemeMode.values, json['themeMode'], ThemeMode.system),
      pureBlack: json['pureBlack'] == true,
      seedColor: seed(json['seedColor']),
      customColors: custom,
      colorStyle: pick(
        XushiColorStyle.values,
        json['colorStyle'],
        XushiColorStyle.tinted,
      ),
      navStyle: pick(
        XushiNavStyle.values,
        json['navStyle'],
        XushiNavStyle.floating,
      ),
      tabAnimation: pick(
        XushiTabAnimation.values,
        json['tabAnimation'],
        XushiTabAnimation.slide,
      ),
      // Glass quality is fixed at the highest tier; legacy lower
      // tiers migrate to ultra and there is no switching entry.
      glassLevel: XushiGlassLevel.ultra,
      fontFamily: font is String && font.isNotEmpty ? font : null,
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
