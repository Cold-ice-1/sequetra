import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../theme/design_tokens.dart';
import 'page_widgets.dart';

/// Schedule with real events: a two-week day strip + the selected
/// day's events, full CRUD, all persisted.
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  late DateTime _day = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).schedule;
    final today = DateTime.now();
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        // Re-read on repository notifications, including deletion without an
        // editor result or a change of the selected day.
        final events = repo.forDay(_day);
        return ModulePage(
          children: [
            PageHeading(
              eyebrow: 'SCHEDULE · 日程',
              title: '日程',
              description: '${_day.year}年${_day.month}月${_day.day}日 · '
                  '${[
                '周一',
                '周二',
                '周三',
                '周四',
                '周五',
                '周六',
                '周日'
              ][_day.weekday - 1]}',
              action: IconButton.filledTonal(
                onPressed: () => _edit(context, repo, null),
                icon: const Icon(Icons.add),
                tooltip: '新建日程',
              ),
            ),
            const SizedBox(height: LayoutTokens.actionGap),
            _DateStrip(
              today: today,
              day: _day,
              onSelected: (day) => setState(() => _day = day),
            ),
            const SizedBox(height: LayoutTokens.sectionGap),
            if (events.isEmpty)
              EmptyState(
                icon: Icons.event_note_outlined,
                title: '这一天没有日程',
                hint: '给这一天添加课程、会议或安排。',
                actionLabel: '新建日程',
                onAction: () => _edit(context, repo, null),
              )
            else
              for (final event in events)
                _EventCard(
                  key: ValueKey(event.id),
                  event: event,
                  onEdit: () => _edit(context, repo, event),
                  onDelete: () => repo.remove(event.id),
                ),
          ],
        );
      },
    );
  }

  Future<void> _edit(
      BuildContext context, ScheduleRepo repo, ScheduleEvent? event) async {
    final result = await showEditorSheet<ScheduleEvent>(
      context,
      _EventEditor(event: event, day: _day),
    );
    if (result == null) return;
    if (event == null) {
      await repo.add(result);
    } else {
      event
        ..title = result.title
        ..date = result.date
        ..startMinutes = result.startMinutes
        ..endMinutes = result.endMinutes
        ..note = result.note;
      await repo.save();
    }
    if (mounted) setState(() => _day = result.date);
  }
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({
    required this.today,
    required this.day,
    required this.onSelected,
  });

  final DateTime today;
  final DateTime day;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Fourteen lightweight chips can size their scroll surface naturally;
    // a fixed-height viewport clips the labels at larger text scales.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < 14; i++)
            Builder(builder: (context) {
              final date = DateTime(today.year, today.month, today.day - 3 + i);
              final selected = DateUtils.isSameDay(date, day);
              final isToday = DateUtils.isSameDay(date, today);
              final weekday = '周${'一二三四五六日'[date.weekday - 1]}';
              return Padding(
                padding: const EdgeInsets.only(right: LayoutTokens.compactGap),
                child: ChoiceChip(
                  key: ValueKey(date),
                  showCheckmark: false,
                  selectedColor: scheme.primaryContainer,
                  backgroundColor: scheme.surfaceContainerLow,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(LayoutTokens.cardRadius)),
                  labelPadding: const EdgeInsets.symmetric(
                    horizontal: LayoutTokens.relatedGap,
                    vertical: LayoutTokens.compactGap,
                  ),
                  label: Semantics(
                    label: '${fmtDate(date)}，$weekday${isToday ? '，今天' : ''}',
                    excludeSemantics: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${date.day}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurface,
                            )),
                        const SizedBox(height: LayoutTokens.compactGap),
                        Text(isToday ? '今天' : weekday,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: selected
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurfaceVariant,
                            )),
                      ],
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) => onSelected(date),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    super.key,
    required this.event,
    required this.onEdit,
    required this.onDelete,
  });

  final ScheduleEvent event;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: LayoutTokens.relatedGap),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LayoutTokens.cardRadius)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(LayoutTokens.cardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(event.timeLabel,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        )),
                  ),
                  IconButton(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: '删除',
                  ),
                ],
              ),
              const SizedBox(height: LayoutTokens.compactGap),
              Text(event.title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              if (event.note != null && event.note!.isNotEmpty) ...[
                const SizedBox(height: LayoutTokens.compactGap),
                Text(event.note!,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EventEditor extends StatefulWidget {
  const _EventEditor({this.event, required this.day});
  final ScheduleEvent? event;
  final DateTime day;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final TextEditingController _title =
      TextEditingController(text: widget.event?.title ?? '');
  late final TextEditingController _note =
      TextEditingController(text: widget.event?.note ?? '');
  late DateTime _date = widget.event?.date ?? widget.day;
  late TimeOfDay _start = TimeOfDay(
    hour: (widget.event?.startMinutes ?? 9 * 60) ~/ 60,
    minute: (widget.event?.startMinutes ?? 9 * 60) % 60,
  );
  late TimeOfDay? _end = widget.event?.endMinutes == null
      ? null
      : TimeOfDay(
          hour: widget.event!.endMinutes! ~/ 60,
          minute: widget.event!.endMinutes! % 60,
        );

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : (_end ?? _start),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _start = picked;
        } else {
          _end = picked;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.event == null ? '新建日程' : '编辑日程',
            style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '标题',
            hintText: '例如：高等数学课',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          decoration: const InputDecoration(
            labelText: '备注（选填）',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: const Text('日期'),
          subtitle: Text(fmtDate(_date)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
            if (picked != null) setState(() => _date = picked);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule_outlined),
          title: const Text('开始时间'),
          subtitle: Text(fmt(_start)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _pickTime(true),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule_outlined),
          title: const Text('结束时间'),
          subtitle: Text(_end == null ? '未设置' : fmt(_end!)),
          trailing: _end == null
              ? const Icon(Icons.chevron_right)
              : IconButton(
                  onPressed: () => setState(() => _end = null),
                  icon: const Icon(Icons.clear),
                ),
          onTap: () => _pickTime(false),
        ),
        if (_end != null &&
            _end!.hour * 60 + _end!.minute <=
                _start.hour * 60 + _start.minute)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('结束时间需晚于开始时间',
                style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: (_end != null &&
                  _end!.hour * 60 + _end!.minute <=
                      _start.hour * 60 + _start.minute)
              ? null
              : () {
            final title = _title.text.trim();
            if (title.isEmpty) return;
            Navigator.pop(
              context,
              ScheduleEvent(
                title: title,
                date: _date,
                startMinutes: _start.hour * 60 + _start.minute,
                endMinutes: _end == null
                    ? null
                    : _end!.hour * 60 + _end!.minute,
                note: _note.text.trim().isEmpty ? null : _note.text.trim(),
              ),
            );
          },
          style:
              FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
