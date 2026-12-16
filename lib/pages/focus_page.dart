import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../data/notifications.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../ui/global_glass.dart';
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

  /// Tick updates go through this notifier so only the dial
  /// rebuilds per second — previously every 250 ms tick setState'd
  /// the whole page (list, steppers, TextPainter measures).
  final ValueNotifier<Duration> _remainingNotifier = ValueNotifier(
    Duration.zero,
  );

  void _setRemaining(Duration value, {bool notify = true}) {
    _remaining = value;
    if (notify && _remainingNotifier.value.inSeconds != value.inSeconds) {
      _remainingNotifier.value = value;
    }
  }

  int _cycle = 0; // completed focus blocks in the current round
  Timer? _ticker;
  bool _bound = false;
  int _sessionRevision = 0;
  int _settingsRevision = 0;
  bool _settingsSaving = false;
  bool _settingsFailed = false;
  Map<String, dynamic>? _failedSettlement;
  final _settingsErrorKey = GlobalKey();

  Future<void> _saveSettings(FocusRepo repo) async {
    final revision = ++_settingsRevision;
    setState(() {
      _settingsSaving = true;
      _settingsFailed = false;
    });
    try {
      // The repository queues a complete snapshot. A partial failure cannot
      // safely be rolled back in memory; retain the choice for a full retry.
      await repo.saveSettings();
    } catch (_) {
      if (!mounted || revision != _settingsRevision) return;
      setState(() {
        _settingsSaving = false;
        _settingsFailed = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || revision != _settingsRevision || !_settingsFailed)
          return;
        final target = _settingsErrorKey.currentContext;
        if (target == null) return;
        // Scroll only this module's list, never an enclosing page navigator.
        Scrollable.of(target).position.ensureVisible(
          target.findRenderObject()!,
          alignment: 1,
          duration: MotionTokens.controlFade,
          curve: MotionTokens.fadeIn,
        );
      });
      return;
    }
    if (!mounted || revision != _settingsRevision) return;
    setState(() {
      _settingsSaving = false;
      _settingsFailed = false;
    });
  }

  int _phaseMinutes(FocusRepo repo) => switch (_phase) {
    _Phase.focus => repo.focusMinutes,
    _Phase.shortBreak => repo.shortBreakMinutes,
    _Phase.longBreak => repo.longBreakMinutes,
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
  void _restore(FocusRepo repo) {
    final s = repo.session ?? repo.pendingSettlementSession;
    if (s == null) {
      // A session that expired while the app was away may already have
      // been settled at startup; open on the phase it advanced to.
      final advance = repo.takeSettledAdvance();
      if (advance != null) {
        _phase = _Phase.values[advance.phase.clamp(0, 2)];
        _cycle = advance.cycle.clamp(0, 100000);
        _setRemaining(Duration(minutes: _phaseMinutes(repo)));
        return;
      }
      _setRemaining(Duration(minutes: repo.focusMinutes));
      return;
    }
    _phase = _Phase.values[(s['phase'] as int? ?? 0).clamp(0, 2)];
    _cycle = (s['cycle'] as int? ?? 0).clamp(0, 100000);
    final running = s['running'] as bool? ?? false;
    final endAtMs = s['endAtMs'] as int?;
    if (running && endAtMs != null) {
      final endAt = DateTime.fromMillisecondsSinceEpoch(endAtMs);
      final left = endAt.difference(DateTime.now());
      if (left > Duration.zero) {
        _run = _Run.running;
        _endAt = endAt;
        _setRemaining(left);
        _armTicker();
        return;
      }
      _beginSettlement(repo, s);
      return;
    }
    _run = _Run.paused;
    _setRemaining(
      Duration(
        milliseconds: (s['remainingMs'] as int? ?? _phaseMinutes(repo) * 60000)
            .clamp(0, 180 * 60000),
      ),
    );
  }

  void _beginSettlement(FocusRepo repo, Map<String, dynamic> snapshot) {
    final revision = _sessionRevision;
    unawaited(
      _settleSnapshot(repo, snapshot).catchError((
        Object error,
        StackTrace stack,
      ) {
        if (mounted &&
            revision == _sessionRevision &&
            repo.canRetrySettlement(snapshot)) {
          setState(() => _failedSettlement = snapshot);
        }
        _reportPersistenceError(error, stack);
      }),
    );
  }

  void _retrySettlement(FocusRepo repo) {
    final snapshot = _failedSettlement;
    if (snapshot == null) return;
    setState(() => _failedSettlement = null);
    if (repo.canRetrySettlement(snapshot) != true) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.removeCurrentSnackBar();
      messenger?.showSnackBar(
        const SnackBar(content: Text('专注状态已更新，请重新打开页面。')),
      );
      return;
    }
    _beginSettlement(repo, snapshot);
  }

  Future<void> _settleSnapshot(
    FocusRepo repo,
    Map<String, dynamic> restoringSession,
  ) async {
    final restoringRevision = _sessionRevision;
    final completedFocus = _phase == _Phase.focus;
    final nextCycle = _cycle + (completedFocus ? 1 : 0);
    final settled = await repo.settleSession(
      restoringSession,
      minutes: completedFocus ? repo.focusMinutes : null,
    );
    if (!settled ||
        !mounted ||
        _sessionRevision != restoringRevision ||
        repo.session != null)
      return;
    var next = _Phase.focus;
    if (completedFocus) {
      next = nextCycle % repo.effectiveCycles == 0
          ? _Phase.longBreak
          : _Phase.shortBreak;
    }
    setState(() {
      _cycle = nextCycle;
      _phase = next;
      _run = _Run.idle;
      _endAt = null;
      _setRemaining(Duration(minutes: _phaseMinutes(repo)));
    });
  }

  void _persist(FocusRepo repo) {
    // Even an idle reset/phase selection (null -> null) supersedes restoration.
    _sessionRevision++;
    _failedSettlement = null;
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
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: StateError(
          'Focus persistence failed (${error.runtimeType})',
        ),
        stack: stack,
        library: 'sequetra.focus',
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          error is FocusSettlementRecoveryAmbiguous
              ? '专注记录待恢复，原始数据已保留，请勿重置。'
              : '专注状态未能保存，退出后可能无法恢复。',
        ),
      ),
    );
  }

  void _armTicker() {
    _ticker?.cancel();
    // 250 ms keeps the finish prompt; the dial only repaints when
    // the displayed second changes (its progress is second-grained
    // already), and no other part of the page rebuilds on a tick.
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final endAt = _endAt;
      if (endAt == null) return;
      final left = endAt.difference(DateTime.now());
      if (left <= Duration.zero) {
        unawaited(_finish().catchError(_reportPersistenceError));
      } else {
        _setRemaining(left);
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _remainingNotifier.dispose();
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
      final left = _endAt!.difference(DateTime.now());
      _setRemaining(left.isNegative ? Duration.zero : left);
    });
    _persist(Services.of(context).focus);
  }

  void _reset(FocusRepo repo) {
    _ticker?.cancel();
    setState(() {
      _run = _Run.idle;
      _endAt = null;
      _setRemaining(Duration(minutes: _phaseMinutes(repo)));
    });
    _persist(repo);
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    final repo = Services.of(context).focus;
    final completingSession = repo.session;
    final completingEndAt = _endAt;
    final completingRevision = _sessionRevision;
    final completedFocus = _phase == _Phase.focus;
    final nextCycle = _cycle + (completedFocus ? 1 : 0);
    final bool settled;
    try {
      settled = await repo.settleSession(
        completingSession,
        minutes: completedFocus ? repo.focusMinutes : null,
      );
    } catch (error, stack) {
      if (mounted &&
          completingSession != null &&
          _sessionRevision == completingRevision &&
          identical(_endAt, completingEndAt) &&
          _run == _Run.running &&
          repo.canRetrySettlement(completingSession)) {
        setState(() => _failedSettlement = completingSession);
      }
      _reportPersistenceError(error, stack);
      return;
    }
    if (!settled) {
      if (mounted &&
          completingSession != null &&
          _sessionRevision == completingRevision &&
          identical(_endAt, completingEndAt) &&
          _run == _Run.running &&
          repo.canRetrySettlement(completingSession)) {
        setState(() => _failedSettlement = completingSession);
      }
      return;
    }
    if (!mounted ||
        !identical(_endAt, completingEndAt) ||
        _run != _Run.running ||
        repo.session != null)
      return;
    var next = _Phase.focus;
    if (completedFocus) {
      next = nextCycle % repo.effectiveCycles == 0
          ? _Phase.longBreak
          : _Phase.shortBreak;
    }
    setState(() {
      _cycle = nextCycle;
      _phase = next;
      _run = _Run.idle;
      _endAt = null;
      _setRemaining(Duration(minutes: _phaseMinutes(repo)));
    });
    // Immediate local notification; fail-soft inside the service.
    unawaited(
      NotificationService.instance.showFocusFinished(
        wasFocus: completedFocus,
        minutes: repo.focusMinutes,
      ),
    );
  }

  void _switchPhase(_Phase phase, FocusRepo repo) {
    _ticker?.cancel();
    setState(() {
      _phase = phase;
      _run = _Run.idle;
      _endAt = null;
      _setRemaining(Duration(minutes: _phaseMinutes(repo)));
    });
    _persist(repo);
  }

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).focus;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = Duration(minutes: _phaseMinutes(repo));
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) => ModulePage(
        storageId: 'focus',
        children: [
          PageHeading(
            title: '专注',
            description:
                '今日已专注 ${repo.today.sessions} 次 · ${repo.today.minutes} 分钟',
          ),
          const SizedBox(height: LayoutTokens.sectionGap),
          ValueListenableBuilder<Duration>(
            valueListenable: _remainingNotifier,
            builder: (context, remaining, _) => RepaintBoundary(
              child: _FocusTimer(
                phase: _phaseLabel,
                remaining: remaining,
                progress: total.inSeconds == 0
                    ? 0.0
                    : (1 - remaining.inSeconds / total.inSeconds).clamp(0, 1),
                status: switch (_run) {
                  _Run.running => '进行中',
                  _Run.paused => '已暂停',
                  _Run.idle => '准备开始',
                },
              ),
            ),
          ),
          if (_failedSettlement != null)
            Column(
              children: [
                Text('专注记录尚未完成保存，请重试。', style: TextStyle(color: scheme.error)),
                TextButton(
                  onPressed: () => _retrySettlement(repo),
                  child: const Text('重试保存专注记录'),
                ),
              ],
            ),
          const SizedBox(height: LayoutTokens.sectionGap),
          _PhaseSegmented(
            labels: [
              '专注 ${repo.focusMinutes}',
              '短休 ${repo.shortBreakMinutes}',
              '长休 ${repo.longBreakMinutes}',
            ],
            selected: _phase.index,
            enabled: _run == _Run.idle,
            onSelected: (index) => _switchPhase(_Phase.values[index], repo),
          ),
          const SizedBox(height: LayoutTokens.actionGap),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: LayoutTokens.compactGap,
            runSpacing: LayoutTokens.compactGap,
            children: [
              FilledButton.icon(
                onPressed: _failedSettlement != null
                    ? null
                    : _run == _Run.running
                    ? _pause
                    : (_remaining > Duration.zero ? _start : null),
                icon: Icon(
                  _run == _Run.running
                      ? CupertinoIcons.pause
                      : CupertinoIcons.play_fill,
                  size: 22,
                ),
                label: Text(switch (_run) {
                  _Run.running => '暂停',
                  _Run.paused => '继续',
                  _Run.idle => '开始',
                }),
                style: FilledButton.styleFrom(
                  // Explicit system blue, not the muted theme primary:
                  // the primary action must read as vivid blue.
                  backgroundColor: accentOf(context),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: scheme.surfaceContainerHighest,
                  disabledForegroundColor: scheme.onSurfaceVariant,
                  elevation: 0,
                  minimumSize: const Size(168, LayoutTokens.controlMinHeight),
                  shape: const StadiumBorder(),
                  textStyle: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              // Reset stays quiet: a plain text action beside the
              // capsule, no outline box competing with it.
              TextButton.icon(
                onPressed: () => _reset(repo),
                icon: const Icon(
                  CupertinoIcons.arrow_counterclockwise,
                  size: 18,
                ),
                label: const Text('重置'),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                  backgroundColor: scheme.surfaceContainerLow.withValues(
                    alpha: 0.72,
                  ),
                  minimumSize: const Size(
                    DesignTokens.minTouch,
                    DesignTokens.minTouch,
                  ),
                  shape: const CircleBorder(),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          const SizedBox(height: LayoutTokens.sectionGap),
          const SectionHeader(title: '今日'),
          Card(
            elevation: 0,
            color: groupedSurfaceOf(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
            ),
            child: Padding(
              padding: const EdgeInsets.all(LayoutTokens.cardInset),
              child: Wrap(
                alignment: WrapAlignment.spaceAround,
                spacing: LayoutTokens.actionGap,
                runSpacing: LayoutTokens.actionGap,
                children: [
                  _Stat(label: '今日专注', value: '${repo.today.sessions} 次'),
                  _Stat(label: '今日时长', value: '${repo.today.minutes} 分钟'),
                  _Stat(
                    label: '本轮进度',
                    value: '$_cycle / ${repo.cyclesBeforeLong}',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          // Keep the small settings group mounted together so a failure can
          // reveal its feedback even when the final stepper is off-screen.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Inset to the card's columns: title over the labels,
              // 分钟 over the steppers' right edge.
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: LayoutTokens.relatedGap,
                ),
                child: SectionHeader(title: '时长设置', trailing: '分钟'),
              ),
              Material(
                color: groupedSurfaceOf(context),
                borderRadius: BorderRadius.circular(
                  LayoutTokens.featuredCardRadius,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _StepperRow(
                      label: '专注时长',
                      value: repo.focusMinutes,
                      onChanged: _run == _Run.idle
                          ? (v) {
                              repo.focusMinutes = v;
                              unawaited(_saveSettings(repo));
                              if (_phase == _Phase.focus) _reset(repo);
                            }
                          : null,
                    ),
                    _StepperHairline(),
                    _StepperRow(
                      label: '短休息',
                      value: repo.shortBreakMinutes,
                      onChanged: (v) {
                        repo.shortBreakMinutes = v;
                        unawaited(_saveSettings(repo));
                      },
                    ),
                    _StepperHairline(),
                    _StepperRow(
                      label: '长休息',
                      value: repo.longBreakMinutes,
                      onChanged: (v) {
                        repo.longBreakMinutes = v;
                        unawaited(_saveSettings(repo));
                      },
                    ),
                  ],
                ),
              ),
              if (_settingsSaving) ...[
                const SizedBox(height: LayoutTokens.relatedGap),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    '正在保存时长设置…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              if (_settingsFailed) ...[
                const SizedBox(height: LayoutTokens.relatedGap),
                Semantics(
                  key: _settingsErrorKey,
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '时长设置未能全部保存，请重试。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                      const SizedBox(height: LayoutTokens.compactGap),
                      TextButton.icon(
                        onPressed: () {
                          if (!_settingsSaving) unawaited(_saveSettings(repo));
                        },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(
                            0,
                            LayoutTokens.controlMinHeight,
                          ),
                        ),
                        icon: const Icon(CupertinoIcons.arrow_clockwise),
                        label: const Text('重试保存'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          // Bottom clearance beyond ModulePage's Dock padding, so the
          // last stepper scrolls fully clear of the floating Dock
          // (real-device screenshot showed it half hidden).
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}

/// Keep the clock inside the dial only when the user's actual typography fits.
/// Larger text gets an unconstrained readout and a linear progress indicator.
class _FocusTimer extends StatelessWidget {
  const _FocusTimer({
    required this.phase,
    required this.remaining,
    required this.progress,
    required this.status,
  });

  final String phase;
  final Duration remaining;
  final double progress;
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    // Display numerals (DESIGN.md 56-72): the countdown is the page.
    var metricStyle = theme.textTheme.displaySmall!.copyWith(
      fontSize: 60,
      height: 1.05,
      letterSpacing: -1,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final phaseStyle = theme.textTheme.titleMedium!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final statusStyle = theme.textTheme.bodyMedium!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final scaler = MediaQuery.textScalerOf(context);

    return Semantics(
      container: true,
      label: '$phase，剩余 $minutes 分钟 $seconds 秒，$status',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final diameter = math.min(
            constraints.maxWidth,
            LayoutTokens.timerDiameter,
          );
          // An inscribed square keeps all three lines clear of the ring.
          final inside =
              (diameter - 2 * LayoutTokens.timerStrokeWidth) / math.sqrt2;
          Size measure(String text, TextStyle style) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: style),
              textScaler: scaler,
              textDirection: Directionality.of(context),
              locale: Localizations.maybeLocaleOf(context),
            )..layout();
            final size = painter.size;
            painter.dispose();
            return size;
          }

          // The countdown sits on the dial's centre line, where the
          // chord is far wider than the inscribed square the phase
          // and status lines must respect.
          final centreWidth = diameter - 2 * LayoutTokens.timerStrokeWidth - 24;
          var metricSize = measure('$mm:$ss', metricStyle);
          if (metricSize.width > centreWidth && scaler.scale(10) <= 12.5) {
            // At normal text sizes a wide user font must shrink the
            // numerals a little rather than lose the dial entirely;
            // large-text users keep the split readout below, which
            // honours their scaler instead of shrinking it away.
            final factor = centreWidth / metricSize.width;
            if (factor >= 0.62) {
              metricStyle = metricStyle.copyWith(fontSize: 60 * factor);
              metricSize = measure('$mm:$ss', metricStyle);
            }
          }
          final sizes = [
            measure(phase, phaseStyle),
            metricSize,
            measure(status, statusStyle),
          ];
          final fits =
              sizes[0].width <= inside &&
              sizes[1].width <= centreWidth &&
              sizes[2].width <= inside &&
              sizes.fold(
                    2 * LayoutTokens.compactGap,
                    (height, size) => height + size.height,
                  ) <=
                  inside;
          if (fits) {
            return Center(
              child: SizedBox.square(
                dimension: diameter,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _DialPainter(
                          progress: progress,
                          arcColor: accentOf(context),
                          trackColor: scheme.outlineVariant.withValues(
                            alpha: 0.45,
                          ),
                          tickColor: scheme.onSurfaceVariant.withValues(
                            alpha: 0.35,
                          ),
                          elapsedTickColor: accentOf(context)
                              .withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: centreWidth,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(phase, style: phaseStyle),
                          const SizedBox(height: LayoutTokens.compactGap),
                          Text('$mm:$ss', style: metricStyle),
                          const SizedBox(height: LayoutTokens.compactGap),
                          Text(status, style: statusStyle),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
          return Column(
            children: [
              Text(phase, style: phaseStyle, textAlign: TextAlign.center),
              const SizedBox(height: LayoutTokens.relatedGap),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: LayoutTokens.sectionGap,
                runSpacing: LayoutTokens.relatedGap,
                children: [
                  for (final part in [(mm, '分钟'), (ss, '秒')])
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(part.$1, style: metricStyle),
                        Text(part.$2, style: statusStyle),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: LayoutTokens.actionGap),
              LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                borderRadius: BorderRadius.circular(6),
                color: accentOf(context),
                backgroundColor: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              Text(status, style: statusStyle, textAlign: TextAlign.center),
            ],
          );
        },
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
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Apple segmented control for the three phases: neutral track,
/// raised selected segment. Disabled (dimmed) while a session is
/// running/paused.
class _PhaseSegmented extends StatelessWidget {
  const _PhaseSegmented({
    required this.labels,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final bool enabled;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  enabled: enabled,
                  selected: i == selected,
                  label: labels[i],
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: enabled ? () => onSelected(i) : null,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: i == selected
                            ? (dark
                                  ? scheme.surfaceContainerHigh
                                  : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: i == selected
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: dark ? 0.35 : 0.12,
                                  ),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: ExcludeSemantics(
                        child: Text(
                          labels[i],
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: i == selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: i == selected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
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

class _StepperHairline extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    thickness: 0.6,
    indent: LayoutTokens.cardInset,
    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.7),
  );
}

/// One duration row with an iOS UIStepper: label and tabular value
/// on the left, a single rounded − / + control (hairline between
/// the halves, system-blue symbols) on the right.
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Fixed columns shared by all three rows: label (flexible,
    // ellipsises first), a right-aligned tabular value column,
    // then the stepper at a fixed 46 + 1 + 46 width. The value
    // column widens a little with the user's text size, capped
    // so narrow screens keep room for the label.
    final valueWidth = MediaQuery.textScalerOf(context)
        .scale(44)
        .clamp(44.0, 72.0);
    Widget half({
      required IconData icon,
      required String tooltip,
      required VoidCallback? onPressed,
    }) => SizedBox(
      width: 46,
      height: 38,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 20),
        color: accentOf(context),
        disabledColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        constraints: const BoxConstraints(minWidth: 46, minHeight: 38),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          shape: const RoundedRectangleBorder(),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: LayoutTokens.cardInset,
        vertical: LayoutTokens.relatedGap,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge,
            ),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          SizedBox(
            width: valueWidth,
            child: Text(
              '$value',
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                half(
                  icon: CupertinoIcons.minus,
                  tooltip: '减少$label',
                  onPressed: onChanged == null || value <= 1
                      ? null
                      : () => onChanged!(value - 1),
                ),
                Container(
                  width: 1,
                  height: 22,
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                ),
                half(
                  icon: CupertinoIcons.plus,
                  tooltip: '增加$label',
                  onPressed: onChanged == null || value >= 180
                      ? null
                      : () => onChanged!(value + 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Thick progress ring with fine inner ticks (render target):
/// a bold accent arc over a quiet track, 120 fine ticks just
/// inside the ring with a longer major every 10. Static paint, no
/// backdrop sampling; repaints only when progress/colours change.
class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.progress,
    required this.arcColor,
    required this.trackColor,
    required this.tickColor,
    required this.elapsedTickColor,
  });

  final double progress;
  final Color arcColor;
  final Color trackColor;
  final Color tickColor;
  final Color elapsedTickColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    const arcWidth = LayoutTokens.timerStrokeWidth;
    final arcRect = Rect.fromCircle(
      center: center,
      radius: radius - arcWidth / 2,
    );
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, track);
    if (progress > 0) {
      final arc = Paint()
        ..color = arcColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = arcWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        arcRect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.0, 1.0),
        false,
        arc,
      );
    }
    // Fine ticks just inside the thick ring; elapsed ticks take
    // the accent, the rest stay quiet grey. Four shared paints
    // instead of allocating one per tick per repaint.
    final tickOuter = radius - arcWidth - 5;
    Paint tickPaint(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final paints = [
      tickPaint(tickColor, 1),
      tickPaint(tickColor, 1.8),
      tickPaint(elapsedTickColor, 1),
      tickPaint(elapsedTickColor, 1.8),
    ];
    for (var i = 0; i < 120; i++) {
      final major = i % 10 == 0;
      final tickInner = tickOuter - (major ? 14 : 7);
      final angle = -math.pi / 2 + i * math.pi * 2 / 120;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final elapsed = i / 120 <= progress;
      canvas.drawLine(
        center + dir * tickInner,
        center + dir * tickOuter,
        paints[(elapsed ? 2 : 0) + (major ? 1 : 0)],
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.progress != progress ||
      old.arcColor != arcColor ||
      old.trackColor != trackColor ||
      old.tickColor != tickColor ||
      old.elapsedTickColor != elapsedTickColor;
}
