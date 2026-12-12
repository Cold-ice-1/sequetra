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

enum XushiTabAnimation { slide, fade }

enum XushiGlassLevel { none, standard, ultra }

extension XushiGlassLabel on XushiGlassLevel {
  String get label => switch (this) {
        XushiGlassLevel.none => '关闭',
        XushiGlassLevel.standard => '标准',
        XushiGlassLevel.ultra => 'Ultra',
      };
}

/// Font choices that resolve to real Android font families.
const Map<String, String?> xushiFontOptions = {
  '系统默认': null,
  '衬线 Serif': 'serif',
  '等宽 Mono': 'monospace',
  '紧凑 Condensed': 'sans-serif-condensed',
};

/// The eight curated accent seeds (Xushi's own low-saturation palette).
const List<int> xushiPresetColors = [
  0xFF007AFF, // 系统蓝
  0xFFB07D4F, // 暖杏
  0xFF2F7FC4, // 清蓝
  0xFFA98F2D, // 米黄
  0xFF3E8E7E, // 雾青
  0xFF5E9450, // 春绿
  0xFFB3546E, // 浅樱
  0xFF7A68B0, // 丁香
];

const int xushiDefaultSeed = 0xFF007AFF; // 系统蓝 accent

/// Immutable theme settings. Field set mirrors the reference design center:
/// mode, pure black, accent management, color style, dock style, tab
/// animation, liquid glass, font family and text scaling.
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

  /// Null means "follow the system dynamic color" (or the default seed when
  /// the platform offers none).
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
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) => values
        .firstWhere((v) => v.name == name, orElse: () => fallback);
    return ThemeSettings(
      themeMode: pick(ThemeMode.values, json['themeMode'], ThemeMode.system),
      pureBlack: json['pureBlack'] == true,
      seedColor: (json['seedColor'] as num?)?.toInt(),
      customColors: ((json['customColors'] as List?) ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      colorStyle: pick(
          XushiColorStyle.values, json['colorStyle'], XushiColorStyle.tinted),
      navStyle: pick(XushiNavStyle.values, json['navStyle'],
          XushiNavStyle.floating),
      tabAnimation: pick(XushiTabAnimation.values, json['tabAnimation'],
          XushiTabAnimation.slide),
      glassLevel: pick(
          XushiGlassLevel.values, json['glassLevel'], XushiGlassLevel.ultra),
      fontFamily: json['fontFamily'] as String?,
      textScaleEnabled: json['textScaleEnabled'] == true,
      textScale: ((json['textScale'] as num?) ?? 1.0).toDouble(),
    );
  }

  String encode() => jsonEncode(toJson());

  static ThemeSettings? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return ThemeSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
