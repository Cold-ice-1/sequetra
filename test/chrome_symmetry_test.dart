import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// 1.2.3 chrome symmetry: the top bar and the Dock are one pair.
/// Floating capsules mirror each other (height, side margin,
/// safe-area gap, radius, glass recipe); edge bars share the flush
/// sides, square corners, no shadow and inner-edge hairline.
void main() {
  test('chrome geometry tokens are the Dock reference proportion', () {
    expect(ChromeGlassTokens.height, DockTokens.height);
    expect(ChromeGlassTokens.height, 62);
    expect(ChromeGlassTokens.sideMargin, DockTokens.sideMargin);
    expect(ChromeGlassTokens.safeAreaGap, DockTokens.bottomMargin);
    expect(ChromeGlassTokens.capsuleRadius, 31);
    // One radius formula for both bars across the morph.
    expect(ChromeGlassTokens.radiusFor(62, 1), 31);
    expect(ChromeGlassTokens.radiusFor(62, 0.5), 15.5);
    expect(ChromeGlassTokens.radiusFor(62, 0), 0);
  });

  test('dock panel optics are exactly the shared chrome recipe', () {
    for (final level in [XushiGlassLevel.standard, XushiGlassLevel.ultra]) {
      for (final scheme in [
        ThemeData.light().colorScheme,
        ThemeData.dark().colorScheme,
      ]) {
        final chrome = ChromeGlassStyle.resolve(level: level, scheme: scheme);
        final dock = DockLiquidStyle.resolve(level: level, scheme: scheme);
        expect(dock.panelBlur, chrome.blur);
        expect(dock.panelLensHeight, chrome.lensHeight);
        expect(dock.panelLensAmount, chrome.lensAmount);
        expect(dock.containerColor, chrome.surfaceColor);
        expect(dock.chromaticAberration, isFalse);
      }
    }
  });

  test('iOS 27 tuning: clearer surface, stronger rim, lighter shadow', () {
    final light = ThemeData.light().colorScheme;
    final ultra = ChromeGlassStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: light,
    );
    final standard = ChromeGlassStyle.resolve(
      level: XushiGlassLevel.standard,
      scheme: light,
    );
    // Clearer than 1.2.2 (dock 0.42/0.68, top bar 0.58/0.72).
    expect(ultra.surfaceColor.a, closeTo(0.14, 0.01));
    expect(standard.surfaceColor.a, closeTo(0.28, 0.01));
    // Edge highlight carries the liquid read (was 0.65/0.50).
    expect(ultra.highlightAlpha, 0.80);
    expect(standard.highlightAlpha, 0.62);
    // Lighter floating shadow (was 0.40).
    expect(ultra.shadowAlpha, 0.30);
    expect(standard.shadowAlpha, 0.30);
    // Perf budget unchanged: no bigger blur/lens, no dispersion.
    expect(ultra.blur, lessThanOrEqualTo(8));
    expect(ultra.lensHeight, lessThanOrEqualTo(20));
    expect(ultra.lensAmount, lessThanOrEqualTo(18));

    // Pill: pale-blue tint clearer than 1.2.2 (0.45/0.65).
    final dockUltra = DockLiquidStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: light,
    );
    final dockStandard = DockLiquidStyle.resolve(
      level: XushiGlassLevel.standard,
      scheme: light,
    );
    expect(dockUltra.pillSurfaceColor.a, closeTo(0.38, 0.01));
    expect(dockStandard.pillSurfaceColor.a, closeTo(0.55, 0.01));

    // High contrast raises opacity, never kills refraction.
    final hc = ChromeGlassStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: light,
      highContrast: true,
    );
    expect(hc.surfaceColor.a, greaterThan(ultra.surfaceColor.a));
    expect(hc.lensHeight, ultra.lensHeight);

    // Solid shadows fade with the morph and are lighter than the
    // old Dock shadows.
    final solid = ChromeGlassTokens.solidShadows(Brightness.light);
    final old = GlassTokens.dockShadows(Brightness.light);
    expect(solid.first.color.a, lessThan(old.first.color.a));
    expect(
      ChromeGlassTokens.solidShadows(Brightness.light, scale: 0).first.color.a,
      0,
    );
  });

  testWidgets('dock surface morphs radius/shadow/hairline on floatingT', (
    tester,
  ) async {
    Future<DrawBackdrop> pumpSurface(double t) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 368,
              height: 62,
              child: DockLiquidSurface(
                level: XushiGlassLevel.ultra,
                floating: t > 0.5,
                floatingT: t,
                backdrop: ColorBackdrop(Colors.white),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.widget<DrawBackdrop>(find.byType(DrawBackdrop));
    }

    final floating = await pumpSurface(1);
    expect((floating.shape() as RoundedRectangle).cornerRadius, 31);
    expect(floating.shadow!()!.alpha, closeTo(0.30, 0.001));
    expect(floating.highlight!()!.alpha, closeTo(0.80, 0.001));

    final mid = await pumpSurface(0.5);
    expect((mid.shape() as RoundedRectangle).cornerRadius, 15.5);
    expect(mid.shadow!()!.alpha, closeTo(0.15, 0.001));

    final edge = await pumpSurface(0);
    expect((edge.shape() as RoundedRectangle).cornerRadius, 0);
    expect(edge.shadow!()!.alpha, 0);
    // Edge hairline on the inner (top) edge, shared width/alpha.
    final hairline = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .where((d) => d.position == DecorationPosition.foreground)
        .single;
    final border = (hairline.decoration as BoxDecoration).border! as Border;
    expect(border.top.width, ChromeGlassTokens.hairlineWidth);
    expect(border.top.color.a, closeTo(ChromeGlassTokens.hairlineAlpha, 0.01));
    expect(border.bottom.width, 0);
  });

  Future<void> pumpShell(
    WidgetTester tester, {
    required XushiNavStyle navStyle,
    required XushiTopBarStyle topBarStyle,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 720);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'xushi_theme_v1': ThemeSettings(
        navStyle: navStyle,
        topBarStyle: topBarStyle,
        glassLevel: XushiGlassLevel.none,
      ).encode(),
    });
    await tester.pumpWidget(const XushiLabApp());
    await tester.pumpAndSettle();
  }

  testWidgets('floating top capsule mirrors the floating dock', (tester) async {
    await pumpShell(
      tester,
      navStyle: XushiNavStyle.floating,
      topBarStyle: XushiTopBarStyle.floating,
    );
    final top = tester.getRect(find.byKey(const ValueKey('chrome-top-bar')));
    final dock = tester.getRect(find.byType(NavigationDock));
    // Same side margins, height and safe-area gap, mirrored.
    expect(top.left, dock.left);
    expect(top.right, dock.right);
    expect(top.height, dock.height);
    expect(top.height, ChromeGlassTokens.height);
    expect(top.top, 24 + ChromeGlassTokens.safeAreaGap);
    expect(dock.bottom, 720 - 24 - ChromeGlassTokens.safeAreaGap);
    // Title + date + gear stay in the capsule.
    expect(find.byIcon(CupertinoIcons.gear), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('chrome-top-bar')),
        matching: find.textContaining('星期'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge top bar and edge dock share the flush treatment', (
    tester,
  ) async {
    await pumpShell(
      tester,
      navStyle: XushiNavStyle.fixed,
      topBarStyle: XushiTopBarStyle.edge,
    );
    final top = tester.getRect(find.byKey(const ValueKey('chrome-top-bar')));
    final dock = tester.getRect(find.byType(NavigationDock));
    // Both flush to the sides at the same bar height; the top bar
    // paints behind the status inset, the dock stays above the
    // gesture inset.
    expect(top.left, 0);
    expect(top.right, 400);
    expect(top.top, 0);
    expect(top.height, 24 + ChromeGlassTokens.height);
    expect(dock.left, 0);
    expect(dock.right, 400);
    expect(dock.height, ChromeGlassTokens.height);
    expect(dock.bottom, 720 - 24);
    expect(tester.takeException(), isNull);
  });
}
