import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme_settings.dart';

enum ThemeSaveStatus { saved, saving, failed }

/// Holds [ThemeSettings], persists them as one JSON document in
/// SharedPreferences (single key, debounced), and notifies listeners.
/// The seed drives the scheme accent (surfaces stay neutral); a null
/// seed means 跟随系统 — wallpaper dynamic colour when the platform
/// provides it, system blue otherwise.
///
/// Fresh installs (no stored document) keep the [ThemeSettings]
/// defaults — explicit #007AFF accent, 鲜明 style, 跟随系统
/// appearance. A stored document always replaces them wholesale in
/// [_load]; the defaults never overwrite an existing user's choices,
/// including an explicit 跟随系统 (null) seed.
class ThemeStore extends ChangeNotifier {
  ThemeStore() : this.withPreferences(SharedPreferences.getInstance);

  @visibleForTesting
  ThemeStore.withPreferences(this._getPreferences) {
    _load();
  }

  final Future<SharedPreferences> Function() _getPreferences;

  /// SharedPreferences key for the theme document. Public so backup
  /// export/import and the data reset can preserve or restore the
  /// theme without duplicating the literal.
  static const String prefsKey = 'xushi_theme_v1';
  static const String _prefsKey = prefsKey;

  ThemeSettings _settings = const ThemeSettings();
  ThemeSettings get settings => _settings;
  ThemeSaveStatus _saveStatus = ThemeSaveStatus.saved;
  ThemeSaveStatus get saveStatus => _saveStatus;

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
    _saveStatus = ThemeSaveStatus.saving;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _saveTimer = null;
      _save();
    });
    // Schedule first: a listener may update again or dispose this store.
    notifyListeners();
  }

  void retrySave() {
    if (_disposed || _saveStatus != ThemeSaveStatus.failed) return;
    _saveStatus = ThemeSaveStatus.saving;
    _saveTimer?.cancel();
    _saveTimer = null;
    // Queue before notifying: listeners may choose a newer theme or dispose.
    _save();
    notifyListeners();
  }

  void _setSaveStatus(ThemeSaveStatus status) {
    if (_saveStatus == status) return;
    _saveStatus = status;
    if (!_disposed) notifyListeners();
  }

  void _save() {
    // Serialize writes, taking the latest snapshot when each queued save starts.
    _pendingSave = _pendingSave.then((_) async {
      if (_savedRevision == _revision) return;
      _setSaveStatus(ThemeSaveStatus.saving);
      final revision = _revision;
      try {
        final encoded = _settings.encode();
        final prefs = await _getPreferences();
        if (!await prefs.setString(_prefsKey, encoded)) {
          throw StateError('Theme preferences could not be saved');
        }
        _savedRevision = revision;
        if (revision == _revision) _setSaveStatus(ThemeSaveStatus.saved);
      } catch (error, stack) {
        // Leave the revision dirty so a later update/dispose can retry.
        // An older result must not hide a newer choice waiting to be saved.
        if (revision == _revision) _setSaveStatus(ThemeSaveStatus.failed);
        _reportStorageError(error, stack);
      }
    });
  }

  void _reportStorageError(Object error, StackTrace stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'ThemeStore',
        context: ErrorDescription('while accessing theme preferences'),
      ),
    );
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

  /// Wallpaper dynamic colour, fed by the app root. Only used while
  /// the user has not picked an accent （跟随系统）; an explicit pick
  /// always wins and dynamic changes then cause no rebuild.
  void setDynamicSeeds(int? light, int? dark) {
    if (_disposed) return;
    if (light == dynamicLightSeed && dark == dynamicDarkSeed) return;
    dynamicLightSeed = light;
    dynamicDarkSeed = dark;
    if (_settings.seedColor == null && !_disposed) notifyListeners();
  }

  /// Effective accent seed: explicit pick, else dynamic colour,
  /// else system blue. The fresh-install default is an explicit
  /// #007AFF pick, so dynamic colour only takes over after the user
  /// chooses 跟随系统 (null seed).
  int seedFor(Brightness brightness) =>
      _settings.seedColor ??
      (brightness == Brightness.dark ? dynamicDarkSeed : dynamicLightSeed) ??
      xushiDefaultSeed;

  Brightness brightnessFor(Brightness platform) =>
      switch (_settings.themeMode) {
        ThemeMode.system => platform,
        ThemeMode.light => Brightness.light,
        ThemeMode.dark => Brightness.dark,
      };
}
