import 'package:flutter/material.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart'
    show GlassSurface;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/glass_adapter.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// The Dock's package-glass contract, after the flutter_liquid_glasses
/// integration and the dual-layer lens:
///
/// * The floating Dock is exactly TWO package glass layers (its body
///   surface and the moving lens) — never one layer per icon.
/// * The fixed (non-floating) Dock has one glass layer (the lens only);
///   its body is a plain surface by design.
/// * At level none there is no glass layer at all: the moving lens is a
///   tint + rim highlight, present only at that level.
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
    testWidgets('floating dock has two package glass layers, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(GlassSurface), findsNothing,
            reason: 'level none must not build a glass layer');
        expect(find.byType(XushiLensHighlight), findsOneWidget,
            reason: 'level none keeps the tint + rim highlight lens');
      } else {
        // Body surface first in tree order, lens second.
        expect(find.byType(GlassSurface), findsNWidgets(2),
            reason: 'the Dock body and the moving lens are the two layers');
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

    testWidgets('fixed dock has only the lens glass layer, level=$level',
        (tester) async {
      await tester.pumpWidget(_dock(level: level, floating: false));
      await tester.pumpAndSettle();
      if (level == XushiGlassLevel.none) {
        expect(find.byType(GlassSurface), findsNothing,
            reason: 'the fixed Dock at level none has no glass layer');
        expect(find.byType(XushiLensHighlight), findsOneWidget);
      } else {
        expect(find.byType(GlassSurface), findsOneWidget,
            reason: 'the fixed Dock keeps only the lens layer');
        expect(find.byType(XushiLensHighlight), findsNothing);
      }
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
    // Body surface first in tree order, lens second.
    final surface = tester
        .widget<GlassSurface>(find.byType(GlassSurface).first);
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
    final darkSurface = tester
        .widget<GlassSurface>(find.byType(GlassSurface).first);
    expect(darkSurface.fallbackColor, isNot(lightFallback),
        reason: 'dark theme must tint the glass from its own scheme');
    expect(darkSurface.params.surfaceColor, isNot(equals(lightCover)),
        reason: 'dark theme must cover the glass with its own surface');
    expect(tester.takeException(), isNull);
  });

  testWidgets('ultra refracts, standard does not bend', (tester) async {
    await tester.pumpWidget(_dock(level: XushiGlassLevel.ultra));
    await tester.pumpAndSettle();
    // Body surface first, lens second in tree order.
    final ultra = tester
        .widget<GlassSurface>(find.byType(GlassSurface).first)
        .params;
    expect(ultra.refractionAmount, lessThan(0),
        reason: 'ultra must bend the backdrop');
    expect(ultra.chromatic, greaterThan(0),
        reason: 'ultra must disperse');
    final ultraLens = tester
        .widget<GlassSurface>(find.byType(GlassSurface).last)
        .params;
    expect(ultraLens.refractionAmount, lessThan(0),
        reason: 'the ultra lens must bend the backdrop too');
    expect(ultraLens.chromatic, greaterThan(0));

    await tester.pumpWidget(_dock(level: XushiGlassLevel.standard));
    await tester.pumpAndSettle();
    final standard = tester
        .widget<GlassSurface>(find.byType(GlassSurface).first)
        .params;
    expect(standard.refractionAmount, 0,
        reason: 'standard is frosted blur, never fake refraction');
    expect(standard.chromatic, 0);
    final standardLens = tester
        .widget<GlassSurface>(find.byType(GlassSurface).last)
        .params;
    expect(standardLens.refractionAmount, 0,
        reason: 'the standard lens is frosted blur too');
    expect(standardLens.chromatic, 0);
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
