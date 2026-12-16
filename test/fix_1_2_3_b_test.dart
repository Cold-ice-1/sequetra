import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/days_page.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/pages/study_page.dart';
import 'package:xushi/ui/snap_sheet.dart';

/// 1.2.3 子任务 B: plan-page quick-entry cards without small
/// print, important-day grouped rows, and editor/quick-add sheet
/// behaviour (sticky footer, opaque surface, keyboard frames do
/// not rebuild the form).
void _phone(WidgetTester tester, {Size size = const Size(390, 844)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
}

Future<Services> _show(
  WidgetTester tester,
  Widget page, {
  Map<String, Object> initialValues = const {},
}) async {
  SharedPreferences.setMockInitialValues({
    'seq.days.v1': '[]',
    'seq.days.seeded': true,
    'seq.study.v1': '[]',
    'seq.study.seeded': true,
    ...initialValues,
  });
  final services = await Services.load();
  addTearDown(() {
    services.days.dispose();
    services.study.dispose();
    services.schedule.dispose();
    services.focus.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ServicesScope(services: services, child: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return services;
}

void main() {
  testWidgets('quick-entry cards show no small print and share one height', (
    tester,
  ) async {
    _phone(tester);
    await _show(tester, StudyPage(onNewTask: () {}));
    // Visible small-print subtitles are gone…
    expect(find.text('记单词 · 遗忘曲线复习'), findsNothing);
    expect(find.text('写日志 · 今天记了啥'), findsNothing);
    expect(find.text('新建任务 · 拆成今天能做的'), findsNothing);
    // …but the explanation survives in tooltip/semantics.
    final tiles = [
      find.byTooltip('词间小记，记单词 · 遗忘曲线复习'),
      find.byTooltip('今日手记，写日志 · 今天记了啥'),
      find.byTooltip('添一件事，新建任务 · 拆成今天能做的'),
    ];
    for (final tile in tiles) {
      expect(tile, findsOneWidget);
    }
    final heights = tiles.map((t) => tester.getRect(t).height).toList();
    expect(heights[1], closeTo(heights[0], 0.5));
    expect(heights[2], closeTo(heights[0], 0.5));
    final tops = tiles.map((t) => tester.getRect(t).top).toList();
    expect(tops[1], closeTo(tops[0], 0.5));
    expect(tops[2], closeTo(tops[0], 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('important days render as one grouped card with actions', (
    tester,
  ) async {
    _phone(tester);
    final today = DateUtils.dateOnly(DateTime.now());
    final days = [
      ImportantDay(
        id: 'a',
        title: '妈妈生日',
        date: today.add(const Duration(days: 17)),
        yearlyRepeat: true,
      ),
      ImportantDay(
        id: 'b',
        title: '交房租',
        date: today.add(const Duration(days: 40)),
      ),
    ];
    final services = await _show(
      tester,
      const DaysPage(),
      initialValues: {
        'seq.days.v1': jsonEncode(days.map((d) => d.toJson()).toList()),
      },
    );
    expect(find.byType(GroupedSurface), findsOneWidget);
    // Countdown now lives in the chip row; info/delete retained.
    expect(find.text('还有 17 天'), findsOneWidget);
    expect(find.text('还有 40 天'), findsOneWidget);
    expect(find.byTooltip('查看详情'), findsNWidgets(2));
    expect(find.byTooltip('删除'), findsNWidgets(2));
    // Rows share the grouped card's left inset.
    final card = tester.getRect(find.byType(GroupedSurface));
    final title = tester.getRect(find.text('妈妈生日').last);
    expect(title.left, greaterThan(card.left));
    // Info still opens details; close returns.
    await tester.ensureVisible(find.byTooltip('查看详情').first);
    await tester.tap(find.byTooltip('查看详情').first);
    await tester.pumpAndSettle();
    expect(find.text('重要日详情'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    // Delete still works from the row.
    await tester.ensureVisible(find.byTooltip('删除').last);
    await tester.tap(find.byTooltip('删除').last);
    await tester.pumpAndSettle();
    expect(services.days.items.map((d) => d.id), ['a']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('day editor footer is sticky above the keyboard, sheet opaque', (
    tester,
  ) async {
    _phone(tester, size: const Size(320, 568));
    await _show(tester, const DaysPage());
    await tester.tap(find.byTooltip('新建重要日'));
    await tester.pumpAndSettle();
    // Near-opaque underlay inside the sheet (combined alpha ~0.998).
    final underlays = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(DecoratedBox),
        )
        .evaluate()
        .map((e) => (e.widget as DecoratedBox).decoration)
        .whereType<BoxDecoration>()
        .where((d) => (d.color?.a ?? 0) >= 0.96);
    expect(underlays, isNotEmpty);
    // Keyboard up: 保存 is already visible/hit-testable without
    // scrolling the form (sticky footer), above the keyboard.
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 0);
    await tester.pumpAndSettle();
    final save = find.text('保存');
    expect(save.hitTestable(), findsOneWidget);
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(568 - 280));
    expect(find.text('取消').hitTestable(), findsOneWidget);
    // Form body still scrolls above the footer.
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(ListView),
      ),
      findsOneWidget,
    );
    tester.view.viewInsets = const FakeViewPadding();
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('snap sheet keeps its detent fraction through keyboard frames '
      'without rebuilding the form', (tester) async {
    _phone(tester, size: const Size(390, 844));
    var builds = 0;
    var closed = false;
    final sheet = SnapSheet(
      detents: const [0.92],
      onClosed: () => closed = true,
      builder: (context, scroll) {
        builds++;
        return ListView(
          controller: scroll,
          physics: const NeverScrollableScrollPhysics(),
          children: const [SizedBox(height: 1200, child: Text('表单'))],
        );
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          // The shell does not let Scaffold consume the inset;
          // the sheet overlay handles it itself.
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              // Mirrors the shell: inset padding in its own
              // subtree, sheet passed as an identical child.
              _Inset(child: sheet),
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    Rect sheetRect() => tester.getRect(
      find
          .descendant(
            of: find.byType(SnapSheet),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    // 92% of available (844 - 24 top padding).
    expect(sheetRect().height, closeTo(0.92 * 820, 8));
    final buildsBeforeKeyboard = builds;
    // Keyboard opens in steps, like the real inset animation.
    for (final inset in [80.0, 160.0, 240.0, 300.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 0);
      await tester.pump(const Duration(milliseconds: 16));
      // Fraction holds in the same frame — no post-frame lag.
      expect(
        sheetRect().height,
        closeTo(0.92 * (844 - 24 - inset), 8),
        reason: 'inset $inset',
      );
      expect(sheetRect().bottom, closeTo(844 - inset, 8));
    }
    expect(
      builds,
      buildsBeforeKeyboard,
      reason: 'keyboard frames must not rebuild the form',
    );
    expect(closed, isFalse);
    expect(tester.takeException(), isNull);
  });
}

class _Inset extends StatelessWidget {
  const _Inset({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: RepaintBoundary(child: child),
    );
  }
}
