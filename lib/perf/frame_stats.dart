import 'dart:async';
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
  static const _notificationInterval = Duration(milliseconds: 500);
  final List<ui.FrameTiming> _samples = [];
  int totalFrames = 0;
  bool _dirty = false;
  bool _notificationPending = false;
  Timer? _notificationTimer;

  double _avgBuildMs = 0;
  double _avgRasterMs = 0;
  double _p95BuildMs = 0;
  double _p95RasterMs = 0;
  double _worstTotalMs = 0;
  double _p95TotalMs = 0;
  double _p99TotalMs = 0;
  double _overBudget60 = 0;
  double _overBudget90 = 0;
  double _overBudget120 = 0;

  double get avgBuildMs {
    _recomputeIfDirty();
    return _avgBuildMs;
  }

  double get avgRasterMs {
    _recomputeIfDirty();
    return _avgRasterMs;
  }

  double get p95BuildMs {
    _recomputeIfDirty();
    return _p95BuildMs;
  }

  double get p95RasterMs {
    _recomputeIfDirty();
    return _p95RasterMs;
  }

  double get worstTotalMs {
    _recomputeIfDirty();
    return _worstTotalMs;
  }

  double get p95TotalMs {
    _recomputeIfDirty();
    return _p95TotalMs;
  }

  double get p99TotalMs {
    _recomputeIfDirty();
    return _p99TotalMs;
  }

  /// Share of sampled frames whose total span exceeds the rounded frame
  /// periods for 60, 90 and 120 Hz. These are latency comparisons, not
  /// measurements of dropped frames or a refresh-rate certification.
  double get overBudget60 {
    _recomputeIfDirty();
    return _overBudget60;
  }

  double get overBudget90 {
    _recomputeIfDirty();
    return _overBudget90;
  }

  double get overBudget120 {
    _recomputeIfDirty();
    return _overBudget120;
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    if (timings.isEmpty) return;
    _samples.addAll(timings);
    totalFrames += timings.length;
    if (_samples.length > _capacity) {
      _samples.removeRange(0, _samples.length - _capacity);
    }
    _dirty = true;
    // Diagnostics may be closed; getters still see the latest samples when
    // opened, without scheduling notification timers in the background.
    if (!hasListeners) return;
    if (_notificationTimer != null) {
      _notificationPending = true;
      return;
    }
    // Notify immediately, then coalesce the remaining batches. A trailing
    // notification ensures the last batch is displayed even if frames stop.
    _notificationTimer = Timer(_notificationInterval, () {
      _notificationTimer = null;
      if (_notificationPending) {
        _notificationPending = false;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void _recomputeIfDirty() {
    if (!_dirty) return;
    _dirty = false;
    if (_samples.isEmpty) return;
    final builds = _samples
        .map((t) => t.buildDuration.inMicroseconds / 1000)
        .toList()
      ..sort();
    final rasters = _samples
        .map((t) => t.rasterDuration.inMicroseconds / 1000)
        .toList()
      ..sort();
    double avg(List<double> v) => v.reduce((a, b) => a + b) / v.length;
    double p95(List<double> v) => v[((v.length - 1) * 0.95).round()];
    _avgBuildMs = avg(builds);
    _avgRasterMs = avg(rasters);
    _p95BuildMs = p95(builds);
    _p95RasterMs = p95(rasters);
    final totals =
        _samples.map((t) => t.totalSpan.inMicroseconds / 1000).toList()..sort();
    _worstTotalMs = totals.last;
    double pct(List<double> v, double q) => v[((v.length - 1) * q).round()];
    _p95TotalMs = pct(totals, 0.95);
    _p99TotalMs = pct(totals, 0.99);
    _overBudget60 = totals.where((v) => v > 16.7).length / totals.length * 100;
    _overBudget90 = totals.where((v) => v > 11.1).length / totals.length * 100;
    _overBudget120 = totals.where((v) => v > 8.3).length / totals.length * 100;
  }

  int get sampleCount => _samples.length;

  void reset() {
    _notificationTimer?.cancel();
    _notificationTimer = null;
    _notificationPending = false;
    _dirty = false;
    _samples.clear();
    totalFrames = 0;
    _avgBuildMs = _avgRasterMs = _p95BuildMs = _p95RasterMs = _worstTotalMs = 0;
    _p95TotalMs = _p99TotalMs = 0;
    _overBudget60 = _overBudget90 = _overBudget120 = 0;
    notifyListeners();
  }
}
