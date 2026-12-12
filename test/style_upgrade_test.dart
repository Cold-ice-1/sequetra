import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/pages/page_widgets.dart';
import 'package:xushi/theme/design_tokens.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/global_glass.dart';

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

ColorScheme _scheme(Brightness b) => SchemeFactory.generate(
  seedArgb: xushiDefaultSeed,
  brightness: b,
  style: XushiColorStyle.tinted,
  pureBlack: false,
);

void main() {
  group('visual identity (style upgrade)', () {
    test('field pools stay inside one seed hue family', () {
      for (final b in Brightness.values) {
        final painter = LiquidFieldPainter(scheme: _scheme(b), phase: 0.18);
        final hues = painter.poolColors
            .map((c) => HSLColor.fromColor(c).hue)
            .toList();
        for (final h in hues) {
          var d = (h - hues.first).abs();
          if (d > 180) d = 360 - d;
          expect(d, lessThanOrEqualTo(64), reason: '$b hue spread');
        }
      }
    });

    test('rim tokens give an at-rest glass cue in both modes', () {
      expect(LiquidMaterialTokens.topRimAlphaLight, greaterThan(0.4));
      expect(LiquidMaterialTokens.topRimAlphaDark, greaterThan(0.25));
      expect(LiquidMaterialTokens.sheetMorphFromScale, lessThan(1));
    });
  });

  group('contrast (WCAG AA)', () {
    test('body and secondary text pass AA on the field base', () {
      for (final b in Brightness.values) {
        final scheme = _scheme(b);
        final base = LiquidFieldPainter(scheme: scheme, phase: 0).baseColor;
        expect(_contrast(scheme.onSurface, base), greaterThanOrEqualTo(4.5));
        expect(
          _contrast(scheme.onSurfaceVariant, base),
          greaterThanOrEqualTo(4.5),
          reason: '$b secondary text',
        );
        expect(
          _contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: '$b pill text',
        );
      }
    });
  });

  group('heading and sheet morph', () {
    testWidgets('page heading renders without eyebrow decoration', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PageHeading(title: '重要日', description: '每一个值得记住的日子。'),
          ),
        ),
      );
      expect(find.text('重要日'), findsOneWidget);
      expect(find.textContaining('DAYS'), findsNothing);
    });

    testWidgets('editor sheet morphs in and settles', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showEditorSheet<void>(context, const Text('编辑内容')),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('编辑内容'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('wide layout', () {
    testWidgets('module page caps content at the wide max width', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ModulePage(
              children: [SizedBox(height: 10, child: Text('x'))],
            ),
          ),
        ),
      );
      final width = tester.getSize(find.byType(ListView)).width;
      final content = tester.getSize(find.text('x')).width;
      expect(width, 1400);
      expect(content, lessThanOrEqualTo(LayoutTokens.wideContentMaxWidth));
    });
  });
}
