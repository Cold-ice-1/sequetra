import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repos.dart';
import '../data/services.dart';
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
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
              ),
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(repo.goalTitle,
                            style: theme.textTheme.titleMedium),
                      ),
                      IconButton(
                        onPressed: () => _editGoal(context, repo),
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        tooltip: '编辑目标',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: progress,
                    borderRadius: BorderRadius.circular(6),
                    minHeight: 8,
                  ),
                  const SizedBox(height: 8),
                  Text('已完成 $done / $total 个任务'
                      '${subTotal > 0 ? ' · 子任务 $subDone / $subTotal' : ''}',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('今日任务', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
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
    final doneStyle = theme.textTheme.bodyLarge?.copyWith(
      decoration: TextDecoration.lineThrough,
      color: scheme.onSurfaceVariant,
    );
    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            ListTile(
              leading: Checkbox(
                value: task.done,
                onChanged: (v) {
                  task.done = v ?? false;
                  onChanged();
                },
              ),
              title: Text(task.title, style: task.done ? doneStyle : null),
              subtitle: _meta(theme),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    tooltip: '编辑',
                  ),
                  IconButton(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline, size: 19),
                    tooltip: '删除',
                  ),
                ],
              ),
            ),
            for (final sub in task.subtasks)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 56, right: 16),
                leading: Checkbox(
                  value: sub.done,
                  onChanged: (v) {
                    sub.done = v ?? false;
                    onChanged();
                  },
                ),
                title: Text(sub.title,
                    style: sub.done ? doneStyle : theme.textTheme.bodyMedium),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _meta(ThemeData theme) {
    final parts = <String>[];
    if (task.due != null) {
      parts.add('截止 ${task.due!.month}月${task.due!.day}日');
    }
    if (task.repeatLabel != null) parts.add(task.repeatLabel!);
    if (parts.isEmpty && !task.overdue) return null;
    return Row(
      children: [
        if (task.overdue)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Chip(
              label: const Text('已逾期'),
              visualDensity: VisualDensity.compact,
              backgroundColor: theme.colorScheme.errorContainer,
              labelStyle: TextStyle(
                  color: theme.colorScheme.onErrorContainer, fontSize: 11),
              side: BorderSide.none,
            ),
          ),
        if (parts.isNotEmpty) Text(parts.join(' · ')),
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
