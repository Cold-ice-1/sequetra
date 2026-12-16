import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';

const _key = 'xushi_theme_v1';
const _light = ThemeSettings(themeMode: ThemeMode.light);
const _dark = ThemeSettings(themeMode: ThemeMode.dark);

class _Write {
  _Write(this.value);
  final String value;
  final result = Completer<bool>();
}

class _Preferences extends Fake implements SharedPreferences {
  // Create the completer inside testWidgets' fake async zone, not setUp's zone.
  late Completer<Map<String, Object>> read = Completer<Map<String, Object>>();
  final writes = <_Write>[];
  String? persisted;

  Map<String, Object> _loaded = {};

  Future<SharedPreferences> load() async {
    _loaded = await read.future;
    return this;
  }

  @override
  String? getString(String key) {
    expectSync(key, _key);
    return _loaded[key] as String?;
  }

  @override
  Future<bool> setString(String key, String value) async {
    expectSync(key, _key);
    final write = _Write(value);
    writes.add(write);
    final ok = await write.result.future;
    if (ok) persisted = write.value;
    return ok;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Preferences prefs;

  setUp(() => prefs = _Preferences());

  testWidgets('loads the existing key and JSON without rewriting them', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.complete({_key: _dark.encode()});
    await tester.pump();
    expect(store.settings.encode(), _dark.encode());
    store.dispose();
    await tester.pump();
    expect(prefs.writes, isEmpty);
  });

  testWidgets('fresh install keeps #007AFF/鲜明/跟随系统 defaults', (tester) async {
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.complete({}); // no stored document
    await tester.pump();
    expect(store.settings.seedColor, 0xFF007AFF);
    expect(store.settings.colorStyle, XushiColorStyle.vivid);
    expect(store.settings.themeMode, ThemeMode.system);
    // Dynamic wallpaper colour must not override the explicit blue.
    store.setDynamicSeeds(0xFF34C759, 0xFFAF52DE);
    expect(store.seedFor(Brightness.light), 0xFF007AFF);
    expect(store.seedFor(Brightness.dark), 0xFF007AFF);
    store.dispose();
    await tester.pump();
    expect(prefs.writes, isEmpty);
  });

  testWidgets('stored 跟随系统/着色/浅色 choices survive loading', (tester) async {
    const stored = ThemeSettings(
      themeMode: ThemeMode.light,
      seedColor: null, // explicit 跟随系统
      colorStyle: XushiColorStyle.tinted,
    );
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.complete({_key: stored.encode()});
    await tester.pump();
    expect(store.settings.seedColor, isNull);
    expect(store.settings.colorStyle, XushiColorStyle.tinted);
    expect(store.settings.themeMode, ThemeMode.light);
    // Only the explicit 跟随系统 pick lets dynamic colour through.
    store.setDynamicSeeds(0xFF34C759, 0xFFAF52DE);
    expect(store.seedFor(Brightness.light), 0xFF34C759);
    expect(store.seedFor(Brightness.dark), 0xFFAF52DE);
    store.dispose();
    await tester.pump();
    expect(prefs.writes, isEmpty);
  });

  testWidgets('delayed loading cannot overwrite a newer user choice', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    var notifications = 0;
    store.addListener(() => notifications++);
    store.update(_dark);
    prefs.read.complete({_key: _light.encode()});
    await tester.pump();
    expect(store.settings, same(_dark));
    expect(notifications, 1);
    await tester.pump(const Duration(milliseconds: 250));
    expect(prefs.writes.single.value, _dark.encode());
    prefs.writes.single.result.complete(true);
    await tester.pump();
    store.dispose();
    await tester.pump();
    expect(prefs.writes, hasLength(1));
  });

  testWidgets('an explicit default choice also wins over delayed loading', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    store.update(const ThemeSettings());
    store.dispose();
    prefs.read.complete({_key: _dark.encode()});
    await tester.pump();
    expect(store.settings.themeMode, ThemeMode.system);
    expect(prefs.writes.single.value, const ThemeSettings().encode());
    prefs.writes.single.result.complete(true);
    await tester.pump(const Duration(seconds: 1));
    expect(prefs.writes, hasLength(1));
  });

  testWidgets('rapid updates restart the debounce and save only the latest', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.complete({});
    await tester.pump();
    store.update(_dark);
    await tester.pump(const Duration(milliseconds: 200));
    store.update(_light);
    await tester.pump(const Duration(milliseconds: 249));
    expect(prefs.writes, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(prefs.writes.single.value, _light.encode());
    prefs.writes.single.result.complete(true);
    await tester.pump();
    expect(prefs.persisted, _light.encode());
    store.dispose();
    await tester.pump();
  });

  testWidgets('dispose queues the final choice behind an in-flight write', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.complete({});
    await tester.pump();
    store.update(_dark);
    await tester.pump(const Duration(milliseconds: 250));
    store.update(_light);
    await tester.pump(const Duration(milliseconds: 250));
    expect(prefs.writes, hasLength(1));
    const last = ThemeSettings(seedColor: 0xFF123456);
    store.update(last);
    store.dispose();
    store.update(_dark);
    store.setDynamicSeeds(1, 2);
    prefs.writes.first.result.complete(true);
    await tester.pump();
    expect(prefs.writes, hasLength(2));
    expect(prefs.writes.last.value, last.encode());
    prefs.writes.last.result.complete(true);
    await tester.pump(const Duration(seconds: 1));
    expect(prefs.persisted, last.encode());
    expect(prefs.writes, hasLength(2));
    expect(store.settings, same(last));
    expect(store.dynamicLightSeed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing before load completes neither notifies nor writes', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    var notifications = 0;
    store.addListener(() => notifications++);
    store.dispose();
    prefs.read.complete({_key: _dark.encode()});
    await tester.pump();
    expect(notifications, 0);
    expect(prefs.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final throws in [false, true]) {
    testWidgets('failed save ($throws) is reported and retried on dispose', (
      tester,
    ) async {
      final store = ThemeStore.withPreferences(prefs.load);
      prefs.read.complete({});
      await tester.pump();
      store.update(_dark);
      await tester.pump(const Duration(milliseconds: 250));
      if (throws) {
        prefs.writes.single.result.completeError(
          PlatformException(code: 'write_failed'),
        );
      } else {
        prefs.writes.single.result.complete(false);
      }
      await tester.pump();
      expect(tester.takeException(), isNotNull);
      expect(prefs.persisted, isNull);
      store.dispose();
      await tester.pump();
      expect(prefs.writes, hasLength(2));
      prefs.writes.last.result.complete(true);
      await tester.pump();
      expect(prefs.persisted, _dark.encode());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('load errors are reported without preventing later saves', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.completeError(PlatformException(code: 'read_failed'));
    await tester.pump();
    expect(tester.takeException(), isA<PlatformException>());
    prefs.read = Completer<Map<String, Object>>()..complete({});
    store.update(_dark);
    store.dispose();
    await tester.pump();
    prefs.writes.single.result.complete(true);
    await tester.pump();
    expect(prefs.persisted, _dark.encode());
    expect(tester.takeException(), isNull);
  });

  for (final oldFails in [false, true]) {
    testWidgets(
      'older write ($oldFails) cannot replace the latest save status',
      (tester) async {
        final store = ThemeStore.withPreferences(prefs.load);
        prefs.read.complete({});
        await tester.pump();
        expect(store.saveStatus, ThemeSaveStatus.saved);
        store.update(_dark);
        expect(store.saveStatus, ThemeSaveStatus.saving);
        await tester.pump(const Duration(milliseconds: 250));
        store.update(_light);
        await tester.pump(const Duration(milliseconds: 250));
        expect(prefs.writes, hasLength(1));
        prefs.writes.first.result.complete(!oldFails);
        await tester.pump();
        expect(tester.takeException(), oldFails ? isA<StateError>() : isNull);
        expect(store.saveStatus, ThemeSaveStatus.saving);
        expect(store.settings, same(_light));
        expect(prefs.writes, hasLength(2));
        expect(prefs.writes.last.value, _light.encode());
        expect(prefs.persisted, oldFails ? isNull : _dark.encode());
        prefs.writes.last.result.complete(true);
        await tester.pump();
        expect(store.saveStatus, ThemeSaveStatus.saved);
        expect(prefs.persisted, _light.encode());
        store.dispose();
        await tester.pump();
        expect(prefs.writes, hasLength(2));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'explicit retry handles both failures and rejects duplicate calls',
    (tester) async {
      for (final throws in [false, true]) {
        final storage = _Preferences();
        final store = ThemeStore.withPreferences(storage.load);
        storage.read.complete({});
        await tester.pump();
        store.retrySave();
        await tester.pump();
        expect(storage.writes, isEmpty);
        store.update(_dark);
        await tester.pump(const Duration(milliseconds: 250));
        if (throws) {
          storage.writes.single.result.completeError(
            PlatformException(code: 'write_failed'),
          );
        } else {
          storage.writes.single.result.complete(false);
        }
        await tester.pump();
        expect(
          tester.takeException(),
          throws ? isA<PlatformException>() : isA<StateError>(),
        );
        expect(store.saveStatus, ThemeSaveStatus.failed);
        expect(store.settings, same(_dark));
        expect(storage.persisted, isNull);
        store.retrySave();
        expect(store.saveStatus, ThemeSaveStatus.saving);
        store.retrySave();
        await tester.pump();
        expect(storage.writes, hasLength(2));
        expect(storage.writes.last.value, _dark.encode());
        store.retrySave();
        await tester.pump(const Duration(milliseconds: 500));
        expect(storage.writes, hasLength(2));
        storage.writes.last.result.complete(true);
        await tester.pump();
        expect(store.saveStatus, ThemeSaveStatus.saved);
        expect(storage.persisted, _dark.encode());
        store.retrySave();
        store.dispose();
        store.retrySave();
        await tester.pump();
        expect(storage.writes, hasLength(2));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('a new choice clears failure and keeps the normal debounce', (
    tester,
  ) async {
    final store = ThemeStore.withPreferences(prefs.load);
    prefs.read.complete({});
    await tester.pump();
    store.update(_dark);
    await tester.pump(const Duration(milliseconds: 250));
    prefs.writes.single.result.complete(false);
    await tester.pump();
    expect(tester.takeException(), isA<StateError>());
    expect(store.saveStatus, ThemeSaveStatus.failed);
    store.update(_light);
    expect(store.saveStatus, ThemeSaveStatus.saving);
    store.retrySave();
    await tester.pump(const Duration(milliseconds: 249));
    expect(prefs.writes, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(prefs.writes, hasLength(2));
    expect(prefs.writes.last.value, _light.encode());
    prefs.writes.last.result.complete(true);
    await tester.pump();
    expect(store.saveStatus, ThemeSaveStatus.saved);
    expect(prefs.persisted, _light.encode());
    store.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a save-status listener can choose a newer theme before debounce',
    (tester) async {
      final store = ThemeStore.withPreferences(prefs.load);
      prefs.read.complete({});
      await tester.pump();
      var changed = false;
      store.addListener(() {
        if (!changed && store.saveStatus == ThemeSaveStatus.saving) {
          changed = true;
          store.update(_light);
        }
      });
      store.update(_dark);
      await tester.pump(const Duration(milliseconds: 250));
      expect(changed, isTrue);
      expect(prefs.writes.single.value, _light.encode());
      prefs.writes.single.result.complete(true);
      await tester.pump();
      expect(store.saveStatus, ThemeSaveStatus.saved);
      expect(prefs.persisted, _light.encode());
      store.dispose();
      await tester.pump();
      expect(prefs.writes, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'disposal scheduled by a result listener never notifies afterward',
    (tester) async {
      for (final fails in [false, true]) {
        final storage = _Preferences();
        final store = ThemeStore.withPreferences(storage.load);
        storage.read.complete({});
        await tester.pump();
        var notifications = 0;
        var disposed = false;
        store.addListener(() {
          expectSync(disposed, isFalse);
          notifications++;
          if (store.saveStatus != ThemeSaveStatus.saving) {
            // ChangeNotifier requires disposal outside its notification stack.
            scheduleMicrotask(() {
              store.dispose();
              disposed = true;
            });
          }
        });
        store.update(_dark);
        await tester.pump(const Duration(milliseconds: 250));
        storage.writes.single.result.complete(!fails);
        await tester.pump();
        expect(tester.takeException(), fails ? isA<StateError>() : isNull);
        expect(disposed, isTrue);
        expect(notifications, 2);
        if (fails) {
          expect(storage.writes, hasLength(2));
          storage.writes.last.result.complete(true);
        }
        store.retrySave();
        await tester.pump(const Duration(seconds: 1));
        expect(notifications, 2);
        expect(storage.persisted, _dark.encode());
        expect(storage.writes, hasLength(fails ? 2 : 1));
        expect(tester.takeException(), isNull);
      }
    },
  );
}
