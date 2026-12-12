import 'package:flutter/material.dart';

import '../data/services.dart';
import '../theme/design_tokens.dart';
import 'page_widgets.dart';

/// 「今天」聚合首屏（方向 A 静默刻度）：一眼知道今天什么最重要。
/// 倒计时只出现一次；日程/学习各 ≤3 行，更多进各分区；
/// 唯一主动作是开始专注。内容层实色，刻度线是唯一母题。
class TodayPage extends StatelessWidget {
  const TodayPage({super.key, required this.onGoTab});

  /// 1=计划 2=日程 3=专注
  final ValueChanged<int> onGoTab;

  @override
  Widget build(BuildContext context) {
    final services = Services.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnimatedBuilder(
      animation: Listenable.merge([
        services.days,
        services.study,
        services.schedule,
        services.focus,
      ]),
      builder: (context, _) {
        final now = DateTime.now();
        final days = services.days.sorted(now);
        final upcoming = days.where((d) => d.daysUntil(now) >= 0).toList();
        final next = upcoming.isEmpty ? null : upcoming.first;
        final events = services.schedule.forDay(now);
        final tasks = services.study.items.where((t) => !t.done).toList()
          ..sort((a, b) {
            if (a.overdue != b.overdue) return a.overdue ? -1 : 1;
            return (a.due ?? DateTime(2100)).compareTo(b.due ?? DateTime(2100));
          });
        final todayFocus = services.focus.today;
        const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
        return ModulePage(
          children: [
            Semantics(
              header: true,
              child: Text('今天', style: theme.textTheme.headlineMedium),
            ),
            const SizedBox(height: 4),
            Text(
              '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: LayoutTokens.actionGap),
            if (next != null) ...[
              _CountdownCard(
                title: next.title,
                days: next.daysUntil(now),
                onTap: () => onGoTab(1),
              ),
              const SizedBox(height: LayoutTokens.actionGap),
            ],
            SectionHeader(
              title: '日程',
              trailing: events.isEmpty ? null : '${events.length} 项',
            ),
            if (events.isEmpty)
              _EmptyLine(
                icon: Icons.event_note_outlined,
                text: '今天没有安排',
                hint: '点按去日程添加安排',
                onTap: () => onGoTab(2),
              )
            else
              for (final e in events.take(3))
                _Row(
                  leading: e.timeLabel,
                  title: e.title,
                  onTap: () => onGoTab(2),
                ),
            const SizedBox(height: LayoutTokens.actionGap),
            SectionHeader(
              title: '学习',
              trailing: tasks.isEmpty ? null : '待完成 ${tasks.length}',
            ),
            if (tasks.isEmpty)
              _EmptyLine(
                icon: Icons.auto_stories_outlined,
                text: '没有待完成的任务',
                hint: '点按去计划新建任务',
                onTap: () => onGoTab(1),
              )
            else
              for (final t in tasks.take(3))
                _TaskRow(
                  title: t.title,
                  overdue: t.overdue,
                  onToggle: () {
                    t.done = true;
                    services.study.update(t);
                  },
                  onTap: () => onGoTab(1),
                ),
            const SizedBox(height: LayoutTokens.actionGap),
            FilledButton.icon(
              onPressed: () => onGoTab(3),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('开始专注 ${services.focus.focusMinutes}:00'),
              style: FilledButton.styleFrom(
                // Explicit system blue: the theme primary is muted
                // and read as grey-blue in screenshots.
                backgroundColor: kSystemBlue,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: LayoutTokens.relatedGap),
            Center(
              child: Text(
                todayFocus.minutes == 0
                    ? '今日尚未专注'
                    : '今日已专注 ${todayFocus.minutes} 分钟 · ${todayFocus.sessions} 次',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CountdownCard extends StatelessWidget {
  const _CountdownCard({
    required this.title,
    required this.days,
    required this.onTap,
  });
  final String title;
  final int days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(LayoutTokens.featuredCardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(LayoutTokens.featuredCardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      '距「$title」',
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '$days',
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text('天', style: theme.textTheme.bodyMedium),
                ],
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              const _TickLine(),
            ],
          ),
        ),
      ),
    );
  }
}

/// 刻度线母题：细密竖线，静态绘制零成本。
class _TickLine extends StatelessWidget {
  const _TickLine();
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outlineVariant;
    return SizedBox(
      height: 10,
      child: CustomPaint(painter: _TickPainter(color), size: Size.infinite),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4;
    for (var x = 0.0; x <= size.width; x += 10) {
      final major = (x / 10).round() % 5 == 0;
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x, major ? 0 : size.height * 0.45),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.color != color;
}

class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.title, required this.onTap});
  final String leading;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            SizedBox(
              width: 96,
              child: Text(
                leading,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(child: Text(title, style: theme.textTheme.bodyLarge)),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.title,
    required this.overdue,
    required this.onToggle,
    required this.onTap,
  });
  final String title;
  final bool overdue;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          IconButton(
            onPressed: onToggle,
            icon: const Icon(Icons.circle_outlined),
            tooltip: '完成任务',
            // The circle is the affordance the seed task points at.
            color: kSystemBlue,
          ),
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(title, style: theme.textTheme.bodyLarge),
              ),
            ),
          ),
          if (overdue)
            Text(
              '逾期',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({
    required this.icon,
    required this.text,
    required this.hint,
    required this.onTap,
  });
  final IconData icon;
  final String text;
  final String hint;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: LayoutTokens.relatedGap),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    hint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
