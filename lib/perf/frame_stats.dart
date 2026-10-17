import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Collects real [ui.FrameTiming] samples from the running app and exposes
/// aggregate build/raster statistics. Numbers come from whatever device or
/// emulator actually runs the build — the UI labels them as such and never
/// presents them as a refresh-rate certification.
class FrameStats extends ChangeNotifier {
  FrameStats._() {
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  static final FrameStats instance = FrameStats._();

  static const int _capacity = 600;
  final List<ui.FrameTiming> _samples = [];
  int totalFrames = 0;

  double avgBuildMs = 0;
  double avgRasterMs = 0;
  double p95BuildMs = 0;
  double p95RasterMs = 0;
  double worstTotalMs = 0;
  double p95TotalMs = 0;
  double p99TotalMs = 0;

  /// Share of sampled frames whose total span exceeded the 60 Hz frame
  /// budget (16.7 ms) and the 120 Hz budget (8.3 ms). Reported as raw
  /// measurements of this device/run — never as an FPS certification.
  double overBudget60 = 0;
  double overBudget120 = 0;

  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  void _onTimings(List<ui.FrameTiming> timings) {
    _samples.addAll(timings);
    totalFrames += timings.length;
    if (_samples.length > _capacity) {
      _samples.removeRange(0, _samples.length - _capacity);
    }
    final now = DateTime.now();
    if (now.difference(_lastNotify) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastNotify = now;
    _recompute();
    notifyListeners();
  }

  void _recompute() {
    if (_samples.isEmpty) return;
    final builds = _samples.map((t) => t.buildDuration.inMicroseconds / 1000).toList()..sort();
    final rasters = _samples.map((t) => t.rasterDuration.inMicroseconds / 1000).toList()..sort();
    double avg(List<double> v) => v.reduce((a, b) => a + b) / v.length;
    double p95(List<double> v) => v[((v.length - 1) * 0.95).round()];
    avgBuildMs = avg(builds);
    avgRasterMs = avg(rasters);
    p95BuildMs = p95(builds);
    p95RasterMs = p95(rasters);
    worstTotalMs = _samples
        .map((t) => t.totalSpan.inMicroseconds / 1000)
        .reduce((a, b) => a > b ? a : b);
    final totals =
        _samples.map((t) => t.totalSpan.inMicroseconds / 1000).toList()
          ..sort();
    double pct(List<double> v, double q) => v[((v.length - 1) * q).round()];
    p95TotalMs = pct(totals, 0.95);
    p99TotalMs = pct(totals, 0.99);
    overBudget60 =
        totals.where((v) => v > 16.7).length / totals.length * 100;
    overBudget120 =
        totals.where((v) => v > 8.3).length / totals.length * 100;
  }

  int get sampleCount => _samples.length;

  void reset() {
    _samples.clear();
    totalFrames = 0;
    avgBuildMs = avgRasterMs = p95BuildMs = p95RasterMs = worstTotalMs = 0;
    p95TotalMs = p99TotalMs = 0;
    overBudget60 = overBudget120 = 0;
    notifyListeners();
  }
}
