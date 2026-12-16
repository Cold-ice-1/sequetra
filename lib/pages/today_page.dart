import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../data/models.dart';
import '../data/services.dart';
import '../theme/design_tokens.dart';
import 'page_widgets.dart';
import 'study_page.dart' show ReviewSection;

/// 「今天」聚合首屏（定稿图）：大日期领衔，倒计时 + 细刻度尺，
/// 今日任务纯列表（圆勾选、发丝线、无卡片），唯一主动作是
/// 胶囊蓝「开始专注」。内容层实色，刻度线是唯一母题。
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
        // sorted() is ascending by days-until, so the next upcoming
        // day is the first non-negative entry — no second pass
        // recomputing lunar conversions.
        final next = days.where((d) => d.daysUntil(now) >= 0).firstOrNull;
        final events = services.schedule.forDay(now);
        final dueReviews = services.study.dueReviews(now);
        // Precompute overdue once per task instead of per sort
        // comparison (the getter reads the clock each time).
        final open =
            [
              for (final t in services.study.items)
                if (!t.done) (t.overdue, t),
            ]..sort((a, b) {
              if (a.$1 != b.$1) return a.$1 ? -1 : 1;
              return (a.$2.due ?? DateTime(2100)).compareTo(
                b.$2.due ?? DateTime(2100),
              );
            });
        final tasks = [for (final entry in open) entry.$2];
        final todayFocus = services.focus.today;
        const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
        final shownEvents = events.take(3).toList();
        final shownTasks = tasks.take(3).toList();
        return ModulePage(
          storageId: 'today',
          children: [
            // 大日期：页面主角，星期右对齐落在日期下方。
            Semantics(
              header: true,
              label: '今天，${now.month}月${now.day}日 ${weekdays[now.weekday - 1]}',
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      weekdays[now.weekday - 1],
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${now.month}月${now.day}日',
                        style: theme.textTheme.displayLarge?.copyWith(
                          fontSize: 56,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.5,
                          height: 1.05,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: LayoutTokens.actionGap),
            if (next != null) ...[
              _Countdown(
                title: next.title,
                days: next.daysUntil(now),
                onTap: () => onGoTab(1),
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
            ],
            if (dueReviews.isNotEmpty) ...[
              ReviewSection(tasks: dueReviews),
              const SizedBox(height: LayoutTokens.sectionGap),
            ],
            SectionHeader(
              title: '今日任务',
              trailing: shownEvents.isEmpty && shownTasks.isEmpty
                  ? null
                  : '${events.length + tasks.length} 项',
            ),
            if (shownEvents.isEmpty && shownTasks.isEmpty)
              _EmptyLine(
                text: '今天没有安排',
                hint: '点按去日程添加安排，或去计划新建任务',
                onTap: () => onGoTab(2),
              )
            else ...[
              for (var i = 0; i < shownEvents.length; i++) ...[
                if (i > 0) const _Hairline(),
                _EventRow(
                  time: shownEvents[i].timeLabel.split(' – ').first,
                  title: shownEvents[i].title,
                  subtitle: shownEvents[i].note,
                  onTap: () => onGoTab(2),
                ),
              ],
              for (var i = 0; i < shownTasks.length; i++) ...[
                if (i > 0 || shownEvents.isNotEmpty) const _Hairline(),
                _TaskRow(
                  title: shownTasks[i].title,
                  subtitle: _taskSubtitle(shownTasks[i]),
                  trailing: shownTasks[i].overdue
                      ? '逾期'
                      : shownTasks[i].due == null
                      ? null
                      : '${shownTasks[i].due!.month}月${shownTasks[i].due!.day}日',
                  overdue: shownTasks[i].overdue,
                  onToggle: () async {
                    // Draft + awaited write with feedback: mutating
                    // the live task first showed it done even when
                    // persistence failed, with an unhandled error.
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    final draft = StudyTask.fromJson(shownTasks[i].toJson())
                      ..done = true;
                    try {
                      await services.study.update(draft);
                    } catch (_) {
                      messenger?.showSnackBar(
                        const SnackBar(content: Text('保存失败，请重试。')),
                      );
                    }
                  },
                  onTap: () => onGoTab(1),
                ),
              ],
            ],
            const SizedBox(height: LayoutTokens.sectionGap),
            FilledButton.icon(
              onPressed: () => onGoTab(3),
              icon: const Icon(CupertinoIcons.play_fill, size: 22),
              label: Text('开始专注 ${services.focus.focusMinutes}:00'),
              style: FilledButton.styleFrom(
                // Explicit system blue capsule: the theme primary is
                // muted and read as grey-blue in screenshots.
                backgroundColor: accentOf(context),
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(
                  DesignTokens.primaryButtonHeight,
                ),
                textStyle: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                shape: const StadiumBorder(),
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

  String? _taskSubtitle(StudyTask t) {
    final parts = <String>[
      if (t.repeatLabel != null) t.repeatLabel!,
      if (t.subtasks.isNotEmpty)
        '子任务 ${t.subtasks.where((s) => s.done).length} / ${t.subtasks.length}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// 倒计时：无卡片。小字「距离…」+ 大数字 + 细刻度尺，
/// 蓝色刻度段随临近变长（装饰性紧迫感，不冒充进度）。
class _Countdown extends StatelessWidget {
  const _Countdown({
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
    final lead = days <= 0
        ? 1.0
        : days <= 7
        ? 0.38
        : days <= 30
        ? 0.18
        : 0.08;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        button: true,
        label: days == 0 ? '距离$title，就是今天' : '距离$title，还有 $days 天',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '距离「$title」',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: LayoutTokens.compactGap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    days == 0 ? '就是今天' : '$days',
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.05,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (days != 0) ...[
                    const SizedBox(width: 4),
                    Text('天', style: theme.textTheme.titleMedium),
                  ],
                ],
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              TickRuler(leadFraction: lead),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hairline extends StatelessWidget {
  const _Hairline();
  @override
  Widget build(BuildContext context) => Divider(
    height: 0.5,
    indent: 48,
    color: Theme.of(context).colorScheme.outlineVariant,
  );
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.time,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String time;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            SizedBox(
              width: 48,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accentOf(context),
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox(width: 8, height: 8),
                ),
              ),
            ),
            Expanded(
              child: _TitleBlock(title: title, subtitle: subtitle),
            ),
            const SizedBox(width: LayoutTokens.relatedGap),
            Text(
              time,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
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
    required this.subtitle,
    required this.trailing,
    required this.overdue,
    required this.onToggle,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
  final String? trailing;
  final bool overdue;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          IconButton(
            onPressed: onToggle,
            icon: const Icon(CupertinoIcons.circle, size: 26),
            tooltip: '完成任务',
            color: scheme.onSurfaceVariant,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          ),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: _TitleBlock(title: title, subtitle: subtitle),
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: LayoutTokens.relatedGap),
            Text(
              trailing!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: overdue ? scheme.error : scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  const _TitleBlock({required this.title, required this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.bodyLarge,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({
    required this.text,
    required this.hint,
    required this.onTap,
  });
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
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            const SizedBox(width: 48, child: Center(child: TickBars())),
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
            Icon(
              CupertinoIcons.chevron_right,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
