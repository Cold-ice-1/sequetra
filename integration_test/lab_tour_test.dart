import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/perf/frame_stats.dart';
import 'package:xushi/ui/liquid_glass.dart';

/// Scripted tour of the phase-1 lab on a real device/emulator: exercises
/// the dock (tap + drag), the pushed theme center, the physical sheet and
/// tab switches, capturing screenshots and the app's own FrameTiming
/// aggregates at the end. Numbers printed here are measured on whatever
/// runs the test — the workflow labels the environment.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lab tour', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const XushiLabApp());
    await tester.pump(const Duration(seconds: 1));

    Future<void> shot(String name) async {
      try {
        await binding.convertFlutterSurfaceToImage();
        await binding.takeScreenshot(name);
      } catch (e) {
        debugPrint('SCREENSHOT $name failed: $e');
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    await shot('01-days');

    // Dock drag: from 重要日 toward 学习计划 (exercises the follow spring).
    final start = tester.getCenter(find.byIcon(Icons.calendar_month_outlined));
    final end = tester.getCenter(find.byIcon(Icons.auto_stories_outlined));
    await tester.timedDragFrom(
      start,
      Offset(end.dx - start.dx, 0),
      const Duration(milliseconds: 700),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await shot('02-study-after-dock-drag');

    // Open the physical sheet from the study page, drag it to the top stop.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump(const Duration(milliseconds: 900));
    await shot('03-sheet-half');
    await tester.timedDragFrom(
      const Offset(200, 500),
      const Offset(0, -260),
      const Duration(milliseconds: 600),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await shot('04-sheet-full');
    // Dismiss the sheet via the scrim.
    await tester.tapAt(const Offset(200, 60));
    await tester.pump(const Duration(milliseconds: 700));

    // Push the theme center (tests the shared-motion page transition).
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pump(const Duration(milliseconds: 1000));
    await shot('05-theme-center');

    // Scroll to the Liquid Glass section and switch to Ultra.
    final centerList = find.ancestor(
      of: find.text('主题设计'),
      matching: find.byType(ListView),
    );
    await tester.dragUntilVisible(
      find.text('Ultra'),
      centerList,
      const Offset(0, -300),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Ultra'));
    await tester.pump(const Duration(milliseconds: 800));
    await shot('06-glass-ultra');

    // Back out (page pop), then switch tabs a few times for timing samples.
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await tester.pump(const Duration(milliseconds: 800));
    for (final icon in [
      Icons.timer_outlined,
      Icons.event_note_outlined,
      Icons.calendar_month_outlined,
    ]) {
      await tester.tap(find.byIcon(icon));
      await tester.pump(const Duration(milliseconds: 700));
    }
    await shot('07-back-to-days');

    final f = FrameStats.instance;
    final gd = GlassDiagnostics.instance;
    debugPrint('GLASSDIAG state=${gd.programState.name} '
        'requested=${gd.requestedLevel.name} '
        'fallback=${gd.fallbackActive} '
        'reason=${gd.fallbackReason ?? gd.failureReason ?? 'none'} '
        'dpr=${gd.devicePixelRatio}');
    debugPrint('FRAMESTATS samples=${f.sampleCount} total=${f.totalFrames} '
        'over16.7=${f.overBudget60.toStringAsFixed(1)}% '
        'over8.3=${f.overBudget120.toStringAsFixed(1)}% '
        'avgBuildMs=${f.avgBuildMs.toStringAsFixed(2)} '
        'p95BuildMs=${f.p95BuildMs.toStringAsFixed(2)} '
        'avgRasterMs=${f.avgRasterMs.toStringAsFixed(2)} '
        'p95RasterMs=${f.p95RasterMs.toStringAsFixed(2)} '
        'worstTotalMs=${f.worstTotalMs.toStringAsFixed(2)}');
  });
}
