import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../ui/global_glass.dart';
import 'page_widgets.dart';

/// Schedule with real events: a month calendar (selected day is a
/// solid system-blue circle) + the selected day's events on a
/// timeline, full CRUD, all persisted.
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, this.onSettings});
  final VoidCallback? onSettings;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  late DateTime _day = DateTime.now();
  late DateTime _month = DateTime(_day.year, _day.month);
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
          storageId: 'schedule',
          children: [
            PageHeading(
              eyebrow:
                  '${_day.year}年${_day.month}月${_day.day}日 · '
                  '${['周一', '周二', '周三', '周四', '周五', '周六', '周日'][_day.weekday - 1]}',
              title: '日程',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onSettings != null) ...[
                    GlassCircleButton(
                      icon: CupertinoIcons.gear,
                      tooltip: '设置',
                      onPressed: widget.onSettings!,
                    ),
                    const SizedBox(width: 10),
                  ],
                  GlassCircleButton(
                    icon: CupertinoIcons.add,
                    tooltip: '新建日程',
                    color: Theme.of(context).colorScheme.primary,
                    onPressed: () => _edit(context, repo, null),
                  ),
                ],
              ),
            ),
            const SizedBox(height: LayoutTokens.actionGap),
            _MonthCalendar(
              today: today,
              day: _day,
              month: _month,
              eventDays: {
                for (final event in repo.items)
                  DateTime(event.date.year, event.date.month, event.date.day),
              },
              onMonthChanged: (month) => setState(() => _month = month),
              onSelected: (day) => setState(() {
                _day = day;
                _month = DateTime(day.year, day.month);
              }),
            ),
            const SizedBox(height: LayoutTokens.sectionGap),
            SectionHeader(
              title: '当天安排',
              trailing: events.isEmpty ? null : '${events.length} 项',
            ),
            if (events.isEmpty)
              EmptyState(
                icon: CupertinoIcons.list_bullet,
                title: '这一天没有日程',
                hint: '给这一天添加课程、会议或安排。',
                actionLabel: '新建日程',
                onAction: () => _edit(context, repo, null),
              )
            else
              for (var i = 0; i < events.length; i++)
                _EventCard(
                  key: ValueKey(events[i].id),
                  isLast: i == events.length - 1,
                  event: events[i],
                  deleting: _deleting.contains(events[i].id),
                  deleteFailed: identical(
                    _failedDeletions[events[i].id],
                    events[i],
                  ),
                  onEdit: _deleting.contains(events[i].id)
                      ? null
                      : () {
                          if (!_deleting.contains(events[i].id)) {
                            _edit(context, repo, events[i]);
                          }
                        },
                  onDetails: _deleting.contains(events[i].id)
                      ? null
                      : () {
                          if (!_deleting.contains(events[i].id)) {
                            _showDetails(context, repo, events[i].id);
                          }
                        },
                  onDelete: _deleting.contains(events[i].id)
                      ? null
                      : () => _delete(repo, events[i]),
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
    if (mounted && savedDay != null) {
      setState(() {
        _day = savedDay;
        _month = DateTime(savedDay.year, savedDay.month);
      });
    }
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

/// Month calendar, Apple Calendar style: weekday header, hairline
/// grid rhythm from spacing alone, today in system blue, the
/// selected day a solid system-blue circle with white numerals,
/// and a small blue dot under days that carry events. Adjacent-
/// month days stay visible (muted) and selectable.
class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.today,
    required this.day,
    required this.month,
    required this.eventDays,
    required this.onMonthChanged,
    required this.onSelected,
  });

  final DateTime today;
  final DateTime day;
  final DateTime month;
  final Set<DateTime> eventDays;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final first = DateTime(month.year, month.month);
    // Monday-first grid: back up to the Monday of the first week.
    final gridStart = DateTime(
      month.year,
      month.month,
      1 - (first.weekday - 1),
    );
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((first.weekday - 1 + daysInMonth) / 7).ceil();
    final showingCurrentMonth =
        month.year == today.year && month.month == today.month;
    return Material(
      color: groupedSurfaceOf(context),
      borderRadius: BorderRadius.circular(LayoutTokens.featuredCardRadius),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LayoutTokens.relatedGap,
          LayoutTokens.compactGap,
          LayoutTokens.relatedGap,
          LayoutTokens.relatedGap,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: LayoutTokens.compactGap,
                    ),
                    child: Semantics(
                      header: true,
                      child: Text(
                        '${month.year}年${month.month}月',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                if (!showingCurrentMonth || !DateUtils.isSameDay(day, today))
                  TextButton(
                    onPressed: () => onSelected(
                      DateTime(today.year, today.month, today.day),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: accentOf(context),
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: LayoutTokens.compactGap,
                      ),
                    ),
                    child: const Text('今天'),
                  ),
                IconButton(
                  onPressed: () =>
                      onMonthChanged(DateTime(month.year, month.month - 1)),
                  icon: const Icon(CupertinoIcons.chevron_left, size: 22),
                  color: accentOf(context),
                  tooltip: '上个月',
                ),
                IconButton(
                  onPressed: () =>
                      onMonthChanged(DateTime(month.year, month.month + 1)),
                  icon: const Icon(CupertinoIcons.chevron_right, size: 22),
                  color: accentOf(context),
                  tooltip: '下个月',
                ),
              ],
            ),
            Row(
              children: [
                for (final label in const ['一', '二', '三', '四', '五', '六', '日'])
                  Expanded(
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: LayoutTokens.compactGap),
            for (var row = 0; row < rows; row++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _dayCell(
                        context,
                        DateTime(
                          gridStart.year,
                          gridStart.month,
                          gridStart.day + row * 7 + col,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(BuildContext context, DateTime date) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = DateUtils.isSameDay(date, day);
    final isToday = DateUtils.isSameDay(date, today);
    final inMonth = date.month == month.month;
    final hasEvents = eventDays.contains(date);
    final weekday = '周${'一二三四五六日'[date.weekday - 1]}';
    final numberColor = selected
        ? Colors.white
        : isToday
        ? accentOf(context)
        : inMonth
        ? scheme.onSurface
        : scheme.onSurfaceVariant.withValues(alpha: 0.55);
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${fmtDate(date)}，$weekday${isToday ? '，今天' : ''}'
          '${hasEvents ? '，有日程' : ''}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey(date),
        onTap: () => onSelected(date),
        customBorder: const CircleBorder(),
        child: SizedBox(
          height: 44,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? accentOf(context) : Colors.transparent,
                ),
                child: Text(
                  '${date.day}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: numberColor,
                    fontWeight: selected || isToday
                        ? FontWeight.w600
                        : FontWeight.w400,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasEvents
                      ? (selected
                            ? accentOf(context).withValues(alpha: 0.55)
                            : accentOf(context))
                      : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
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
    this.isLast = false,
  });

  final ScheduleEvent event;
  final bool isLast;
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
    String fmt(int minutes) =>
        '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
        '${(minutes % 60).toString().padLeft(2, '0')}';
    // Timeline row: tabular time column, blue node on a hairline
    // rail, then the event on one grouped surface. The rail runs
    // through the gap to the next node and stops after the last.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            // Tabular time column widens with the user's text size
            // instead of clipping at large scales.
            width: MediaQuery.textScalerOf(context).scale(52).clamp(52, 96),
            child: Padding(
              padding: const EdgeInsets.only(top: LayoutTokens.cardInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fmt(event.startMinutes),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (event.endMinutes != null)
                    Text(
                      fmt(event.endMinutes!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          Column(
            children: [
              const SizedBox(height: LayoutTokens.cardInset + 3),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: groupedSurfaceOf(context),
                  border: Border.all(color: accentOf(context), width: 2),
                ),
              ),
              Expanded(
                child: Container(
                  width: 1,
                  color: widget.isLast
                      ? Colors.transparent
                      : scheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: widget.isLast ? 0 : LayoutTokens.relatedGap,
              ),
              child: Material(
                color: groupedSurfaceOf(context),
                borderRadius: BorderRadius.circular(
                  LayoutTokens.featuredCardRadius,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onEdit,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      LayoutTokens.cardInset,
                      LayoutTokens.relatedGap,
                      LayoutTokens.compactGap,
                      LayoutTokens.cardInset,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Builder, not LayoutBuilder: the timeline
                        // row is under IntrinsicHeight.
                        Builder(
                          builder: (context) {
                            final title = Padding(
                              padding: const EdgeInsets.only(
                                top: LayoutTokens.compactGap,
                              ),
                              child: Text(
                                event.title,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                            final actions = [
                              IconButton(
                                onPressed: widget.onDetails,
                                icon: const Icon(
                                  CupertinoIcons.info_circle,
                                  size: 20,
                                ),
                                color: scheme.onSurfaceVariant,
                                tooltip: '查看详情',
                              ),
                              IconButton(
                                onPressed: widget.onDelete,
                                icon: const Icon(
                                  CupertinoIcons.trash,
                                  size: 20,
                                ),
                                color: scheme.onSurfaceVariant,
                                tooltip: '删除',
                              ),
                            ];
                            // Narrow card + large text: the two icon
                            // buttons would squeeze the title into a
                            // sliver, so they drop below it instead.
                            if (MediaQuery.sizeOf(context).width < 420 &&
                                MediaQuery.textScalerOf(context).scale(14) >
                                    19) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  title,
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: actions,
                                  ),
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: title),
                                ...actions,
                              ],
                            );
                          },
                        ),
                        if (event.note != null && event.note!.isNotEmpty) ...[
                          const SizedBox(height: LayoutTokens.compactGap),
                          Padding(
                            padding: const EdgeInsets.only(
                              right: LayoutTokens.relatedGap,
                            ),
                            child: Text(
                              event.note!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        if (widget.deleting) ...[
                          const SizedBox(height: LayoutTokens.relatedGap),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              '正在删除日程…',
                              style: theme.textTheme.bodySmall,
                            ),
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
                            style: TextButton.styleFrom(
                              foregroundColor: accentOf(context),
                            ),
                            child: const Text('重试删除'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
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
                      Icon(icon, color: accentOf(context), size: 22),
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
                          CupertinoIcons.chevron_right,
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
              icon: const Icon(CupertinoIcons.xmark),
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
            icon: CupertinoIcons.calendar,
            onTap: _pickDate,
          ),
          Divider(
            height: 1,
            thickness: 0.6,
            indent: 52,
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
          _pickerRow(
            label: '开始时间',
            value: fmt(_start),
            icon: CupertinoIcons.clock,
            onTap: () => _pickTime(true),
          ),
          Divider(
            height: 1,
            thickness: 0.6,
            indent: 52,
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
          _pickerRow(
            label: '结束时间',
            value: _end == null ? '未设置' : fmt(_end!),
            icon: CupertinoIcons.clock,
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
