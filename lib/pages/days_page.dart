import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../data/lunar.dart';
import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../ui/global_glass.dart';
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
          storageId: 'days',
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    days.isEmpty
                        ? '添加生日、纪念日或节日。'
                        : '共 ${days.length} 个日子，按最近排序。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                SmallBlueAddButton(
                  onPressed: () => _edit(context, repo, null),
                  tooltip: '新建重要日',
                ),
              ],
            ),
            const SizedBox(height: LayoutTokens.actionGap),
            if (days.isEmpty)
              EmptyState(
                icon: CupertinoIcons.calendar,
                title: '还没有重要日',
                hint: '添加生日、纪念日或节日，开始倒计时。',
                actionLabel: '新建重要日',
                onAction: () => _edit(context, repo, null),
              )
            else ...[
              // Prefer the nearest upcoming day for the hero; fall back to
              // the first item when everything is in the past.
              _Hero(
                day: days.firstWhere(
                  (day) => day.daysUntil(now) >= 0,
                  orElse: () => days.first,
                ),
                now: now,
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
              SectionHeader(title: '全部重要日', trailing: '${days.length} 个'),
              // One inset-grouped card for the whole list: rows
              // share insets and hairlines instead of floating as
              // loose text lines on the page background.
              GroupedSurface(
                children: [
                  for (final day in days)
                    _DayRow(
                      key: ValueKey(day.id),
                      day: day,
                      now: now,
                      currentDay: () => repo.items
                          .where((item) => item.id == day.id)
                          .firstOrNull,
                      onTap: () => _edit(context, repo, day),
                      onDetails: () => _showDetails(context, repo, day.id),
                      onDelete: () async {
                        // Capture before removal: the row leaves the tree
                        // once the item is gone, but undo needs the
                        // messenger, snapshot and original position.
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        final index = repo.items.indexWhere(
                          (e) => e.id == day.id,
                        );
                        final snapshot = ImportantDay.fromJson(day.toJson());
                        await repo.remove(day.id);
                        if (messenger != null) {
                          showDeleteUndoSnackBar(
                            messenger,
                            label: snapshot.title,
                            onUndo: () => repo.restore(snapshot, index),
                          );
                        }
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: LayoutTokens.relatedGap),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '农历重复按农历月日逐年计算。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showDetails(
    BuildContext context,
    DaysRepo repo,
    String id,
  ) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final edit = await showEditorSheet<bool>(
      context,
      _DayDetails(repo: repo, id: id),
    );
    if (!context.mounted || edit != true) return;
    final day = repo.items.where((day) => day.id == id).firstOrNull;
    if (day != null) await _edit(context, repo, day);
  }

  Future<void> _edit(
    BuildContext context,
    DaysRepo repo,
    ImportantDay? day,
  ) async {
    await showEditorSheet<void>(
      context,
      _DayEditor(repo: repo, day: day),
      fillHeight: true,
    );
  }
}

class _DayDetails extends StatelessWidget {
  const _DayDetails({required this.repo, required this.id});

  final DaysRepo repo;
  final String id;

  Widget _field(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: LayoutTokens.compactGap),
          Text(value, style: theme.textTheme.bodyLarge),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        // Resolve by identity so another repository update cannot leave a
        // removed or replaced record editable from this read-only view.
        final day = repo.items.where((day) => day.id == id).firstOrNull;
        final now = DateTime.now();
        final lunar = day == null ? null : LunarCalendar.fromSolar(day.date);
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
              child: Text('重要日详情', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: LayoutTokens.sectionGap),
            if (day == null) ...[
              Semantics(
                liveRegion: true,
                child: Text('这条重要日已不存在。', style: theme.textTheme.bodyLarge),
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
              close,
            ] else ...[
              _Hero(day: day, now: now),
              const SizedBox(height: LayoutTokens.sectionGap),
              Semantics(
                header: true,
                child: Text('日期信息', style: theme.textTheme.titleSmall),
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              Container(
                padding: const EdgeInsets.all(LayoutTokens.cardInset),
                decoration: BoxDecoration(
                  color: groupedSurfaceOf(context),
                  borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _field(context, '原始日期', fmtDate(day.date)),
                    if (lunar != null) ...[
                      const SizedBox(height: LayoutTokens.actionGap),
                      _field(context, '原始农历', lunar.label),
                    ],
                    const SizedBox(height: LayoutTokens.actionGap),
                    _field(
                      context,
                      '重复方式',
                      !day.yearlyRepeat
                          ? '不重复'
                          : day.lunarRepeat
                          ? '每年（农历）'
                          : '每年（公历）',
                    ),
                    if (day.yearlyRepeat) ...[
                      const SizedBox(height: LayoutTokens.actionGap),
                      _field(context, '下次日期', fmtDate(day.nextOccurrence(now))),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: LayoutTokens.sectionGap),
              LayoutBuilder(
                builder: (context, constraints) {
                  final edit = LiquidGlassButton(
                    tinted: true,
                    minimumSize: const Size(0, LayoutTokens.controlMinHeight),
                    child: Text('编辑重要日'),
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
    // Hero on pale blue (never the seed's grey-purple
    // primaryContainer), tick ruler under the countdown.
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '最近的一个',
          style: theme.textTheme.labelMedium?.copyWith(
            color: accentOf(context),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: LayoutTokens.compactGap),
        Text(
          day.title,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LayoutTokens.relatedGap),
        _DateDetails(day: day, next: next, color: scheme.onSurface),
      ],
    );
    return GlassCard(
      fallbackColor: lightBlueContainerOf(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Wide: title/meta left, countdown right — no dead half.
          // Narrow: stacked, countdown leads.
          if (constraints.maxWidth >= LayoutTokens.wideMetricMinWidth) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: LayoutTokens.sectionGap),
                _Countdown(count: count),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: LayoutTokens.actionGap),
              _Countdown(count: count),
            ],
          );
        },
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
    final color = theme.colorScheme.onSurface;
    return Semantics(
      label: _countdownLabel(count),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Use a compact display tier on phones, without disabling the user's
          // text scaler. The unit can wrap independently of the day count.
          final metricStyle =
              constraints.maxWidth >= LayoutTokens.wideMetricMinWidth
              ? theme.textTheme.displayLarge
              : theme.textTheme.displaySmall;
          if (count == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '就是今天',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LayoutTokens.relatedGap),
                const TickRuler(leadFraction: 1),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count > 0 ? '还有' : '已过去',
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
              const SizedBox(height: LayoutTokens.compactGap),
              Wrap(
                spacing: LayoutTokens.compactGap,
                runSpacing: LayoutTokens.compactGap,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  Text(
                    '${count.abs()}',
                    style: metricStyle?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '天',
                    style: theme.textTheme.titleLarge?.copyWith(color: color),
                  ),
                ],
              ),
              const SizedBox(height: LayoutTokens.relatedGap),
              TickRuler(
                leadFraction: count < 0
                    ? 0.08
                    : count <= 7
                    ? 0.38
                    : count <= 30
                    ? 0.18
                    : 0.08,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DateDetails extends StatelessWidget {
  const _DateDetails({
    required this.day,
    required this.next,
    required this.color,
    this.countdown,
  });

  final ImportantDay day;
  final DateTime next;
  final Color color;

  /// List rows pass their countdown so it sits in the same chip
  /// row as the lunar/repeat notes — one meta line language.
  /// The hero omits it (it has the big countdown numeral).
  final String? countdown;

  Widget _chip(
    BuildContext context,
    String label, {
    required Color background,
    required Color foreground,
    FontWeight weight = FontWeight.w600,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.bodySmall?.copyWith(
          color: foreground,
          fontWeight: weight,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lunar = LunarCalendar.fromSolar(next);
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final notes = [
      if (lunar != null) '农历${lunar.label}',
      if (day.yearlyRepeat) '每年重复${day.lunarRepeat ? '（农历）' : ''}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              fmtDate(next),
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
            Text(
              ' · ${weekdays[next.weekday - 1]}',
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ],
        ),
        if (countdown != null || notes.isNotEmpty) ...[
          const SizedBox(height: LayoutTokens.relatedGap),
          Wrap(
            alignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: LayoutTokens.compactGap,
            runSpacing: LayoutTokens.compactGap,
            children: [
              if (countdown != null)
                _chip(
                  context,
                  countdown!,
                  background: scheme.primary,
                  foreground: scheme.onPrimary,
                  weight: FontWeight.w700,
                ),
              for (final note in notes)
                _chip(
                  context,
                  note,
                  background: lightBlueContainerOf(context),
                  foreground: onLightBlueContainerOf(context),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Date badge anchoring each list row: day numeral over month,
/// same width on every row so titles share one left edge.
/// Past one-time days read muted instead of accent-tinted.
class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date, required this.past});

  final DateTime date;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: LayoutTokens.relatedGap),
      decoration: BoxDecoration(
        color: past
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.6)
            : lightBlueContainerOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${date.day}',
              style: theme.textTheme.titleLarge?.copyWith(
                color: past
                    ? scheme.onSurfaceVariant
                    : onLightBlueContainerOf(context),
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              '${date.month}月',
              style: theme.textTheme.labelSmall?.copyWith(
                color: past
                    ? scheme.onSurfaceVariant
                    : onLightBlueContainerOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayRow extends StatefulWidget {
  const _DayRow({
    super.key,
    required this.day,
    required this.now,
    required this.currentDay,
    required this.onTap,
    required this.onDetails,
    required this.onDelete,
  });

  final ImportantDay day;
  final DateTime now;
  final ImportantDay? Function() currentDay;
  final VoidCallback onTap;
  final VoidCallback onDetails;
  final Future<void> Function() onDelete;

  @override
  State<_DayRow> createState() => _DayRowState();
}

class _DayRowState extends State<_DayRow> with AutomaticKeepAliveClientMixin {
  final _errorKey = GlobalKey();
  bool _deleting = false;
  ImportantDay? _failedDay;

  bool get _canInteract =>
      !_deleting && identical(widget.day, widget.currentDay());

  @override
  bool get wantKeepAlive => _deleting || _failedDay != null;

  @override
  void didUpdateWidget(covariant _DayRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.day, widget.day) &&
        !identical(_failedDay, widget.day)) {
      // Retain a failure already bound to this saved version, but never replay
      // it after a subsequent edit or same-ID replacement.
      _failedDay = null;
      updateKeepAlive();
    }
  }

  Future<void> _delete(ImportantDay original) async {
    if (!_canInteract || !identical(widget.day, original)) return;
    setState(() {
      _deleting = true;
      _failedDay = null;
    });
    updateKeepAlive();
    try {
      await widget.onDelete();
    } catch (_) {
      if (mounted) {
        // An earlier queued edit may have replaced the object before this
        // deletion ran. Bind feedback to the version that remains on failure.
        final remaining = widget.currentDay();
        if (remaining != null) {
          setState(() => _failedDay = remaining);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                !identical(_failedDay, remaining) ||
                !identical(widget.currentDay(), remaining))
              return;
            final errorContext = _errorKey.currentContext;
            final target = errorContext?.findRenderObject();
            if (errorContext == null ||
                target is! RenderBox ||
                !target.attached ||
                !target.hasSize)
              return;
            // Offscreen errors stay available on return; scroll only this list.
            Scrollable.maybeOf(errorContext)?.position.ensureVisible(
              target,
              alignment: 0.1,
              duration: MotionTokens.controlFade,
              curve: MotionTokens.fadeIn,
            );
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
        updateKeepAlive();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final day = widget.day;
    final now = widget.now;
    final enabled = _canInteract;
    final failedDay = _failedDay;
    final next = day.nextOccurrence(now);
    // Grouped-card row: date badge anchors the left edge, title /
    // date / chips share one column, detail+delete stack on the
    // right edge. Every row uses the same insets (cardInset
    // horizontal, actionGap vertical) so the list reads as one
    // surface. Tap edits; the icons keep their own actions.
    return InkWell(
      onTap: !enabled
          ? null
          : () {
              if (_canInteract) widget.onTap();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LayoutTokens.cardInset,
          vertical: LayoutTokens.actionGap,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DateBadge(date: next, past: day.daysUntil(now) < 0),
                const SizedBox(width: LayoutTokens.relatedGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        day.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: LayoutTokens.compactGap),
                      _DateDetails(
                        day: day,
                        next: next,
                        color: scheme.onSurfaceVariant,
                        countdown: _countdownLabel(day.daysUntil(now)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: LayoutTokens.compactGap),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QuietIconButton(
                      onPressed: !enabled
                          ? null
                          : () {
                              if (_canInteract) widget.onDetails();
                            },
                      icon: CupertinoIcons.info_circle,
                      tooltip: '查看详情',
                    ),
                    QuietIconButton(
                      onPressed: !enabled ? null : () => _delete(day),
                      icon: CupertinoIcons.trash,
                      tooltip: '删除',
                    ),
                  ],
                ),
              ],
            ),
            if (_deleting) ...[
              const SizedBox(height: LayoutTokens.relatedGap),
              Semantics(
                liveRegion: true,
                child: Text('正在删除重要日…', style: theme.textTheme.bodySmall),
              ),
            ],
            if (failedDay != null && identical(failedDay, day)) ...[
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
                onPressed: !enabled
                    ? null
                    : () {
                        if (identical(_failedDay, failedDay)) {
                          _delete(failedDay);
                        }
                      },
                child: const Text('重试删除'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayEditor extends StatefulWidget {
  const _DayEditor({required this.repo, this.day});
  final DaysRepo repo;
  final ImportantDay? day;

  @override
  State<_DayEditor> createState() => _DayEditorState();
}

class _DayEditorState extends State<_DayEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.day?.title ?? '',
  );
  final _titleFocus = FocusNode();
  final _titleKey = GlobalKey();
  final _errorKey = GlobalKey();
  String? _titleError;
  bool _saving = false;
  bool _saveFailed = false;
  bool _missing = false;
  late DateTime _date = widget.day?.date ?? DateTime.now();
  late bool _repeat = widget.day?.yearlyRepeat ?? false;
  late bool _lunar = widget.day?.lunarRepeat ?? false;

  @override
  void dispose() {
    _title.dispose();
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
    if (_saving || _missing) return;
    final title = _title.text.trim();
    final error = validateTitle(
      _title.text,
      emptyMessage: '请输入名称',
      tooLongMessage: '名称最多 $kTitleMaxLength 个字',
    );
    if (error != null) {
      setState(() => _titleError = error);
      _titleFocus.requestFocus();
      _reveal(_titleKey);
      return;
    }
    final draft = ImportantDay(
      id: widget.day?.id,
      title: title,
      date: _date,
      yearlyRepeat: _repeat,
      lunarRepeat: _repeat && _lunar,
    );
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      if (widget.day == null) {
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
            widget.day != null &&
            !widget.repo.items.any((item) => item.id == widget.day!.id);
      });
      _reveal(_errorKey);
      return;
    }
    // Native sheet dismissal may outlive a pending write. Keep the save lock
    // through closing and never pop a replacement route when it finishes.
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickDate() async {
    if (_saving) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1920),
      lastDate: DateTime(2100),
    );
    if (mounted && !_saving && picked != null) setState(() => _date = picked);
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
          child: Column(children: children),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lunar = LunarCalendar.fromSolar(_date);
    // Sticky footer: 保存/取消 stay above the keyboard while the
    // form scrolls between grabber and footer.
    return EditorSheetLayout(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              widget.day == null ? '新建重要日' : '编辑重要日',
              style: theme.textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: LayoutTokens.compactGap),
          Text(
            '记下值得期待和纪念的日子。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: LayoutTokens.sectionGap),
          _section('基本信息', [
            Padding(
              padding: const EdgeInsets.all(LayoutTokens.cardInset),
              child: TextField(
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
                            emptyMessage: '请输入名称',
                            tooLongMessage: '名称最多 $kTitleMaxLength 个字',
                          ) ==
                          null) {
                    setState(() => _titleError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: '名称',
                  hintText: '例如：妈妈生日',
                  errorText: _titleError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            MergeSemantics(
              child: Semantics(
                button: true,
                enabled: !_saving,
                child: InkWell(
                  onTap: _saving ? null : _pickDate,
                  child: Padding(
                    padding: const EdgeInsets.all(LayoutTokens.cardInset),
                    child: Row(
                      children: [
                        Icon(CupertinoIcons.calendar, color: accentOf(context)),
                        const SizedBox(width: LayoutTokens.relatedGap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('日期', style: theme.textTheme.titleSmall),
                              const SizedBox(height: LayoutTokens.compactGap),
                              Text(
                                fmtDate(_date),
                                style: theme.textTheme.bodyLarge,
                              ),
                              if (lunar != null) ...[
                                const SizedBox(height: LayoutTokens.compactGap),
                                Text(
                                  '农历${lunar.label}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: LayoutTokens.relatedGap),
                        Icon(
                          CupertinoIcons.chevron_right,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: LayoutTokens.sectionGap),
          _section('重复规则', [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: LayoutTokens.cardInset,
                vertical: LayoutTokens.compactGap,
              ),
              title: const Text('每年重复'),
              value: _repeat,
              onChanged: _saving ? null : (v) => setState(() => _repeat = v),
            ),
            if (_repeat) ...[
              Divider(height: 1, color: scheme.outlineVariant),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: LayoutTokens.cardInset,
                  vertical: LayoutTokens.compactGap,
                ),
                title: const Text('按农历重复'),
                subtitle: const Text('按所选日期对应的农历月日逐年计算'),
                value: _lunar,
                onChanged: _saving ? null : (v) => setState(() => _lunar = v),
              ),
            ],
          ]),
          const SizedBox(height: LayoutTokens.sectionGap),
          if (_saveFailed) ...[
            Semantics(
              key: _errorKey,
              liveRegion: true,
              child: Text(
                _missing ? '这条重要日已不存在，请取消后重新打开。' : '保存失败，请重试。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.error,
                ),
              ),
            ),
            const SizedBox(height: LayoutTokens.relatedGap),
          ],
        ],
      ),
      // Always one row: a stacked footer at large text sizes
      // would eat half the sheet above the keyboard and cover
      // the form it is meant to save.
      footer: Row(
        children: [
          Expanded(
            child: TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, LayoutTokens.controlMinHeight),
              ),
              child: const Text(
                '取消',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
              ),
            ),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          Expanded(
            child: LiquidGlassButton(
              tinted: true,
              minimumSize: const Size(0, LayoutTokens.controlMinHeight),
              onPressed: _saving || _missing ? null : _save,
              child: Text(
                _saving ? '保存中…' : '保存',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.fade,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
