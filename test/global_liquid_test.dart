import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';
import 'package:xushi/ui/navigation_dock.dart';

void main() {
  group('dock proportion (reference bar)', () {
    test('selected cell expands, pill is a wide oval', () {
      final g = DockGeometry(
        width: 400,
        count: 4,
        weights: DockGeometry.weightsFor(4, 0),
      );
      final pill = g.lensRectFor(0, DockTokens.height);
      expect(pill.height, DockTokens.height - 2 * DockTokens.pillInset);
      // Wide oval, not a near-circle: reference pill is about 2.2:1.
      expect(pill.width / pill.height, greaterThan(2.0));
      expect(g.cellWidths[0], greaterThan(g.cellWidths[1] * 1.35));
      // Hit cells and visual cells are the same geometry.
      expect(g.indexForDx(g.cellRect(0, 62).right - 1), 0);
      expect(g.indexForDx(g.cellRect(0, 62).right + 1), 1);
      expect(g.fractionalForDx(g.cellCenter(2)), closeTo(2, 0.001));
      final mid = g.lensRectFor(0.5, DockTokens.height);
      expect(
        mid.center.dx,
        closeTo((g.cellCenter(0) + g.cellCenter(1)) / 2, 0.001),
      );
    });

    test('tokens match the measured reference proportion', () {
      expect(DockTokens.height, 62);
      expect(DockTokens.sideMargin, 16);
      expect(DockTokens.bottomMargin, 14);
      expect(DockTokens.iconSize, 24);
      expect(DockTokens.labelSize, 11);
    });
  });

  group('colour field', () {
    test('light field is a restrained seed family, never pastel rainbow', () {
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: Brightness.light,
        style: XushiColorStyle.tinted,
        pureBlack: false,
      );
      final painter = LiquidFieldPainter(scheme: scheme, phase: 0);
      expect(painter.baseColor, const Color(0xFFEDF2FA));
      for (final pool in painter.poolColors) {
        final hsl = HSLColor.fromColor(pool);
        expect(hsl.lightness, inInclusiveRange(0.75, 0.97));
        expect(hsl.saturation, inInclusiveRange(0.09, 0.40));
      }
    });

    test('dark field is deep blue-teal, never flat black', () {
      final scheme = SchemeFactory.generate(
        seedArgb: xushiDefaultSeed,
        brightness: Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: false,
      );
      final painter = LiquidFieldPainter(scheme: scheme, phase: 0);
      expect(painter.baseColor, const Color(0xFF05070D));
      for (final pool in painter.poolColors) {
        final hsl = HSLColor.fromColor(pool);
        expect(hsl.lightness, inInclusiveRange(0.15, 0.36));
        expect(hsl.saturation, inInclusiveRange(0.25, 0.65));
      }
    });
  });

  group('global glass surfaces', () {
    Widget harness(XushiGlassLevel level, LiquidBackdropBundle bundle) {
      return MaterialApp(
        home: LiquidGlassScope(
          backdrops: bundle,
          level: level,
          child: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: BackdropLayer(
                    backdrop: bundle.field,
                    child: LiquidBackground(level: level),
                  ),
                ),
                const Center(
                  child: LiquidGlassPanel(
                    capsule: true,
                    refract: true,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('glass'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('ultra mounts a true DrawBackdrop over the field', (
      tester,
    ) async {
      final bundle = LiquidBackdropBundle();
      addTearDown(bundle.dispose);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: harness(XushiGlassLevel.ultra, bundle),
        ),
      );
      await tester.pump();
      expect(find.byType(DrawBackdrop), findsOneWidget);
      expect(find.byType(LiquidBackground), findsOneWidget);
    });

    testWidgets('none mounts no backdrop element, clean solid surface', (
      tester,
    ) async {
      final bundle = LiquidBackdropBundle();
      addTearDown(bundle.dispose);
      await tester.pumpWidget(harness(XushiGlassLevel.none, bundle));
      await tester.pump();
      expect(find.byType(DrawBackdrop), findsNothing);
      expect(find.text('glass'), findsOneWidget);
    });

    testWidgets('add button is a labelled cheap-material control that taps', (
      tester,
    ) async {
      final bundle = LiquidBackdropBundle();
      addTearDown(bundle.dispose);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidGlassScope(
            backdrops: bundle,
            level: XushiGlassLevel.standard,
            child: Scaffold(
              body: Center(
                child: LiquidAddButton(onPressed: () => taps++, tooltip: '新建'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(CupertinoIcons.plus));
      await tester.pump();
      expect(taps, 1);
      // Perf guardrail: small controls never sample the backdrop.
      expect(find.byType(DrawBackdrop), findsNothing);
    });
  });
}
