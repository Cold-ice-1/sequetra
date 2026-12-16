import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/ui/global_glass.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/tab_view.dart';

void _surface(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Widget _app(Widget child, {double textScale = 1, ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(body: child),
  );
}

TextStyle _renderedStyle(WidgetTester tester, String text) {
  return tester
      .widget<RichText>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      )
      .text
      .style!;
}

void main() {
  testWidgets(
    'narrow or enlarged headings keep semantics and reachable actions',
    (tester) async {
      _surface(tester, const Size(320, 568));
      var actions = 0;
      const title = '让每天的安排更从容';
      const description = '所有重要的事情都值得被记住。';
      for (final scenario in [
        (width: 320.0, scale: 1.0),
        (width: 320.0, scale: 2.0),
        (width: 600.0, scale: 2.0),
      ]) {
        tester.view.physicalSize = Size(scenario.width, 568);
        await tester.pumpWidget(
          _app(
            ModulePage(
              children: [
                PageHeading(
                  eyebrow: '每天一点进步',
                  title: title,
                  description: description,
                  action: FilledButton(
                    onPressed: () => actions++,
                    child: const Text('添加计划'),
                  ),
                ),
              ],
            ),
            textScale: scenario.scale,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSemantics(find.text(title)).flagsCollection.isHeader,
          isTrue,
        );
        final action = find.widgetWithText(FilledButton, '添加计划');
        expect(
          tester.getRect(action).top,
          greaterThan(tester.getRect(find.text(description)).bottom),
        );
        expect(action.hitTestable(), findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(actions, 3);
    },
  );

  testWidgets('regular headings keep the action beside the title', (
    tester,
  ) async {
    _surface(tester, const Size(600, 700));
    await tester.pumpWidget(
      _app(
        ModulePage(
          children: [
            PageHeading(
              eyebrow: 'STUDY',
              title: '学习计划',
              description: '把目标拆成每天的小进步。',
              action: IconButton(
                tooltip: '添加',
                onPressed: () {},
                icon: const Icon(CupertinoIcons.plus),
              ),
            ),
          ],
        ),
      ),
    );
    final action = tester.getRect(find.byTooltip('添加'));
    expect(action.left, greaterThan(tester.getRect(find.text('学习计划')).right));
    expect(action.top, lessThan(tester.getRect(find.text('把目标拆成每天的小进步。')).top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty states wrap at 2x and stay centered on wide screens', (
    tester,
  ) async {
    _surface(tester, const Size(320, 568));
    var actions = 0;
    const title = '这里还没有安排的新计划';
    const hint = '添加一个计划，把想做的事情拆成小步骤，从今天开始慢慢完成。';
    const actionLabel = '创建第一个计划';
    final page = ModulePage(
      children: [
        EmptyState(
          icon: Icons.checklist,
          title: title,
          hint: hint,
          actionLabel: actionLabel,
          onAction: () => actions++,
        ),
      ],
    );
    await tester.pumpWidget(_app(page, textScale: 2));
    expect(tester.takeException(), isNull);
    for (final text in [title, hint, actionLabel]) {
      expect(tester.widget<Text>(find.text(text)).textAlign, TextAlign.center);
      final rect = tester.getRect(find.text(text));
      expect(rect.left, greaterThanOrEqualTo(16));
      expect(rect.right, lessThanOrEqualTo(304));
    }
    final action = find.widgetWithText(LiquidGlassButton, actionLabel);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(actions, 1);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1100, 700);
    await tester.pumpWidget(_app(page));
    for (final text in [title, hint, actionLabel]) {
      final rect = tester.getRect(find.text(text));
      expect(rect.width, lessThanOrEqualTo(360));
      expect(rect.center.dx, closeTo(550, 0.01));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wide module pages center content and scroll from the outer edge',
    (tester) async {
      _surface(tester, const Size(1100, 600));
      var actions = 0;
      await tester.pumpWidget(
        _app(
          ModulePage(
            children: [
              const SizedBox(key: Key('first-item'), height: 40),
              const SizedBox(height: 1200),
              FilledButton(
                onPressed: () => actions++,
                child: const Text('最后一个操作'),
              ),
            ],
          ),
        ),
      );
      final content = tester.getRect(find.byKey(const Key('first-item')));
      expect(
        content.width,
        lessThanOrEqualTo(LayoutTokens.wideContentMaxWidth),
      );
      expect(content.center.dx, closeTo(550, 0.01));
      expect(tester.getRect(find.byType(ListView)).width, 1100);
      await tester.dragFrom(const Offset(12, 500), const Offset(0, -450));
      await tester.pumpAndSettle();
      final scrollable = find.byType(Scrollable);
      expect(
        tester.state<ScrollableState>(scrollable).position.pixels,
        greaterThan(0),
      );
      final action = find.widgetWithText(FilledButton, '最后一个操作');
      await tester.scrollUntilVisible(action, 300, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(tester.getRect(action).bottom, lessThanOrEqualTo(600));
      expect(action.hitTestable(), findsOneWidget);
      await tester.tap(action);
      expect(actions, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['light', 'dark', 'black']) {
    testWidgets('page furniture inherits $mode colors and the selected font', (
      tester,
    ) async {
      _surface(tester, const Size(600, 700));
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: mode == 'light' ? Brightness.light : Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: mode == 'black',
      );
      await tester.pumpWidget(
        _app(
          ModulePage(
            children: [
              const PageHeading(
                eyebrow: 'MODULE',
                title: '模块标题',
                description: '模块说明',
              ),
              EmptyState(
                icon: Icons.checklist,
                title: '空状态标题',
                hint: '空状态说明',
                actionLabel: '创建',
                onAction: () {},
              ),
            ],
          ),
          theme: SchemeFactory.themeData(scheme, 'serif'),
        ),
      );
      for (final text in ['模块标题', '空状态标题']) {
        expect(_renderedStyle(tester, text).color, scheme.onSurface);
      }
      for (final text in ['MODULE', '模块说明', '空状态说明']) {
        expect(_renderedStyle(tester, text).color, scheme.onSurfaceVariant);
      }
      for (final text in ['MODULE', '模块标题', '模块说明', '空状态标题', '空状态说明', '创建']) {
        expect(_renderedStyle(tester, text).fontFamily, 'serif');
      }
      expect(
        tester.widget<Icon>(find.byIcon(Icons.checklist)).color,
        scheme.onSurfaceVariant,
      );
      final surfaceContext = tester.element(find.byType(Scaffold));
      expect(Theme.of(surfaceContext).scaffoldBackgroundColor, scheme.surface);
      if (mode == 'black') expect(scheme.surface, Colors.black);
      expect(tester.takeException(), isNull);
    });
  }

  for (final animation in XushiTabAnimation.values) {
    testWidgets(
      'module scroll positions survive ${animation.name} tab changes',
      (tester) async {
        _surface(tester, const Size(600, 600));
        final pages = [
          for (var page = 0; page < 2; page++)
            ModulePage(
              key: ValueKey('page-$page'),
              children: [
                for (var row = 0; row < 15; row++)
                  SizedBox(height: 100, child: Text('page $page row $row')),
              ],
            ),
        ];
        Future<void> select(int index) async {
          await tester.pumpWidget(
            _app(
              XushiTabView(index: index, animation: animation, children: pages),
            ),
          );
          await tester.pumpAndSettle();
        }

        Finder pageScroll(int page) => find.descendant(
          of: find.byKey(ValueKey('page-$page')),
          matching: find.byType(Scrollable),
        );

        await select(0);
        await tester.drag(pageScroll(0), const Offset(0, -450));
        await tester.pumpAndSettle();
        final position = tester
            .state<ScrollableState>(pageScroll(0))
            .position
            .pixels;
        expect(position, greaterThan(0));
        await select(1);
        expect(tester.state<ScrollableState>(pageScroll(1)).position.pixels, 0);
        await tester.drag(pageScroll(1), const Offset(0, -200));
        await tester.pumpAndSettle();
        await select(0);
        expect(
          tester.state<ScrollableState>(pageScroll(0)).position.pixels,
          closeTo(position, 0.01),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
