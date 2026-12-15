import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/theme_settings.dart';

/// 1.2.7: large title never half-clipped under the floating top
/// bar, on any tab. The reserve (inset + bar height + margins)
/// travels as MediaQuery top padding applied inside each page's
/// scrollable, so the viewport is full-height: title clear at
/// rest, scrolled content slides under the clear glass.
void main() {
  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 720);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'xushi_theme_v1': ThemeSettings(
        topBarStyle: XushiTopBarStyle.floating,
        glassLevel: XushiGlassLevel.none,
      ).encode(),
    });
    await tester.pumpWidget(const XushiLabApp());
    await tester.pumpAndSettle();
  }

  testWidgets('large title clear of top bar on every tab', (tester) async {
    await pumpShell(tester);
    for (final label in ['今天', '计划', '日程', '专注']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byKey(const ValueKey('chrome-top-bar')));
      final large = find.byWidgetPredicate(
        (w) => w is Text && (w.style?.fontSize ?? 0) >= 30,
      );
      expect(large, findsWidgets, reason: label);
      final title = tester.getRect(large.first);
      expect(
        title.top,
        greaterThanOrEqualTo(bar.bottom + 8),
        reason: '$label title ${title.top} vs bar bottom ${bar.bottom}',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('scrolled content slides under glass, not clipped', (
    tester,
  ) async {
    await pumpShell(tester);
    await tester.tap(find.text('专注').last);
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byKey(const ValueKey('chrome-top-bar')));
    await tester.drag(find.byType(ListView).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    // Viewport reaches the screen top: some content now sits
    // above the bar's bottom edge (under the glass), proving no
    // invisible reserve-line clip.
    final list = tester.getRect(find.byType(ListView).first);
    expect(list.top, lessThan(bar.bottom));
    expect(tester.takeException(), isNull);
  });
}
