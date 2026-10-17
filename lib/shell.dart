import 'package:flutter/material.dart';

import 'theme/theme_settings.dart';
import 'theme/theme_store.dart';
import 'pages/demo_pages.dart';
import 'pages/theme_center.dart';
import 'ui/navigation_dock.dart';
import 'ui/page_stack.dart';
import 'ui/snap_sheet.dart';
import 'ui/tab_view.dart';

const List<DockItem> xushiDockItems = [
  DockItem(Icons.calendar_month_outlined, '重要日'),
  DockItem(Icons.timer_outlined, '番茄钟'),
  DockItem(Icons.auto_stories_outlined, '学习计划'),
  DockItem(Icons.event_note_outlined, '日程'),
];

/// The lab shell: brand bar + tab content + dock as the base layer, the
/// theme center as a pushed page layer (shared-motion transition with edge
/// drag-back), and the demo sheet above everything.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key, required this.store});

  final ThemeStore store;

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> with TickerProviderStateMixin {
  late final PageStackController _pages = PageStackController(this);
  int _tab = 0;
  bool _sheetOpen = false;
  final GlobalKey<SnapSheetState> _sheetKey = GlobalKey();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _openThemeCenter() {
    _pages.push(PageLayer(
      builder: (_) => ThemeCenterPage(
        store: widget.store,
        onBack: () => _pages.pop(),
      ),
    ));
  }

  void _openSheet() => setState(() => _sheetOpen = true);

  void _handleBack() {
    if (_sheetOpen) {
      _sheetKey.currentState?.close();
    } else if (_pages.isUp) {
      _pages.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.store.settings;
    final floating = settings.navStyle == XushiNavStyle.floating;

    final base = Column(
      children: [
        _BrandBar(onSettings: _openThemeCenter),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: XushiTabView(
                  index: _tab,
                  animation: settings.tabAnimation,
                  children: [
                    const DaysPage(),
                    const FocusPage(),
                    StudyPage(onNewTask: _openSheet),
                    const SchedulePage(),
                  ],
                ),
              ),
              if (floating)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: MediaQuery.paddingOf(context).bottom + 12,
                  child: NavigationDock(
                    items: xushiDockItems,
                    selectedIndex: _tab,
                    onSelect: (i) => setState(() => _tab = i),
                    glassLevel: settings.glassLevel,
                    floating: true,
                  ),
                ),
            ],
          ),
        ),
        if (!floating)
          NavigationDock(
            items: xushiDockItems,
            selectedIndex: _tab,
            onSelect: (i) => setState(() => _tab = i),
            glassLevel: settings.glassLevel,
            floating: false,
          ),
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Stack(
          children: [
            PageStack(base: base, controller: _pages),
            if (_sheetOpen) ...[
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => _sheetKey.currentState?.close(),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.28),
                  ),
                ),
              ),
              SnapSheet(
                key: _sheetKey,
                detents: const [0.55, 0.92],
                onClosed: () => setState(() => _sheetOpen = false),
                builder: (context, scroll) => _SheetDemoContent(scroll: scroll),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BrandBar extends StatelessWidget {
  const _BrandBar({required this.onSettings});
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primaryContainer,
              ),
            ),
            const SizedBox(width: 9),
            Text('序时',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            Text('SEQUETRA',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            const Spacer(),
            Text('演示数据',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            IconButton(
              onPressed: onSettings,
              icon: const Icon(Icons.tune_outlined),
              tooltip: '主题设计',
            ),
          ],
        ),
      ),
    );
  }
}

/// Demo sheet content: a small new-task form (illustrative data) inside a
/// scrollable list the sheet arbitrates.
class _SheetDemoContent extends StatelessWidget {
  const _SheetDemoContent({required this.scroll});
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      controller: scroll,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 32),
      children: [
        Text('新建学习任务', style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        Text('演示表单 · 在此 Sheet 内滚动，拖动时先长高、再滚动（物理弹窗演示）',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        for (final (label, hint) in [
          ('任务名称', '例如：完成每日练习'),
          ('备注', '选填'),
          ('计划日期', '2026年10月18日'),
          ('截止时间', '18:00'),
        ]) ...[
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Text(hint,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {},
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: const Text('保存（演示）'),
        ),
        const SizedBox(height: 24),
        Text('继续上滑：Sheet 会先长到最高停靠点，再把剩余位移交给这份列表滚动；下滑时先收回滚动，再缩短 Sheet。',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }
}
