import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/ui/snap_sheet.dart';

/// Physical sheet tests: detent settle, and the grow-first / drain-first
/// scroll arbitration between the sheet and its content.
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

  late ScrollController captured;
  late bool closed;

  Widget harness() {
    closed = false;
    return MaterialApp(
      home: Scaffold(
        body: Stack(
          children: [
            SnapSheet(
              detents: const [0.4, 0.85],
              onClosed: () => closed = true,
              builder: (context, scroll) {
                captured = scroll;
                return ListView.builder(
                  controller: scroll,
                  // Same contract as the app's sheet content: the sheet
                  // owns scrolling (grow/drain arbitration via jumpTo);
                  // the content itself never scrolls on its own.
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 40,
                  itemBuilder: (_, i) => SizedBox(
                    height: 40,
                    child: Text('row $i'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // The SnapSheet widget itself spans its parent; the visible sheet
  // surface is the DecoratedBox inside it.
  Rect sheetRect(WidgetTester tester) => tester.getRect(find
      .descendant(
          of: find.byType(SnapSheet), matching: find.byType(DecoratedBox))
      .first);
  double sheetHeight(WidgetTester tester) => sheetRect(tester).height;

  testWidgets('opens at the first detent', (tester) async {
    await tester.pumpWidget(harness());
    await settle(tester, 900);
    // Default test surface is 800x600; available height is 600.
    expect(sheetHeight(tester), closeTo(0.4 * 600, 8));
  });

  testWidgets('drag up past the midpoint settles at the top detent',
      (tester) async {
    await tester.pumpWidget(harness());
    await settle(tester, 900);
    final top = sheetRect(tester).topLeft;
    await tester.timedDragFrom(
      Offset(400, top.dy + 9),
      const Offset(0, -200),
      const Duration(milliseconds: 500),
    );
    await settle(tester, 900);
    expect(sheetHeight(tester), closeTo(0.85 * 600, 10));
  });

  testWidgets('arbitration: upward drag grows the sheet before the '
      'content scrolls', (tester) async {
    await tester.pumpWidget(harness());
    await settle(tester, 900);
    final top = sheetRect(tester).topLeft;
    // Start on the content, drag up: sheet can still grow, so the list
    // must not scroll at all during the gesture.
    final g = await tester.startGesture(Offset(400, top.dy + 120));
    await g.moveBy(const Offset(0, -100));
    await tester.pump();
    expect(captured.offset, 0,
        reason: 'sheet absorbs upward drag until it reaches max extent');
    await g.up();
    await settle(tester, 900);
  });

  testWidgets('at the top detent, upward drag scrolls the content',
      (tester) async {
    await tester.pumpWidget(harness());
    await settle(tester, 900);
    var top = sheetRect(tester).topLeft;
    await tester.timedDragFrom(
      Offset(400, top.dy + 9),
      const Offset(0, -200),
      const Duration(milliseconds: 500),
    );
    await settle(tester, 900);
    expect(sheetHeight(tester), closeTo(0.85 * 600, 10));
    top = sheetRect(tester).topLeft;
    final g = await tester.startGesture(Offset(400, top.dy + 150));
    await g.moveBy(const Offset(0, -120));
    await tester.pump();
    expect(captured.offset, greaterThan(0),
        reason: 'with the sheet maxed, leftover drag must scroll content');
    await g.up();
    await settle(tester, 400);
  });

  testWidgets('drag down past the midpoint settles at the lower detent',
      (tester) async {
    await tester.pumpWidget(harness());
    await settle(tester, 900);
    var top = sheetRect(tester).topLeft;
    await tester.timedDragFrom(
      Offset(400, top.dy + 9),
      const Offset(0, -200),
      const Duration(milliseconds: 500),
    );
    await settle(tester, 900);
    top = sheetRect(tester).topLeft;
    await tester.timedDragFrom(
      Offset(400, top.dy + 9),
      const Offset(0, 200),
      const Duration(milliseconds: 500),
    );
    await settle(tester, 900);
    expect(sheetHeight(tester), closeTo(0.4 * 600, 10));
    expect(closed, isFalse);
  });
}
