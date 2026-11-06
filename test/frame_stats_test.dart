import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/perf/frame_stats.dart';

ui.FrameTiming _frame(int totalMs) => _frameMicros(totalMs * 1000);

ui.FrameTiming _frameMicros(int totalUs) => ui.FrameTiming(
      vsyncStart: 0,
      buildStart: 0,
      buildFinish: 2000,
      rasterStart: 2000,
      rasterFinish: totalUs,
      rasterFinishWallTime: totalUs,
    );

void main() {
  testWidgets('statistics include every reported batch and refresh after reset',
      (tester) async {
    final stats = FrameStats.instance;
    stats.reset();
    final report = tester.binding.platformDispatcher.onReportTimings!;
    report([_frame(10)]);
    expect(stats.sampleCount, 1);
    expect(stats.worstTotalMs, 10);
    report([_frame(40)]);
    expect(stats.sampleCount, 2);
    expect(stats.totalFrames, 2);
    expect(stats.worstTotalMs, 40,
        reason: 'Current statistics must include the latest reported frames.');
    expect(stats.p95TotalMs, 40);
    expect(stats.p99TotalMs, 40);
    expect(stats.avgRasterMs, 23);
    expect(stats.overBudget60, 50);
    stats.reset();
    report([_frame(6)]);
    expect(stats.sampleCount, 1);
    expect(stats.worstTotalMs, 6,
        reason: 'The first batch after reset must be reflected immediately.');
    expect(stats.overBudget60, 0);
    stats.reset();
  });
  testWidgets('last throttled batch notifies even when frames stop',
      (tester) async {
    final stats = FrameStats.instance;
    stats.reset();
    var notifications = 0;
    void listener() => notifications++;
    stats.addListener(listener);
    try {
      final report = tester.binding.platformDispatcher.onReportTimings!;
      report([_frame(10)]);
      report([_frame(40)]);
      expect(notifications, 1);
      expect(stats.worstTotalMs, 40);
      await tester.pump(const Duration(milliseconds: 499));
      expect(notifications, 1);
      await tester.pump(const Duration(milliseconds: 1));
      expect(notifications, 2);
      expect(stats.worstTotalMs, 40);
    } finally {
      stats.removeListener(listener);
      stats.reset();
    }
  });

  testWidgets('reset cancels pending notifications and starts a fresh window',
      (tester) async {
    final stats = FrameStats.instance;
    stats.reset();
    var notifications = 0;
    void listener() => notifications++;
    stats.addListener(listener);
    try {
      final report = tester.binding.platformDispatcher.onReportTimings!;
      report([_frame(10)]);
      report([_frame(40)]);
      expect(notifications, 1);
      stats.reset();
      expect(notifications, 2);
      await tester.pump(const Duration(milliseconds: 500));
      expect(notifications, 2);
      report([_frame(6)]);
      expect(notifications, 3);
      expect(stats.worstTotalMs, 6);
    } finally {
      stats.removeListener(listener);
      stats.reset();
    }
  });

  testWidgets('statistics retain only the latest 600 frames', (tester) async {
    final stats = FrameStats.instance;
    stats.reset();
    try {
      tester.binding.platformDispatcher.onReportTimings!(
          [_frame(100), ...List.generate(600, (_) => _frame(10))]);
      expect(stats.totalFrames, 601);
      expect(stats.sampleCount, 600);
      expect(stats.worstTotalMs, 10);
      expect(stats.p95TotalMs, 10);
      expect(stats.overBudget60, 0);
    } finally {
      stats.reset();
    }
  });
  testWidgets('visible diagnostics show the final throttled batch',
      (tester) async {
    final stats = FrameStats.instance;
    stats.reset();
    try {
      await tester.pumpWidget(MaterialApp(
        home: AnimatedBuilder(
          animation: stats,
          builder: (context, _) =>
              Text('${stats.sampleCount}/${stats.worstTotalMs}'),
        ),
      ));
      final report = tester.binding.platformDispatcher.onReportTimings!;
      report([_frame(10)]);
      await tester.pump();
      expect(find.text('1/10.0'), findsOneWidget);
      report([_frame(40)]);
      await tester.pump();
      expect(find.text('1/10.0'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('2/40.0'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      stats.reset();
    }
  });
  testWidgets('60, 90 and 120 Hz thresholds use the stated boundaries',
      (tester) async {
    final stats = FrameStats.instance;
    stats.reset();
    try {
      tester.binding.platformDispatcher.onReportTimings!([
        _frameMicros(8300),
        _frameMicros(8301),
        _frameMicros(11100),
        _frameMicros(11101),
        _frameMicros(16700),
        _frameMicros(16701),
      ]);
      expect(stats.sampleCount, 6);
      expect(stats.overBudget60, closeTo(100 / 6, .0001));
      expect(stats.overBudget90, 50);
      expect(stats.overBudget120, closeTo(500 / 6, .0001));
      stats.reset();
      expect(stats.overBudget90, 0);
    } finally {
      stats.reset();
    }
  });
}
