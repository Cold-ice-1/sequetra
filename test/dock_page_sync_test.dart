import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';
import 'package:xushi/ui/tab_view.dart';

const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

Future<(ValueNotifier<int>, List<int>)> _mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final selection = ValueNotifier<int>(0);
  final calls = <int>[];
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selection.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ValueListenableBuilder<int>(
        valueListenable: selection,
        builder: (context, index, _) => Column(children: [
          Expanded(
            child: XushiTabView(
              index: index,
              animation: XushiTabAnimation.slide,
              children: List.generate(
                  4, (i) => Center(child: Text('Page $i', key: ValueKey(i)))),
            ),
          ),
          NavigationDock(
            items: _items,
            selectedIndex: index,
            onSelect: (i) {
              calls.add(i);
              selection.value = i;
            },
            glassLevel: XushiGlassLevel.none,
            floating: false,
          ),
        ]),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return (selection, calls);
}

Offset _cell(WidgetTester tester, int i) {
  final rect = tester.getRect(find.byType(NavigationDock));
  return Offset(rect.left + (i + .5) * rect.width / 4, rect.center.dy);
}

double _page(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!;

void main() {
  testWidgets('returning to the starting tab interrupts the outgoing page',
      (tester) async {
    final (selection, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 15));
    expect(_page(tester), greaterThan(0));
    expect(_page(tester), lessThan(0.5));
    await tester.tapAt(_cell(tester, 0));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(calls, [3, 0]);
    expect(selection.value, 0);
    expect(_page(tester), closeTo(0, 0.001));
    expect(tester.getCenter(find.byKey(const ValueKey(0))).dx,
        closeTo(tester.getCenter(find.byType(PageView)).dx, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning to the last tab cancels an early reverse transition',
      (tester) async {
    final (selection, calls) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    await tester.pumpAndSettle();
    expect(_page(tester), closeTo(3, .001));
    await tester.tapAt(_cell(tester, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 15));
    expect(_page(tester), greaterThan(2.5));
    expect(_page(tester), lessThan(3));
    await tester.tapAt(_cell(tester, 3));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(calls, [3, 0, 3]);
    expect(selection.value, 3);
    expect(_page(tester), closeTo(3, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('several quick choices finish on the latest page and dock item',
      (tester) async {
    final (selection, calls) = await _mount(tester);
    for (final i in [3, 1, 2]) {
      await tester.tapAt(_cell(tester, i));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 15));
    }
    await tester.pumpAndSettle();
    expect(calls, [3, 1, 2]);
    expect(selection.value, 2);
    expect(_page(tester), closeTo(2, .001));
    final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
    expect(lens.center.dx, closeTo(_cell(tester, 2).dx, 1));
    expect(tester.takeException(), isNull);
  });
}
