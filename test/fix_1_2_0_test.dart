import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/ui/snap_sheet.dart';

/// 1.2.0 regressions: forgetting-curve scheduling, old-JSON
/// compatibility, and pull-down-to-dismiss on both sheet kinds.
void main() {
  group('ReviewPlan', () {
    final day0 = DateTime(2026, 12, 13);

    test('starts due tomorrow at stage 0', () {
      final plan = ReviewPlan.start(day0);
      expect(plan.stage, 0);
      expect(plan.nextDue, DateTime(2026, 12, 14));
      expect(plan.isDue(day0), isFalse);
      expect(plan.isDue(DateTime(2026, 12, 14)), isTrue);
    });

    test('remembered advances 1/2/4/7/15/30 then consolidates', () {
      final plan = ReviewPlan.start(day0);
      var today = DateTime(2026, 12, 14);
      final expectedGaps = [2, 4, 7, 15, 30];
      for (final gap in expectedGaps) {
        plan.markRemembered(today);
        expect(plan.nextDue.difference(today).inDays, gap);
        today = plan.nextDue;
      }
      expect(plan.stage, 5);
      plan.markRemembered(today);
      expect(plan.consolidated, isTrue);
      expect(plan.isDue(today.add(const Duration(days: 365))), isFalse);
      expect(plan.statusLabel(today), '已巩固');
    });

    test('late review anchors on the actual day, no skipped stages', () {
      final plan = ReviewPlan.start(day0);
      final late = DateTime(2026, 12, 25);
      plan.markRemembered(late);
      expect(plan.stage, 1);
      expect(plan.nextDue, DateTime(2026, 12, 27));
    });

    test('forgotten drops one stage, never below zero, due tomorrow', () {
      final plan = ReviewPlan.start(day0);
      plan.markForgotten(DateTime(2026, 12, 14));
      expect(plan.stage, 0);
      expect(plan.lapses, 1);
      expect(plan.nextDue, DateTime(2026, 12, 15));
      plan.markRemembered(DateTime(2026, 12, 15));
      plan.markRemembered(DateTime(2026, 12, 17));
      expect(plan.stage, 2);
      plan.markForgotten(DateTime(2026, 12, 21));
      expect(plan.stage, 1);
      expect(plan.nextDue, DateTime(2026, 12, 22));
    });

    test('snooze pushes a day, capped at three', () {
      final plan = ReviewPlan.start(day0);
      final due = DateTime(2026, 12, 14);
      expect(plan.snooze(due), isTrue);
      expect(plan.nextDue, DateTime(2026, 12, 15));
      expect(plan.snooze(DateTime(2026, 12, 15)), isTrue);
      expect(plan.snooze(DateTime(2026, 12, 16)), isTrue);
      expect(plan.snooze(DateTime(2026, 12, 17)), isFalse);
      plan.markRemembered(DateTime(2026, 12, 17));
      expect(plan.snoozes, 0);
    });

    test('cross-month scheduling', () {
      final plan = ReviewPlan.start(DateTime(2026, 12, 31));
      expect(plan.nextDue, DateTime(2027, 1, 1));
    });
  });

  group('StudyTask JSON', () {
    test('old JSON without kind/content/review/createdAt decodes', () {
      final task = StudyTask.fromJson({
        'id': 'a',
        'title': '旧任务',
        'done': false,
        'due': null,
        'repeatLabel': null,
        'subtasks': <dynamic>[],
      });
      expect(task.kind, StudyKind.task);
      expect(task.content, isNull);
      expect(task.review, isNull);
      expect(task.createdAt.millisecondsSinceEpoch, 0);
    });

    test('words entry with review round-trips', () {
      final task = StudyTask(
        title: 'Day 1 单词',
        kind: StudyKind.words,
        content: 'abandon - 放弃',
        review: ReviewPlan.start(DateTime(2026, 12, 13)),
        createdAt: DateTime(2026, 12, 13, 9),
      );
      final decoded = StudyTask.fromJson(
        jsonDecode(jsonEncode(task.toJson())) as Map<String, dynamic>,
      );
      expect(decoded.kind, StudyKind.words);
      expect(decoded.content, 'abandon - 放弃');
      expect(decoded.review!.nextDue, DateTime(2026, 12, 14));
      expect(decoded.createdAt, DateTime(2026, 12, 13, 9));
    });
  });

  testWidgets('editor sheet: pull down from content dismisses', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showEditorSheet<void>(
                  context,
                  const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('编辑任务'),
                      SizedBox(height: 120),
                      Text('内容区'),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    await tester.timedDragFrom(
      tester.getCenter(find.text('内容区')),
      const Offset(0, 180),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsNothing);
  });

  testWidgets('snap sheet: moderate pull down dismisses', (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              SnapSheet(
                detents: const [0.55, 0.92],
                onClosed: () => closed = true,
                builder: (context, scroll) => ListView(
                  controller: scroll,
                  physics: const NeverScrollableScrollPhysics(),
                  children: const [SizedBox(height: 60, child: Text('表单'))],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    Future<void> settle(int ms) async {
      var left = ms;
      while (left > 0) {
        final step = left >= 50 ? 50 : left;
        await tester.pump(Duration(milliseconds: step));
        left -= step;
      }
    }

    await settle(900);
    final rect = tester.getRect(
      find
          .descendant(
            of: find.byType(SnapSheet),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    // A normal one-thumb pull (~160px), not a full-screen drag.
    await tester.timedDragFrom(
      Offset(400, rect.top + 30),
      const Offset(0, 160),
      const Duration(milliseconds: 500),
    );
    await settle(1200);
    expect(closed, isTrue);
  });
}
