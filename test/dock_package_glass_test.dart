import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassQuality, GlassTabBar;
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's glass contract, after the liquid_glass_widgets
/// integration (this file previously asserted the flutter_liquid_glasses
/// dual-layer lens):
///
/// * The glass Dock is exactly ONE [GlassTabBar] — the library's bar
///   plus its indicator lens — never a glass layer per icon.
/// * At level none there is no glass bar at all: the moving lens is a
///   tint + rim highlight, present only at that level.
/// * The level maps to the library quality: standard -> standard,
///   ultra -> premium.
/// * The selected tab sits on the flat HCT chassis
///   ([GlassTokens.dockChassisColor]); light and dark themes get
///   different chassis colors (tone 90 vs tone 4).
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
    testWidgets('floating dock has one glass bar, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(GlassTabBar), findsNothing,
            reason: 'level none must not build a glass bar');
        expect(find.byType(XushiLensHighlight), findsOneWidget,
            reason: 'level none keeps the tint + rim highlight lens');
      } else {
        expect(find.byType(GlassTabBar), findsOneWidget,
            reason: 'the glass Dock is a single GlassTabBar');
        expect(find.byType(XushiLensHighlight), findsNothing,
            reason: 'the highlight lens exists only at level none');
      }
      expect(
        find.descendant(
          of: find.byType(NavigationDock),
          matching: find.byType(OverflowBox),
        ),
        findsNothing,
        reason: 'the glyph-copy refraction source is gone',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('fixed dock has one glass bar, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level, floating: false));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(GlassTabBar), findsNothing,
            reason: 'the fixed Dock at level none has no glass bar');
        expect(find.byType(XushiLensHighlight), findsOneWidget);
      } else {
        expect(find.byType(GlassTabBar), findsOneWidget,
            reason: 'the fixed Dock is the same single glass bar');
        expect(find.byType(XushiLensHighlight), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('glass quality follows the level', (tester) async {
    await tester.pumpWidget(_dock(level: XushiGlassLevel.standard));
    await tester.pumpAndSettle();
    expect(tester.widget<GlassTabBar>(find.byType(GlassTabBar)).quality,
        GlassQuality.standard);
    await tester.pumpWidget(_dock(level: XushiGlassLevel.ultra));
    await tester.pumpAndSettle();
    expect(tester.widget<GlassTabBar>(find.byType(GlassTabBar)).quality,
        GlassQuality.premium);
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
        tester.widget<GlassTabBar>(find.byType(GlassTabBar)).indicatorColor;
    expect(lightChassis, isNotNull);
    expect(lightChassis!.a, closeTo(GlassTokens.dockChassisAlpha, 0.01),
        reason: 'the chassis is flat at alpha 0.85');

    await tester.pumpWidget(dock(ThemeMode.dark));
    await tester.pumpAndSettle();
    final darkChassis =
        tester.widget<GlassTabBar>(find.byType(GlassTabBar)).indicatorColor;
    expect(darkChassis, isNot(lightChassis),
        reason: 'dark theme must chassis the glass from its own tone');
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
