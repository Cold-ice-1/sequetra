import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_settings.dart';

/// Holds [ThemeSettings], persists them as one JSON document in
/// SharedPreferences (single key, debounced), and notifies listeners.
/// Dynamic (wallpaper) seeds are fed in by the app root when the platform
/// provides them.
class ThemeStore extends ChangeNotifier {
  ThemeStore() {
    _load();
  }

  static const String _prefsKey = 'xushi_theme_v1';

  ThemeSettings _settings = const ThemeSettings();
  ThemeSettings get settings => _settings;

  int? dynamicLightSeed;
  int? dynamicDarkSeed;

  Timer? _saveTimer;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final decoded = ThemeSettings.tryDecode(prefs.getString(_prefsKey));
    if (decoded != null) {
      _settings = decoded;
      notifyListeners();
    }
  }

  void update(ThemeSettings next) {
    if (next == _settings) return;
    _settings = next;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, _settings.encode());
    });
  }

  void setDynamicSeeds(int? light, int? dark) {
    if (light == dynamicLightSeed && dark == dynamicDarkSeed) return;
    dynamicLightSeed = light;
    dynamicDarkSeed = dark;
    if (_settings.seedColor == null) notifyListeners();
  }

  /// Effective seed for a brightness: user choice, else dynamic, else the
  /// curated default.
  int seedFor(Brightness brightness) {
    final chosen = _settings.seedColor;
    if (chosen != null) return chosen;
    final dynamic =
        brightness == Brightness.light ? dynamicLightSeed : dynamicDarkSeed;
    return dynamic ?? xushiDefaultSeed;
  }

  Brightness brightnessFor(Brightness platform) => switch (_settings.themeMode) {
        ThemeMode.system => platform,
        ThemeMode.light => Brightness.light,
        ThemeMode.dark => Brightness.dark,
      };
}
