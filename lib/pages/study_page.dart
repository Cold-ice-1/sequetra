import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../ui/global_glass.dart';
import 'page_widgets.dart';

/// Study plan: guided next step first, then due reviews, quick
/// entries （词间小记/今日手记/添一件事）, goal + heatmap, today's record
/// and the task groups. The page answers "进来先干什么" at the top
/// instead of presenting a bare list.
class StudyPage extends StatelessWidget {
  const StudyPage({super.key, required this.onNewTask, this.onNewEntry});

  final VoidCallback onNewTask;

  /// Kind-preset creation （词间小记/今日手记直达对应表单）; falls back to
  /// [onNewTask] when the host does not provide it.
  final ValueChanged<StudyKind>? onNewEntry;

  void _create(StudyKind kind) {
    final entry = onNewEntry;
    if (entry != null) {
      entry(kind);
    } else {
      onNewTask();
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).study;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reviewKey = GlobalKey();
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final total = repo.items.length;
        final done = repo.doneCount;
        final subDone = repo.items
            .expand((t) => t.subtasks)
            .where((s) => s.done)
            .length;
        final subTotal = repo.items.expand((t) => t.subtasks).length;
        final denom = total + subTotal;
        final progress = denom == 0 ? 0.0 : (done + subDone) / denom;
        final due = repo.dueReviews();
        final open = repo.items.where((t) => !t.done).toList();
        final todayRecord = repo.createdToday();
        return ModulePage(
          storageId: 'study',
          children: [
            _NextStepCard(
              due: due,
              open: open,
              recordedToday: todayRecord.isNotEmpty,
              onReview: () {
                final ctx = reviewKey.currentContext;
                if (ctx != null) {
                  Scrollable.ensureVisible(
                    ctx,
                    alignment: 0.05,
                    duration: MotionTokens.pagePop,
                    curve: MotionTokens.fadeIn,
                  );
                }
              },
              onComplete: (task) async {
                final messenger = ScaffoldMessenger.maybeOf(context);
                final draft = StudyTask.fromJson(task.toJson())..done = true;
                try {
                  await repo.update(draft);
                } catch (_) {
                  messenger?.showSnackBar(
                    const SnackBar(content: Text('保存失败，请重试。')),
                  );
                }
              },
              onCreate: _create,
            ),
            if (due.isNotEmpty) ...[
              const SizedBox(height: LayoutTokens.sectionGap),
              KeyedSubtree(
                key: reviewKey,
                child: ReviewSection(tasks: due),
              ),
            ],
            const SizedBox(height: LayoutTokens.sectionGap),
            _QuickEntries(onCreate: _create),
            const SizedBox(height: LayoutTokens.sectionGap),
            // Goal surface: accent-tinted container, tick ruler under
            // the progress.
            GlassCard(
              fallbackColor: groupedSurfaceOf(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          '学习目标',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      QuietIconButton(
                        onPressed: () => _editGoal(context, repo),
                        icon: CupertinoIcons.pencil,
                        tooltip: '编辑目标',
                      ),
                    ],
                  ),
                  const SizedBox(height: LayoutTokens.compactGap),
                  Text(
                    repo.goalTitle,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: LayoutTokens.actionGap),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: progress),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 520),
                    curve: MotionTokens.settle,
                    builder: (context, value, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LinearProgressIndicator(
                          value: value,
                          semanticsLabel: '学习总进度',
                          color: accentOf(context),
                          backgroundColor: Colors.white.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(
                            LayoutTokens.compactGap,
                          ),
                          minHeight: 8,
                        ),
                        const SizedBox(height: LayoutTokens.relatedGap),
                        TickRuler(leadFraction: value, height: 10),
                      ],
                    ),
                  ),
                  const SizedBox(height: LayoutTokens.relatedGap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          '已完成 $done / $total 个任务',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (subTotal > 0)
                        Text(
                          '子任务 $subDone / $subTotal',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            // Heatmap sits directly under the goal card as its
            // companion surface: same radius and content inset,
            // a related gap instead of a full section break.
            const SizedBox(height: LayoutTokens.relatedGap),
            Container(
              padding: const EdgeInsets.all(LayoutTokens.featuredCardInset),
              decoration: BoxDecoration(
                color: groupedSurfaceOf(context),
                borderRadius: BorderRadius.circular(
                  LayoutTokens.featuredCardRadius,
                ),
              ),
              child: _StudyHeatmap(activity: repo.activityByDay()),
            ),
            if (todayRecord.isNotEmpty) ...[
              const SizedBox(height: LayoutTokens.sectionGap),
              _TodayRecord(tasks: todayRecord),
            ],
            const SizedBox(height: LayoutTokens.sectionGap),
            if (repo.items.isEmpty)
              EmptyState(
                icon: CupertinoIcons.book,
                title: '还没有任务',
                hint: '从词间小记记一组单词开始，或者添一件事，进度会从这里累计。',
                actionLabel: '词间小记',
                onAction: () => _create(StudyKind.words),
              )
            else
              for (final group in _groupTasks(repo.items)) ...[
                _GroupHeader(title: group.title, range: group.range),
                for (final (i, task) in group.tasks.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 0.5,
                      indent: 48,
                      color: scheme.outlineVariant,
                    ),
                  _TaskCard(
                    key: ValueKey(task.id),
                    task: task,
                    // Old callbacks can survive until the replacement is built.
                    canInteract: () =>
                        !repo.isUpdating(task.id) && repo.items.contains(task),
                    onSave: repo.update,
                    onEdit: () => _editTask(context, repo, task),
                    onDelete: () async {
                      // Capture before removal for the undo SnackBar.
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      final index = repo.items.indexWhere(
                        (e) => e.id == task.id,
                      );
                      final snapshot = StudyTask.fromJson(task.toJson());
                      await repo.remove(task.id);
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
                const SizedBox(height: LayoutTokens.sectionGap),
              ],
          ],
        );
      },
    );
  }

  Future<void> _editGoal(BuildContext context, StudyRepo repo) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _GoalEditorDialog(repo: repo),
    );
  }

  Future<void> _editTask(
    BuildContext context,
    StudyRepo repo,
    StudyTask task,
  ) async {
    if (repo.isUpdating(task.id)) return;
    await showEditorSheet<void>(
      context,
      _TaskEditor(repo: repo, task: task),
      fillHeight: true,
    );
  }
}

/// One day-part group （上午/下午/晚上） with its tasks in list order.
class _TaskGroup {
  const _TaskGroup(this.title, this.range, this.tasks);
  final String title;
  final String range;
  final List<StudyTask> tasks;
}

/// Groups tasks into 上午/下午/晚上. A task whose due date carries a
/// time of day goes to that day-part; untimed tasks are spread by
/// their list order across the three parts (all into 上午 when there
/// are fewer than three) so the page keeps its rhythm. Empty groups
/// are omitted — no hollow headers, no gaps.
List<_TaskGroup> _groupTasks(List<StudyTask> items) {
  const titles = ['上午', '下午', '晚上'];
  const ranges = ['08:00 – 12:00', '13:00 – 18:00', '19:00 – 22:00'];
  final buckets = <int, List<StudyTask>>{0: [], 1: [], 2: []};
  final untimed = <StudyTask>[];
  for (final task in items) {
    final due = task.due;
    if (due != null && (due.hour != 0 || due.minute != 0)) {
      buckets[due.hour < 12
              ? 0
              : due.hour < 18
              ? 1
              : 2]!
          .add(task);
    } else {
      untimed.add(task);
    }
  }
  if (untimed.length < 3) {
    buckets[0]!.addAll(untimed);
  } else {
    final per = (untimed.length / 3).ceil();
    for (var i = 0; i < untimed.length; i++) {
      buckets[(i ~/ per).clamp(0, 2)]!.add(untimed[i]);
    }
  }
  // Restore original list order inside each bucket.
  final order = {for (var i = 0; i < items.length; i++) items[i].id: i};
  return [
    for (var g = 0; g < 3; g++)
      if (buckets[g]!.isNotEmpty)
        _TaskGroup(
          titles[g],
          ranges[g],
          buckets[g]!..sort((a, b) => order[a.id]!.compareTo(order[b.id]!)),
        ),
  ];
}

/// Group header: tick bars + day-part, dotted leader, time range.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, required this.range});
  final String title;
  final String range;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: LayoutTokens.compactGap),
      child: Row(
        children: [
          const TickBars(),
          const SizedBox(width: LayoutTokens.relatedGap),
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          Expanded(
            child: CustomPaint(
              painter: _DottedLeaderPainter(scheme.outlineVariant),
              size: const Size(double.infinity, 1),
            ),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          // Flexible so the time range wraps at large text sizes
          // instead of overflowing the group header.
          Flexible(
            flex: 2,
            child: Text(
              range,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DottedLeaderPainter extends CustomPainter {
  _DottedLeaderPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawCircle(Offset(x, 0.5), 1, paint);
    }
  }

  @override
  bool shouldRepaint(_DottedLeaderPainter old) => old.color != color;
}

class _GoalEditorDialog extends StatefulWidget {
  const _GoalEditorDialog({required this.repo});

  final StudyRepo repo;

  @override
  State<_GoalEditorDialog> createState() => _GoalEditorDialogState();
}

class _GoalEditorDialogState extends State<_GoalEditorDialog> {
  late final _title = TextEditingController(text: widget.repo.goalTitle);
  final _focus = FocusNode();
  final _fieldKey = GlobalKey();
  final _errorKey = GlobalKey();
  String? _titleError;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    _title.dispose();
    _focus.dispose();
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
    if (_saving) return;
    final title = _title.text.trim();
    final error = validateTitle(
      _title.text,
      emptyMessage: '请输入学习目标',
      tooLongMessage: '学习目标最多 $kTitleMaxLength 个字',
    );
    if (error != null) {
      setState(() => _titleError = error);
      _focus.requestFocus();
      _reveal(_fieldKey);
      return;
    }
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await widget.repo.setGoal(title);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
      _reveal(_errorKey);
      return;
    }
    // Keep the save lock through the exit animation. A replaced route must
    // not pop whichever page or dialog is now on top.
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.all(LayoutTokens.pageInset),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LayoutTokens.featuredCardRadius),
        ),
        titlePadding: const EdgeInsets.fromLTRB(
          LayoutTokens.featuredCardInset,
          LayoutTokens.featuredCardInset,
          LayoutTokens.featuredCardInset,
          LayoutTokens.relatedGap,
        ),
        title: const Text('学习目标'),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: LayoutTokens.featuredCardInset,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '写下这一阶段最想完成的事。',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: LayoutTokens.relatedGap),
            TextField(
              key: _fieldKey,
              controller: _title,
              focusNode: _focus,
              autofocus: true,
              readOnly: _saving,
              maxLength: kTitleMaxLength,
              buildCounter: lengthCounter,
              minLines: 2,
              maxLines: 4,
              onChanged: (value) {
                if (_titleError != null &&
                    validateTitle(
                          value,
                          emptyMessage: '请输入学习目标',
                          tooLongMessage: '学习目标最多 $kTitleMaxLength 个字',
                        ) ==
                        null) {
                  setState(() => _titleError = null);
                }
              },
              decoration: InputDecoration(
                labelText: '目标名称',
                hintText: '例如：本学期通过英语四级',
                errorText: _titleError,
                border: const OutlineInputBorder(),
              ),
            ),
            if (_saveFailed) ...[
              const SizedBox(height: LayoutTokens.relatedGap),
              Semantics(
                key: _errorKey,
                liveRegion: true,
                child: Text(
                  '保存失败，请重试。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        ),
        actionsPadding: const EdgeInsets.all(LayoutTokens.featuredCardInset),
        actionsOverflowButtonSpacing: LayoutTokens.compactGap,
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, LayoutTokens.controlMinHeight),
            ),
            child: const Text('取消'),
          ),
          LiquidGlassButton(
            tinted: true,
            minimumSize: const Size(0, LayoutTokens.controlMinHeight),
            child: Text(_saving ? '保存中…' : '保存'),
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatefulWidget {
  const _TaskCard({
    super.key,
    required this.task,
    required this.canInteract,
    required this.onSave,
    required this.onEdit,
    required this.onDelete,
  });

  final StudyTask task;
  final bool Function() canInteract;
  final Future<void> Function(StudyTask) onSave;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard>
    with AutomaticKeepAliveClientMixin {
  final _errorKey = GlobalKey();
  bool _saving = false;
  bool _deleting = false;
  bool _deleteFailed = false;
  StudyTask? _failedDraft;

  StudyTask get task => widget.task;
  bool canInteract() => !_saving && !_deleting && widget.canInteract();

  @override
  bool get wantKeepAlive =>
      _saving || _deleting || _deleteFailed || _failedDraft != null;

  @override
  void didUpdateWidget(covariant _TaskCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.task, task)) {
      // An edit or another successful update supersedes this retry snapshot.
      _failedDraft = null;
      _deleteFailed = false;
      updateKeepAlive();
    }
  }

  void _revealError(bool Function() stillCurrent) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !stillCurrent()) return;
      final errorContext = _errorKey.currentContext;
      final target = errorContext?.findRenderObject();
      // Kept-alive cards outside the viewport may not have laid out a new
      // error yet. Retain it for the return scroll without forcing layout.
      if (errorContext == null ||
          target is! RenderBox ||
          !target.attached ||
          !target.hasSize)
        return;
      // Reveal only within this module's list, never its outer PageView.
      Scrollable.maybeOf(errorContext)?.position.ensureVisible(
        target,
        alignment: 0.1,
        duration: MotionTokens.controlFade,
        curve: MotionTokens.fadeIn,
      );
    });
  }

  Future<void> _delete(StudyTask original) async {
    if (!canInteract() || !identical(task, original)) return;
    setState(() {
      _deleting = true;
      _deleteFailed = false;
      _failedDraft = null;
    });
    updateKeepAlive();
    try {
      await widget.onDelete();
    } catch (_) {
      if (mounted && identical(task, original)) {
        setState(() => _deleteFailed = true);
        _revealError(() => _deleteFailed && identical(task, original));
      }
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
        updateKeepAlive();
      }
    }
  }

  Future<void> _save(StudyTask original, StudyTask draft) async {
    if (!canInteract() || !identical(task, original)) return;
    setState(() {
      _saving = true;
      _failedDraft = null;
      _deleteFailed = false;
    });
    updateKeepAlive();
    try {
      await widget.onSave(draft);
    } catch (_) {
      if (mounted && identical(task, original)) {
        setState(() => _failedDraft = draft);
        _revealError(() => identical(_failedDraft, draft));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        updateKeepAlive();
      }
    }
  }

  void _setDone(StudyTask original, bool done, {SubTask? subtask}) {
    if (!canInteract() || !identical(task, original)) return;
    final index = subtask == null ? null : original.subtasks.indexOf(subtask);
    if (index != null && index < 0) return;
    final draft = StudyTask.fromJson(original.toJson());
    if (index == null) {
      draft.done = done;
    } else {
      draft.subtasks[index].done = done;
    }
    _save(original, draft);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = canInteract();
    final current = task;
    final failedDraft = _failedDraft;
    final deleteFailed = _deleteFailed;
    TextStyle? titleStyle(TextStyle? base, bool done) => base?.copyWith(
      decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
      color: done ? scheme.onSurfaceVariant : scheme.onSurface,
    );
    // Pure list row: no card, hairlines come from the group list.
    // A small pop on completion makes the check feel alive.
    return _DonePop(
      done: task.done,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LayoutTokens.compactGap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    // Circular check, blue when done (定稿图圆勾选）.
                    checkboxShape: const CircleBorder(),
                    activeColor: accentOf(context),
                    checkColor: Colors.white,
                    side: BorderSide(color: scheme.onSurfaceVariant),
                    value: task.done,
                    onChanged: !enabled
                        ? null
                        : (v) => _setDone(current, v ?? false),
                    title: Text(
                      task.title,
                      style: titleStyle(
                        theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                        task.done,
                      ),
                    ),
                  ),
                ),
                QuietIconButton(
                  onPressed: !enabled
                      ? null
                      : () {
                          if (canInteract()) widget.onEdit();
                        },
                  icon: CupertinoIcons.pencil,
                  tooltip: '编辑',
                ),
                QuietIconButton(
                  onPressed: !enabled ? null : () => _delete(current),
                  icon: CupertinoIcons.trash,
                  tooltip: '删除',
                ),
              ],
            ),
            if (task.done ||
                task.due != null ||
                task.repeatLabel != null ||
                task.kind != StudyKind.task ||
                task.review != null)
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: _meta(theme),
              ),
            if (!enabled) ...[
              const SizedBox(height: LayoutTokens.compactGap),
              Semantics(
                liveRegion: true,
                child: Text(
                  _deleting ? '正在删除任务…' : '正在保存任务…',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
            if (failedDraft != null || deleteFailed) ...[
              const SizedBox(height: LayoutTokens.relatedGap),
              Semantics(
                key: _errorKey,
                liveRegion: true,
                child: Text(
                  deleteFailed ? '删除失败，请重试。' : '完成状态保存失败，请重试。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
              TextButton(
                onPressed: !enabled
                    ? null
                    : () {
                        if (deleteFailed) {
                          if (_deleteFailed) _delete(current);
                        } else if (failedDraft != null &&
                            identical(_failedDraft, failedDraft)) {
                          _save(current, failedDraft);
                        }
                      },
                child: Text(deleteFailed ? '重试删除' : '重试保存'),
              ),
            ],
            if (task.subtasks.isNotEmpty) ...[
              const SizedBox(height: LayoutTokens.relatedGap),
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: Text(
                  '子任务 ${task.subtasks.where((sub) => sub.done).length} / ${task.subtasks.length}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final sub in task.subtasks)
                Padding(
                  padding: const EdgeInsets.only(left: 36),
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    checkboxShape: const CircleBorder(),
                    activeColor: accentOf(context),
                    checkColor: Colors.white,
                    side: BorderSide(color: scheme.onSurfaceVariant),
                    value: sub.done,
                    onChanged: !enabled
                        ? null
                        : (v) => _setDone(current, v ?? false, subtask: sub),
                    title: Text(
                      sub.title,
                      style: titleStyle(theme.textTheme.bodyMedium, sub.done),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _meta(ThemeData theme) {
    final scheme = theme.colorScheme;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Wrap(
      spacing: LayoutTokens.relatedGap,
      runSpacing: LayoutTokens.compactGap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (task.done)
          Text(
            '已完成',
            style: theme.textTheme.labelMedium?.copyWith(
              color: accentOf(context),
            ),
          )
        else if (task.overdue)
          Chip(
            label: const Text('已逾期'),
            backgroundColor: scheme.errorContainer,
            labelStyle: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onErrorContainer,
            ),
            side: BorderSide.none,
          ),
        if (task.kind != StudyKind.task) Text(task.kind.label, style: style),
        if (task.review != null)
          Text(
            task.review!.statusLabel(DateTime.now()),
            style: style?.copyWith(
              color: task.reviewDue ? accentOf(context) : null,
              fontWeight: task.reviewDue ? FontWeight.w600 : null,
            ),
          ),
        if (task.due != null) Text('截止 ${fmtDate(task.due!)}', style: style),
        if (task.repeatLabel != null) Text(task.repeatLabel!, style: style),
      ],
    );
  }
}

/// Scale pop when a task flips to done (1 → 1.025 → 1); no motion
/// when un-completing or under reduced-motion.
class _DonePop extends StatefulWidget {
  const _DonePop({required this.done, required this.child});
  final bool done;
  final Widget child;

  @override
  State<_DonePop> createState() => _DonePopState();
}

class _DonePopState extends State<_DonePop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1, end: 1.025), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.025, end: 1), weight: 60),
  ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(_DonePop old) {
    super.didUpdateWidget(old);
    if (widget.done && !old.done && !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// Editor used both for page-level edits; the shell's quick-add sheet
/// writes tasks directly without this editor.
class _TaskEditor extends StatefulWidget {
  const _TaskEditor({required this.repo, required this.task});
  final StudyRepo repo;
  final StudyTask task;

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  late final TextEditingController _title = TextEditingController(
    text: widget.task.title,
  );
  final _titleFocus = FocusNode();
  final _titleKey = GlobalKey();
  final _errorKey = GlobalKey();
  String? _titleError;
  bool _saving = false;
  bool _saveFailed = false;
  bool _missing = false;
  late DateTime? _due = widget.task.due;
  late String? _repeat = widget.task.repeatLabel;
  late StudyKind _kind = widget.task.kind;
  late final TextEditingController _content = TextEditingController(
    text: widget.task.content ?? '',
  );
  late bool _reviewOn = widget.task.review != null;
  // Detached drafts keep completion attached to its own row through removals.
  // Cancelling the sheet must not mutate the repository's SubTask objects.
  late final List<SubTask> _subs = [
    for (final sub in widget.task.subtasks)
      SubTask(title: sub.title, done: sub.done),
  ];

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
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
      emptyMessage: '请输入任务名称',
      tooLongMessage: '任务名称最多 $kTitleMaxLength 个字',
    );
    if (error != null) {
      setState(() => _titleError = error);
      _titleFocus.requestFocus();
      _reveal(_titleKey);
      return;
    }
    final draft = StudyTask(
      id: widget.task.id,
      title: title,
      done: widget.task.done,
      due: _due,
      repeatLabel: _repeat,
      subtasks: [
        for (final sub in _subs)
          if (sub.title.trim().isNotEmpty)
            SubTask(title: sub.title.trim(), done: sub.done),
      ],
      kind: _kind,
      content: _kind == StudyKind.task || _content.text.trim().isEmpty
          ? null
          : _content.text.trim(),
      // Keep an existing plan's progress; start a fresh one only
      // when the curve is newly switched on.
      review: !_reviewOn
          ? null
          : (widget.task.review ?? ReviewPlan.start(DateTime.now())),
      createdAt: widget.task.createdAt,
    );
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await widget.repo.update(draft);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
        _missing = !widget.repo.items.any((item) => item.id == widget.task.id);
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

  Future<void> _pickDue() async {
    if (_saving) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (mounted && !_saving && picked != null) setState(() => _due = picked);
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

  Widget _subtaskRow(SubTask sub, int number) => Padding(
    key: ObjectKey(sub),
    padding: const EdgeInsets.all(LayoutTokens.cardInset),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          // The field owns its controller. Its stable parent key keeps
          // text/focus with this draft and disposes removed rows safely.
          child: TextFormField(
            initialValue: sub.title,
            readOnly: _saving,
            maxLength: kTitleMaxLength,
            buildCounter: lengthCounter,
            onChanged: (value) => sub.title = value,
            decoration: InputDecoration(
              labelText: '子任务 $number',
              helperText: sub.done ? '已完成' : null,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: LayoutTokens.compactGap),
        IconButton(
          onPressed: _saving ? null : () => setState(() => _subs.remove(sub)),
          icon: const Icon(CupertinoIcons.minus_circle),
          tooltip: '删除子任务 $number',
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Sticky footer: 保存/取消 stay above the keyboard while the
    // form scrolls between grabber and footer.
    return EditorSheetLayout(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('编辑任务', style: theme.textTheme.titleLarge),
          ),
          const SizedBox(height: LayoutTokens.compactGap),
          Text(
            '安排截止日期，把目标拆成具体步骤。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: LayoutTokens.sectionGap),
          _section('任务信息', [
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
                            emptyMessage: '请输入任务名称',
                            tooLongMessage: '任务名称最多 $kTitleMaxLength 个字',
                          ) ==
                          null) {
                    setState(() => _titleError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: '任务名称',
                  errorText: _titleError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Row(
              children: [
                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      enabled: !_saving,
                      child: InkWell(
                        onTap: _saving ? null : _pickDue,
                        child: Padding(
                          padding: const EdgeInsets.all(LayoutTokens.cardInset),
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.calendar,
                                color: accentOf(context),
                              ),
                              const SizedBox(width: LayoutTokens.relatedGap),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '截止日期',
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    const SizedBox(
                                      height: LayoutTokens.compactGap,
                                    ),
                                    Text(
                                      _due == null ? '未设置' : fmtDate(_due!),
                                      style: theme.textTheme.bodyLarge,
                                    ),
                                  ],
                                ),
                              ),
                              if (_due == null) ...[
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
                if (_due != null)
                  Padding(
                    padding: const EdgeInsets.only(
                      right: LayoutTokens.compactGap,
                    ),
                    child: IconButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() => _due = null),
                      icon: const Icon(CupertinoIcons.xmark),
                      tooltip: '清除截止日期',
                    ),
                  ),
              ],
            ),
          ]),
          const SizedBox(height: LayoutTokens.sectionGap),
          _section('类型与复习', [
            Padding(
              padding: const EdgeInsets.all(LayoutTokens.cardInset),
              child: Wrap(
                spacing: LayoutTokens.relatedGap,
                runSpacing: LayoutTokens.compactGap,
                children: [
                  for (final kind in StudyKind.values)
                    ChoiceChip(
                      label: Text(kind.label),
                      selected: _kind == kind,
                      showCheckmark: false,
                      selectedColor: lightBlueContainerOf(context),
                      labelStyle: TextStyle(
                        color: _kind == kind
                            ? onLightBlueContainerOf(context)
                            : scheme.onSurface,
                      ),
                      onSelected: _saving
                          ? null
                          : (_) => setState(() {
                              _kind = kind;
                              if (widget.task.review == null) {
                                _reviewOn = kind == StudyKind.words;
                              }
                            }),
                    ),
                ],
              ),
            ),
            if (_kind != StudyKind.task) ...[
              Divider(height: 1, color: scheme.outlineVariant),
              Padding(
                padding: const EdgeInsets.all(LayoutTokens.cardInset),
                child: TextField(
                  controller: _content,
                  readOnly: _saving,
                  maxLines: _kind == StudyKind.words ? 4 : 3,
                  minLines: 2,
                  decoration: InputDecoration(
                    labelText: _kind == StudyKind.words ? '单词（每行一个）' : '日志内容',
                    hintText: _kind == StudyKind.words
                        ? '例如：abandon - 放弃'
                        : '今天记了啥，写下来。',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            ],
            Divider(height: 1, color: scheme.outlineVariant),
            SwitchListTile(
              title: const Text('按遗忘曲线复习'),
              subtitle: Text(
                widget.task.review != null && _reviewOn
                    ? widget.task.review!.statusLabel(DateTime.now())
                    : '明天第一次复习，之后 2 / 4 / 7 / 15 / 30 天。',
              ),
              value: _reviewOn,
              onChanged: _saving ? null : (v) => setState(() => _reviewOn = v),
            ),
          ]),
          const SizedBox(height: LayoutTokens.sectionGap),
          _section('重复规则', [
            Padding(
              padding: const EdgeInsets.all(LayoutTokens.cardInset),
              child: Wrap(
                spacing: LayoutTokens.relatedGap,
                runSpacing: LayoutTokens.compactGap,
                children: [
                  for (final repeat in [null, '每天', '每周'])
                    ChoiceChip(
                      label: Text(repeat ?? '不重复'),
                      selected: _repeat == repeat,
                      showCheckmark: false,
                      selectedColor: lightBlueContainerOf(context),
                      labelStyle: TextStyle(
                        color: _repeat == repeat
                            ? onLightBlueContainerOf(context)
                            : scheme.onSurface,
                      ),
                      onSelected: _saving
                          ? null
                          : (_) => setState(() => _repeat = repeat),
                    ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: LayoutTokens.sectionGap),
          _section('子任务', [
            if (_subs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(LayoutTokens.cardInset),
                child: Text(
                  '添加具体步骤，逐项完成。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (var i = 0; i < _subs.length; i++) _subtaskRow(_subs[i], i + 1),
            TextButton.icon(
              onPressed: _saving
                  ? null
                  : () => setState(() => _subs.add(SubTask(title: ''))),
              icon: const Icon(CupertinoIcons.plus, size: 18),
              label: const Text('添加子任务'),
            ),
          ]),
          const SizedBox(height: LayoutTokens.sectionGap),
          if (_saveFailed) ...[
            Semantics(
              key: _errorKey,
              liveRegion: true,
              child: Text(
                _missing ? '这条学习任务已不存在，请取消后重新打开。' : '保存失败，请重试。',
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

/// 今天记了啥: entries created today, newest first, with kind tags.
class _TodayRecord extends StatelessWidget {
  const _TodayRecord({required this.tasks});
  final List<StudyTask> tasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            '今天记了啥 · ${tasks.length}',
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(height: LayoutTokens.relatedGap),
        for (final task in tasks)
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: LayoutTokens.compactGap,
            ),
            child: Row(
              children: [
                Icon(
                  task.kind == StudyKind.words
                      ? CupertinoIcons.textformat_abc
                      : task.kind == StudyKind.journal
                      ? CupertinoIcons.doc_text
                      : CupertinoIcons.checkmark_circle,
                  size: 18,
                  color: accentOf(context),
                ),
                const SizedBox(width: LayoutTokens.relatedGap),
                Expanded(
                  child: Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                Text(
                  task.kind.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 「今天先做这件」: one clear next action, in priority order —
/// due reviews first, then the first open task, then recording
/// something new. Never a dead end.
class _NextStepCard extends StatelessWidget {
  const _NextStepCard({
    required this.due,
    required this.open,
    required this.recordedToday,
    required this.onReview,
    required this.onComplete,
    required this.onCreate,
  });

  final List<StudyTask> due;
  final List<StudyTask> open;
  final bool recordedToday;
  final VoidCallback onReview;
  final ValueChanged<StudyTask> onComplete;
  final ValueChanged<StudyKind> onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (
      IconData icon,
      String title,
      String subtitle,
      String action,
      VoidCallback onAction,
    ) = due.isNotEmpty
        ? (
            CupertinoIcons.arrow_counterclockwise,
            '先复习「${due.first.title}」',
            due.length > 1
                ? '今天有 ${due.length} 项到期复习，按遗忘曲线判定一次。'
                : '今天有 1 项到期复习，按遗忘曲线判定一次。',
            '去复习',
            onReview,
          )
        : open.isNotEmpty
        ? (
            CupertinoIcons.checkmark_circle,
            '完成「${open.first.title}」',
            open.length > 1
                ? '还有 ${open.length} 个任务没完成，先做这件。'
                : '这是最后一个未完成的任务。',
            '标记完成',
            () => onComplete(open.first),
          )
        : !recordedToday
        ? (
            CupertinoIcons.textformat_abc,
            '记一组单词',
            '写下今天要记的词，会自动按遗忘曲线安排复习。',
            '词间小记',
            () => onCreate(StudyKind.words),
          )
        : (
            CupertinoIcons.doc_text,
            '留一句今日手记',
            '任务都清完了，写下今天学到了啥。',
            '今日手记',
            () => onCreate(StudyKind.journal),
          );
    return GlassCard(
      fallbackColor: groupedSurfaceOf(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: scheme.onPrimary),
          ),
          const SizedBox(width: LayoutTokens.relatedGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '今天先做这件',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LayoutTokens.compactGap),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: LayoutTokens.compactGap),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: LayoutTokens.relatedGap),
                FilledButton(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(action),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Three big, obvious entries. The names keep 序时's quiet
/// tone and stand alone on the tile — no small-print subtitle
/// under them (1.2.3). What each entry does （记单词/写日志/
/// 新建任务） stays in the tooltip/semantics label only, so the
/// function remains discoverable without visual clutter.
class _QuickEntries extends StatelessWidget {
  const _QuickEntries({required this.onCreate});
  final ValueChanged<StudyKind> onCreate;

  @override
  Widget build(BuildContext context) {
    final entries = <(StudyKind, IconData, String, String)>[
      (StudyKind.words, CupertinoIcons.textformat_abc, '词间小记', '记单词 · 遗忘曲线复习'),
      (StudyKind.journal, CupertinoIcons.doc_text, '今日手记', '写日志 · 今天记了啥'),
      (StudyKind.task, CupertinoIcons.plus_circle, '添一件事', '新建任务 · 拆成今天能做的'),
    ];
    // IntrinsicHeight + stretch: the three tiles share one
    // height at every text size.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(width: LayoutTokens.relatedGap),
            Expanded(
              child: _QuickEntryTile(
                icon: entries[i].$2,
                title: entries[i].$3,
                description: entries[i].$4,
                onTap: () => onCreate(entries[i].$1),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickEntryTile extends StatefulWidget {
  const _QuickEntryTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });
  final IconData icon;
  final String title;

  /// Spoken/tooltip explanation only; never rendered on the tile.
  final String description;
  final VoidCallback onTap;

  @override
  State<_QuickEntryTile> createState() => _QuickEntryTileState();
}

class _QuickEntryTileState extends State<_QuickEntryTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Tooltip(
      message: '${widget.title}，${widget.description}',
      child: Semantics(
        button: true,
        label: '${widget.title}，${widget.description}',
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed && !reduceMotion ? 0.96 : 1,
            duration: _pressed ? MotionTokens.pressIn : MotionTokens.pressOut,
            curve: MotionTokens.fadeIn,
            child: Container(
              // One shared tile height: icon disc + title, same
              // insets on all three cards.
              constraints: const BoxConstraints(minHeight: 76),
              padding: const EdgeInsets.all(LayoutTokens.actionGap),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(
                  LayoutTokens.featuredCardRadius,
                ),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.55),
                  width: 0.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Fixed icon disc so titles start on one line
                  // across the three tiles.
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: lightBlueContainerOf(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(widget.icon, size: 20, color: scheme.primary),
                  ),
                  const SizedBox(height: LayoutTokens.relatedGap),
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// GitHub-style study heatmap: last 12 weeks, Monday-first columns,
/// accent intensity by that day's completed / reviewed / recorded
/// count. Cells stagger in by column once; reduced motion shows
/// them immediately.
class _StudyHeatmap extends StatelessWidget {
  const _StudyHeatmap({required this.activity});
  final Map<DateTime, int> activity;

  static const int weeks = 12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = ReviewPlan.dayOf(DateTime.now());
    // Monday of the current week, then back (weeks-1) columns.
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final start = thisMonday.subtract(Duration(days: (weeks - 1) * 7));
    var total = 0;
    var activeDays = 0;
    for (var i = 0; i < weeks * 7; i++) {
      final day = start.add(Duration(days: i));
      if (day.isAfter(today)) break;
      final count = activity[day] ?? 0;
      total += count;
      if (count > 0) activeDays++;
    }
    // Current streak: consecutive active days ending today/yesterday.
    var streak = 0;
    var cursor = (activity[today] ?? 0) > 0
        ? today
        : today.subtract(const Duration(days: 1));
    while ((activity[cursor] ?? 0) > 0 && streak < 3660) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Color cellColor(int count, bool future) {
      if (future) return Colors.transparent;
      if (count == 0) {
        return scheme.surfaceContainerHighest.withValues(alpha: 0.55);
      }
      final alpha = switch (count) {
        1 => 0.35,
        2 => 0.55,
        3 => 0.78,
        _ => 1.0,
      };
      return scheme.primary.withValues(alpha: alpha);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              flex: 2,
              child: Semantics(
                header: true,
                child: Text(
                  '学习热力图',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: LayoutTokens.relatedGap),
            Expanded(
              flex: 3,
              child: Text(
                total == 0
                    ? '近 12 周'
                    : '近 12 周 $total 次 · 活跃 $activeDays 天'
                          '${streak > 1 ? ' · 连续 $streak 天' : ''}',
                textAlign: TextAlign.end,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: LayoutTokens.relatedGap),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 3.0;
            final cell = (constraints.maxWidth - gap * (weeks - 1)) / weeks;
            Widget grid(double progress) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var w = 0; w < weeks; w++) ...[
                  if (w > 0) const SizedBox(width: gap),
                  Column(
                    children: [
                      for (var d = 0; d < 7; d++) ...[
                        if (d > 0) const SizedBox(height: gap),
                        Builder(
                          builder: (context) {
                            final day = start.add(Duration(days: w * 7 + d));
                            final future = day.isAfter(today);
                            final count = activity[day] ?? 0;
                            final box = Container(
                              width: cell,
                              height: cell,
                              decoration: BoxDecoration(
                                color: cellColor(count, future),
                                borderRadius: BorderRadius.circular(3),
                                border: day == today
                                    ? Border.all(
                                        color: scheme.primary,
                                        width: 1.2,
                                      )
                                    : null,
                              ),
                            );
                            if (future) return box;
                            // Column stagger derived from the single
                            // grid progress (was 84 separate
                            // TweenAnimationBuilder tickers).
                            final local = ((progress * 685 - w * 35) / 300)
                                .clamp(0.0, 1.0);
                            final t = Curves.easeOutCubic.transform(local);
                            return Opacity(
                              opacity: t,
                              child: Transform.scale(
                                scale: 0.6 + 0.4 * t,
                                child: box,
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            );
            if (reduceMotion) return grid(1);
            return RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 685),
                builder: (context, value, _) => grid(value),
              ),
            );
          },
        ),
        const SizedBox(height: LayoutTokens.relatedGap),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                total == 0
                    ? '完成任务、复习或记一组词后，这里会亮起来。'
                    : '按完成任务、复习判定与新记录着色，今天有描边。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              '少 ',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            for (final count in [0, 1, 2, 3, 4])
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: cellColor(count, false),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            Text(
              '多',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 待复习: forgetting-curve entries due today, judged in place.
/// Words hide their content until tapped (recall first, then check).
class ReviewSection extends StatefulWidget {
  const ReviewSection({super.key, required this.tasks});
  final List<StudyTask> tasks;

  @override
  State<ReviewSection> createState() => _ReviewSectionState();
}

class _ReviewSectionState extends State<ReviewSection> {
  final Set<String> _revealed = {};
  final Set<String> _busy = {};

  Future<void> _judge(StudyTask task, String verdict) async {
    if (_busy.contains(task.id)) return;
    final repo = Services.of(context).study;
    final draft = StudyTask.fromJson(task.toJson());
    final plan = draft.review;
    if (plan == null) return;
    final today = DateTime.now();
    switch (verdict) {
      case 'remembered':
        plan.markRemembered(today);
      case 'forgotten':
        plan.markForgotten(today);
      case 'snooze':
        if (!plan.snooze(today)) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(const SnackBar(content: Text('已经顺延 3 次了，今天判定一次吧。')));
          return;
        }
    }
    setState(() => _busy.add(task.id));
    try {
      await repo.update(draft);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(const SnackBar(content: Text('复习判定保存失败，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(task.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: '待复习', trailing: '${widget.tasks.length} 项'),
        for (var i = 0; i < widget.tasks.length; i++) ...[
          if (i > 0) Divider(height: 0.5, color: scheme.outlineVariant),
          _reviewRow(theme, scheme, widget.tasks[i]),
        ],
      ],
    );
  }

  Widget _reviewRow(ThemeData theme, ColorScheme scheme, StudyTask task) {
    final revealed = _revealed.contains(task.id);
    final busy = _busy.contains(task.id);
    final hasContent = task.content != null && task.content!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LayoutTokens.relatedGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                task.review!.statusLabel(DateTime.now()),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (hasContent) ...[
            const SizedBox(height: LayoutTokens.compactGap),
            InkWell(
              onTap: revealed
                  ? null
                  : () => setState(() => _revealed.add(task.id)),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(LayoutTokens.cardInset),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  revealed
                      ? task.content!
                      : task.kind == StudyKind.words
                      ? '先回忆，再点按看单词'
                      : '点按查看内容',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: revealed
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: LayoutTokens.relatedGap),
          Wrap(
            spacing: LayoutTokens.relatedGap,
            children: [
              FilledButton(
                onPressed: busy ? null : () => _judge(task, 'remembered'),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: const StadiumBorder(),
                ),
                child: const Text('记住了'),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => _judge(task, 'forgotten'),
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                child: const Text('忘了'),
              ),
              TextButton(
                onPressed: busy ? null : () => _judge(task, 'snooze'),
                child: const Text('明天再说'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
