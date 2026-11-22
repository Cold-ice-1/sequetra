import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

void main() {
  for (final level in XushiGlassLevel.values) {
    for (final floating in [false, true]) {
      testWidgets(
          'one accessible action per dock item, $level, floating=$floating',
          (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final selected = ValueNotifier(1);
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
                    selected.value = i;
                  },
                  glassLevel: level,
                  floating: floating,
                ),
              ),
            ))),
          ));
          await tester.pumpAndSettle();
          SemanticsOwner owner() => tester
              .renderObject<RenderObject>(find.byType(NavigationDock))
              .owner!
              .semanticsOwner!;
          List<SemanticsNode> nodes() {
            final result = <SemanticsNode>[];
            void collect(SemanticsNode node) {
              result.add(node);
              node.visitChildren((child) {
                collect(child);
                return true;
              });
            }

            collect(owner().rootSemanticsNode!);
            return result;
          }

          SemanticsNode checkItem(int index) {
            final label = _items[index].label;
            final matches = nodes()
                .where((n) => n.label.split('\n').contains(label))
                .toList();
            expect(matches, hasLength(1), reason: '$label must have one node');
            final node = matches.single;
            expect(node.label, label, reason: '$label must be spoken once');
            final data = node.getSemanticsData();
            expect(data.flagsCollection.isButton, isTrue);
            expect(
                data.flagsCollection.isSelected,
                index == selected.value
                    ? ui.Tristate.isTrue
                    : ui.Tristate.isFalse);
            expect(data.hasAction(SemanticsAction.tap), isTrue);
            return node;
          }

          for (var i = 0; i < _items.length; i++) {
            checkItem(i);
          }
          final target = checkItem(2);
          owner().performAction(target.id, SemanticsAction.tap);
          await tester.pump();
          expect(calls, [2]);
          for (var i = 0; i < _items.length; i++) {
            checkItem(i);
          }
          final dock = tester.getRect(find.byType(NavigationDock));
          final gesture = await tester
              .startGesture(Offset(dock.left + 250, dock.center.dy));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          await gesture.moveTo(Offset(dock.left + 150, dock.center.dy));
          await tester.pump();
          for (var i = 0; i < _items.length; i++) {
            checkItem(i);
          }
          await gesture.cancel();
          await tester.pumpAndSettle();
          if (level == XushiGlassLevel.none) {
            // Plain bar: cancel never commits.
            expect(calls, [2]);
          } else {
            // Library bar: a cancelled drag settles on the nearest tab
            // (the drag ended over cell 1), so the cancel commits 1.
            // This is the library's documented drag-cancel behaviour,
            // not the plain bar's never-commit rule.
            expect(calls, [2, 1]);
            expect(selected.value, 1);
          }
          expect(tester.takeException(), isNull);
        } finally {
          handle.dispose();
        }
      });
    }
  }
}

