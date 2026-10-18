import 'dart:async';

import 'package:flutter/material.dart';

import '../data/services.dart';
import 'page_widgets.dart';

enum _Phase { focus, shortBreak, longBreak }
enum _Run { idle, running, paused }

/// Pomodoro with a real engine: remaining time is always derived from
/// a wall-clock end timestamp (never from tick counts), so pauses,
/// lifecycle changes and rebuilds cannot drift it. Completed focus
/// blocks are recorded per day in [FocusRepo].
class FocusPage extends StatefulWidget {
  const FocusPage({super.key});

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  _Phase _phase = _Phase.focus;
  _Run _run = _Run.idle;
  DateTime? _endAt;
  Duration _remaining = Duration.zero;
  int _cycle = 0; // completed focus blocks in the current round
  Timer? _ticker;
  bool _bound = false;
  int _sessionRevision = 0;

  int _phaseMinutes(dynamic repo) => switch (_phase) {
        _Phase.focus => repo.focusMinutes as int,
        _Phase.shortBreak => repo.shortBreakMinutes as int,
        _Phase.longBreak => repo.longBreakMinutes as int,
      };

  String get _phaseLabel => switch (_phase) {
        _Phase.focus => '专注',
        _Phase.shortBreak => '短休息',
        _Phase.longBreak => '长休息',
      };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_bound) {
      _bound = true;
      _restore(Services.of(context).focus);
    }
  }

  /// Restores a persisted in-progress session (see
  /// [FocusRepo.saveSession]): resumes it if time remains, settles
  /// it (recording a finished focus block and advancing the cycle)
  /// if it ended while the app was away, or re-shows it paused.
  void _restore(dynamic repo) {
    final s = repo.session as Map<String, dynamic>?;
    if (s == null) {
      _remaining = Duration(minutes: repo.focusMinutes);
      return;
    }
    _phase = _Phase.values[(s['phase'] as int? ?? 0).clamp(0, 2)];
    _cycle = s['cycle'] as int? ?? 0;
    final running = s['running'] as bool? ?? false;
    final endAtMs = s['endAtMs'] as int?;
    if (running && endAtMs != null) {
      final endAt = DateTime.fromMillisecondsSinceEpoch(endAtMs);
      final left = endAt.difference(DateTime.now());
      if (left > Duration.zero) {
        _run = _Run.running;
        _endAt = endAt;
        _remaining = left;
        _armTicker();
        return;
      }
      unawaited(_settleAfterRestore(repo).catchError(_reportPersistenceError));
      return;
    }
    _run = _Run.paused;
    _remaining = Duration(
        milliseconds:
            s['remainingMs'] as int? ?? _phaseMinutes(repo) * 60000);
  }

  Future<void> _settleAfterRestore(dynamic repo) async {
    final restoringSession = repo.session;
    final restoringRevision = _sessionRevision;
    final completedFocus = _phase == _Phase.focus;
    final nextCycle = _cycle + (completedFocus ? 1 : 0);
    var next = _Phase.focus;
    if (completedFocus) {
      await repo.recordSession(repo.focusMinutes);
      next = nextCycle % (repo.effectiveCycles as int) == 0
          ? _Phase.longBreak
          : _Phase.shortBreak;
    }
    if (_sessionRevision != restoringRevision ||
        !identical(repo.session, restoringSession)) return;
    // Finish persistence after disposal, but never clear a replacement session.
    await repo.saveSession(null);
    if (!mounted ||
        _sessionRevision != restoringRevision ||
        repo.session != null) return;
    setState(() {
      _cycle = nextCycle;
      _phase = next;
      _run = _Run.idle;
      _endAt = null;
      _remaining = Duration(minutes: _phaseMinutes(repo));
    });
  }

  void _persist(dynamic repo) {
    // Even an idle reset/phase selection (null -> null) supersedes restoration.
    _sessionRevision++;
    final Future<void> write = repo.saveSession(
      _run == _Run.idle
          ? null
          : {
              'phase': _phase.index,
              'running': _run == _Run.running,
              'endAtMs': _endAt?.millisecondsSinceEpoch,
              'remainingMs': _remaining.inMilliseconds,
              'cycle': _cycle,
            },
    );
    unawaited(write.catchError(_reportPersistenceError));
  }

  void _reportPersistenceError(Object error, StackTrace stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: StateError('Focus persistence failed (${error.runtimeType})'),
      stack: stack,
      library: 'sequetra.focus',
    ));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
      content: Text('专注状态未能保存，退出后可能无法恢复。'),
    ));
  }

  void _armTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final left = _endAt!.difference(DateTime.now());
      if (left <= Duration.zero) {
        unawaited(_finish().catchError(_reportPersistenceError));
      } else {
        setState(() => _remaining = left);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _run = _Run.running;
      _endAt = DateTime.now().add(_remaining);
    });
    _armTicker();
    _persist(Services.of(context).focus);
  }

  void _pause() {
    _ticker?.cancel();
    setState(() {
      _run = _Run.paused;
      _remaining = _endAt!.difference(DateTime.now());
    });
    _persist(Services.of(context).focus);
  }

  void _reset(dynamic repo) {
    _ticker?.cancel();
    setState(() {
      _run = _Run.idle;
      _endAt = null;
      _remaining = Duration(minutes: _phaseMinutes(repo));
    });
    _persist(repo);
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    final repo = Services.of(context).focus;
    final completingSession = repo.session;
    final completingEndAt = _endAt;
    final completedFocus = _phase == _Phase.focus;
    if (completedFocus) await repo.recordSession(repo.focusMinutes);
    // A reset or restart during the write belongs to a newer session.
    if (!identical(repo.session, completingSession)) return;
    var next = _Phase.focus;
    if (completedFocus) {
      _cycle++;
      next = _cycle % repo.effectiveCycles == 0
          ? _Phase.longBreak
          : _Phase.shortBreak;
    }
    // Finalize persistence even if the page was disposed while saving history.
    // Otherwise a restored, expired session would record this focus block again.
    await repo.saveSession(null);
    if (!mounted ||
        !identical(_endAt, completingEndAt) ||
        _run != _Run.running ||
        repo.session != null) return;
    setState(() {
      _phase = next;
      _run = _Run.idle;
      _endAt = null;
      _remaining = Duration(minutes: _phaseMinutes(repo));
    });
  }

  void _switchPhase(_Phase phase, dynamic repo) {
    _ticker?.cancel();
    setState(() {
      _phase = phase;
      _run = _Run.idle;
      _endAt = null;
      _remaining = Duration(minutes: _phaseMinutes(repo));
    });
    _persist(repo);
  }

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).focus;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = Duration(minutes: _phaseMinutes(repo));
    final progress =
        total.inSeconds == 0 ? 0.0 : 1 - _remaining.inSeconds / total.inSeconds;
    final mm = _remaining.inMinutes.toString().padLeft(2, '0');
    final ss = (_remaining.inSeconds % 60).toString().padLeft(2, '0');
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const PageHeading(
            eyebrow: 'FOCUS · 番茄钟',
            title: '番茄钟',
            description: '专注一段时间，休息一段时间。',
          ),
          const SizedBox(height: 24),
          Center(
            child: SizedBox(
              width: 230,
              height: 230,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress.clamp(0, 1),
                      strokeWidth: 10,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_phaseLabel,
                          style: theme.textTheme.titleMedium?.copyWith(
                              color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text('$mm:$ss',
                          style: theme.textTheme.displayMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                      Text(
                        _run == _Run.running
                            ? '进行中'
                            : _run == _Run.paused
                                ? '已暂停'
                                : '准备开始',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final phase in _Phase.values) ...[
                ChoiceChip(
                  label: Text(switch (phase) {
                    _Phase.focus => '专注 ${repo.focusMinutes}',
                    _Phase.shortBreak => '短休 ${repo.shortBreakMinutes}',
                    _Phase.longBreak => '长休 ${repo.longBreakMinutes}',
                  }),
                  selected: _phase == phase,
                  onSelected:
                      _run == _Run.idle ? (_) => _switchPhase(phase, repo) : null,
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _run == _Run.running
                    ? _pause
                    : (_remaining > Duration.zero ? _start : null),
                icon: Icon(_run == _Run.running
                    ? Icons.pause
                    : Icons.play_arrow),
                label: Text(_run == _Run.paused ? '继续' : '开始'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(130, 50),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => _reset(repo),
                icon: const Icon(Icons.restart_alt),
                label: const Text('重置'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(110, 50),
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Card(
            elevation: 0,
            color: scheme.surfaceContainerLow,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _Stat(label: '今日专注', value: '${repo.today.sessions} 次'),
                  _Stat(label: '今日时长', value: '${repo.today.minutes} 分钟'),
                  _Stat(label: '本轮进度', value: '$_cycle / ${repo.cyclesBeforeLong}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text('时长设置（分钟）', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _StepperRow(
            label: '专注时长',
            value: repo.focusMinutes,
            onChanged: _run == _Run.idle
                ? (v) {
                    repo.focusMinutes = v;
                    repo.saveSettings();
                    if (_phase == _Phase.focus) _reset(repo);
                  }
                : null,
          ),
          _StepperRow(
            label: '短休息',
            value: repo.shortBreakMinutes,
            onChanged: (v) {
              repo.shortBreakMinutes = v;
              repo.saveSettings();
            },
          ),
          _StepperRow(
            label: '长休息',
            value: repo.longBreakMinutes,
            onChanged: (v) {
              repo.longBreakMinutes = v;
              repo.saveSettings();
            },
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(value,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onChanged == null || value <= 1
                ? null
                : () => onChanged!(value - 1),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 34,
            child: Text('$value',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
          ),
          IconButton(
            onPressed: onChanged == null || value >= 180
                ? null
                : () => onChanged!(value + 1),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }
}
