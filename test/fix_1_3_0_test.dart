import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/pages/focus_page.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// 1.3.0: brand row + settings gear are pinned in the shell
/// header and never scroll; symmetric 16px margins; the content
/// viewport starts below the header so nothing slides through
/// the brand row; on the schedule tab the add button sits fixed
/// beside the gear.
void main() {
  Future<void> pumpShell(
    WidgetTester tester, {
    XushiTopBarStyle topBarStyle = XushiTopBarStyle.floating,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 720);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'xushi_theme_v1': ThemeSettings(
        topBarStyle: topBarStyle,
        glassLevel: XushiGlassLevel.none,
      ).encode(),
    });
    await tester.pumpWidget(const XushiLabApp());
    await tester.pumpAndSettle();
  }

  Finder dockLabel(String label) => find.descendant(
    of: find.byType(NavigationDock),
    matching: find.text(label),
  );

  testWidgets('brand and gear pinned, 16px margins, one gear', (tester) async {
    await pumpShell(tester);
    expect(find.byIcon(CupertinoIcons.gear), findsOneWidget);
    expect(find.byTooltip('新建日程'), findsNothing);
    final brand = tester.getRect(
      find.byKey(const ValueKey('fixed-brand-mark')),
    );
    final gear = tester.getRect(find.byKey(const ValueKey('fixed-settings')));
    expect(brand.left, 16);
    expect(gear.right, 400 - 16);
    expect(brand.center.dy, gear.center.dy);
    expect(brand.top, greaterThanOrEqualTo(24));
    expect(brand.bottom, lessThanOrEqualTo(24 + 56));
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge top-bar setting no longer moves the header', (
    tester,
  ) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.edge);
    final brand = tester.getRect(
      find.byKey(const ValueKey('fixed-brand-mark')),
    );
    final gear = tester.getRect(find.byKey(const ValueKey('fixed-settings')));
    expect(brand.left, 16);
    expect(gear.right, 400 - 16);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scrolling content stays below the fixed header', (tester) async {
    await pumpShell(tester);
    await tester.tap(dockLabel('专注'));
    await tester.pumpAndSettle();
    final brandBefore = tester.getRect(
      find.byKey(const ValueKey('fixed-brand-mark')),
    );
    final gearBefore = tester.getRect(
      find.byKey(const ValueKey('fixed-settings')),
    );
    final viewport = find.descendant(
      of: find.byType(FocusPage),
      matching: find.byType(Scrollable),
    );
    // Viewport clipped at the header's bottom edge (24 + 56).
    expect(tester.getRect(viewport).top, 80);
    await tester.drag(viewport, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey('fixed-brand-mark'))),
      brandBefore,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('fixed-settings'))),
      gearBefore,
    );
    expect(find.byIcon(CupertinoIcons.gear), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('schedule add fixed beside gear and opens the editor', (
    tester,
  ) async {
    await pumpShell(tester);
    await tester.tap(dockLabel('日程'));
    await tester.pumpAndSettle();
    final add = tester.getRect(
      find.byKey(const ValueKey('fixed-schedule-add')),
    );
    final gear = tester.getRect(find.byKey(const ValueKey('fixed-settings')));
    expect(gear.left - add.right, 10);
    expect(add.top, gear.top);
    expect(gear.right, 400 - 16);
    await tester.tap(find.byKey(const ValueKey('fixed-schedule-add')));
    await tester.pumpAndSettle();
    expect(find.text('新建日程'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
