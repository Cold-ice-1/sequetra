import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xushi/main.dart';
import 'package:xushi/perf/frame_stats.dart';
import 'package:xushi/ui/liquid_glass.dart';

/// Guided tour over the real app (beta.3): all four modules, the theme
/// center, and a real quick-add flow that writes a study task.
/// Prints FRAMESTATS / GLASSDIAG lines for the CI log.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester,
      [Duration step = const Duration(milliseconds: 120)]) async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(step);
    }
  }

  Future<void> shot(String name) async {
    await IntegrationTestWidgetsFlutterBinding.instance
        .convertFlutterSurfaceToImage();
    // Screenshots are captured by the driver side; the call above
    // prepares the surface. A tiny delay lets the frame land.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    stdout.writeln('SHOT $name');
  }

  testWidgets('sequetra beta.3 tour', (tester) async {
    await tester.pumpWidget(const XushiLabApp());
    await settle(tester, const Duration(milliseconds: 250));

    // Days module (seeded with a yearly New Year countdown).
    expect(find.text('距离「新年」'), findsOneWidget);
    await shot('01-days');

    // Theme center.
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await settle(tester);
    expect(find.text('主题模式'), findsOneWidget);
    await shot('02-theme-center');
    await tester.scrollUntilVisible(find.text('液态玻璃'), 300,
        scrollable: find.byType(Scrollable).first);
    await settle(tester);
    await shot('03-theme-glass');
    // Glass lab: the package-glass verification page (draggable lens over
    // scrolling colour content, refraction vs. blur comparison).
    await tester.scrollUntilVisible(find.text('打开玻璃验证页'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('打开玻璃验证页'));
    await settle(tester);
    expect(find.text('玻璃验证'), findsOneWidget);
    await shot('07-glass-lab');
    // Horizontal drag only: a vertical drag would also scroll the list
    // under the lens and fight the lens gesture.
    await tester.drag(find.byKey(const ValueKey('glass-lab-lens')),
        const Offset(120, 0));
    await settle(tester);
    await shot('08-glass-lab-dragged');
    await tester.tap(
        find.byKey(const ValueKey('glass-lab-refraction-switch')));
    await settle(tester);
    await shot('09-glass-lab-no-refraction');
    await tester.pageBack();
    await settle(tester);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await settle(tester);

    // Focus module.
    await tester.tap(find.byIcon(Icons.timer_outlined));
    await settle(tester);
    expect(find.text('今日专注'), findsOneWidget);
    await shot('04-focus');

    // Study module + real quick-add through the physical sheet.
    await tester.tap(find.byIcon(Icons.auto_stories_outlined));
    await settle(tester);
    expect(find.text('今日任务'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add).last);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '巡演任务：验证快速新建');
    await tester.tap(find.text('保存任务'));
    await settle(tester);
    expect(find.text('巡演任务：验证快速新建'), findsOneWidget);
    await shot('05-study-after-add');

    // Schedule module.
    await tester.tap(find.byIcon(Icons.event_note_outlined));
    await settle(tester);
    await shot('06-schedule');

    final f = FrameStats.instance;
    if (f.sampleCount == 0) {
      stdout.writeln(
          'FRAMESTATS frames=${f.totalFrames} samples=0 status=no_samples');
    } else {
      stdout.writeln(
          'FRAMESTATS frames=${f.totalFrames} samples=${f.sampleCount} '
          'avgBuild=${f.avgBuildMs.toStringAsFixed(2)}ms '
          'avgRaster=${f.avgRasterMs.toStringAsFixed(2)}ms '
          'p95Total=${f.p95TotalMs.toStringAsFixed(2)}ms '
          'p99Total=${f.p99TotalMs.toStringAsFixed(2)}ms '
          'worst=${f.worstTotalMs.toStringAsFixed(2)}ms '
          'over16.7=${f.overBudget60.toStringAsFixed(1)}% '
          'over11.1=${f.overBudget90.toStringAsFixed(1)}% '
          'over8.3=${f.overBudget120.toStringAsFixed(1)}%');
    }
    final gd = GlassDiagnostics.instance;
    stdout.writeln('PKGGLASSDIAG shaderFilterSupported='
        '${ui.ImageFilter.isShaderFilterSupported} backend='
        '${ui.ImageFilter.isShaderFilterSupported ? 'impeller-refraction' : 'blur-fallback'}');
    stdout.writeln('GLASSDIAG backend=${gd.backendLabel} '
        'state=${gd.programState.name} requested=${gd.requestedLevel.name} '
        'fallback=${gd.fallbackActive} reason=${gd.fallbackReason} '
        'failure=${gd.failureReason} dpr=${gd.devicePixelRatio}');
  });
}
