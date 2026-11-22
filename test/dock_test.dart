import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Interaction-correctness tests for the rebuilt dock: hit geometry and
/// visual geometry share one source, drags follow the finger directly,
/// releases commit the right cell, cancels never commit, second pointers
/// are ignored, and the shell page always matches the dock selection.
///
/// NOTE on the shell tests: the own Dock draws each glyph once in
/// its row at rest. The lens content (a second copy of the selected
/// glyph) exists only while lift > 0, and by the time each shell tap
/// lands the previous lift has dropped (settle + 250 ms lift-out are
/// done within the 12 x 100 ms pumps), so `find.byIcon` matches one
/// widget and no `.first` is needed. If a future change keeps the
/// lens lifted across taps, these taps will fail with "found
/// multiple" — that is the signal, not a flake to paper over.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Animations only advance one frame per pump, so long settle waits
  // must be stepped — a single pump(900ms) delivers a single frame in
  // which the animation merely starts.
  Future<void> settle(WidgetTester tester, [int ms = 900]) async {
    var left = ms;
    while (left > 0) {
      final step = left >= 50 ? 50 : left;
      await tester.pump(Duration(milliseconds: step));
      left -= step;
    }
  }

  const items = [
    DockItem(Icons.calendar_month_outlined, '重要日'),
    DockItem(Icons.timer_outlined, '番茄钟'),
    DockItem(Icons.auto_stories_outlined, '学习计划'),
    DockItem(Icons.event_note_outlined, '日程'),
  ];

  late ValueNotifier<int> selected;
  late List<int> calls;

  Widget harness() {
    selected = ValueNotifier<int>(0);
    calls = [];
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            const Spacer(),
            ValueListenableBuilder<int>(
              valueListenable: selected,
              builder: (context, v, child) => Text('sel=$v'),
            ),
            NavigationDock(
              items: items,
              selectedIndex: selected.value,
              onSelect: (i) {
                calls.add(i);
                selected.value = i;
              },
              glassLevel: XushiGlassLevel.none,
              floating: false,
            ),
          ],
        ),
      ),
    );
  }

  Rect dockRect(WidgetTester tester) =>
      tester.getRect(find.byType(NavigationDock));
  Offset cellCenter(WidgetTester tester, int i) {
    final r = dockRect(tester);
    return Offset(r.left + (i + 0.5) * r.width / 4, r.center.dy);
  }

  Future<void> pumpDock(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 220);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(harness());
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('tap at each cell center selects exactly that item',
      (tester) async {
    await pumpDock(tester);
    for (var i = 0; i < 4; i++) {
      calls.clear();
      await tester.tapAt(cellCenter(tester, i));
      await tester.pump(const Duration(milliseconds: 30));
      expect(selected.value, i, reason: 'tap at center of cell $i');
      if (i != 0) expect(calls, [i]);
    }
  });

  testWidgets('tap near a cell border lands in the touched cell',
      (tester) async {
    await pumpDock(tester);
    final r = dockRect(tester);
    final cellW = r.width / 4;
    // 1 px inside cell 0's right edge -> cell 0 (already selected: no call)
    await tester.tapAt(Offset(r.left + cellW - 1, r.center.dy));
    await tester.pump(const Duration(milliseconds: 30));
    expect(selected.value, 0);
    // 1 px past the border -> cell 1
    await tester.tapAt(Offset(r.left + cellW + 1, r.center.dy));
    await tester.pump(const Duration(milliseconds: 30));
    expect(selected.value, 1);
  });

  testWidgets('drag: lens center follows the finger exactly, release '
      'commits the nearest cell', (tester) async {
    await pumpDock(tester);
    final g = await tester.startGesture(cellCenter(tester, 0));
    final target = Offset(cellCenter(tester, 2).dx + 20, dockRect(tester).center.dy);
    await g.moveTo(target);
    await tester.pump();
    final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
    expect((lens.center.dx - target.dx).abs(), lessThan(3),
        reason: 'lens must sit under the finger with no chase lag');
    await g.up();
    await settle(tester, 700);
    expect(selected.value, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fast back-and-forth drag ends on the final cell, no desync',
      (tester) async {
    await pumpDock(tester);
    final g = await tester.startGesture(cellCenter(tester, 0));
    await g.moveTo(cellCenter(tester, 3));
    await tester.pump();
    await g.moveTo(cellCenter(tester, 1));
    await tester.pump();
    await g.moveTo(cellCenter(tester, 3));
    await tester.pump();
    await g.moveTo(cellCenter(tester, 1));
    await tester.pump();
    await g.up();
    await settle(tester, 700);
    expect(selected.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel never commits and the lens returns to the selection',
      (tester) async {
    await pumpDock(tester);
    final g = await tester.startGesture(cellCenter(tester, 0));
    await g.moveTo(cellCenter(tester, 3));
    await tester.pump();
    await g.cancel();
    await settle(tester, 900);
    expect(selected.value, 0);
    expect(calls, isEmpty);
    final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
    expect((lens.center.dx - cellCenter(tester, 0).dx).abs(), lessThan(4));
  });

  testWidgets('a second pointer cannot hijack the gesture', (tester) async {
    await pumpDock(tester);
    final g1 = await tester.startGesture(cellCenter(tester, 0));
    final g2 = await tester.startGesture(cellCenter(tester, 3));
    await g2.moveTo(cellCenter(tester, 3));
    await tester.pump();
    await g2.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(selected.value, 0, reason: 'second pointer must be ignored');
    await g1.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(selected.value, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('press feedback is immediate: touched glyph scales before '
      'any move', (tester) async {
    await pumpDock(tester);
    double glyphScale() {
      final t = tester.widget<Transform>(
        find
            .ancestor(
              of: find.byIcon(Icons.event_note_outlined),
              matching: find.byType(Transform),
            )
            .first,
      );
      return t.transform.storage[0];
    }

    expect(glyphScale(), 1.0);
    final g = await tester.startGesture(cellCenter(tester, 3));
    await settle(tester, 200); // press-in done
    expect(glyphScale(), greaterThan(1.0),
        reason: 'pressed glyph must visibly respond in the press frame');
    await g.cancel();
    await settle(tester, 400);
  });

  testWidgets('shell: dock selection and page content stay in sync',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const XushiLabApp());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('新年'), findsWidgets);
    // Tap the schedule dock item by its icon.
    await tester.tap(find.byIcon(Icons.event_note_outlined));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('这一天没有日程'), findsOneWidget);
    expect(find.text('新年'), findsNothing);
    // And back to days via the dock.
    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('新年'), findsWidgets);
  });

  _statePreservationTests();
}

void _statePreservationTests() {
  testWidgets('tab switch preserves the focus page scroll position',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const XushiLabApp());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byIcon(Icons.timer_outlined));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    expect(scrollable, findsWidgets);
    await tester.drag(scrollable.first, const Offset(0, -240));
    await tester.pump(const Duration(milliseconds: 300));
    final offsetBefore =
        tester.state<ScrollableState>(scrollable.first).position.pixels;
    expect(offsetBefore, greaterThan(0));
    await tester.tap(find.byIcon(Icons.event_note_outlined));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.tap(find.byIcon(Icons.timer_outlined));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final offsetAfter =
        tester.state<ScrollableState>(scrollable.first).position.pixels;
    expect(offsetAfter, closeTo(offsetBefore, 1),
        reason: 'page state must survive tab switches');
  });
}

