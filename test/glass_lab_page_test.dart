import 'package:flutter/material.dart';
import 'package:flutter_liquid_glasses/flutter_liquid_glasses.dart'
    show GlassSurface;
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/pages/glass_lab_page.dart';

/// The glass lab verification page: a draggable refractive lens over
/// scrolling colour content, with optics switches. In widget tests there
/// is no Impeller, so the package renders its honest blur fallback — these
/// tests assert structure, drag behaviour and optics wiring, not pixels.
void main() {
  testWidgets('lab page shows a draggable lens over scrolling content',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GlassLabPage()));
    await tester.pumpAndSettle();
    expect(find.text('玻璃验证'), findsOneWidget);
    expect(find.byKey(const ValueKey('glass-lab-lens')), findsOneWidget);
    expect(find.text('折射镜片 · 可拖动'), findsOneWidget);
    expect(find.byKey(const ValueKey('glass-lab-standard-pill')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('glass-lab-refraction-switch')),
        findsOneWidget);

    // A horizontal drag moves the lens (a vertical drag would also scroll
    // the list under it and fight the lens gesture).
    final before =
        tester.getRect(find.byKey(const ValueKey('glass-lab-lens')));
    await tester.drag(find.byKey(const ValueKey('glass-lab-lens')),
        const Offset(80, 0));
    await tester.pumpAndSettle();
    final after =
        tester.getRect(find.byKey(const ValueKey('glass-lab-lens')));
    expect(after.left, greaterThan(before.left));
    expect(after.top, closeTo(before.top, 0.01));

    // Switching refraction off zeroes the lens optics: the same lens
    // becomes the frosted comparison instead of fake refraction.
    await tester.tap(
        find.byKey(const ValueKey('glass-lab-refraction-switch')));
    await tester.pump();
    final params = tester
        .widget<GlassSurface>(find.descendant(
          of: find.byKey(const ValueKey('glass-lab-lens')),
          matching: find.byType(GlassSurface),
        ))
        .params;
    expect(params.refractionAmount, 0);
    expect(params.refractionHeight, 0);
    expect(params.chromatic, 0);
    expect(params.depthEffect, 0);

    // The colour content underneath still scrolls.
    await tester.flingFrom(const Offset(350, 150), const Offset(0, -300),
        1000);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('glass-lab-lens')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lab page reports the glass backend honestly',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GlassLabPage()));
    await tester.pumpAndSettle();
    expect(find.textContaining('后端'), findsOneWidget);
    expect(find.textContaining('模拟器为软件渲染'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
