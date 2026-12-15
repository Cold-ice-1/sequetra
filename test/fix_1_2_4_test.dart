import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

/// 1.2.6: the white backing plate under the top bar was the
/// scroll-edge mask (gradient BackdropFilter + surface tint in
/// the shell), not the capsule — earlier rounds changed the
/// capsule and the plate stayed. The mask is deleted outright,
/// top and bottom: no BackdropFilter, no gradient tint strip
/// under either bar, at rest or scrolled. The floating top bar
/// keeps the Dock's exact clear-glass recipe (1.2.5) floating
/// directly over the content, the large title starts fully
/// clear below it, and edge style is unchanged. (File name kept
/// from 1.2.4 so the push set needs no deletion.)
void main() {
  test('chrome recipe is the shared clear Dock recipe', () {
    for (final scheme in [
      ThemeData.light().colorScheme,
      ThemeData.dark().colorScheme,
    ]) {
      final ultra = ChromeGlassStyle.resolve(
        level: XushiGlassLevel.ultra,
        scheme: scheme,
      );
      expect(ultra.surfaceColor.a, closeTo(0.14, 0.01));
      expect(ultra.highlightAlpha, 0.80);
      expect(ultra.shadowAlpha, 0.30);
      final standard = ChromeGlassStyle.resolve(
        level: XushiGlassLevel.standard,
        scheme: scheme,
      );
      expect(standard.surfaceColor.a, closeTo(0.28, 0.01));
      expect(standard.highlightAlpha, 0.62);
      expect(standard.shadowAlpha, 0.30);
    }
  });

  Future<void> pumpShell(
    WidgetTester tester, {
    required XushiTopBarStyle topBarStyle,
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

  Iterable<BoxDecoration> topBarDecorations(WidgetTester tester) => tester
      .widgetList<DecoratedBox>(
        find.descendant(
          of: find.byKey(const ValueKey('chrome-top-bar')),
          matching: find.byType(DecoratedBox),
        ),
      )
      .map((d) => d.decoration)
      .whereType<BoxDecoration>();

  testWidgets('floating capsule: no backing plate, rim or gear circle', (
    tester,
  ) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.floating);
    final decorations = topBarDecorations(tester).toList();
    for (final d in decorations) {
      // No tinted circle behind the gear.
      expect(d.shape, isNot(BoxShape.circle));
      // No 1px outline rim: only the shared 0.8 hairline border
      // of the solid level, exactly like the Dock.
      if (d.border is Border) {
        final border = d.border! as Border;
        expect(border.top.width, ChromeGlassTokens.hairlineWidth);
      }
      // No painted shadow layer: only the shared solid shadows.
      if (d.boxShadow != null) {
        expect(d.boxShadow!.first.color.a, lessThanOrEqualTo(0.12));
      }
    }
    expect(find.byIcon(CupertinoIcons.gear), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large title starts fully clear below the capsule', (
    tester,
  ) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.floating);
    final top = tester.getRect(find.byKey(const ValueKey('chrome-top-bar')));
    final now = DateTime.now();
    final heading = tester.getRect(find.text('${now.month}月${now.day}日').first);
    // 24px breathing gap reserved below the capsule, plus the
    // page's own top inset — the title is never under the bar.
    expect(heading.top - top.bottom, greaterThanOrEqualTo(24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('no scroll-edge mask plate, at rest or scrolled', (tester) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.floating);
    // The deleted white plate was a BackdropFilter + gradient
    // tint; nothing in the shell may bring one back.
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    // Scroll the page so content passes under the bar: still no
    // mask fades in over it.
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge style has no mask plate either', (tester) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.edge);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge top bar keeps only the bottom hairline', (tester) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.edge);
    final top = tester.getRect(find.byKey(const ValueKey('chrome-top-bar')));
    expect(top.left, 0);
    expect(top.right, 400);
    expect(top.top, 0);
    final hairlines = topBarDecorations(tester).where(
      (d) =>
          d.border is Border &&
          (d.border! as Border).bottom.color.a > 0.5 &&
          (d.border! as Border).bottom.width == ChromeGlassTokens.hairlineWidth,
    );
    expect(hairlines, isNotEmpty);
    expect(tester.takeException(), isNull);
  });
}
