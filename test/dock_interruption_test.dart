import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.calendar_month, 'Days'),
  DockItem(Icons.timer, 'Focus'),
  DockItem(Icons.school, 'Study'),
  DockItem(Icons.event, 'Schedule'),
];

Future<(ValueNotifier<int>, List<int>)> _mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(500, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final selected = ValueNotifier(0);
  final calls = <int>[];
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selected.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 20, top: 100),
          child: SizedBox(
            width: 400,
            child: ValueListenableBuilder<int>(
              valueListenable: selected,
              builder: (context, value, _) => NavigationDock(
                items: _items,
                selectedIndex: value,
                onSelect: (index) {
                  calls.add(index);
                  selected.value = index;
                },
                glassLevel: XushiGlassLevel.none,
                floating: false,
              ),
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
  final rect = tester.getRect(find.byType(NavigationDock));
  return Offset(rect.left + x, rect.center.dy);
}

double _lens(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('dock-lens'))).center.dx;

void main() {
  testWidgets('press interrupts an in-flight settle without a position jump',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_point(tester, 350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final before = _lens(tester);
    expect(before, greaterThan(_point(tester, 50).dx));
    expect(before, lessThan(_point(tester, 350).dx));
    final gesture = await tester.startGesture(_point(tester, 250));
    await tester.pump();
    expect(_lens(tester), closeTo(before, 0.01));
    await tester.pump(const Duration(milliseconds: 80));
    expect(_lens(tester), closeTo(before, 0.01));
    await gesture.moveTo(_point(tester, 150));
    await tester.pump();
    expect(_lens(tester), closeTo(_point(tester, 150).dx, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected.value, 1);
    expect(calls, [3, 1]);
    expect(_lens(tester), closeTo(_point(tester, 150).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid taps and a drag settle on the last selection',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_point(tester, 350));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tapAt(_point(tester, 150));
    await tester.pump(const Duration(milliseconds: 20));
    final gesture = await tester.startGesture(_point(tester, 150));
    await gesture.moveTo(_point(tester, 250));
    await tester.pump();
    expect(_lens(tester), closeTo(_point(tester, 250).dx, 0.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, [3, 1, 2]);
    expect(selected.value, 2);
    expect(_lens(tester), closeTo(_point(tester, 250).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('external selection during a gesture wins after cancellation',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    final gesture = await tester.startGesture(_point(tester, 50));
    await gesture.moveTo(_point(tester, 150));
    await tester.pump();
    selected.value = 3;
    await tester.pump();
    expect(_lens(tester), closeTo(_point(tester, 150).dx, 0.01));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(selected.value, 3);
    expect(_lens(tester), closeTo(_point(tester, 350).dx, 1));
    expect(tester.takeException(), isNull);
  });
}
