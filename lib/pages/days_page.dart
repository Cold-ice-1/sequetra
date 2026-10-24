import 'package:flutter/material.dart';

import '../data/lunar.dart';
import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../theme/design_tokens.dart';
import 'page_widgets.dart';

/// Important days with real persistence: countdown hero for the
/// nearest day, yearly + lunar-yearly recurrence, full CRUD.
class DaysPage extends StatelessWidget {
  const DaysPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).days;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final now = DateTime.now();
        final days = repo.sorted(now);
        return ModulePage(
          children: [
            PageHeading(
              eyebrow: 'DAYS · 重要日',
              title: '重要日',
              description: '每一个值得记住的日子。',
              action: IconButton.filledTonal(
                onPressed: () => _edit(context, repo, null),
                icon: const Icon(Icons.add),
                tooltip: '新建重要日',
              ),
            ),
            const SizedBox(height: 20),
            if (days.isEmpty)
              EmptyState(
                icon: Icons.calendar_month_outlined,
                title: '还没有重要日',
                hint: '添加生日、纪念日或节日，开始倒计时。',
                actionLabel: '新建重要日',
                onAction: () => _edit(context, repo, null),
              )
            else ...[
              _Hero(day: days.first, now: now),
              const SizedBox(height: 22),
              Text('全部重要日', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              for (final day in days)
                _DayRow(
                  key: ValueKey(day.id),
                  day: day,
                  now: now,
                  onTap: () => _edit(context, repo, day),
                  onDelete: () => repo.remove(day.id),
                ),
            ],
            const SizedBox(height: 8),
            Text('点按卡片编辑，点按删除按钮移除；农历重复按农历月日逐年计算。',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        );
      },
    );
  }

  Future<void> _edit(
      BuildContext context, DaysRepo repo, ImportantDay? day) async {
    final result = await showEditorSheet<ImportantDay>(
      context,
      _DayEditor(day: day),
    );
    if (result == null) return;
    if (day == null) {
      await repo.add(result);
    } else {
      day
        ..title = result.title
        ..date = result.date
        ..yearlyRepeat = result.yearlyRepeat
        ..lunarRepeat = result.lunarRepeat;
      await repo.save();
    }
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.day, required this.now});
  final ImportantDay day;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final next = day.nextOccurrence(now);
    final count = day.daysUntil(now);
    return Container(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(LayoutTokens.featuredCardRadius),
      ),
      padding: const EdgeInsets.all(LayoutTokens.featuredCardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(day.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: LayoutTokens.actionGap),
          _Countdown(count: count),
          const SizedBox(height: LayoutTokens.actionGap),
          _DateDetails(
            day: day,
            next: next,
            color: scheme.onPrimaryContainer,
          ),
        ],
      ),
    );
  }
}

String _countdownLabel(int count) {
  if (count == 0) return '就是今天';
  return count > 0 ? '还有 $count 天' : '已过去 ${count.abs()} 天';
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    return Semantics(
      label: _countdownLabel(count),
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, constraints) {
        // Use a compact display tier on phones, without disabling the user's
        // text scaler. The unit can wrap independently of the day count.
        final metricStyle =
            constraints.maxWidth >= LayoutTokens.wideMetricMinWidth
                ? theme.textTheme.displayLarge
                : theme.textTheme.displaySmall;
        if (count == 0) {
          return Text('就是今天',
              style: theme.textTheme.headlineMedium
                  ?.copyWith(color: color, fontWeight: FontWeight.w600));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(count > 0 ? '还有' : '已过去',
                style: theme.textTheme.labelLarge?.copyWith(color: color)),
            const SizedBox(height: LayoutTokens.compactGap),
            Wrap(
              spacing: LayoutTokens.compactGap,
              runSpacing: LayoutTokens.compactGap,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text('${count.abs()}',
                    style: metricStyle?.copyWith(
                        color: color, fontWeight: FontWeight.w600)),
                Text('天',
                    style: theme.textTheme.titleLarge?.copyWith(color: color)),
              ],
            ),
          ],
        );
      }),
    );
  }
}

class _DateDetails extends StatelessWidget {
  const _DateDetails(
      {required this.day, required this.next, required this.color});

  final ImportantDay day;
  final DateTime next;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lunar = LunarCalendar.fromSolar(next);
    final notes = [
      if (lunar != null) '农历${lunar.label}',
      if (day.yearlyRepeat) '每年重复${day.lunarRepeat ? '（农历）' : ''}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(fmtDate(next),
            style: theme.textTheme.bodyMedium?.copyWith(color: color)),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: LayoutTokens.compactGap),
          Text(notes.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: color)),
        ],
      ],
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    super.key,
    required this.day,
    required this.now,
    required this.onTap,
    required this.onDelete,
  });

  final ImportantDay day;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final next = day.nextOccurrence(now);
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: LayoutTokens.relatedGap),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LayoutTokens.cardRadius)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(LayoutTokens.cardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(day.title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: LayoutTokens.compactGap),
              _DateDetails(
                  day: day, next: next, color: scheme.onSurfaceVariant),
              const SizedBox(height: LayoutTokens.relatedGap),
              Row(
                children: [
                  Expanded(
                    child: Text(_countdownLabel(day.daysUntil(now)),
                        style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: LayoutTokens.relatedGap),
                  IconButton(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline, size: 20),
                    tooltip: '删除',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayEditor extends StatefulWidget {
  const _DayEditor({this.day});
  final ImportantDay? day;

  @override
  State<_DayEditor> createState() => _DayEditorState();
}

class _DayEditorState extends State<_DayEditor> {
  late final TextEditingController _title =
      TextEditingController(text: widget.day?.title ?? '');
  late DateTime _date = widget.day?.date ?? DateTime.now();
  late bool _repeat = widget.day?.yearlyRepeat ?? false;
  late bool _lunar = widget.day?.lunarRepeat ?? false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lunar = LunarCalendar.fromSolar(_date);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.day == null ? '新建重要日' : '编辑重要日',
            style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '名称',
            hintText: '例如：妈妈生日',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: const Text('日期'),
          subtitle: Text(
              '${fmtDate(_date)}${lunar == null ? '' : ' · 农历${lunar.label}'}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(1920),
              lastDate: DateTime(2100),
            );
            if (picked != null) setState(() => _date = picked);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('每年重复'),
          value: _repeat,
          onChanged: (v) => setState(() => _repeat = v),
        ),
        if (_repeat)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('按农历重复'),
            subtitle: const Text('按所选日期对应的农历月日逐年计算'),
            value: _lunar,
            onChanged: (v) => setState(() => _lunar = v),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            if (title.isEmpty) return;
            Navigator.pop(
              context,
              ImportantDay(
                title: title,
                date: _date,
                yearlyRepeat: _repeat,
                lunarRepeat: _repeat && _lunar,
              ),
            );
          },
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50)),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
