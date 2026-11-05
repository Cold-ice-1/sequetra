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

Future<(ValueNotifier<int>, List<int>)> _mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(500, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final selection = ValueNotifier(0);
  final calls = <int>[];
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selection.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 400,
          child: ValueListenableBuilder<int>(
            valueListenable: selection,
            builder: (context, index, _) => NavigationDock(
              items: _items,
              selectedIndex: index,
              onSelect: calls.add,
              glassLevel: XushiGlassLevel.none,
              floating: false,
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return (selection, calls);
}

Offset _point(WidgetTester tester, double x) {
  final rect = tester.getRect(find.byType(NavigationDock));
  return Offset(rect.left + x, rect.center.dy);
}

double _center(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('dock-lens'))).center.dx;

void main() {
  testWidgets('delayed parent acknowledgment preserves a continuous settle',
      (tester) async {
    final (selection, calls) = await _mount(tester);
    await tester.tapAt(_point(tester, 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    final beforeAck = _center(tester);
    selection.value = 3;
    await tester.pump();
    expect(_center(tester), closeTo(beforeAck, .01));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_center(tester), greaterThan(beforeAck));
    expect(_center(tester), lessThan(_point(tester, 350).dx + 20));
    await tester.pumpAndSettle();
    expect(calls, [3]);
    expect(_center(tester), closeTo(_point(tester, 350).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('external retarget interrupts without jumping to the new tab',
      (tester) async {
    final (selection, calls) = await _mount(tester);
    await tester.tapAt(_point(tester, 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    selection.value = 3;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    final beforeRetarget = _center(tester);
    selection.value = 1;
    await tester.pump();
    expect(_center(tester), closeTo(beforeRetarget, .01));
    await tester.pumpAndSettle();
    expect(selection.value, 1);
    expect(calls, [3]);
    expect(_center(tester), closeTo(_point(tester, 150).dx, 1));
    expect(tester.takeException(), isNull);
  });

  for (final step in [8, 11, 16]) {
    testWidgets(
        'same-target acknowledgment stays continuous at ${step}ms steps',
        (tester) async {
      final (selection, calls) = await _mount(tester);
      await tester.tapAt(_point(tester, 350));
      await tester.pump();
      await tester.pump(Duration(milliseconds: step * 2));
      final before = _center(tester);
      selection.value = 3;
      await tester.pump();
      expect(_center(tester), closeTo(before, .01));
      await tester.pump(Duration(milliseconds: step));
      final after = _center(tester);
      expect(after, greaterThan(before));
      expect(after, lessThan(_point(tester, 350).dx));
      await tester.pumpAndSettle();
      expect(calls, [3]);
      expect(_center(tester), closeTo(_point(tester, 350).dx, 1));
      expect(tester.takeException(), isNull);
    });
  }
}
