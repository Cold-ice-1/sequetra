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
  await tester.pumpWidget(
    MaterialApp(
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
                  floating: true,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (selected, calls);
}

Rect _dock(WidgetTester tester) =>
    tester.getRect(find.byType(NavigationDock));
Rect _lens(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('dock-lens')));
Offset _cell(WidgetTester tester, int i) =>
    tester.getRect(find.byKey(ValueKey('dock-item-$i'))).center;

void main() {
  testWidgets('double tap on another tab commits once and settles centred',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 2));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(_cell(tester, 2));
    await tester.pumpAndSettle();
    expect(selected.value, 2);
    expect(calls, [2], reason: 'second tap on the committed tab is a no-op');
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 2).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('double tap on the current tab does not move or recommit',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    final rest = _lens(tester);
    await tester.tapAt(_cell(tester, 0));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(_cell(tester, 0));
    await tester.pumpAndSettle();
    expect(selected.value, 0);
    expect(calls, isEmpty);
    expect(_lens(tester).center.dx, closeTo(rest.center.dx, 1));
    expect(_lens(tester).width, closeTo(rest.width, 1));
  });

  testWidgets('rapid alternating taps converge on the last tap',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    for (final i in [3, 1, 3, 1, 2]) {
      await tester.tapAt(_cell(tester, i));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    expect(selected.value, 2);
    expect(calls.last, 2);
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 2).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('lens deformation fully relaxes after a fast drag',
      (tester) async {
    final (selected, _) = await _mount(tester);
    final restWidth = _lens(tester).width;
    final g = await tester.startGesture(_cell(tester, 0));
    // Several fast moves so the jelly stretch engages.
    for (var x = 80.0; x <= 240; x += 40) {
      await g.moveTo(Offset(_dock(tester).left + x, _dock(tester).center.dy));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(selected.value, 2);
    // Selected cell width is the same for every index, so the resting
    // lens width must return to the pre-drag resting width.
    expect(_lens(tester).width, closeTo(restWidth, 1.5),
        reason: 'jelly stretch must not persist after settle');
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 2).dx, 1));
  });

  testWidgets('tap during settle then double tap still converges',
      (tester) async {
    final (selected, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(_cell(tester, 1));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(_cell(tester, 1));
    await tester.pumpAndSettle();
    expect(selected.value, 1);
    expect(calls, [3, 1]);
    expect(_lens(tester).center.dx, closeTo(_cell(tester, 1).dx, 1));
    expect(tester.takeException(), isNull);
  });
}
