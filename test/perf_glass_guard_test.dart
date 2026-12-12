import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';
import 'package:xushi/ui/navigation_dock.dart';

/// Performance guardrails for the 0.4.3 glass diet. 0.4.2 stuttered
/// everywhere (worst on double-tap) because the colour field repainted
/// every frame and every chip/button/sheet sampled the backdrop.
/// These tests pin the budget so the effect cannot creep back.
void main() {
  testWidgets('colour field is static: no per-frame repaint driver', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: LiquidBackground(level: XushiGlassLevel.ultra)),
    );
    expect(
      find.descendant(
        of: find.byType(LiquidBackground),
        matching: find.byType(AnimatedBuilder),
      ),
      findsNothing,
    );
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(LiquidBackground),
        matching: find.byType(CustomPaint),
      ),
    );
    final painter = paint.painter! as LiquidFieldPainter;
    expect(painter.phase, LiquidBackground.phase);
    // Advancing time must not change the painter.
    await tester.pump(const Duration(seconds: 5));
    final later = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(LiquidBackground),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((later.painter! as LiquidFieldPainter).phase, painter.phase);
  });

  testWidgets('small controls use cheap material, never DrawBackdrop', (
    tester,
  ) async {
    final bundle = LiquidBackdropBundle();
    addTearDown(bundle.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassScope(
          backdrops: bundle,
          level: XushiGlassLevel.ultra,
          child: Scaffold(
            body: Column(
              children: [
                LiquidAddButton(onPressed: () {}, tooltip: '新建'),
                LiquidGlassButton(onPressed: () {}, child: const Text('保存')),
                LiquidChip(label: '专注', selected: true, onSelected: (_) {}),
                const LiquidGlassPanel(
                  prominent: true,
                  overContent: true,
                  child: SizedBox(width: 200, height: 80),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DrawBackdrop), findsNothing);
  });

  testWidgets('only an opted-in chrome panel refracts', (tester) async {
    final bundle = LiquidBackdropBundle();
    addTearDown(bundle.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassScope(
          backdrops: bundle,
          level: XushiGlassLevel.ultra,
          child: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: BackdropLayer(
                    backdrop: bundle.field,
                    child: const LiquidBackground(level: XushiGlassLevel.ultra),
                  ),
                ),
                const Center(
                  child: LiquidGlassPanel(
                    capsule: true,
                    prominent: true,
                    refract: true,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('brand'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(DrawBackdrop), findsOneWidget);
  });

  test('dock optics stay inside the perf budget at ultra', () {
    final style = DockLiquidStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: ColorScheme.fromSeed(seedColor: Colors.blue),
    );
    expect(style.panelBlur, lessThanOrEqualTo(8));
    expect(style.panelLensHeight, lessThanOrEqualTo(24));
    expect(style.panelLensAmount, lessThanOrEqualTo(24));
    expect(style.pillLensHeight, lessThanOrEqualTo(10));
    expect(style.pillLensAmount, lessThanOrEqualTo(14));
    expect(style.chromaticAberration, isFalse);
  });

  test('panel optics stay inside the perf budget at ultra', () {
    final style = LiquidGlassStyle.resolve(
      level: XushiGlassLevel.ultra,
      scheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      prominent: true,
    );
    expect(style.blur, lessThanOrEqualTo(5));
    expect(style.lensHeight, lessThanOrEqualTo(16));
    expect(style.chromaticAberration, isFalse);
  });
}
