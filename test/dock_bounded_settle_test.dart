import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

Future<(ValueNotifier<int>, List<int>)> _mount(WidgetTester tester,
    {int initial = 0,
    double dpr = 1,
    bool floating = false,
    bool autoCommit = true}) async {
  tester.view.physicalSize = Size(500 * dpr, 300 * dpr);
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  final selected = ValueNotifier(initial);
  final calls = <int>[];
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selected.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 400,
          child: ValueListenableBuilder<int>(
            valueListenable: selected,
            builder: (context, index, _) => NavigationDock(
              items: _items,
              selectedIndex: index,
              onSelect: (i) {
                calls.add(i);
                if (autoCommit) selected.value = i;
              },
              glassLevel: XushiGlassLevel.none,
              floating: floating,
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return (selected, calls);
}

Offset _point(WidgetTester tester, double x) {
  final r = tester.getRect(find.byType(NavigationDock));
  return Offset(r.left + x, r.center.dy);
}

double _center(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('dock-lens'))).center.dx;

Future<void> _withinBounds(WidgetTester tester) async {
  final rect = tester.getRect(find.byType(NavigationDock));
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 8));
    expect(_center(tester), inInclusiveRange(rect.left, rect.right),
        reason:
            'The indicator center must remain inside the dock during settle.');
  }
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  for (final ms in [8, 32, 120]) {
    for (final right in [false, true]) {
      testWidgets('flick ${right ? 'right' : 'left'} in ${ms}ms stays inside',
          (tester) async {
        final (selected, calls) = await _mount(tester, initial: right ? 0 : 3);
        final gesture =
            await tester.startGesture(_point(tester, right ? 150 : 250));
        await gesture.moveTo(_point(tester, right ? 350 : 50),
            timeStamp: Duration(milliseconds: ms));
        await tester.pump();
        expect(
            _center(tester), closeTo(_point(tester, right ? 350 : 50).dx, .01));
        await gesture.up(timeStamp: Duration(milliseconds: ms + 1));
        await tester.pump();
        await _withinBounds(tester);
        expect(calls, [right ? 3 : 0]);
        expect(selected.value, right ? 3 : 0);
        expect(
            _center(tester), closeTo(_point(tester, right ? 350 : 50).dx, 1));
      });
    }
  }

  testWidgets('middle target stays bounded with floating dock and DPR 3',
      (tester) async {
    final (selected, calls) = await _mount(tester, dpr: 3, floating: true);
    final gesture = await tester.startGesture(_point(tester, 50));
    await gesture.moveTo(_point(tester, 250),
        timeStamp: const Duration(milliseconds: 8));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(milliseconds: 9));
    await tester.pump();
    await _withinBounds(tester);
    expect(calls, [2]);
    expect(selected.value, 2);
    expect(_center(tester), closeTo(_point(tester, 250).dx, 1));
  });

  testWidgets('a fast flick still has a visible spring return', (tester) async {
    final (_, calls) = await _mount(tester);
    final gesture = await tester.startGesture(_point(tester, 150));
    await gesture.moveTo(_point(tester, 350),
        timeStamp: const Duration(milliseconds: 32));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(milliseconds: 33));
    await tester.pump();
    final target = _point(tester, 350).dx;
    final rect = tester.getRect(find.byType(NavigationDock));
    var maxCenter = target;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      final center = _center(tester);
      if (center > maxCenter) maxCenter = center;
      expect(center, inInclusiveRange(rect.left, rect.right));
    }
    expect(maxCenter, greaterThan(target + 1));
    await tester.pumpAndSettle();
    expect(_center(tester), closeTo(target, 1));
    expect(calls, [3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delayed parent acknowledgment keeps a fast settle bounded',
      (tester) async {
    final (selected, calls) = await _mount(tester, autoCommit: false);
    final gesture = await tester.startGesture(_point(tester, 150));
    await gesture.moveTo(_point(tester, 350),
        timeStamp: const Duration(milliseconds: 8));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(milliseconds: 9));
    await tester.pump();
    final rect = tester.getRect(find.byType(NavigationDock));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 8));
      expect(_center(tester), inInclusiveRange(rect.left, rect.right));
    }
    final before = _center(tester);
    selected.value = 3;
    await tester.pump();
    expect(_center(tester), closeTo(before, .01));
    await _withinBounds(tester);
    expect(calls, [3]);
    expect(_center(tester), closeTo(_point(tester, 350).dx, 1));
  });

  testWidgets('external retarget during a fast settle remains bounded',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    final gesture = await tester.startGesture(_point(tester, 150));
    await gesture.moveTo(_point(tester, 350),
        timeStamp: const Duration(milliseconds: 8));
    await tester.pump();
    await gesture.up(timeStamp: const Duration(milliseconds: 9));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 24));
    final before = _center(tester);
    selected.value = 0;
    await tester.pump();
    expect(_center(tester), closeTo(before, .01));
    await _withinBounds(tester);
    expect(calls, [3]);
    expect(selected.value, 0);
    expect(_center(tester), closeTo(_point(tester, 50).dx, 1));
  });

  testWidgets('cancel and a new touch interrupt a rapid flick', (tester) async {
    final (selected, calls) = await _mount(tester);
    final gesture = await tester.startGesture(_point(tester, 50));
    await gesture.moveTo(_point(tester, 350),
        timeStamp: const Duration(milliseconds: 8));
    await tester.pump();
    await gesture.cancel(timeStamp: const Duration(milliseconds: 9));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 24));
    final before = _center(tester);
    final next = await tester.startGesture(_point(tester, 250));
    await tester.pump();
    expect(_center(tester), closeTo(before, .01));
    await next.moveTo(_point(tester, 150),
        timeStamp: const Duration(milliseconds: 24));
    await tester.pump();
    expect(_center(tester), closeTo(_point(tester, 150).dx, .01));
    await next.up(timeStamp: const Duration(milliseconds: 25));
    await tester.pump();
    await _withinBounds(tester);
    expect(calls, [1]);
    expect(selected.value, 1);
    expect(_center(tester), closeTo(_point(tester, 150).dx, 1));
  });
}
