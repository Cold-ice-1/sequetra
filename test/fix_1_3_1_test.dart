import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/backup.dart';
import 'package:xushi/data/lunar.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/page_stack.dart';
import 'package:xushi/ui/snap_sheet.dart';
import 'package:xushi/ui/tab_view.dart';

String _envelope(Map<String, Object?> data) => jsonEncode({
  'app': 'sequetra',
  'kind': 'sequetra-backup',
  'schemaVersion': 1,
  'exportedAt': '2026-12-16T00:00:00.000',
  'appVersion': '1.3.0+33',
  'data': data,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('backup fidelity (1.3.1)', () {
    test('study kind/content/review survive parse', () {
      final parsed = SequetraBackup.parse(
        _envelope({
          'study': [
            {
              'id': 'w1',
              'title': '核心词',
              'done': false,
              'kind': 'words',
              'content': 'abandon - 放弃',
              'review': {
                'stage': 2,
                'learnedAt': '2026-12-10T00:00:00.000',
                'nextDue': '2026-12-17T00:00:00.000',
                'lastReviewedAt': '2026-12-13T00:00:00.000',
                'lapses': 1,
                'snoozes': 0,
              },
              'createdAt': '2026-12-10T08:00:00.000',
              'completedAt': null,
            },
          ],
        }),
      );
      final task = parsed.study.single;
      expect(task.kind, StudyKind.words);
      expect(task.content, 'abandon - 放弃');
      expect(task.review?.stage, 2);
      expect(task.review?.lapses, 1);
      expect(task.createdAt, DateTime(2026, 12, 10, 8));
    });

    test('merge id remap preserves kind/content/review', () async {
      SharedPreferences.setMockInitialValues({
        'seq.study.v1': jsonEncode([
          {'id': 'w1', 'title': '已有'},
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final parsed = SequetraBackup.parse(
        _envelope({
          'study': [
            {
              'id': 'w1',
              'title': '日志',
              'kind': 'journal',
              'content': '今天搞懂了凑微分',
              'review': {
                'stage': 0,
                'learnedAt': '2026-12-15T00:00:00.000',
                'nextDue': '2026-12-16T00:00:00.000',
              },
            },
          ],
        }),
      );
      final result = await SequetraBackup.importBackup(prefs, parsed);
      expect(result.remappedIds, 1);
      final stored = jsonDecode(prefs.getString('seq.study.v1')!) as List;
      final imported = stored.last as Map;
      expect(imported['kind'], 'journal');
      expect(imported['content'], '今天搞懂了凑微分');
      expect((imported['review'] as Map)['stage'], 0);
    });

    test('parse rejects crafted records', () {
      final cases = <Map<String, Object?>>[
        {
          'study': [
            {'id': 'a', 'title': '   '},
          ],
        },
        {
          'study': [
            {'id': 'a', 'title': 'x', 'kind': 'bogus'},
          ],
        },
        {
          'schedule': [
            {
              'id': 'e',
              'title': 'x',
              'date': '2026-12-16',
              'startMinutes': 600,
              'endMinutes': 600,
            },
          ],
        },
        {
          'days': [
            {'id': 'd', 'title': 'x', 'date': '2026-02-31'},
          ],
        },
        {
          'focusSettings': {'len': 0, 'short': 5, 'long': 15, 'cycles': 4},
        },
        {
          'theme': {'customColors': List.filled(65, 0xFF007AFF)},
        },
        {
          'theme': {'fontFamily': 'Comic Sans'},
        },
        {
          'study': [
            {
              'id': 'a',
              'title': 'x',
              'subtasks': [
                for (var i = 0; i < 201; i++) {'title': 's$i'},
              ],
            },
          ],
        },
      ];
      for (final data in cases) {
        expect(
          () => SequetraBackup.parse(_envelope(data)),
          throwsA(isA<BackupException>()),
          reason: '$data',
        );
      }
    });
  });

  testWidgets('tab view builds only the visible page at startup', (
    tester,
  ) async {
    final built = <int>[];
    Widget page(int i) => Builder(
      builder: (context) {
        built.add(i);
        return Center(child: Text('page $i'));
      },
    );
    final index = ValueNotifier(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: index,
          builder: (context, value, _) => XushiTabView(
            index: value,
            animation: XushiTabAnimation.slide,
            children: [page(0), page(1), page(2), page(3)],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(built.toSet(), {0});
    index.value = 2;
    await tester.pumpAndSettle();
    expect(find.text('page 2'), findsOneWidget);
    expect(built.toSet(), contains(2));
  });

  testWidgets('tab view slide snaps under reduced motion', (tester) async {
    final index = ValueNotifier(0);
    addTearDown(index.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ValueListenableBuilder<int>(
            valueListenable: index,
            builder: (context, value, _) => XushiTabView(
              index: value,
              animation: XushiTabAnimation.slide,
              children: const [
                Center(child: Text('page 0')),
                Center(child: Text('page 1')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    index.value = 1;
    await tester.pump();
    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    expect(controller.page, closeTo(1, 0.001));
  });

  testWidgets('page stack push/pop are instant under reduced motion', (
    tester,
  ) async {
    late PageStackController controller;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              return _StackHarness(onController: (c) => controller = c);
            },
          ),
        ),
      ),
    );
    await tester.pump();
    controller.push(PageLayer(builder: (_) => const Text('pushed')));
    await tester.pump();
    expect(controller.animation.value, 1);
    expect(find.text('pushed'), findsOneWidget);
    await controller.pop();
    await tester.pump();
    expect(controller.animation.value, 0);
    expect(find.text('pushed'), findsNothing);
  });

  testWidgets('grabbing a closing sheet cancels the close', (tester) async {
    var closed = false;
    final key = GlobalKey<SnapSheetState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              SnapSheet(
                key: key,
                detents: const [0.5],
                onClosed: () => closed = true,
                builder: (context, scroll) =>
                    const Center(child: Text('sheet body')),
              ),
            ],
          ),
        ),
      ),
    );
    // Let the open spring settle (stepped pumps).
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    key.currentState!.close();
    await tester.pump(const Duration(milliseconds: 50));
    // Grab the sheet mid-close and hold it.
    final gesture = await tester.startGesture(const Offset(400, 400));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(closed, isFalse, reason: 'close must not fire under the finger');
    await gesture.up();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(closed, isFalse);
    expect(find.text('sheet body'), findsOneWidget);
  });

  test('lunar toSolar rejects out-of-table dates instead of throwing', () {
    expect(LunarCalendar.toSolar(const LunarDate(1899, 1, 1)), isNull);
    expect(LunarCalendar.toSolar(const LunarDate(2101, 1, 1)), isNull);
    expect(LunarCalendar.toSolar(const LunarDate(2026, 13, 1)), isNull);
    expect(LunarCalendar.toSolar(const LunarDate(2026, 1, 31)), isNull);
    expect(LunarCalendar.toSolar(const LunarDate(2026, 1, 1)), isNotNull);
  });
}

class _StackHarness extends StatefulWidget {
  const _StackHarness({required this.onController});
  final ValueChanged<PageStackController> onController;

  @override
  State<_StackHarness> createState() => _StackHarnessState();
}

class _StackHarnessState extends State<_StackHarness>
    with TickerProviderStateMixin {
  late final PageStackController _controller = PageStackController(this);

  @override
  void initState() {
    super.initState();
    widget.onController(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PageStack(base: const Text('base'), controller: _controller);
}
