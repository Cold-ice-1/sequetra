import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
import '../theme/design_tokens.dart';
import 'page_widgets.dart';

/// Study plan with real tasks: goal + progress, tasks with subtasks,
/// due dates and overdue marking — all persisted.
class StudyPage extends StatelessWidget {
  const StudyPage({super.key, required this.onNewTask});

  final VoidCallback onNewTask;

  @override
  Widget build(BuildContext context) {
    final repo = Services.of(context).study;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final total = repo.items.length;
        final done = repo.doneCount;
        final subDone =
            repo.items.expand((t) => t.subtasks).where((s) => s.done).length;
        final subTotal = repo.items.expand((t) => t.subtasks).length;
        final denom = total + subTotal;
        final progress = denom == 0 ? 0.0 : (done + subDone) / denom;
        return ModulePage(
          children: [
            PageHeading(
              eyebrow: 'STUDY · 学习计划',
              title: '学习计划',
              description: '把目标拆成今天能完成的任务。',
              action: IconButton.filledTonal(
                onPressed: onNewTask,
                icon: const Icon(Icons.add),
                tooltip: '新建任务',
              ),
            ),
            const SizedBox(height: LayoutTokens.sectionGap),
            Container(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius:
                    BorderRadius.circular(LayoutTokens.featuredCardRadius),
              ),
              padding: const EdgeInsets.all(LayoutTokens.featuredCardInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('学习目标',
                            style: theme.textTheme.labelLarge
                                ?.copyWith(color: scheme.onPrimaryContainer)),
                      ),
                      IconButton(
                        onPressed: () => _editGoal(context, repo),
                        icon: const Icon(Icons.edit_outlined),
                        color: scheme.onPrimaryContainer,
                        tooltip: '编辑目标',
                      ),
                    ],
                  ),
                  const SizedBox(height: LayoutTokens.compactGap),
                  Text(repo.goalTitle,
                      style: theme.textTheme.headlineSmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: LayoutTokens.actionGap),
                  LinearProgressIndicator(
                    value: progress,
                    semanticsLabel: '学习总进度',
                    color: scheme.onPrimaryContainer,
                    backgroundColor:
                        scheme.onPrimaryContainer.withValues(alpha: 0.12),
                    borderRadius:
                        BorderRadius.circular(LayoutTokens.compactGap),
                    minHeight: 8,
                  ),
                  const SizedBox(height: LayoutTokens.relatedGap),
                  Text('已完成 $done / $total 个任务',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onPrimaryContainer)),
                  if (subTotal > 0) ...[
                    const SizedBox(height: LayoutTokens.compactGap),
                    Text('子任务 $subDone / $subTotal',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onPrimaryContainer)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: LayoutTokens.sectionGap),
            Semantics(
              header: true,
              child: Text('学习任务', style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: LayoutTokens.relatedGap),
            if (repo.items.isEmpty)
              EmptyState(
                icon: Icons.auto_stories_outlined,
                title: '还没有任务',
                hint: '新建第一个学习任务，进度会从这里开始累计。',
                actionLabel: '新建任务',
                onAction: onNewTask,
              )
            else
              for (final task in repo.items)
                _TaskCard(
                  key: ValueKey(task.id),
                  task: task,
                  onChanged: repo.save,
                  onEdit: () => _editTask(context, repo, task),
                  onDelete: () => repo.remove(task.id),
                ),
          ],
        );
      },
    );
  }

  Future<void> _editGoal(BuildContext context, StudyRepo repo) async {
    final controller = TextEditingController(text: repo.goalTitle);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('学习目标'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '例如：本学期通过英语四级'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) await repo.setGoal(result);
  }

  Future<void> _editTask(
      BuildContext context, StudyRepo repo, StudyTask task) async {
    final result = await showEditorSheet<StudyTask>(
      context,
      _TaskEditor(task: task),
    );
    if (result == null) return;
    task
      ..title = result.title
      ..due = result.due
      ..repeatLabel = result.repeatLabel;
    task.subtasks
      ..clear()
      ..addAll(result.subtasks);
    await repo.save();
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    super.key,
    required this.task,
    required this.onChanged,
    required this.onEdit,
    required this.onDelete,
  });

  final StudyTask task;
  final Future<void> Function() onChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    TextStyle? titleStyle(TextStyle? base, bool done) => base?.copyWith(
          decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
          color: done ? scheme.onSurfaceVariant : scheme.onSurface,
        );
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: LayoutTokens.relatedGap),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LayoutTokens.cardRadius)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(LayoutTokens.cardInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: task.done,
              onChanged: (v) {
                task.done = v ?? false;
                onChanged();
              },
              title: Text(task.title,
                  style: titleStyle(
                      theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                      task.done)),
            ),
            if (task.done || task.due != null || task.repeatLabel != null) ...[
              const SizedBox(height: LayoutTokens.compactGap),
              _meta(theme),
            ],
            const SizedBox(height: LayoutTokens.compactGap),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: '编辑',
                ),
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                  tooltip: '删除',
                ),
              ],
            ),
            if (task.subtasks.isNotEmpty) ...[
              const SizedBox(height: LayoutTokens.relatedGap),
              const Divider(height: 1),
              const SizedBox(height: LayoutTokens.relatedGap),
              Text(
                '子任务 ${task.subtasks.where((sub) => sub.done).length} / ${task.subtasks.length}',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              for (final sub in task.subtasks)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: sub.done,
                  onChanged: (v) {
                    sub.done = v ?? false;
                    onChanged();
                  },
                  title: Text(sub.title,
                      style: titleStyle(theme.textTheme.bodyMedium, sub.done)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _meta(ThemeData theme) {
    final scheme = theme.colorScheme;
    final style =
        theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Wrap(
      spacing: LayoutTokens.relatedGap,
      runSpacing: LayoutTokens.compactGap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (task.done)
          Text('已完成',
              style:
                  theme.textTheme.labelMedium?.copyWith(color: scheme.primary))
        else if (task.overdue)
          Chip(
            label: const Text('已逾期'),
            backgroundColor: scheme.errorContainer,
            labelStyle: theme.textTheme.labelMedium
                ?.copyWith(color: scheme.onErrorContainer),
            side: BorderSide.none,
          ),
        if (task.due != null) Text('截止 ${fmtDate(task.due!)}', style: style),
        if (task.repeatLabel != null) Text(task.repeatLabel!, style: style),
      ],
    );
  }
}

/// Editor used both for page-level edits; the shell's quick-add sheet
/// writes tasks directly without this editor.
class _TaskEditor extends StatefulWidget {
  const _TaskEditor({required this.task});
  final StudyTask task;

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  late final TextEditingController _title =
      TextEditingController(text: widget.task.title);
  late DateTime? _due = widget.task.due;
  late String? _repeat = widget.task.repeatLabel;
  late final List<TextEditingController> _subs = [
    for (final s in widget.task.subtasks)
      TextEditingController(text: s.title),
  ];

  @override
  void dispose() {
    _title.dispose();
    for (final c in _subs) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('编辑任务', style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '任务名称',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: const Text('截止日期'),
          subtitle: Text(_due == null ? '未设置' : fmtDate(_due!)),
          trailing: _due == null
              ? const Icon(Icons.chevron_right)
              : IconButton(
                  onPressed: () => setState(() => _due = null),
                  icon: const Icon(Icons.clear),
                ),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _due ?? DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
            if (picked != null) setState(() => _due = picked);
          },
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final r in [null, '每天', '每周'])
              ChoiceChip(
                label: Text(r ?? '不重复'),
                selected: _repeat == r,
                onSelected: (_) => setState(() => _repeat = r),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text('子任务', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        for (var i = 0; i < _subs.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _subs[i],
                    decoration: InputDecoration(
                      hintText: '子任务 ${i + 1}',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    _subs.removeAt(i).dispose();
                  }),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: () =>
              setState(() => _subs.add(TextEditingController())),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('添加子任务'),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            if (title.isEmpty) return;
            Navigator.pop(
              context,
              StudyTask(
                title: title,
                due: _due,
                repeatLabel: _repeat,
                subtasks: [
                  for (var i = 0; i < _subs.length; i++)
                    if (_subs[i].text.trim().isNotEmpty)
                      SubTask(
                        title: _subs[i].text.trim(),
                        done: i < widget.task.subtasks.length
                            ? widget.task.subtasks[i].done
                            : false,
                      ),
                ],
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
