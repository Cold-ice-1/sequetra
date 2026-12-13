import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/focus_page.dart';

const _channel = MethodChannel('plugins.flutter.io/shared_preferences');
const _keys = [
  'flutter.seq.focus.len',
  'flutter.seq.focus.short',
  'flutter.seq.focus.long',
  'flutter.seq.focus.cycles',
];
const _error = '时长设置未能全部保存，请重试。';
const _saving = '正在保存时长设置…';

class _Disk {
  final data = <String, Object>{
    'flutter.seq.days.v1': '[]',
    'flutter.seq.days.seeded': true,
    'flutter.seq.study.v1': '[]',
    'flutter.seq.study.seeded': true,
    _keys[0]: 25,
    _keys[1]: 5,
    _keys[2]: 15,
    _keys[3]: 4,
    'flutter.seq.focus.days': '{"2026-01-01":{"sessions":2,"minutes":50}}',
  };
  final writes = <(String, Object?)>[];
  final settings = <(String, Object?)>[];
  final holds = <int, Completer<void>>{};
  String? failKey;
  int? failAt;
  bool throwing = false;

  Future<Object?> handle(MethodCall call) async {
    if (call.method == 'getAll') return Map<String, Object>.of(data);
    final args = Map<String, Object?>.from(call.arguments as Map);
    final key = args['key']! as String;
    final value = args['value'];
    writes.add((key, value));
    if (_keys.contains(key)) {
      settings.add((key, value));
      final count = settings.length;
      final hold = holds[count];
      if (hold != null) await hold.future;
      if (key == failKey && (failAt == null || count == failAt)) {
        if (throwing) throw PlatformException(code: 'write_failed');
        return false;
      }
    }
    if (call.method == 'remove') {
      data.remove(key);
    } else {
      data[key] = value!;
    }
    return true;
  }
}

Future<(_Disk, Services)> _mount(WidgetTester tester,
    {Size size = const Size(600, 1100),
    double scale = 1,
    Map<String, dynamic>? session}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  SharedPreferences.resetStatic();
  final disk = _Disk();
  if (session != null)
    disk.data['flutter.seq.focus.session'] = jsonEncode(session);
  tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, disk.handle);
  final services = await Services.load();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    SharedPreferences.resetStatic();
  });
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(
        body: ServicesScope(services: services, child: const FocusPage())),
  ));
  await tester.pumpAndSettle();
  return (disk, services);
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  final scroll = find.byType(Scrollable).first;
  for (var i = 0; i < 30; i++) {
    if (target.evaluate().isNotEmpty &&
        target.hitTestable().evaluate().isNotEmpty) {
      expect(tester.takeException(), isNull);
      return;
    }
    final viewport = tester.getRect(scroll);
    final above = target.evaluate().isNotEmpty &&
        tester.getRect(target).center.dy < viewport.top;
    await tester.timedDragFrom(Offset(viewport.left + 8, viewport.center.dy),
        Offset(0, above ? 170 : -170), const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
  fail('Focus setting control not reachable: $target');
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await _reach(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<FocusRepo> _reload() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final repo = FocusRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  for (final throwing in [false, true]) {
    testWidgets(
        'failed settings ${throwing ? 'exception' : 'false'} retains choices and retries',
        (tester) async {
      final (disk, services) = await _mount(tester);
      final before = Map<String, Object>.of(disk.data);
      disk.failKey = _keys[1];
      disk.throwing = throwing;
      await _tap(tester, find.byTooltip('增加短休息'));
      expect(find.text(_error), findsOneWidget);
      expect(find.text('重试保存'), findsOneWidget);
      expect(find.text(_saving), findsNothing);
      expect(services.focus.shortBreakMinutes, 6);
      expect(disk.data[_keys[1]], 5);
      expect(disk.settings.map((write) => write.$1), _keys.take(2));
      expect(disk.data, before);
      disk.failKey = null;
      await _tap(tester, find.text('重试保存'));
      expect(find.text(_error), findsNothing);
      expect(find.text(_saving), findsNothing);
      expect(disk.settings.skip(2).map((write) => write.$1), _keys);
      expect(disk.data, {...before, _keys[1]: 6});
      final reread = await _reload();
      expect([
        reread.focusMinutes,
        reread.shortBreakMinutes,
        reread.longBreakMinutes,
        reread.cyclesBeforeLong
      ], [
        25,
        6,
        15,
        4
      ]);
      expect(disk.writes.every((write) => _keys.contains(write.$1)), isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('partial last-key failure stays unconfirmed until complete retry',
      (tester) async {
    final (disk, services) = await _mount(tester);
    final before = Map<String, Object>.of(disk.data);
    disk.failKey = _keys[3];
    await _tap(tester, find.byTooltip('增加长休息'));
    expect(find.text(_error), findsOneWidget);
    expect(services.focus.longBreakMinutes, 16);
    // The first three writes really persisted; a UI rollback would lie about
    // this partial snapshot rather than restore a multi-key transaction.
    expect(disk.data, {...before, _keys[2]: 16});
    expect(disk.settings.map((write) => write.$1), _keys);
    disk.failKey = null;
    final release = Completer<void>();
    disk.holds[8] = release;
    await _reach(tester, find.text('重试保存'));
    final retryPoint = tester.getCenter(find.text('重试保存'));
    await tester.tapAt(retryPoint);
    await tester.tapAt(retryPoint);
    await tester.pumpAndSettle();
    expect(disk.settings.length, 8);
    expect(find.text(_saving), findsOneWidget);
    expect(find.text(_error), findsNothing);
    expect(disk.settings.skip(4).map((write) => write.$1), _keys);
    release.complete();
    await tester.pumpAndSettle();
    expect(find.text(_saving), findsNothing);
    expect(find.text(_error), findsNothing);
    expect(disk.settings.length, 8);
    expect((await _reload()).longBreakMinutes, 16);
    expect(disk.data, {...before, _keys[2]: 16});
    expect(tester.takeException(), isNull);
  });

  testWidgets('queued rapid changes keep newest status and latest settings',
      (tester) async {
    final (disk, services) = await _mount(tester);
    final history = disk.data['flutter.seq.focus.days'];
    final first = Completer<void>();
    final second = Completer<void>();
    final last = Completer<void>();
    disk.holds.addAll({1: first, 3: second, 10: last});
    disk.failKey = _keys[1];
    disk.failAt = 2;
    await _tap(tester, find.byTooltip('增加专注时长'));
    await _tap(tester, find.byTooltip('增加短休息'));
    await _tap(tester, find.byTooltip('增加长休息'));
    expect([
      services.focus.focusMinutes,
      services.focus.shortBreakMinutes,
      services.focus.longBreakMinutes
    ], [
      26,
      6,
      16
    ]);
    expect(disk.settings.length, 1);
    expect(find.text(_saving), findsOneWidget);
    first.complete();
    await tester.pumpAndSettle();
    // A superseded failure cannot replace the newest pending state.
    expect(disk.settings.length, 3);
    expect(find.text(_saving), findsOneWidget);
    expect(find.text(_error), findsNothing);
    second.complete();
    await tester.pumpAndSettle();
    // Nor may an older success clear the last snapshot's pending state.
    expect(disk.settings.length, 10);
    expect(find.text(_saving), findsOneWidget);
    expect(find.text(_error), findsNothing);
    last.complete();
    await tester.pumpAndSettle();
    expect(find.text(_saving), findsNothing);
    expect(find.text(_error), findsNothing);
    expect([for (final key in _keys) disk.data[key]], [26, 6, 16, 4]);
    final reread = await _reload();
    expect([
      reread.focusMinutes,
      reread.shortBreakMinutes,
      reread.longBreakMinutes,
      reread.cyclesBeforeLong
    ], [
      26,
      6,
      16,
      4
    ]);
    expect(disk.data['flutter.seq.focus.days'], history);
    expect(disk.writes.where((write) => write.$1 == 'flutter.seq.focus.days'),
        isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final failing in [false, true]) {
    testWidgets(
        'pending settings ${failing ? 'failure' : 'success'} is safe after page disposal',
        (tester) async {
      final (disk, _) = await _mount(tester);
      final release = Completer<void>();
      disk.holds[1] = release;
      if (failing) {
        disk.failKey = _keys[1];
        disk.throwing = true;
      }
      await _tap(tester, find.byTooltip('增加短休息'));
      expect(find.text(_saving), findsOneWidget);
      await tester
          .pumpWidget(const MaterialApp(home: Scaffold(body: Text('替代页面'))));
      await tester.pumpAndSettle();
      release.complete();
      await tester.pumpAndSettle();
      expect(find.text('替代页面'), findsOneWidget);
      expect(find.text(_error), findsNothing);
      expect(disk.data[_keys[1]], failing ? 5 : 6);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('narrow double-text feedback and retry stay reachable',
      (tester) async {
    final (disk, _) =
        await _mount(tester, size: const Size(320, 568), scale: 2);
    disk.failKey = _keys[1];
    await _tap(tester, find.byTooltip('增加短休息'));
    for (final target in [find.text(_error), find.text('重试保存')]) {
      await _reach(tester, target);
      final bounds = tester.getRect(target);
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(320));
    }
    final error = tester.widget<Text>(find.text(_error));
    expect(error.style!.color,
        Theme.of(tester.element(find.text(_error))).colorScheme.error);
    disk.failKey = null;
    await _tap(tester, find.text('重试保存'));
    expect(find.text(_error), findsNothing);
    expect((await _reload()).shortBreakMinutes, 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('break settings do not reset running or paused focus sessions',
      (tester) async {
    for (final running in [true, false]) {
      final session = {
        'phase': 0,
        'running': running,
        'endAtMs': running
            ? DateTime.now()
                .add(const Duration(minutes: 24))
                .millisecondsSinceEpoch
            : null,
        'remainingMs': 24 * 60000,
        'cycle': 2,
      };
      final (disk, services) = await _mount(tester, session: session);
      final originalSession = disk.data['flutter.seq.focus.session'];
      final history = disk.data['flutter.seq.focus.days'];
      await _reach(tester, find.byTooltip('增加专注时长'));
      expect(
          tester
              .widget<IconButton>(find
                  .ancestor(
                      of: find.byTooltip('增加专注时长'),
                      matching: find.byType(IconButton))
                  .first)
              .onPressed,
          isNull);
      await _tap(tester, find.byTooltip('增加短休息'));
      await _tap(tester, find.byTooltip('增加长休息'));
      expect(services.focus.focusMinutes, 25);
      expect(services.focus.shortBreakMinutes, 6);
      expect(services.focus.longBreakMinutes, 16);
      expect(disk.data['flutter.seq.focus.session'], originalSession);
      expect(services.focus.session, session);
      expect(disk.data['flutter.seq.focus.days'], history);
      expect(disk.writes.every((write) => _keys.contains(write.$1)), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });
}
