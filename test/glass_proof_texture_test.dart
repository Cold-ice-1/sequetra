import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/ui/liquid_glass.dart';

Future<Uint8List> _capture(WidgetTester tester, Key key, int scale) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scale.toDouble());
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final bytes = Uint8List.fromList(data.buffer.asUint8List());
    image.dispose();
    return bytes;
  }))!;
}

/// The theme centre's proof card is gone, so the test mounts its own
/// stationary striped backdrop with a draggable ultra-glass pill over
/// it: the texture must stay fixed in space while the glass moves.
class _ProofCard extends StatefulWidget {
  const _ProofCard();

  @override
  State<_ProofCard> createState() => _ProofCardState();
}

class _ProofCardState extends State<_ProofCard> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: SizedBox(
        height: 148,
        child: Stack(
          children: [
            Positioned.fill(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 56; i++)
                    Expanded(
                      child: ColoredBox(
                        color: i.isEven ? Colors.black : Colors.white,
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              left: _dx,
              top: 46,
              child: GestureDetector(
                onHorizontalDragUpdate: (details) =>
                    setState(() => _dx += details.delta.dx),
                child: const LiquidGlassSurface(
                  level: XushiGlassLevel.ultra,
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                  child: SizedBox(
                    width: 160,
                    height: 56,
                    child: Center(child: Text('极致 · 可拖动')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  for (final scale in [1, 2]) {
    testWidgets(
      'proof card has stationary visible texture during drag at ${scale}x',
      (tester) async {
        tester.view.physicalSize = Size(600.0 * scale, 900.0 * scale);
        tester.view.devicePixelRatio = scale.toDouble();
        addTearDown(tester.view.reset);
        const key = ValueKey('proof-texture-capture');
        await tester.pumpWidget(
          const MaterialApp(
            home: RepaintBoundary(
              key: key,
              child: Scaffold(body: _ProofCard()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        final pill = find.text('极致 · 可拖动');
        await tester.runAsync(() async {
          for (
            var i = 0;
            i < 40 && GlassProgram.state.value == GlassProgramState.loading;
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pump();
        expect(GlassProgram.state.value, GlassProgramState.ready);
        if (ui.ImageFilter.isShaderFilterSupported) {
          expect(GlassProgram.usageFailed, isFalse);
          expect(GlassDiagnostics.instance.fallbackActive, isFalse);
        } else {
          expect(GlassProgram.usageFailed, isTrue);
          expect(GlassDiagnostics.instance.fallbackActive, isTrue);
          expect(GlassDiagnostics.instance.fallbackReason, isNotNull);
        }
        final card = find.ancestor(
          of: pill,
          matching: find.byWidgetPredicate(
            (w) => w is SizedBox && w.height == 148,
          ),
        );
        final surface = find.ancestor(
          of: pill,
          matching: find.byType(LiquidGlassSurface),
        );
        final bounds = tester.getRect(card);
        final initialLeft = tester.getRect(surface).left;
        final first = await _capture(tester, key, scale);
        var edges = 0;
        var samples = 0;
        for (
          var y = ((bounds.top + 60) * scale).round();
          y < (bounds.top + 90) * scale;
          y++
        ) {
          for (
            var x = ((bounds.left + 180) * scale).round();
            x < (bounds.left + 380) * scale - 1;
            x++
          ) {
            final i = (y * 600 * scale + x) * 4;
            final j = i + 4;
            final difference =
                (first[i] - first[j]).abs() +
                (first[i + 1] - first[j + 1]).abs() +
                (first[i + 2] - first[j + 2]).abs();
            if (difference >= 30) edges++;
            samples++;
          }
        }
        debugPrint(
          'proof texture scale=$scale high-contrast edges=$edges/$samples',
        );
        expect(
          edges / samples,
          greaterThan(.03),
          reason: 'The proof backdrop needs distinct detail, not only a smooth gradient.',
        );
        final gesture = await tester.startGesture(tester.getCenter(pill));
        for (final dx in [40.0, 40.0, 40.0]) {
          await gesture.moveBy(Offset(dx, 0));
          await tester.pump();
        }
        await gesture.up();
        await tester.pump();
        expect(tester.getRect(surface).left, greaterThan(initialLeft + 40));
        final moved = await _capture(tester, key, scale);
        var difference = 0;
        var count = 0;
        // This strip is outside both the initial and the moved pill.
        for (
          var y = ((bounds.top + 60) * scale).round();
          y < (bounds.top + 90) * scale;
          y++
        ) {
          for (
            var x = ((bounds.left + 320) * scale).round();
            x < (bounds.left + 380) * scale;
            x++
          ) {
            final i = (y * 600 * scale + x) * 4;
            for (var c = 0; c < 3; c++) {
              difference += (first[i + c] - moved[i + c]).abs();
              count++;
            }
          }
        }
        expect(
          difference / count,
          lessThan(.5),
          reason: 'The texture must stay fixed while the glass moves.',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
