import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../ui/global_glass.dart';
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
  // Cards leave the tree when the selected date changes. Keep in-flight
  // operations and retry feedback here so returning cannot submit twice.
  final _deleting = <String>{};
  final _failedDeletions = <String, ScheduleEvent>{};

  Future<void> _delete(ScheduleRepo repo, ScheduleEvent original) async {
    if (!mounted ||
        _deleting.contains(original.id) ||
        !repo.items.any((event) => identical(event, original)))
      return;
    // Capture before removal for the undo SnackBar (see days/study).
    final messenger = ScaffoldMessenger.maybeOf(context);
    final index = repo.items.indexWhere((e) => e.id == original.id);
    final snapshot = ScheduleEvent.fromJson(original.toJson());
    setState(() {
      _deleting.add(original.id);
      _failedDeletions.remove(original.id);
    });
    try {
      await repo.remove(original.id);
      if (messenger != null) {
        showDeleteUndoSnackBar(
          messenger,
          label: snapshot.title,
          onUndo: () => repo.restore(snapshot, index),
        );
      }
    } catch (_) {
      if (mounted) {
        // A previously queued edit may have moved or replaced this event.
        // Retry the version that remains, without changing the selected date.
        final remaining = repo.items
            .where((event) => event.id == original.id)
            .firstOrNull;
        if (remaining != null) {
          _failedDeletions[original.id] = remaining;
        }
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(original.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).schedule;
    final today = DateTime.now();
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        // An edit or same-ID replacement invalidates a previous retry, even
        // when that event is on a different date from the visible list.
        _failedDeletions.removeWhere(
          (_, failed) => !repo.items.any((event) => identical(event, failed)),
        );
        // Re-read on repository notifications, including deletion without an
        // editor result or a change of the selected day.
        final events = repo.forDay(_day);
        return ModulePage(
          children: [
            PageHeading(
              title: '日程',
              description:
                  '${_day.year}年${_day.month}月${_day.day}日 · '
                  '${['周一', '周二', '周三', '周四', '周五', '周六', '周日'][_day.weekday - 1]}',
              action: LiquidAddButton(
                onPressed: () => _edit(context, repo, null),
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
            SectionHeader(
              title: '当天安排',
              trailing: events.isEmpty ? null : '${events.length} 项',
            ),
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
                  deleting: _deleting.contains(event.id),
                  deleteFailed: identical(_failedDeletions[event.id], event),
                  onEdit: _deleting.contains(event.id)
                      ? null
                      : () {
                          if (!_deleting.contains(event.id)) {
                            _edit(context, repo, event);
                          }
                        },
                  onDetails: _deleting.contains(event.id)
                      ? null
                      : () {
                          if (!_deleting.contains(event.id)) {
                            _showDetails(context, repo, event.id);
                          }
                        },
                  onDelete: _deleting.contains(event.id)
                      ? null
                      : () => _delete(repo, event),
                ),
          ],
        );
      },
    );
  }

  Future<void> _showDetails(
    BuildContext context,
    ScheduleRepo repo,
    String id,
  ) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final edit = await showEditorSheet<bool>(
      context,
      _EventDetails(repo: repo, id: id),
    );
    if (!context.mounted || edit != true) return;
    final event = repo.items.where((event) => event.id == id).firstOrNull;
    if (event != null) await _edit(context, repo, event);
  }

  Future<void> _edit(
    BuildContext context,
    ScheduleRepo repo,
    ScheduleEvent? event,
  ) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    // A card callback can outlive its object until the next rebuild.
    final current = event == null
        ? null
        : repo.items.where((item) => item.id == event.id).firstOrNull;
    if (event != null && current == null) return;
    final savedDay = await showEditorSheet<DateTime>(
      context,
      _EventEditor(repo: repo, event: current, day: _day),
    );
    if (mounted && savedDay != null) setState(() => _day = savedDay);
  }
}

class _EventDetails extends StatelessWidget {
  const _EventDetails({required this.repo, required this.id});

  final ScheduleRepo repo;
  final String id;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        // Follow identity rather than the selected day: an event can move to
        // another date, or be removed, while its details are open.
        final event = repo.items.where((event) => event.id == id).firstOrNull;
        final close = TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, LayoutTokens.controlMinHeight),
          ),
          child: const Text('关闭'),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('日程详情', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: LayoutTokens.sectionGap),
            if (event == null) ...[
              Semantics(
                liveRegion: true,
                child: Text('这条日程已不存在。', style: theme.textTheme.bodyLarge),
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
              close,
            ] else ...[
              // The detail hero is glass now: same content, sampled
              // from the sheet behind it. At level none it falls back
              // to the old primaryContainer fill.
              GlassCard(
                fallbackColor: scheme.surfaceContainerLow,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: LayoutTokens.actionGap),
                    Text(
                      event.timeLabel,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    if (event.endMinutes == null) ...[
                      const SizedBox(height: LayoutTokens.compactGap),
                      Text(
                        '未设置结束时间',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                    const SizedBox(height: LayoutTokens.relatedGap),
                    Text(
                      fmtDate(event.date),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
              Semantics(
                header: true,
                child: Text('备注', style: theme.textTheme.titleSmall),
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              Container(
                padding: const EdgeInsets.all(LayoutTokens.cardInset),
                decoration: BoxDecoration(
                  color: groupedSurfaceOf(context),
                  borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
                ),
                child: Text(
                  event.note?.isNotEmpty == true ? event.note! : '暂无备注',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: event.note?.isNotEmpty == true
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
              LayoutBuilder(
                builder: (context, constraints) {
                  final edit = LiquidGlassButton(
                    tinted: true,
                    minimumSize: const Size(0, LayoutTokens.controlMinHeight),
                    child: Text('编辑日程'),
                    onPressed: () => Navigator.of(context).pop(true),
                  );
                  if (constraints.maxWidth <
                          LayoutTokens.headingInlineMinWidth ||
                      MediaQuery.textScalerOf(context).scale(14) > 24) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        edit,
                        const SizedBox(height: LayoutTokens.relatedGap),
                        close,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: close),
                      const SizedBox(width: LayoutTokens.relatedGap),
                      Expanded(child: edit),
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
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
            Builder(
              builder: (context) {
                final date = DateTime(
                  today.year,
                  today.month,
                  today.day - 3 + i,
                );
                final selected = DateUtils.isSameDay(date, day);
                final isToday = DateUtils.isSameDay(date, today);
                final weekday = '周${'一二三四五六日'[date.weekday - 1]}';
                return Padding(
                  padding: const EdgeInsets.only(
                    right: LayoutTokens.compactGap,
                  ),
                  child: ChoiceChip(
                    key: ValueKey(date),
                    showCheckmark: false,
                    selectedColor: scheme.primaryContainer,
                    backgroundColor: scheme.surfaceContainerLow,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        LayoutTokens.cardRadius,
                      ),
                    ),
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
                          Text(
                            '${date.day}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: LayoutTokens.compactGap),
                          Text(
                            isToday ? '今天' : weekday,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: selected
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    selected: selected,
                    onSelected: (_) => onSelected(date),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _EventCard extends StatefulWidget {
  const _EventCard({
    super.key,
    required this.event,
    required this.deleting,
    required this.deleteFailed,
    required this.onEdit,
    required this.onDetails,
    required this.onDelete,
  });

  final ScheduleEvent event;
  final bool deleting;
  final bool deleteFailed;
  final VoidCallback? onEdit;
  final VoidCallback? onDetails;
  final VoidCallback? onDelete;

  @override
  State<_EventCard> createState() => _EventCardState();
}

class _EventCardState extends State<_EventCard> {
  final _errorKey = GlobalKey();

  @override
  void didUpdateWidget(covariant _EventCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deleteFailed && !oldWidget.deleteFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.deleteFailed) return;
        final errorContext = _errorKey.currentContext;
        final target = errorContext?.findRenderObject();
        if (errorContext == null ||
            target is! RenderBox ||
            !target.attached ||
            !target.hasSize)
          return;
        // Only scroll this list; offscreen errors remain available on return.
        Scrollable.maybeOf(errorContext)?.position.ensureVisible(
          target,
          alignment: 0.1,
          duration: MotionTokens.controlFade,
          curve: MotionTokens.fadeIn,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final event = widget.event;
    return Card(
      elevation: 0,
      color: groupedSurfaceOf(context),
      margin: const EdgeInsets.only(bottom: LayoutTokens.compactGap),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onEdit,
        child: Padding(
          padding: const EdgeInsets.all(LayoutTokens.cardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      event.timeLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: widget.onDetails,
                    icon: const Icon(Icons.info_outline),
                    tooltip: '查看详情',
                  ),
                  IconButton(
                    onPressed: widget.onDelete,
                    icon: const Icon(Icons.delete_outline),
                    tooltip: '删除',
                  ),
                ],
              ),
              const SizedBox(height: LayoutTokens.compactGap),
              Text(
                event.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (event.note != null && event.note!.isNotEmpty) ...[
                const SizedBox(height: LayoutTokens.compactGap),
                Text(
                  event.note!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (widget.deleting) ...[
                const SizedBox(height: LayoutTokens.relatedGap),
                Semantics(
                  liveRegion: true,
                  child: Text('正在删除日程…', style: theme.textTheme.bodySmall),
                ),
              ],
              if (widget.deleteFailed) ...[
                const SizedBox(height: LayoutTokens.relatedGap),
                Semantics(
                  key: _errorKey,
                  liveRegion: true,
                  child: Text(
                    '删除失败，请重试。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onDelete,
                  child: const Text('重试删除'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EventEditor extends StatefulWidget {
  const _EventEditor({required this.repo, this.event, required this.day});
  final ScheduleRepo repo;
  final ScheduleEvent? event;
  final DateTime day;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.event?.title ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.event?.note ?? '',
  );
  final _titleFocus = FocusNode();
  final _titleKey = GlobalKey();
  final _errorKey = GlobalKey();
  String? _titleError;
  bool _saving = false;
  bool _saveFailed = false;
  bool _missing = false;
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

  int get _startMinutes => _start.hour * 60 + _start.minute;
  int? get _endMinutes => _end == null ? null : _end!.hour * 60 + _end!.minute;
  bool get _invalidRange =>
      _endMinutes != null && _endMinutes! <= _startMinutes;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _reveal(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || key.currentContext == null) return;
      Scrollable.ensureVisible(
        key.currentContext!,
        alignment: 0.1,
        duration: MotionTokens.controlFade,
        curve: MotionTokens.fadeIn,
      );
    });
  }

  Future<void> _save() async {
    if (_saving || _missing || _invalidRange) return;
    final title = _title.text.trim();
    final error = validateTitle(
      _title.text,
      emptyMessage: '请输入标题',
      tooLongMessage: '标题最多 $kTitleMaxLength 个字',
    );
    if (error != null) {
      setState(() => _titleError = error);
      _titleFocus.requestFocus();
      _reveal(_titleKey);
      return;
    }
    final draft = ScheduleEvent(
      id: widget.event?.id,
      title: title,
      date: _date,
      startMinutes: _startMinutes,
      endMinutes: _endMinutes,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      if (widget.event == null) {
        await widget.repo.add(draft);
      } else {
        await widget.repo.update(draft);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
        _missing =
            widget.event != null &&
            !widget.repo.items.any((item) => item.id == widget.event!.id);
      });
      _reveal(_errorKey);
      return;
    }
    // Explicit dismissal leaves the queued write running, but must not close
    // a replacement route or change the day the user is now viewing.
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(draft.date);
    }
  }

  Future<void> _pickDate() async {
    if (_saving) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (mounted && !_saving && picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime(bool isStart) async {
    if (_saving) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : (_end ?? _start),
    );
    if (mounted && !_saving && picked != null) {
      setState(() {
        if (isStart) {
          _start = picked;
        } else {
          _end = picked;
        }
      });
    }
  }

  Widget _section(String title, List<Widget> children) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.titleSmall),
        ),
        const SizedBox(height: LayoutTokens.relatedGap),
        Material(
          color: groupedSurfaceOf(context),
          borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _pickerRow({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              button: true,
              enabled: !_saving,
              child: InkWell(
                onTap: _saving ? null : onTap,
                child: Padding(
                  padding: const EdgeInsets.all(LayoutTokens.cardInset),
                  child: Row(
                    children: [
                      Icon(icon, color: scheme.primary),
                      const SizedBox(width: LayoutTokens.relatedGap),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: theme.textTheme.titleSmall),
                            const SizedBox(height: LayoutTokens.compactGap),
                            Text(value, style: theme.textTheme.bodyLarge),
                          ],
                        ),
                      ),
                      if (onClear == null) ...[
                        const SizedBox(width: LayoutTokens.relatedGap),
                        Icon(
                          Icons.chevron_right,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (onClear != null)
          Padding(
            padding: const EdgeInsets.only(right: LayoutTokens.compactGap),
            child: IconButton(
              onPressed: _saving ? null : onClear,
              icon: const Icon(Icons.clear),
              tooltip: '清除$label',
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.event == null ? '新建日程' : '编辑日程',
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: LayoutTokens.compactGap),
        Text(
          '安排时间，也留下一点提醒自己的细节。',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: LayoutTokens.sectionGap),
        _section('日程信息', [
          Padding(
            padding: const EdgeInsets.all(LayoutTokens.cardInset),
            child: Column(
              children: [
                TextField(
                  key: _titleKey,
                  controller: _title,
                  focusNode: _titleFocus,
                  autofocus: true,
                  readOnly: _saving,
                  maxLength: kTitleMaxLength,
                  buildCounter: lengthCounter,
                  onChanged: (value) {
                    if (_titleError != null &&
                        validateTitle(
                              value,
                              emptyMessage: '请输入标题',
                              tooLongMessage: '标题最多 $kTitleMaxLength 个字',
                            ) ==
                            null) {
                      setState(() => _titleError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: '标题',
                    hintText: '例如：高等数学课',
                    errorText: _titleError,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: LayoutTokens.relatedGap),
                TextField(
                  controller: _note,
                  readOnly: _saving,
                  maxLength: kNoteMaxLength,
                  buildCounter: lengthCounter,
                  minLines: 2,
                  maxLines: 4,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(
                    labelText: '备注（选填）',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: LayoutTokens.sectionGap),
        _section('日期与时间', [
          _pickerRow(
            label: '日期',
            value: fmtDate(_date),
            icon: Icons.event_outlined,
            onTap: _pickDate,
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          _pickerRow(
            label: '开始时间',
            value: fmt(_start),
            icon: Icons.schedule_outlined,
            onTap: () => _pickTime(true),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          _pickerRow(
            label: '结束时间',
            value: _end == null ? '未设置' : fmt(_end!),
            icon: Icons.schedule_outlined,
            onTap: () => _pickTime(false),
            onClear: _end == null ? null : () => setState(() => _end = null),
          ),
          if (_invalidRange)
            Padding(
              padding: const EdgeInsets.all(LayoutTokens.cardInset),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  '结束时间需晚于开始时间',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: LayoutTokens.sectionGap),
        if (_saveFailed) ...[
          Semantics(
            key: _errorKey,
            liveRegion: true,
            child: Text(
              _missing ? '这条日程已不存在，请取消后重新打开。' : '保存失败，请重试。',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
            ),
          ),
          const SizedBox(height: LayoutTokens.relatedGap),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final save = LiquidGlassButton(
              tinted: true,
              minimumSize: const Size(0, LayoutTokens.controlMinHeight),
              child: Text(_saving ? '保存中…' : '保存'),
              onPressed: _saving || _missing || _invalidRange ? null : _save,
            );
            final cancel = TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, LayoutTokens.controlMinHeight),
              ),
              child: const Text('取消'),
            );
            if (constraints.maxWidth < LayoutTokens.headingInlineMinWidth ||
                MediaQuery.textScalerOf(context).scale(14) > 24) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  save,
                  const SizedBox(height: LayoutTokens.relatedGap),
                  cancel,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: cancel),
                const SizedBox(width: LayoutTokens.relatedGap),
                Expanded(child: save),
              ],
            );
          },
        ),
      ],
    );
  }
}
