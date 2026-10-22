import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_settings.dart';

/// Holds [ThemeSettings], persists them as one JSON document in
/// SharedPreferences (single key, debounced), and notifies listeners.
/// Dynamic (wallpaper) seeds are fed in by the app root when the platform
/// provides them.
class ThemeStore extends ChangeNotifier {
  ThemeStore() : this.withPreferences(SharedPreferences.getInstance);

  @visibleForTesting
  ThemeStore.withPreferences(this._getPreferences) {
    _load();
  }

  final Future<SharedPreferences> Function() _getPreferences;
  static const String _prefsKey = 'xushi_theme_v1';

  ThemeSettings _settings = const ThemeSettings();
  ThemeSettings get settings => _settings;

  int? dynamicLightSeed;
  int? dynamicDarkSeed;

  Timer? _saveTimer;
  bool _disposed = false;
  int _revision = 0;
  int _savedRevision = 0;
  Future<void> _pendingSave = Future<void>.value();

  Future<void> _load() async {
    try {
      final prefs = await _getPreferences();
      // An explicit user choice always wins over the startup snapshot.
      if (_disposed || _revision != 0) return;
      final decoded = ThemeSettings.tryDecode(prefs.getString(_prefsKey));
      if (decoded != null) {
        _settings = decoded;
        notifyListeners();
      }
    } catch (error, stack) {
      _reportStorageError(error, stack);
    }
  }

  void update(ThemeSettings next) {
    if (_disposed || (next == _settings && _revision != 0)) return;
    _settings = next;
    _revision++;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _saveTimer = null;
      _save();
    });
    // Schedule first: a listener may update again or dispose this store.
    notifyListeners();
  }

  void _save() {
    // Serialize writes, taking the latest snapshot when each queued save starts.
    _pendingSave = _pendingSave.then((_) async {
      if (_savedRevision == _revision) return;
      final revision = _revision;
      try {
        final encoded = _settings.encode();
        final prefs = await _getPreferences();
        if (!await prefs.setString(_prefsKey, encoded)) {
          throw StateError('Theme preferences could not be saved');
        }
        _savedRevision = revision;
      } catch (error, stack) {
        // Leave the revision dirty so a later update/dispose can retry.
        _reportStorageError(error, stack);
      }
    });
  }

  void _reportStorageError(Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'ThemeStore',
      context: ErrorDescription('while accessing theme preferences'),
    ));
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    _saveTimer = null;
    // dispose cannot await I/O. Keep the final write queued even after teardown;
    // this is best effort, not a guarantee against process termination.
    _save();
    super.dispose();
  }

  void setDynamicSeeds(int? light, int? dark) {
    if (_disposed) return;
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

  Brightness brightnessFor(Brightness platform) =>
      switch (_settings.themeMode) {
        ThemeMode.system => platform,
        ThemeMode.light => Brightness.light,
        ThemeMode.dark => Brightness.dark,
      };
}
