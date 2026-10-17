import 'package:flutter/material.dart';

import '../data/lunar.dart';
import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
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
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
                  day: day,
                  now: now,
                  onTap: () => _edit(context, repo, day),
                  onDelete: () => repo.remove(day.id),
                ),
            ],
            const SizedBox(height: 8),
            Text('点按条目编辑，长按删除按钮移除；农历重复按农历月日逐年计算。',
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
    final lunar = LunarCalendar.fromSolar(next);
    final count = day.daysUntil(now);
    return Container(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('距离「${day.title}」',
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: scheme.onPrimaryContainer)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('$count',
                  style: theme.textTheme.displayLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              Text(count == 0 ? '就是今天' : '天',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(color: scheme.onPrimaryContainer)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${fmtDate(next)}${lunar == null ? '' : ' · 农历${lunar.label}'}'
            '${day.yearlyRepeat ? ' · 每年重复${day.lunarRepeat ? '（农历）' : ''}' : ''}',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: scheme.onPrimaryContainer),
          ),
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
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
    final lunar = LunarCalendar.fromSolar(next);
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        onTap: onTap,
        title: Text(day.title),
        subtitle: Text(
            '${fmtDate(next)}${lunar == null ? '' : ' · ${lunar.label}'}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Chip(
              label: Text('${day.daysUntil(now)} 天'),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 20),
              tooltip: '删除',
            ),
          ],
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
