import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/theme_settings.dart';

/// 1.2.8: no full-width top bar, no duplicate title/date.
/// Only a small circular glass gear at top-right; each page's
/// large title is the header and starts near the top.
void main() {
  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 720);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'xushi_theme_v1': ThemeSettings(glassLevel: XushiGlassLevel.none).encode(),
    });
    await tester.pumpWidget(const XushiLabApp());
    await tester.pumpAndSettle();
  }

  testWidgets('only gear circle, title near top, no mask', (tester) async {
    await pumpShell(tester);
    expect(find.byIcon(CupertinoIcons.gear), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    final now = DateTime.now();
    final heading = tester.getRect(find.text('${now.month}月${now.day}日').first);
    expect(heading.top, lessThan(150));
    expect(tester.takeException(), isNull);
  });
}
