import 'package:flutter/material.dart';

import 'data/models.dart';
import 'data/services.dart';
import 'theme/theme_settings.dart';
import 'theme/theme_store.dart';
import 'pages/days_page.dart';
import 'pages/page_widgets.dart' show fmtDate;
import 'pages/focus_page.dart';
import 'pages/schedule_page.dart';
import 'pages/study_page.dart';
import 'pages/theme_center.dart';
import 'ui/brand_mark.dart';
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
/// drag-back), and the quick-add sheet above everything.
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
                child: Padding(
                  // The floating dock overlays the content area; give
                  // pages a bottom inset so nothing hides beneath it.
                  padding: EdgeInsets.only(
                    bottom: floating
                        ? 64 + 28 + MediaQuery.paddingOf(context).bottom
                        : 0,
                  ),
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
              ),
              if (floating)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: MediaQuery.paddingOf(context).bottom + 20,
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
      // Pages use Material widgets (ListTile, chips, checkboxes) but
      // the shell has no Scaffold — provide the Material context here.
      child: Material(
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
                builder: (context, scroll) => _SheetQuickAdd(scroll: scroll, onSaved: () => _sheetKey.currentState?.close()),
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
            const BrandMark(size: 26),
            const SizedBox(width: 9),
            Text('序时',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            Text('SEQUETRA',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            const Spacer(),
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

/// Quick-add sheet content: a real new-task form writing into the
/// study repository (the physical sheet arbitrates its scrolling).
class _SheetQuickAdd extends StatefulWidget {
  const _SheetQuickAdd({required this.scroll, required this.onSaved});
  final ScrollController scroll;
  final VoidCallback onSaved;

  @override
  State<_SheetQuickAdd> createState() => _SheetQuickAddState();
}

class _SheetQuickAddState extends State<_SheetQuickAdd> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _sub = TextEditingController();
  DateTime? _due;

  @override
  void dispose() {
    _title.dispose();
    _sub.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final study = Services.of(context).study;
    await study.add(StudyTask(
      title: title,
      due: _due,
      subtasks: [
        if (_sub.text.trim().isNotEmpty) SubTask(title: _sub.text.trim()),
      ],
    ));
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      controller: widget.scroll,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 32),
      children: [
        Text('新建学习任务', style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        Text('保存后立即写入学习计划，重启应用也不会丢失。',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        Text('任务名称', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        TextField(
          controller: _title,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '例如：完成每日练习',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        Text('第一个子任务（选填）', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        TextField(
          controller: _sub,
          decoration: const InputDecoration(
            hintText: '例如：先复习昨天的错题',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: const Text('截止日期'),
          subtitle: Text(_due == null ? '未设置' : fmtDate(_due!)),
          trailing: const Icon(Icons.chevron_right),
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
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          child: const Text('保存任务'),
        ),
        const SizedBox(height: 24),
        Text('继续上滑：Sheet 会先长到最高停靠点，再把剩余位移交给这份表单滚动；下滑时先收回滚动，再缩短 Sheet。',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }
}
