import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/controls.dart';
import 'package:xushi/ui/global_glass.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Design-system material tokens and cheap-material motion (0.4.4).
/// The perf guardrails in perf_glass_guard_test still pin the true
/// refraction budget; these pin the material language and prove the
/// new press/knob motion adds no backdrop sample and rests still.
void main() {
  test('material tokens match the reference card rules', () {
    expect(LiquidMaterialTokens.featuredTintAlphaLight, 0.85);
    expect(LiquidMaterialTokens.featuredTintAlphaDark, 0.62);
    expect(LiquidMaterialTokens.frostBlur, 3);
    expect(LiquidMaterialTokens.rimAlphaLight, 0);
    expect(
      LiquidMaterialTokens.rimAlphaDark,
      greaterThan(LiquidMaterialTokens.rimAlphaLight),
    );
    // Long-form dark surface stays more opaque than the featured card.
    expect(
      LiquidMaterialTokens.groupedAlphaDark,
      greaterThan(LiquidMaterialTokens.featuredTintAlphaDark),
    );
    expect(LiquidMaterialTokens.concentricRadius(32, 4), 28);
    expect(LiquidMaterialTokens.concentricRadius(10, 20), 0);
  });

  test('dock lens clears while travelling, tinted at rest', () {
    expect(DockLiquidLens.travelClarity(1), 0);
    expect(DockLiquidLens.travelClarity(1.5), 1);
    expect(DockLiquidLens.travelClarity(0.25), 0.5);
    expect(DockLiquidLens.tintAlphaFactor(0), 1);
    expect(DockLiquidLens.tintAlphaFactor(1), lessThan(0.35));
  });

  test('knob swells mid-crossing and settles at both ends', () {
    expect(XushiToggle.knobScaleFor(0), 1);
    expect(XushiToggle.knobScaleFor(1), 1);
    expect(XushiToggle.knobScaleFor(0.5), greaterThan(1.3));
  });

  testWidgets('press swell grows, springs back, samples no backdrop', (
    tester,
  ) async {
    final bundle = LiquidBackdropBundle();
    addTearDown(bundle.dispose);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassScope(
          backdrops: bundle,
          level: XushiGlassLevel.ultra,
          child: Scaffold(
            body: Center(
              child: LiquidGlassButton(
                onPressed: () => taps++,
                child: const Text('保存'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(DrawBackdrop), findsNothing);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LiquidGlassButton)),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final transform = tester.widget<Transform>(
      find
          .descendant(
            of: find.byType(LiquidPressable),
            matching: find.byType(Transform),
          )
          .first,
    );
    expect(transform.transform.getMaxScaleOnAxis(), greaterThan(1.01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    final settled = tester.widget<Transform>(
      find
          .descendant(
            of: find.byType(LiquidPressable),
            matching: find.byType(Transform),
          )
          .first,
    );
    expect(settled.transform.getMaxScaleOnAxis(), closeTo(1, 0.01));
    expect(find.byType(DrawBackdrop), findsNothing);
  });

  testWidgets('toggle crossing animates and settles, no backdrop', (
    tester,
  ) async {
    var value = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Center(
              child: XushiToggle(
                value: value,
                onChanged: (v) => setState(() => value = v),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(XushiToggle));
    await tester.pump(const Duration(milliseconds: 170));
    expect(value, isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(DrawBackdrop), findsNothing);
  });

  testWidgets('featured and grouped alphas resolve by brightness', (
    tester,
  ) async {
    final bundle = LiquidBackdropBundle();
    addTearDown(bundle.dispose);
    late Color featuredDark;
    late Color groupedDark;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: LiquidGlassScope(
          backdrops: bundle,
          level: XushiGlassLevel.ultra,
          child: Builder(
            builder: (context) {
              featuredDark = featuredSurfaceOf(context);
              groupedDark = groupedSurfaceOf(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(featuredDark.a, closeTo(0.62, 0.01));
    expect(groupedDark.a, closeTo(0.74, 0.01));
  });
}
