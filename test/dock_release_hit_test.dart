import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.calendar_month_outlined, '重要日'),
  DockItem(Icons.timer_outlined, '番茄钟'),
  DockItem(Icons.auto_stories_outlined, '学习计划'),
  DockItem(Icons.event_note_outlined, '日程'),
];

Future<(ValueNotifier<int>, ValueNotifier<double>, List<int>)> _mount(
    WidgetTester tester,
    {bool floating = false,
    double dpr = 1}) async {
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = Size(500 * dpr, 300 * dpr);
  addTearDown(tester.view.reset);
  final selected = ValueNotifier(0);
  final width = ValueNotifier(400.0);
  final calls = <int>[];
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    selected.dispose();
    width.dispose();
  });
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 20, top: 100),
          child: AnimatedBuilder(
            animation: Listenable.merge([selected, width]),
            builder: (context, _) => SizedBox(
              width: width.value,
              child: NavigationDock(
                items: _items,
                selectedIndex: selected.value,
                onSelect: (index) {
                  calls.add(index);
                  selected.value = index;
                },
                glassLevel: XushiGlassLevel.none,
                floating: floating,
              ),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return (selected, width, calls);
}

Offset _point(WidgetTester tester, double dx) {
  final rect = tester.getRect(find.byType(NavigationDock));
  return Offset(rect.left + dx, rect.center.dy);
}

Future<void> _dragTo(WidgetTester tester, double dx) async {
  await tester.sendEventToBinding(
      PointerDownEvent(pointer: 1, position: _point(tester, 50)));
  await tester.sendEventToBinding(PointerMoveEvent(
      pointer: 1,
      position: _point(tester, dx),
      delta: Offset(dx - 50, 0),
      timeStamp: const Duration(milliseconds: 100)));
  await tester.pump();
}

Future<void> _up(WidgetTester tester, double dx, {int pointer = 1}) =>
    tester.sendEventToBinding(PointerUpEvent(
        pointer: pointer,
        position: _point(tester, dx),
        timeStamp: const Duration(milliseconds: 110)));

void _expectSelection(
    WidgetTester tester, ValueNotifier<int> selected, int index) {
  expect(selected.value, index);
  final dock = find.byType(NavigationDock);
  expect(tester.widget<NavigationDock>(dock).selectedIndex, index);
  final rect = tester.getRect(dock);
  final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
  expect(lens.center.dx,
      closeTo(rect.left + (index + 0.5) * rect.width / _items.length, 1));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('drag commits the actual up position instead of the last move',
      (tester) async {
    final (selected, _, calls) = await _mount(tester);
    await _dragTo(tester, 199);
    await _up(tester, 201);
    await tester.pumpAndSettle();
    expect(calls, [2]);
    _expectSelection(tester, selected, 2);
  });

  testWidgets('release can cross the last move boundary in reverse',
      (tester) async {
    final (selected, _, calls) = await _mount(tester);
    await _dragTo(tester, 201);
    await _up(tester, 199);
    await tester.pumpAndSettle();
    expect(calls, [1]);
    _expectSelection(tester, selected, 1);
  });

  testWidgets('exact release boundaries and both outside edges use cell hits',
      (tester) async {
    final (selected, _, calls) = await _mount(tester);
    for (final (move, up, index) in [
      (99.0, 100.0, 1),
      (199.0, 200.0, 2),
      (299.0, 300.0, 3),
      (101.0, -30.0, 0),
      (299.0, 430.0, 3),
    ]) {
      calls.clear();
      await _dragTo(tester, move);
      await _up(tester, up);
      await tester.pumpAndSettle();
      expect(calls, [index]);
      _expectSelection(tester, selected, index);
    }
  });

  testWidgets('offset docks use logical local release coordinates at DPR 3',
      (tester) async {
    for (final floating in [false, true]) {
      final (selected, _, calls) =
          await _mount(tester, floating: floating, dpr: 3);
      expect(tester.getTopLeft(find.byType(NavigationDock)),
          const Offset(20, 100));
      await _dragTo(tester, 201);
      await _up(tester, 199);
      await tester.pumpAndSettle();
      expect(calls, [1], reason: 'floating=$floating');
      _expectSelection(tester, selected, 1);
    }
  });

  testWidgets('release uses the current width after a fixed-left resize',
      (tester) async {
    final (selected, width, calls) = await _mount(tester);
    await _dragTo(tester, 199);
    width.value = 300;
    await tester.pump();
    final rect = tester.getRect(find.byType(NavigationDock));
    expect(rect.left, 20);
    expect(rect.width, 300);
    expect(calls, isEmpty);
    await _up(tester, 260);
    await tester.pumpAndSettle();
    expect(calls, [3]);
    _expectSelection(tester, selected, 3);
  });

  testWidgets('only the owner releases and owner cancel never commits',
      (tester) async {
    final (selected, _, calls) = await _mount(tester);
    await _dragTo(tester, 199);
    await tester.sendEventToBinding(
        PointerDownEvent(pointer: 2, position: _point(tester, 350)));
    await _up(tester, 350, pointer: 2);
    await tester.sendEventToBinding(
        PointerDownEvent(pointer: 3, position: _point(tester, 350)));
    await tester.sendEventToBinding(
        PointerCancelEvent(pointer: 3, position: _point(tester, 350)));
    await tester.pump();
    expect(calls, isEmpty);
    expect(selected.value, 0);
    final lens = tester.getRect(find.byKey(const ValueKey('dock-lens')));
    expect(lens.center.dx, closeTo(_point(tester, 199).dx, 1));
    await _up(tester, 201);
    await tester.pumpAndSettle();
    expect(calls, [2]);
    _expectSelection(tester, selected, 2);

    calls.clear();
    await _dragTo(tester, 350);
    await tester.sendEventToBinding(
        PointerCancelEvent(pointer: 1, position: _point(tester, 350)));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    _expectSelection(tester, selected, 2);
  });

  testWidgets('only a changed selection emits a callback and selection click',
      (tester) async {
    final (selected, _, calls) = await _mount(tester);
    final clicks = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') clicks.add(call.arguments);
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _dragTo(tester, 199);
    await _up(tester, 50);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(clicks, isEmpty);
    _expectSelection(tester, selected, 0);

    for (final (move, up) in [(199.0, 201.0), (301.0, 250.0)]) {
      await _dragTo(tester, move);
      await _up(tester, up);
      await tester.pumpAndSettle();
      expect(calls, [2]);
      expect(clicks, ['HapticFeedbackType.selectionClick']);
      _expectSelection(tester, selected, 2);
    }
  });
}
