import 'package:flutter/material.dart';

import '../data/models.dart';
import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import 'days_page.dart';
import 'page_widgets.dart';
import 'study_page.dart';

/// 「计划」分区：学习任务与重要日同属「未来的事」。
/// 大标题 + 分段白滑块（浅灰蓝轨道、白色滑块）切换，
/// 重要日数据与完整 CRUD 入口在此可达。
class PlanPage extends StatefulWidget {
  const PlanPage({
    super.key,
    required this.onNewTask,
    this.onNewEntry,
    this.initialSegment = 0,
  });
  final VoidCallback onNewTask;
  final ValueChanged<StudyKind>? onNewEntry;
  final int initialSegment;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  late int _segment = widget.initialSegment;

  /// Segments mount on first selection, then stay alive (scroll /
  /// state preserved). Previously both the study list and the days
  /// list built — and painted at opacity 0 — from first frame.
  late final Set<int> _visited = {_segment};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Consume the shell top-bar reserve for the fixed header,
    // then zero it below so inner ModulePages don't re-apply.
    final reserve = MediaQuery.paddingOf(context).top;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(padding: MediaQuery.paddingOf(context).copyWith(top: 0)),
      child: Padding(
        padding: EdgeInsets.only(top: reserve),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LayoutTokens.pageInset + 4,
                LayoutTokens.pageTopInset,
                LayoutTokens.pageInset + 4,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${DateTime.now().month}月${DateTime.now().day}日 · '
                    '${['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'][DateTime.now().weekday - 1]}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Semantics(
                    header: true,
                    child: Text(
                      '计划',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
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
                onChanged: (i) => setState(() {
                  _segment = i;
                  _visited.add(i);
                }),
              ),
            ),
            Expanded(
              // Both segments stay mounted (scroll/state preserved) but
              // cross-fade with a small directional slide instead of the
              // old hard IndexedStack cut.
              child: Stack(
                children: [
                  for (var i = 0; i < 2; i++)
                    if (_visited.contains(i))
                      Positioned.fill(
                        child: IgnorePointer(
                          ignoring: _segment != i,
                          child: AnimatedOpacity(
                            opacity: _segment == i ? 1 : 0,
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : MotionTokens.tabFade,
                            curve: MotionTokens.fadeIn,
                            child: AnimatedSlide(
                              offset: _segment == i
                                  ? Offset.zero
                                  : Offset(i < _segment ? -0.04 : 0.04, 0),
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : MotionTokens.tabSlide,
                              curve: MotionTokens.fadeIn,
                              child: ExcludeSemantics(
                                // The hidden segment must not be
                                // reachable by assistive tech.
                                excluding: _segment != i,
                                child: RepaintBoundary(
                                  child: i == 0
                                      ? StudyPage(
                                          onNewTask: widget.onNewTask,
                                          onNewEntry: widget.onNewEntry,
                                        )
                                      : const DaysPage(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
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
      height: DesignTokens.segmentedHeight,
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
