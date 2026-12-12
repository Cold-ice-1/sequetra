import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';

import 'data/models.dart';
import 'data/services.dart';
import 'motion/motion.dart';
import 'theme/design_tokens.dart';
import 'theme/theme_settings.dart';
import 'theme/theme_store.dart';
import 'pages/plan_page.dart';
import 'pages/today_page.dart';
import 'pages/page_widgets.dart'
    show fmtDate, kTitleMaxLength, lengthCounter, validateTitle;
import 'pages/focus_page.dart';
import 'pages/schedule_page.dart';
import 'pages/theme_center.dart';
import 'ui/brand_mark.dart';
import 'ui/global_glass.dart';
import 'ui/navigation_dock.dart';
import 'ui/page_stack.dart';
import 'ui/snap_sheet.dart';
import 'ui/tab_view.dart';

const List<DockItem> xushiDockItems = [
  DockItem(Icons.today_outlined, '今天'),
  DockItem(Icons.auto_stories_outlined, '计划'),
  DockItem(Icons.event_note_outlined, '日程'),
  DockItem(Icons.timer_outlined, '专注'),
];

/// The lab shell: brand bar + tab content + dock as the base layer, the
/// theme center as a pushed page layer (shared-motion transition with edge
/// drag-back), and the quick-add sheet above everything.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key, required this.store, this.backdrops});

  final ThemeStore store;

  /// Shared backdrop bundle (app root provides it so dialogs and
  /// sheets above the Navigator sample the same field/content).
  final LiquidBackdropBundle? backdrops;

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> with TickerProviderStateMixin {
  late final PageStackController _pages = PageStackController(this);
  int _tab = 0;
  bool _sheetOpen = false;

  /// Captured backdrops every glass element refracts: the colour
  /// field and the scrolling content, combined for floating chrome.
  late final LiquidBackdropBundle _backdrops =
      widget.backdrops ?? LiquidBackdropBundle();
  late final bool _ownsBackdrops = widget.backdrops == null;
  final GlobalKey<SnapSheetState> _sheetKey = GlobalKey();

  @override
  void dispose() {
    _pages.dispose();
    if (_ownsBackdrops) _backdrops.dispose();
    super.dispose();
  }

  void _openThemeCenter() {
    _pages.push(
      PageLayer(
        builder: (_) =>
            ThemeCenterPage(store: widget.store, onBack: () => _pages.pop()),
      ),
    );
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

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // One captured colour field behind everything, one captured
    // content layer for the scrolling pages. Floating chrome (brand
    // bar, Dock, sheet) sits as a sibling over both and refracts the
    // combined backdrop; in-page controls refract the field. Glass
    // never samples itself.
    final base = Stack(
      // The pressed Dock pill grows past the panel by design.
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: BackdropLayer(
            backdrop: _backdrops.field,
            child: LiquidBackground(level: settings.glassLevel),
          ),
        ),
        Column(
          children: [
            _BrandBar(onSettings: _openThemeCenter),
            Expanded(
              child: BackdropLayer(
                backdrop: _backdrops.content,
                child: Padding(
                  // The floating dock overlays the content area and
                  // the content slides under it, so the glass has
                  // something to refract. Only the system bottom
                  // inset stays here; the Dock clearance moved into
                  // the pages' scrollables (ModulePage). The fixed
                  // dock reserves its own height plus the inset.
                  padding: EdgeInsets.only(
                    bottom: floating
                        ? bottomInset
                        : DockTokens.height + bottomInset,
                  ),
                  child: Stack(
                    children: [
                      XushiTabView(
                        index: _tab,
                        animation: settings.tabAnimation,
                        children: [
                          TodayPage(onGoTab: (i) => setState(() => _tab = i)),
                          PlanPage(onNewTask: _openSheet),
                          const SchedulePage(),
                          const FocusPage(),
                        ],
                      ),
                      // Scroll-edge fades: content dissolves under
                      // the floating chrome instead of ending in a
                      // hard line. Static gradients, painted once,
                      // no backdrop sample and no repaint at rest.
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _ScrollEdgeFade(top: true),
                      ),
                      const Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: _ScrollEdgeFade(top: false),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          left: floating ? DockTokens.sideMargin : 0,
          right: floating ? DockTokens.sideMargin : 0,
          bottom: bottomInset + (floating ? DockTokens.bottomMargin : 0),
          child: NavigationDock(
            items: xushiDockItems,
            selectedIndex: _tab,
            onSelect: (i) {
              // Double-tapping the current tab must not rebuild the
              // shell or restart page/backdrop work.
              if (i != _tab) setState(() => _tab = i);
            },
            glassLevel: settings.glassLevel,
            backdrop: _backdrops.combined,
            floating: floating,
          ),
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
        color: Colors.transparent,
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
              Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SnapSheet(
                  key: _sheetKey,
                  detents: const [0.55, 0.92],
                  onClosed: () => setState(() => _sheetOpen = false),
                  builder: (context, scroll) => _SheetQuickAdd(
                    scroll: scroll,
                    onSaved: () => _sheetKey.currentState?.close(),
                    onCancel: () => _sheetKey.currentState?.close(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScrollEdgeFade extends StatelessWidget {
  const _ScrollEdgeFade({required this.top});
  final bool top;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final edge = scheme.surface.withValues(alpha: 0.38);
    return IgnorePointer(
      child: SizedBox(
        height: top ? 26 : 72,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: [edge, edge.withValues(alpha: 0)],
            ),
          ),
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
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
        child: LiquidGlassPanel(
          // Slim rounded bar, not a tall capsule: the chrome should
          // frame the content, not compete with it.
          radius: 16,
          prominent: true,
          refract: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
            child: Row(
              children: [
                const BrandMark(size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '序时',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: onSettings,
                  // SF-style monochrome gear, kept quiet next to the brand.
                  icon: const Icon(Icons.settings_outlined, size: 17),
                  label: const Text('设置'),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onSurfaceVariant,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quick-add sheet content: a real new-task form writing into the
/// study repository (the physical sheet arbitrates its scrolling).
class _SheetQuickAdd extends StatefulWidget {
  const _SheetQuickAdd({
    required this.scroll,
    required this.onSaved,
    required this.onCancel,
  });
  final ScrollController scroll;
  final VoidCallback onSaved;
  final VoidCallback onCancel;

  @override
  State<_SheetQuickAdd> createState() => _SheetQuickAddState();
}

class _SheetQuickAddState extends State<_SheetQuickAdd> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _sub = TextEditingController();
  final _titleFocus = FocusNode();
  final _titleKey = GlobalKey();
  final _errorKey = GlobalKey();
  DateTime? _due;
  String? _titleError;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    _title.dispose();
    _sub.dispose();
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
    if (_saving) return;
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
    final study = Services.of(context).study;
    final task = StudyTask(
      title: title,
      due: _due,
      subtasks: [
        if (_sub.text.trim().isNotEmpty) SubTask(title: _sub.text.trim()),
      ],
    );
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await study.add(task);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
      _reveal(_errorKey);
      return;
    }
    // Keep saving latched through the close animation. A dismissed form must
    // never close a new sheet when its pending write eventually completes.
    if (mounted) widget.onSaved();
  }

  Future<void> _pickDue() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (mounted && picked != null) setState(() => _due = picked);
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
          color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.72),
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
    return Material(
      color: Colors.transparent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inset =
              constraints.maxWidth >
                  LayoutTokens.pageContentMaxWidth + 2 * LayoutTokens.pageInset
              ? (constraints.maxWidth - LayoutTokens.pageContentMaxWidth) / 2
              : LayoutTokens.pageInset;
          return ListView(
            controller: widget.scroll,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              inset,
              LayoutTokens.compactGap,
              inset,
              LayoutTokens.pageBottomInset +
                  MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              // A finite form stays mounted so validation can reveal any field;
              // the existing SnapSheet still owns all drag/scroll arbitration.
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text('新建学习任务', style: theme.textTheme.titleLarge),
                  ),
                  const SizedBox(height: LayoutTokens.compactGap),
                  Text(
                    '把学习目标拆成今天能完成的一小步。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: LayoutTokens.sectionGap),
                  _section('任务信息', [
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
                                        emptyMessage: '请输入任务名称',
                                        tooLongMessage:
                                            '任务名称最多 $kTitleMaxLength 个字',
                                      ) ==
                                      null) {
                                setState(() => _titleError = null);
                              }
                            },
                            decoration: InputDecoration(
                              labelText: '任务名称',
                              hintText: '例如：完成每日练习',
                              errorText: _titleError,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: LayoutTokens.relatedGap),
                          TextField(
                            controller: _sub,
                            readOnly: _saving,
                            maxLength: kTitleMaxLength,
                            buildCounter: lengthCounter,
                            decoration: const InputDecoration(
                              labelText: '子任务（选填）',
                              hintText: '例如：先复习昨天的错题',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: LayoutTokens.sectionGap),
                  _section('截止日期', [
                    Row(
                      children: [
                        Expanded(
                          child: MergeSemantics(
                            child: Semantics(
                              label: '截止日期',
                              button: true,
                              enabled: !_saving,
                              child: InkWell(
                                onTap: _saving ? null : _pickDue,
                                child: Padding(
                                  padding: const EdgeInsets.all(
                                    LayoutTokens.cardInset,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.event_outlined,
                                        color: scheme.primary,
                                      ),
                                      const SizedBox(
                                        width: LayoutTokens.relatedGap,
                                      ),
                                      Expanded(
                                        child: Text(
                                          _due == null ? '未设置' : fmtDate(_due!),
                                          style: theme.textTheme.bodyLarge,
                                        ),
                                      ),
                                      if (_due == null) ...[
                                        const SizedBox(
                                          width: LayoutTokens.relatedGap,
                                        ),
                                        Icon(
                                          Icons.chevron_right,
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
                              icon: const Icon(Icons.clear),
                              tooltip: '清除截止日期',
                            ),
                          ),
                      ],
                    ),
                  ]),
                  const SizedBox(height: LayoutTokens.sectionGap),
                  if (_saveFailed) ...[
                    Semantics(
                      key: _errorKey,
                      liveRegion: true,
                      child: Text(
                        '保存失败，请重试。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: LayoutTokens.relatedGap),
                  ],
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final save = LiquidGlassButton(
                        tinted: true,
                        minimumSize: const Size(
                          0,
                          LayoutTokens.controlMinHeight,
                        ),
                        child: Text(_saving ? '保存中…' : '保存任务'),
                        onPressed: _saving ? null : _save,
                      );
                      final cancel = TextButton(
                        onPressed: _saving ? null : widget.onCancel,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(
                            0,
                            LayoutTokens.controlMinHeight,
                          ),
                        ),
                        child: const Text('取消'),
                      );
                      if (constraints.maxWidth <
                              LayoutTokens.headingInlineMinWidth ||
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
              ),
            ],
          );
        },
      ),
    );
  }
}
