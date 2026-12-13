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

Future<(ValueNotifier<int>, ValueNotifier<XushiTabAnimation>)> _mount(
    WidgetTester tester,
    {XushiTabAnimation initial = XushiTabAnimation.slide}) async {
  tester.view.physicalSize = const Size(400, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final selection = ValueNotifier<int>(0);
  final mode = ValueNotifier<XushiTabAnimation>(initial);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selection.dispose();
    mode.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: AnimatedBuilder(
        animation: Listenable.merge([selection, mode]),
        builder: (context, _) => Column(children: [
          Expanded(
            child: XushiTabView(
              index: selection.value,
              animation: mode.value,
              children: List.generate(
                  4,
                  (i) =>
                      Center(child: Text('Page $i', key: ValueKey('page-$i')))),
            ),
          ),
          NavigationDock(
            items: _items,
            selectedIndex: selection.value,
            onSelect: (i) => selection.value = i,
            glassLevel: XushiGlassLevel.none,
            floating: false,
          ),
        ]),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return (selection, mode);
}

Offset _cell(WidgetTester tester, int i) {
  final r = tester.getRect(find.byType(NavigationDock));
  return Offset(r.left + (i + .5) * r.width / 4, r.center.dy);
}

double _page(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!;

void main() {
  testWidgets('returning to slide after selection in fade keeps selected page',
      (tester) async {
    final (selection, mode) = await _mount(tester);
    mode.value = XushiTabAnimation.fade;
    await tester.pumpAndSettle();
    await tester.tapAt(_cell(tester, 3));
    await tester.pumpAndSettle();
    expect(selection.value, 3);
    expect(find.byKey(const ValueKey('page-3')), findsOneWidget);
    mode.value = XushiTabAnimation.slide;
    await tester.pump();
    expect(_page(tester), closeTo(3, .001));
    expect(tester.getCenter(find.byKey(const ValueKey('page-3'))).dx,
        closeTo(tester.getCenter(find.byType(PageView)).dx, 1));
    await tester.tapAt(_cell(tester, 1));
    await tester.pumpAndSettle();
    expect(selection.value, 1);
    expect(_page(tester), closeTo(1, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('repeated mode changes restore each latest selection immediately',
      (tester) async {
    final (selection, mode) = await _mount(tester);
    for (final index in [2, 1, 3, 0]) {
      mode.value = XushiTabAnimation.fade;
      await tester.pumpAndSettle();
      await tester.tapAt(_cell(tester, index));
      await tester.pumpAndSettle();
      expect(selection.value, index);
      mode.value = XushiTabAnimation.slide;
      await tester.pump();
      expect(_page(tester), closeTo(index, .001));
      await tester.pumpAndSettle();
      expect(_page(tester), closeTo(index, .001));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('mode change during a slide abandons its old destination',
      (tester) async {
    final (selection, mode) = await _mount(tester);
    await tester.tapAt(_cell(tester, 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 15));
    expect(_page(tester), greaterThan(0));
    expect(_page(tester), lessThan(3));
    mode.value = XushiTabAnimation.fade;
    await tester.pump();
    await tester.tapAt(_cell(tester, 1));
    await tester.pump();
    mode.value = XushiTabAnimation.slide;
    await tester.pump();
    expect(selection.value, 1);
    expect(_page(tester), closeTo(1, .001));
    await tester.pumpAndSettle();
    expect(_page(tester), closeTo(1, .001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing mode and selection together uses the new selection',
      (tester) async {
    final (selection, mode) =
        await _mount(tester, initial: XushiTabAnimation.fade);
    selection.value = 2;
    mode.value = XushiTabAnimation.slide;
    await tester.pump();
    expect(_page(tester), closeTo(2, .001));
    expect(tester.takeException(), isNull);
  });
}
