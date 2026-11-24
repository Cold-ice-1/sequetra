import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's glass contract, after the custom-Dock rebuild (0.3.7).
/// The 0.3.6 library bar is gone; the contract is now:
///
/// * The glass Dock is exactly ONE own pill ([DockGlassPill]) plus
///   exactly ONE flat HCT chassis ([DockChassis]) under the selected
///   tab. The raised glass lens ([DockGlassLens], key `dock-lens`)
///   exists only while lift > 0 — at rest there is no lens, the
///   chassis is the resting selected state.
/// * At level none there is no glass pill and no chassis: the moving
///   lens is a tint + rim highlight ([XushiLensHighlight]), present
///   only at that level.
/// * Quality follows the level: standard = whole-frost (refraction
///   zeroed, haze as the frost, no dispersion); ultra = full
///   refraction + dispersion + lens-content bend.
/// * The selected tab sits on the flat HCT chassis
///   ([GlassTokens.dockChassisColor]); light and dark themes get
///   different chassis colors (tone 90 vs tone 4, alpha 0.85).
/// * Input behaviour is unchanged: taps still select.
const _items = [
  DockItem(Icons.looks_one, 'One'),
  DockItem(Icons.looks_two, 'Two'),
  DockItem(Icons.looks_3, 'Three'),
  DockItem(Icons.looks_4, 'Four'),
];

Widget _dock({
  required XushiGlassLevel level,
  bool floating = true,
  int selected = 1,
  ValueChanged<int>? onSelect,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 400,
          child: NavigationDock(
            items: _items,
            selectedIndex: selected,
            onSelect: onSelect ?? (_) {},
            glassLevel: level,
            floating: floating,
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final level in XushiGlassLevel.values) {
    testWidgets('floating dock has one own pill and chassis, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(DockGlassPill), findsNothing,
            reason: 'level none must not build a glass pill');
        expect(find.byType(DockChassis), findsNothing,
            reason: 'level none has no chassis');
        expect(find.byType(XushiLensHighlight), findsOneWidget,
            reason: 'level none keeps the tint + rim highlight lens');
        expect(find.byKey(const ValueKey('dock-lens')), findsOneWidget,
            reason: 'level none keeps the resting highlight lens');
      } else {
        expect(find.byType(DockGlassPill), findsOneWidget,
            reason: 'the glass Dock is a single own pill');
        expect(find.byType(DockChassis), findsOneWidget,
            reason: 'the glass Dock has one flat chassis');
        expect(find.byType(XushiLensHighlight), findsNothing,
            reason: 'the highlight lens exists only at level none');
        // At rest the lens is not lifted, so no raised lens yet.
        expect(find.byKey(const ValueKey('dock-lens')), findsNothing,
            reason: 'lift = 0 at rest: no raised lens is built');
        expect(find.byKey(const ValueKey('dock-lens-content')),
            findsNothing);
      }
      expect(
        find.descendant(
          of: find.byType(NavigationDock),
          matching: find.byType(OverflowBox),
        ),
        findsNothing,
        reason: 'no duplicate glyph row',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('fixed dock has one own pill and chassis, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level, floating: false));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(DockGlassPill), findsNothing);
        expect(find.byType(DockChassis), findsNothing);
        expect(find.byType(XushiLensHighlight), findsOneWidget);
      } else {
        expect(find.byType(DockGlassPill), findsOneWidget,
            reason: 'the fixed Dock is the same single own pill');
        expect(find.byType(DockChassis), findsOneWidget);
        expect(find.byType(XushiLensHighlight), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pill renders the Dock pill recipe, not the package default',
      (tester) async {
    // Fix record B: DockGlassPill must pass DockGlassMapping
    // .dockPillOptics into its XushiGlassSurface, so the claimed
    // pill values (zero dispersion, per-brightness saturation,
    // standard whole-frost) are what the pill actually renders.
    await tester.pumpWidget(_dock(level: XushiGlassLevel.ultra));
    await tester.pumpAndSettle();
    final ultraSurface = tester.widget<XushiGlassSurface>(
      find.descendant(
        of: find.byType(DockGlassPill),
        matching: find.byType(XushiGlassSurface),
      ),
    );
    final ultraOptics = ultraSurface.optics;
    expect(ultraOptics, isNotNull,
        reason: 'the pill must carry dockPillOptics, not the package '
            'navigation recipe');
    expect(ultraOptics!.chromatic, 0,
        reason: 'pill has zero dispersion — the rainbow lives only '
            'on the lens edge');
    expect(ultraOptics.saturation, GlassTokens.dockPillSaturationLight);
    expect(ultraOptics.refractionAmount, GlassTokens.dockRefractionAmount);
    expect(ultraOptics.blurSigma, GlassTokens.ultraBlurSigma);

    await tester.pumpWidget(_dock(level: XushiGlassLevel.standard));
    await tester.pumpAndSettle();
    final standardSurface = tester.widget<XushiGlassSurface>(
      find.descendant(
        of: find.byType(DockGlassPill),
        matching: find.byType(XushiGlassSurface),
      ),
    );
    final standardOptics = standardSurface.optics;
    expect(standardOptics, isNotNull);
    expect(standardOptics!.refractionAmount, 0);
    expect(standardOptics.refractionHeight, 0);
    expect(standardOptics.chromatic, 0);
    expect(standardOptics.blurSigma, GlassTokens.dockHazeBlur,
        reason: 'standard is whole-frost at the haze blur');
    expect(tester.takeException(), isNull);
  });

  testWidgets('glass quality follows the level', (tester) async {
    await tester.pumpWidget(_dock(level: XushiGlassLevel.standard));
    await tester.pumpAndSettle();
    final standardPill =
        tester.widget<DockGlassPill>(find.byType(DockGlassPill));
    expect(standardPill.glassLevel, XushiGlassLevel.standard);
    expect(standardPill.isStandardFrost, isTrue,
        reason: 'standard is whole-frost: refraction zeroed, no dispersion');
    await tester.pumpWidget(_dock(level: XushiGlassLevel.ultra));
    await tester.pumpAndSettle();
    final ultraPill =
        tester.widget<DockGlassPill>(find.byType(DockGlassPill));
    expect(ultraPill.glassLevel, XushiGlassLevel.ultra);
    expect(ultraPill.isStandardFrost, isFalse,
        reason: 'ultra is full refraction + dispersion + lens bend');
    expect(tester.takeException(), isNull);
  });

  testWidgets('pressing raises the lens and the lens content',
      (tester) async {
    await tester.pumpWidget(_dock(level: XushiGlassLevel.ultra));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(NavigationDock));
    final gesture = await tester.startGesture(
        Offset(dock.left + 2.5 * dock.width / 4, dock.center.dy));
    // One frame first: the lift ticker anchors its start time to the
    // next frame after the down event, so a single timed pump would
    // leave lift at 0 (CI #124). The timed pump below then advances it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('dock-lens')), findsOneWidget,
        reason: 'lift > 0 while pressed: the raised lens is built');
    expect(find.byKey(const ValueKey('dock-lens-content')), findsOneWidget,
        reason: 'the selected glyph is drawn a second time inside the lens');
    expect(find.byType(DockLensContent), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('chassis color follows the light theme scheme',
      (tester) async {
    Widget dock(ThemeMode mode) => MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: mode,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: NavigationDock(
                  items: _items,
                  selectedIndex: 1,
                  onSelect: (_) {},
                  glassLevel: XushiGlassLevel.ultra,
                ),
              ),
            ),
          ),
        );
    await tester.pumpWidget(dock(ThemeMode.light));
    await tester.pumpAndSettle();
    final lightChassis =
        tester.widget<DockChassis>(find.byType(DockChassis));
    expect(lightChassis.color.a, closeTo(GlassTokens.dockChassisAlpha, 0.01),
        reason: 'the chassis is flat at alpha 0.85 at rest (lift 0)');

    await tester.pumpWidget(dock(ThemeMode.dark));
    await tester.pumpAndSettle();
    final darkChassis =
        tester.widget<DockChassis>(find.byType(DockChassis));
    expect(darkChassis.color, isNot(lightChassis.color),
        reason: 'dark theme must chassis the glass from its own tone');
    expect(darkChassis.color.a,
        closeTo(GlassTokens.dockChassisAlpha, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping an item still selects it', (tester) async {
    final calls = <int>[];
    await tester.pumpWidget(
        _dock(level: XushiGlassLevel.ultra, onSelect: calls.add));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(NavigationDock));
    await tester.tapAt(
        Offset(dock.left + 2.5 * dock.width / 4, dock.center.dy));
    await tester.pumpAndSettle();
    expect(calls, [2]);
    expect(tester.takeException(), isNull);
  });
}
