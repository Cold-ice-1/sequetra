import 'package:flutter/material.dart';

import 'days_page.dart';
import 'study_page.dart';

/// 「计划」分区：学习任务与重要日同属「未来的事」，
/// 分段切换，重要日数据与完整 CRUD 入口在此可达。
class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.onNewTask, this.initialSegment = 0});
  final VoidCallback onNewTask;
  final int initialSegment;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  late int _segment = widget.initialSegment;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.auto_stories_outlined, size: 18),
                label: Text('学习'),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.calendar_month_outlined, size: 18),
                label: Text('重要日'),
              ),
            ],
            selected: {_segment},
            onSelectionChanged: (s) => setState(() => _segment = s.first),
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 48),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _segment,
            children: [
              StudyPage(onNewTask: widget.onNewTask),
              const DaysPage(),
            ],
          ),
        ),
      ],
    );
  }
}
