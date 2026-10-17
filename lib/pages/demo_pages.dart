import 'dart:async';

import 'package:flutter/material.dart';

import '../motion/motion.dart';

/// Demo content for the four destinations. Data is illustrative; the
/// widgets are the real components the migrated app will reuse.

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
  });

  final String eyebrow;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: theme.textTheme.labelMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Text(title, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(
          description,
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

String _weekday(DateTime d) =>
    ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'][d.weekday - 1];

// ---------------------------------------------------------------- days

class DaysPage extends StatelessWidget {
  const DaysPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final demo = [
      ('下一次出发', 18, '去山里，过一个慢周末。'),
      ('妈妈的生日', 42, '记得提前准备礼物'),
      ('相识纪念日', 96, '每年重复'),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 120),
      children: [
        PageHeading(
          eyebrow: '${now.month}月${now.day}日 · ${_weekday(now)}',
          title: '重要日',
          description: '把值得记住的日子，好好珍藏。',
        ),
        const SizedBox(height: 20),
        // Countdown hero: one soft container, the number is the focus.
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(26),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('距离下一个重要日',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${demo.first.$2}',
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontSize: 54,
                        fontWeight: FontWeight.w600,
                      )),
                  const SizedBox(width: 6),
                  Text('天后', style: theme.textTheme.titleLarge),
                ],
              ),
              const SizedBox(height: 12),
              Text(demo.first.$1, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(demo.first.$3,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('我的重要日', style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        for (final item in demo.skip(1)) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.$1, style: theme.textTheme.titleMedium),
                      Text(item.$3,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                Text('${item.$2} 天',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          Divider(
              height: 1,
              thickness: 0.6,
              color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- focus

class FocusPage extends StatefulWidget {
  const FocusPage({super.key});

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  static const int _totalSeconds = 25 * 60;
  int _remaining = _totalSeconds;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_timer?.isActive == true) {
      _timer?.cancel();
      setState(() {});
    } else {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_remaining <= 0) {
          _timer?.cancel();
        } else {
          setState(() => _remaining--);
        }
      });
      setState(() {});
    }
  }

  String get _label {
    final m = (_remaining ~/ 60).toString().padLeft(2, '0');
    final s = (_remaining % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final running = _timer?.isActive == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 120),
      children: [
        const PageHeading(
          eyebrow: '专注',
          title: '番茄钟',
          description: '一次只做一件事。',
        ),
        const SizedBox(height: 28),
        Center(
          child: SizedBox(
            width: 264,
            height: 264,
            child: CustomPaint(
              painter: _RingPainter(
                progress: 1 - _remaining / _totalSeconds,
                track: scheme.surfaceContainerHighest,
                active: scheme.primary,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_label,
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        )),
                    const SizedBox(height: 4),
                    Text(running ? '专注中' : '准备开始',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        Center(
          child: FilledButton(
            onPressed: _toggle,
            style: FilledButton.styleFrom(
              minimumSize: const Size(148, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
            ),
            child: Text(running ? '暂停' : '开始专注'),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: () => setState(() {
              _timer?.cancel();
              _remaining = _totalSeconds;
            }),
            child: const Text('重置'),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.all(18),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _Stat(value: '3', label: '今日完成'),
              _Stat(value: '1 小时 15 分', label: '今日专注'),
              _Stat(value: '12', label: '累计次数'),
            ],
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(value, style: theme.textTheme.titleMedium),
        const SizedBox(height: 2),
        Text(label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.active,
  });

  final double progress;
  final Color track;
  final Color active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 6;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (progress > 0) {
      final arcPaint = Paint()
        ..color = active
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -1.5708,
        6.2832 * progress.clamp(0, 1).toDouble(),
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.active != active || old.track != track;
}

// ---------------------------------------------------------------- study

class StudyPage extends StatefulWidget {
  const StudyPage({super.key, required this.onNewTask});

  final VoidCallback onNewTask;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  final List<(String, bool)> _tasks = [
    ('复习学习笔记', true),
    ('完成每日练习', false),
    ('整理学习重点', false),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = _tasks.where((t) => t.$2).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 120),
      children: [
        const PageHeading(
          eyebrow: '一点一滴，慢慢积累',
          title: '学习计划',
          description: '今天也向目标靠近一点。',
        ),
        const SizedBox(height: 20),
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('今日已完成',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text('$done / ${_tasks.length}',
                            style: theme.textTheme.headlineLarge),
                      ],
                    ),
                  ),
                  Icon(Icons.school_outlined, color: scheme.primary, size: 26),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (var i = 0; i < _tasks.length; i++) ...[
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i < done
                              ? scheme.primaryContainer
                              : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    if (i < _tasks.length - 1) const SizedBox(width: 6),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
                child: Text('今日任务', style: theme.textTheme.titleLarge)),
            IconButton(
              onPressed: widget.onNewTask,
              icon: const Icon(Icons.add),
              tooltip: '新建任务（演示 Sheet）',
            ),
          ],
        ),
        for (var i = 0; i < _tasks.length; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                _RoundCheck(
                  checked: _tasks[i].$2,
                  onTap: () =>
                      setState(() => _tasks[i] = (_tasks[i].$1, !_tasks[i].$2)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _tasks[i].$1,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: _tasks[i].$2
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      decoration:
                          _tasks[i].$2 ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
              height: 1,
              thickness: 0.6,
              color: scheme.outlineVariant.withValues(alpha: 0.55)),
        ],
        const SizedBox(height: 24),
        Text('学习目标', style: theme.textTheme.titleLarge),
        const SizedBox(height: 12),
        _GoalRow(title: '阶段学习计划', detail: '已完成 4/6 项任务', fraction: 4 / 6),
        const SizedBox(height: 14),
        _GoalRow(title: '英语词汇 2000', detail: '已完成 1/4 项任务', fraction: 1 / 4),
      ],
    );
  }
}

class _RoundCheck extends StatelessWidget {
  const _RoundCheck({required this.checked, required this.onTap});
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        child: AnimatedContainer(
          duration: MotionTokens.quickFade,
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked ? scheme.onSurface : Colors.transparent,
            border: Border.all(
              color: checked ? scheme.onSurface : scheme.outline,
              width: 1.5,
            ),
          ),
          child: checked
              ? Icon(Icons.check, size: 15, color: scheme.surface)
              : null,
        ),
      ),
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({
    required this.title,
    required this.detail,
    required this.fraction,
  });

  final String title;
  final String detail;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            Text(detail,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 5,
            backgroundColor: scheme.surfaceContainerHighest,
            color: scheme.primary,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- schedule

class SchedulePage extends StatelessWidget {
  const SchedulePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 120),
      children: [
        PageHeading(
          eyebrow: '${now.year}年${now.month}月',
          title: '日程',
          description: '把时间留给重要的事。',
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(builder: (context) {
                  final day = monday.add(Duration(days: i));
                  final isToday = day.day == now.day;
                  return Column(
                    children: [
                      Text(
                        ['一', '二', '三', '四', '五', '六', '日'][i],
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isToday ? scheme.primary : Colors.transparent,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${day.day}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: isToday
                                ? scheme.onPrimary
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i.isEven
                              ? scheme.primaryContainer
                              : Colors.transparent,
                        ),
                      ),
                    ],
                  );
                }),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('今天', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        _EventRow(time: '09:00', title: '晨间阅读', note: '《瓦尔登湖》第二章'),
        _EventRow(time: '14:00', title: '午后练习', note: '高等数学 · 极限与连续'),
        _EventRow(time: '19:30', title: '晚间复盘', note: '整理今天的学习笔记'),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.time, required this.title, required this.note});
  final String time;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(time,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          Container(
            width: 3,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(note,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
