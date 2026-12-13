import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';
import 'days_page.dart';
import 'page_widgets.dart';
import 'study_page.dart';

/// 「计划」分区：学习任务与重要日同属「未来的事」。
/// 大标题 + 分段白滑块（浅灰蓝轨道、白色滑块）切换，
/// 重要日数据与完整 CRUD 入口在此可达。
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
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LayoutTokens.pageInset + 4,
            LayoutTokens.pageTopInset,
            LayoutTokens.pageInset + 4,
            0,
          ),
          child: Semantics(
            header: true,
            child: Text(
              '计划',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LayoutTokens.pageInset + 4,
            LayoutTokens.relatedGap,
            LayoutTokens.pageInset + 4,
            LayoutTokens.compactGap,
          ),
          child: _SegmentedSlider(
            labels: const ['学习', '重要日'],
            selected: _segment,
            onChanged: (i) => setState(() => _segment = i),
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

/// iOS 分段控件：浅灰蓝轨道 + 白色滑块（深色为深灰轨道 +
/// 浅灰滑块），滑块弹簧式滑动，减动效时直接到位。
class _SegmentedSlider extends StatelessWidget {
  const _SegmentedSlider({
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final track = dark
        ? const Color(0xFF2C2C2E)
        : lightBlueContainerOf(context).withValues(alpha: 0.55);
    final thumb = dark ? const Color(0xFF636366) : Colors.white;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cell = constraints.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: cell * selected,
                top: 0,
                bottom: 0,
                width: cell,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: thumb,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.35 : 0.10,
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == selected,
                        label: labels[i],
                        child: InkWell(
                          onTap: () => onChanged(i),
                          borderRadius: BorderRadius.circular(11),
                          child: Center(
                            child: ExcludeSemantics(
                              child: Text(
                                labels[i],
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: i == selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: i == selected
                                      ? scheme.onSurface
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
