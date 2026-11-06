import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/pages/theme_center.dart';
import 'package:xushi/theme/theme_settings.dart';
import 'package:xushi/theme/theme_store.dart';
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

void main() {
  for (final scale in [1, 2]) {
    testWidgets(
        'proof card has stationary visible texture during drag at ${scale}x',
        (tester) async {
      tester.view.physicalSize = Size(600.0 * scale, 900.0 * scale);
      tester.view.devicePixelRatio = scale.toDouble();
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'xushi_theme_v1':
            const ThemeSettings(glassLevel: XushiGlassLevel.ultra).encode(),
      });
      final services = await Services.load();
      final store = ThemeStore();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        store.dispose();
        services.days.dispose();
        services.study.dispose();
        services.schedule.dispose();
        services.focus.dispose();
      });
      const key = ValueKey('proof-texture-capture');
      await tester.pumpWidget(MaterialApp(
          home: RepaintBoundary(
        key: key,
        child: ServicesScope(
            services: services,
            child: ThemeCenterPage(store: store, onBack: () {})),
      )));
      await tester.pump(const Duration(milliseconds: 350));
      final pill = find.text('极致 · 可拖动');
      await tester.scrollUntilVisible(pill, 180,
          scrollable: find.byType(Scrollable).first);
      final position =
          tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      position
          .jumpTo((position.pixels - 250).clamp(0.0, position.maxScrollExtent));
      await tester.runAsync(() async {
        for (var i = 0;
            i < 40 && GlassProgram.state.value == GlassProgramState.loading;
            i++) {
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
        matching:
            find.byWidgetPredicate((w) => w is SizedBox && w.height == 148),
      );
      final surface =
          find.ancestor(of: pill, matching: find.byType(LiquidGlassSurface));
      final bounds = tester.getRect(card);
      final initialLeft = tester.getRect(surface).left;
      final first = await _capture(tester, key, scale);
      var edges = 0;
      var samples = 0;
      for (var y = ((bounds.top + 60) * scale).round();
          y < (bounds.top + 90) * scale;
          y++) {
        for (var x = ((bounds.left + 180) * scale).round();
            x < (bounds.left + 380) * scale - 1;
            x++) {
          final i = (y * 600 * scale + x) * 4;
          final j = i + 4;
          final difference = (first[i] - first[j]).abs() +
              (first[i + 1] - first[j + 1]).abs() +
              (first[i + 2] - first[j + 2]).abs();
          if (difference >= 30) edges++;
          samples++;
        }
      }
      debugPrint(
          'proof texture scale=$scale high-contrast edges=$edges/$samples');
      expect(edges / samples, greaterThan(.03),
          reason:
              'The proof backdrop needs distinct detail, not only a smooth gradient.');
      final gesture = await tester.startGesture(tester.getCenter(pill));
      for (final dx in [30.0, 60.0, 60.0]) {
        await gesture.moveBy(Offset(dx, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();
      expect(tester.getRect(surface).left, greaterThan(initialLeft + 40));
      final moved = await _capture(tester, key, scale);
      var difference = 0;
      var count = 0;
      // This strip is outside both the moving lens and the standard pill.
      for (var y = ((bounds.top + 60) * scale).round();
          y < (bounds.top + 90) * scale;
          y++) {
        for (var x = ((bounds.left + 320) * scale).round();
            x < (bounds.left + 380) * scale;
            x++) {
          final i = (y * 600 * scale + x) * 4;
          for (var c = 0; c < 3; c++) {
            difference += (first[i + c] - moved[i + c]).abs();
            count++;
          }
        }
      }
      expect(difference / count, lessThan(.5),
          reason: 'The texture must stay fixed while the glass moves.');
      expect(tester.takeException(), isNull);
    });
  }
}
