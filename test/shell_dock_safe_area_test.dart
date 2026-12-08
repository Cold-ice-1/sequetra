import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/navigation_dock.dart';
import 'package:xushi/ui/tab_view.dart';

void main() {
  for (final style in XushiNavStyle.values) {
    for (final dpr in [1.0, 3.0]) {
      testWidgets('dock respects bottom system inset, $style at ${dpr}x',
          (tester) async {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(400 * dpr, 720 * dpr);
        tester.view.viewPadding =
            FakeViewPadding(top: 24 * dpr, bottom: 24 * dpr);
        tester.view.padding = FakeViewPadding(top: 24 * dpr, bottom: 24 * dpr);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({
          'xushi_theme_v1':
              ThemeSettings(navStyle: style, glassLevel: XushiGlassLevel.none)
                  .encode(),
        });
        await tester.pumpWidget(const XushiLabApp());
        await tester.pumpAndSettle();
        final dock = tester.getRect(find.byType(NavigationDock));
        expect(dock.bottom, lessThanOrEqualTo(720 - 24),
            reason: 'The dock must not overlap the system navigation inset.');
        expect(
            dock.bottom,
            closeTo(
                720 - 24 - (style == XushiNavStyle.floating ? 14 : 0), .01));
        await tester
            .tapAt(Offset(dock.left + dock.width * 3 / 8, dock.center.dy));
        await tester.pumpAndSettle();
        expect(tester.widget<XushiTabView>(find.byType(XushiTabView)).index, 1);
        // System navigation and immersive mode can change while mounted.
        for (final bottom in [0.0, 48.0]) {
          tester.view.viewPadding =
              FakeViewPadding(top: 24 * dpr, bottom: bottom * dpr);
          tester.view.padding =
              FakeViewPadding(top: 24 * dpr, bottom: bottom * dpr);
          await tester.pump();
          final current = tester.getRect(find.byType(NavigationDock));
          expect(
              current.bottom,
              closeTo(720 - bottom - (style == XushiNavStyle.floating ? 14 : 0),
                  .01));
          expect(
              tester.widget<XushiTabView>(find.byType(XushiTabView)).index, 1);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
