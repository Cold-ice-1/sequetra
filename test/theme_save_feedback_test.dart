import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/theme_center.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _key = 'flutter.xushi_theme_v1';
const _error = '主题设置保存失败，当前预览尚未保存。';
const _saving = '正在保存主题设置…';
const _original = ThemeSettings(themeMode: ThemeMode.light);

class _Disk {
  final data = <String, Object>{
    _key: _original.encode(),
    'flutter.seq.days.v1': '[]',
    'flutter.seq.days.seeded': true,
    'flutter.seq.study.v1': '[]',
    'flutter.seq.study.seeded': true,
    'flutter.seq.schedule.v1': '[]',
    'flutter.seq.focus.len': 35,
  };
  final writes = <String>[];
  final values = <String>[];
  Completer<bool>? release;
  bool reject = false;
  bool throwing = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    writes.add(key);
    if (key == _key) {
      values.add(args['value']! as String);
      final barrier = release;
      release = null;
      if (barrier != null && !await barrier.future) return false;
      if (reject) {
        if (throwing) throw PlatformException(code: 'write_failed');
        return false;
      }
    }
    data[key] = args['value']!;
    return true;
  }
}

class _ThemeApp extends StatelessWidget {
  const _ThemeApp(this.store, this.services, this.visible, this.scale);
  final ThemeStore store;
  final Services services;
  final ValueNotifier<bool> visible;
  final double scale;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      ThemeData theme(Brightness brightness) => SchemeFactory.themeData(
        SchemeFactory.generate(
          seedArgb: store.seedFor(brightness),
          brightness: brightness,
          style: store.settings.colorStyle,
          pureBlack: store.settings.pureBlack,
        ),
        store.settings.fontFamily,
      );
      return MaterialApp(
        themeMode: store.settings.themeMode,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: ServicesScope(
          services: services,
          child: ValueListenableBuilder<bool>(
            valueListenable: visible,
            builder: (context, show, _) => show
                ? ThemeCenterPage(
                    store: store,
                    onBack: () => visible.value = false,
                  )
                : Material(
                    child: Center(
                      child: TextButton(
                        onPressed: () => visible.value = true,
                        child: const Text('重新打开主题'),
                      ),
                    ),
                  ),
          ),
        ),
      );
    },
  );
}

Future<(_Disk, ThemeStore)> _mount(
  WidgetTester tester, {
  Size size = const Size(600, 1000),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    _channel,
    disk.handle,
  );
  final services = await Services.load();
  final store = ThemeStore();
  final visible = ValueNotifier(true);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    disk.reject = false;
    store.dispose();
    await tester.pump();
    visible.dispose();
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      null,
    );
    SharedPreferences.resetStatic();
  });
  await tester.pumpWidget(_ThemeApp(store, services, visible, scale));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  expect(tester.takeException(), isNull);
  return (disk, store);
}

/// Segmented appearance option, by selected-state semantics.
Finder _option(String label) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.label == label &&
      widget.properties.selected != null,
);
Finder get _retry => find.widgetWithText(TextButton, '重试保存');

Future<void> _reach(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  expect(target.hitTestable(), findsOneWidget);
}

Future<void> _choose(WidgetTester tester, String label) async {
  await _reach(tester, _option(label));
  await tester.tap(_option(label));
  await tester.pump();
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump();
}

Future<String?> _reloadTheme() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return prefs.getString('xushi_theme_v1');
}

void main() {
  setUp(() {
    final previous = WidgetController.hitTestWarningShouldBeFatal;
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = previous);
  });

  for (final throwing in [false, true]) {
    testWidgets(
      'failed ${throwing ? 'exception' : 'false'} write keeps disk and offers retry',
      (tester) async {
        final (disk, store) = await _mount(tester);
        final before = Map<String, Object>.of(disk.data);
        disk.reject = true;
        disk.throwing = throwing;
        await _choose(tester, '深色');
        await _finish(tester);
        expect(
          tester.takeException(),
          throwing ? isA<PlatformException>() : isA<StateError>(),
        );
        expect(store.settings.themeMode, ThemeMode.dark);
        expect(disk.data, before);
        expect(disk.values, hasLength(1));
        expect(find.text(_error), findsOneWidget);
        expect(_retry, findsOneWidget);
        disk.reject = false;
        await tester.tap(_retry);
        await _finish(tester);
        expect(find.text(_error), findsNothing);
        expect(find.text(_saving), findsNothing);
        expect(await _reloadTheme(), store.settings.encode());
        expect(
          Map<String, Object>.of(disk.data)..remove(_key),
          Map<String, Object>.of(before)..remove(_key),
        );
        expect(disk.writes.every((key) => key == _key), isTrue);
        expect(disk.values, hasLength(2));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('rapid real choices debounce to the final theme', (tester) async {
    final (disk, store) = await _mount(tester);
    await _reach(tester, _option('深色'));
    await tester.tap(_option('深色'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(store.settings.themeMode, ThemeMode.dark);
    await tester.ensureVisible(_option('浅色'));
    await tester.pump();
    await tester.tap(_option('浅色'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(store.settings.themeMode, ThemeMode.light);
    await tester.ensureVisible(_option('深色'));
    await tester.pump();
    await tester.tap(_option('深色'));
    expect(store.settings.themeMode, ThemeMode.dark);
    await tester.pump(const Duration(milliseconds: 249));
    expect(find.text(_saving), findsOneWidget);
    expect(disk.values, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(disk.values, hasLength(1));
    expect(store.settings.themeMode, ThemeMode.dark);
    expect(await _reloadTheme(), store.settings.encode());
    expect(find.text(_saving), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate retry is ignored and a later choice stays pending', (
    tester,
  ) async {
    final (disk, store) = await _mount(tester);
    disk.reject = true;
    await _choose(tester, '深色');
    await _finish(tester);
    expect(tester.takeException(), isA<StateError>());
    disk.reject = false;
    final retryRelease = Completer<bool>();
    disk.release = retryRelease;
    final point = tester.getCenter(_retry);
    await tester.tapAt(point);
    await tester.tapAt(point);
    await tester.pump();
    expect(disk.values, hasLength(2));
    expect(find.text(_error), findsNothing);
    expect(find.text(_saving), findsOneWidget);
    await _choose(tester, '浅色');
    await _finish(tester);
    expect(disk.values, hasLength(2));
    final latestRelease = Completer<bool>();
    disk.release = latestRelease;
    retryRelease.complete(true);
    await tester.pump();
    expect(disk.values, hasLength(3));
    expect(
      ThemeSettings.tryDecode(disk.data[_key] as String)!.themeMode,
      ThemeMode.dark,
    );
    expect(find.text(_saving), findsOneWidget);
    expect(store.settings.themeMode, ThemeMode.light);
    latestRelease.complete(true);
    await _finish(tester);
    expect(find.text(_saving), findsNothing);
    expect(await _reloadTheme(), store.settings.encode());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'older write failure does not label the newer pending choice failed',
    (tester) async {
      final (disk, store) = await _mount(tester);
      final first = Completer<bool>();
      disk.release = first;
      await _choose(tester, '深色');
      await _finish(tester);
      expect(disk.values, hasLength(1));
      await _choose(tester, '跟随系统');
      await _finish(tester);
      final latest = Completer<bool>();
      disk.release = latest;
      first.complete(false);
      await tester.pump();
      expect(tester.takeException(), isA<StateError>());
      expect(disk.values, hasLength(2));
      expect(find.text(_saving), findsOneWidget);
      expect(find.text(_error), findsNothing);
      expect(disk.data[_key], _original.encode());
      latest.complete(true);
      await _finish(tester);
      expect(store.settings.themeMode, ThemeMode.system);
      expect(find.text(_saving), findsNothing);
      expect(await _reloadTheme(), store.settings.encode());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'leaving the theme page retains the failure and retry on return',
    (tester) async {
      final (disk, store) = await _mount(tester);
      disk.reject = true;
      await _choose(tester, '深色');
      await _finish(tester);
      expect(tester.takeException(), isA<StateError>());
      await _reach(tester, find.byTooltip('返回'));
      await tester.tap(find.byTooltip('返回'));
      await _finish(tester);
      expect(find.byType(ThemeCenterPage), findsNothing);
      expect(disk.values, hasLength(1));
      expect(disk.data[_key], _original.encode());
      await tester.tap(find.text('重新打开主题'));
      await _finish(tester);
      expect(find.text(_error), findsOneWidget);
      expect(store.settings.themeMode, ThemeMode.dark);
      disk.reject = false;
      await tester.tap(_retry);
      await _finish(tester);
      expect(await _reloadTheme(), store.settings.encode());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow double-text failure and retry stay visible while scrolling',
    (tester) async {
      final (disk, store) = await _mount(
        tester,
        size: const Size(320, 568),
        scale: 2,
      );
      final before = Map<String, Object>.of(disk.data);
      disk.reject = true;
      await _choose(tester, '深色');
      await _finish(tester);
      expect(tester.takeException(), isA<StateError>());
      await _reach(tester, find.text('帧耗时与玻璃诊断'));
      for (final target in [find.text(_error), _retry]) {
        expect(target.hitTestable(), findsOneWidget);
        final rect = tester.getRect(target);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(320));
        expect(rect.top, greaterThanOrEqualTo(24));
        expect(rect.bottom, lessThanOrEqualTo(544));
      }
      expect(disk.data, before);
      disk.reject = false;
      await tester.tap(_retry);
      await _finish(tester);
      expect(await _reloadTheme(), store.settings.encode());
      expect(find.text(_error), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
