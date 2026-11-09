import 'package:flutter/material.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart'
    show GlassSurface;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's package-glass contract, after the flutter_liquid_glasses
/// integration:
///
/// * The floating Dock is exactly ONE package glass layer (its body
///   surface) — never one layer per icon, and no second filter for the
///   moving lens.
/// * The fixed (non-floating) Dock has no glass layer by design.
/// * The moving lens is a tint + rim highlight, present at every level.
/// * The old glyph-copy refraction source is gone: no duplicate row.
/// * Light and dark themes tint the glass from their own schemes.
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
    testWidgets('floating dock has one package glass layer, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(GlassSurface), findsNothing,
            reason: 'level none must not build a glass layer');
      } else {
        expect(find.byType(GlassSurface), findsOneWidget,
            reason: 'the Dock body is the one and only glass layer');
      }
      expect(find.byType(XushiLensHighlight), findsOneWidget,
          reason: 'the lens highlight is present at every level');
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

    testWidgets('fixed dock has no glass layer, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level, floating: false));
      await tester.pumpAndSettle();
      expect(find.byType(GlassSurface), findsNothing,
          reason: 'the fixed Dock is a plain surface by design');
      expect(find.byType(XushiLensHighlight), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('glass tint follows the light theme scheme', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: ThemeMode.light,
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
    ));
    await tester.pumpAndSettle();
    final surface =
        tester.widget<GlassSurface>(find.byType(GlassSurface));
    final lightFallback = surface.fallbackColor;
    final lightCover = surface.params.surfaceColor;
    expect(lightFallback, isNotNull);

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: ThemeMode.dark,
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
    ));
    await tester.pumpAndSettle();
    final darkSurface =
        tester.widget<GlassSurface>(find.byType(GlassSurface));
    expect(darkSurface.fallbackColor, isNot(lightFallback),
        reason: 'dark theme must tint the glass from its own scheme');
    expect(darkSurface.params.surfaceColor, isNot(equals(lightCover)),
        reason: 'dark theme must cover the glass with its own surface');
    expect(tester.takeException(), isNull);
  });

  testWidgets('ultra refracts, standard does not bend', (tester) async {
    await tester.pumpWidget(_dock(level: XushiGlassLevel.ultra));
    await tester.pumpAndSettle();
    final ultra =
        tester.widget<GlassSurface>(find.byType(GlassSurface)).params;
    expect(ultra.refractionAmount, lessThan(0),
        reason: 'ultra must bend the backdrop');
    expect(ultra.chromatic, greaterThan(0),
        reason: 'ultra must disperse');

    await tester.pumpWidget(_dock(level: XushiGlassLevel.standard));
    await tester.pumpAndSettle();
    final standard =
        tester.widget<GlassSurface>(find.byType(GlassSurface)).params;
    expect(standard.refractionAmount, 0,
        reason: 'standard is frosted blur, never fake refraction');
    expect(standard.chromatic, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping an item still selects it', (tester) async {
    final calls = <int>[];
    await tester.pumpWidget(
        _dock(level: XushiGlassLevel.ultra, onSelect: calls.add));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dock-item-2')));
    await tester.pumpAndSettle();
    expect(calls, [2]);
    expect(tester.takeException(), isNull);
  });
}
