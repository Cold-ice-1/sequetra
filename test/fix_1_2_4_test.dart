import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

/// 1.2.4: the floating top bar must read as an independent glass
/// block (it dissolved into the light field at the shared 0.40
/// alpha), while the edge bar stays exactly as 1.2.3.
void main() {
  test('floating top recipe solidifies, edge recipe is untouched', () {
    for (final scheme in [
      ThemeData.light().colorScheme,
      ThemeData.dark().colorScheme,
    ]) {
      for (final level in [XushiGlassLevel.standard, XushiGlassLevel.ultra]) {
        final shared = ChromeGlassStyle.resolve(level: level, scheme: scheme);
        // Edge (t = 0): the shared Dock recipe, byte for byte.
        final edge = shared.topBarFloating(0, scheme.brightness);
        expect(edge.surfaceColor, shared.surfaceColor);
        expect(edge.shadowAlpha, shared.shadowAlpha);
        expect(edge.highlightAlpha, shared.highlightAlpha);
        // Floating (t = 1): more solid surface, deeper shadow,
        // stronger rim — same blur/lens as the Dock.
        final floating = shared.topBarFloating(1, scheme.brightness);
        expect(
          floating.surfaceColor.a,
          closeTo(
            level == XushiGlassLevel.ultra
                ? ChromeGlassTokens.topFloatingAlphaUltra
                : ChromeGlassTokens.topFloatingAlphaStandard,
            0.01,
          ),
        );
        expect(floating.surfaceColor.a, greaterThan(shared.surfaceColor.a));
        expect(floating.shadowAlpha, ChromeGlassTokens.topFloatingShadowAlpha);
        expect(floating.highlightAlpha, greaterThan(shared.highlightAlpha));
        expect(floating.blur, shared.blur);
        expect(floating.lensHeight, shared.lensHeight);
        expect(floating.lensAmount, shared.lensAmount);
        // Mid-morph interpolates, never pops.
        final mid = shared.topBarFloating(0.5, scheme.brightness);
        expect(mid.surfaceColor.a, greaterThan(shared.surfaceColor.a));
        expect(mid.surfaceColor.a, lessThan(floating.surfaceColor.a));
      }
    }
    // High contrast never gets clearer than the resolved recipe.
    final hc = ChromeGlassStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: ThemeData.light().colorScheme,
      highContrast: true,
    );
    expect(
      hc.topBarFloating(1, Brightness.light).surfaceColor.a,
      greaterThanOrEqualTo(hc.surfaceColor.a),
    );
    // Painted floating shadows: present at t = 1, gone at t = 0,
    // stronger than the solid-level chrome shadows.
    final shadows = ChromeGlassTokens.topFloatingShadows(Brightness.light);
    expect(shadows.first.color.a, greaterThan(0.12));
    expect(
      ChromeGlassTokens.topFloatingShadows(
        Brightness.light,
        scale: 0,
      ).first.color.a,
      0,
    );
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

  testWidgets('floating top capsule has outline and painted shadow', (
    tester,
  ) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.floating);
    final decorations = topBarDecorations(tester).toList();
    // Defined full rim around the capsule.
    final outlined = decorations.where(
      (d) => d.border is Border && (d.border! as Border).top.width > 0,
    );
    expect(outlined, isNotEmpty);
    final border = outlined.first.border! as Border;
    expect(border.top.width, ChromeGlassTokens.topOutlineWidth);
    expect(border.left.color.a, greaterThan(0));
    expect(border.right.color.a, greaterThan(0));
    expect(border.bottom.color.a, greaterThan(0));
    // Explicit floating shadow under the capsule.
    final shadowed = decorations.where(
      (d) => d.boxShadow != null && d.boxShadow!.first.color.a > 0,
    );
    expect(shadowed, isNotEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge top bar keeps only the bottom hairline, no shadow', (
    tester,
  ) async {
    await pumpShell(tester, topBarStyle: XushiTopBarStyle.edge);
    final decorations = topBarDecorations(tester).toList();
    for (final d in decorations) {
      if (d.border is Border) {
        final border = d.border! as Border;
        // Sides carry no visible outline in edge style.
        expect(border.top.color.a, 0);
        expect(border.left.color.a, 0);
        expect(border.right.color.a, 0);
      }
      if (d.boxShadow != null) {
        expect(d.boxShadow!.first.color.a, 0);
      }
    }
    // The bottom hairline is still there at the shared alpha.
    final hairlines = decorations.where(
      (d) => d.border is Border && (d.border! as Border).bottom.color.a > 0.5,
    );
    expect(hairlines, isNotEmpty);
    expect(tester.takeException(), isNull);
  });
}
