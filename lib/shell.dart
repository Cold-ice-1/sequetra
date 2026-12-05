import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';

import 'data/models.dart';
import 'data/services.dart';
import 'motion/motion.dart';
import 'theme/design_tokens.dart';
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

  /// Captured page backdrop the Dock glass refracts. The page content
  /// is wrapped in a [BackdropLayer] and the Dock sits over it as a
  /// sibling, so real content slides underneath and is sampled by
  /// the panel/pill lenses.
  final LayerBackdrop _dockBackdrop = LayerBackdrop();
  final GlobalKey<SnapSheetState> _sheetKey = GlobalKey();

  @override
  void dispose() {
    _pages.dispose();
    _dockBackdrop.dispose();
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
    // One continuous tinted field behind brand bar, pages and Dock:
    // the wash used to start below the brand bar and fade to almost
    // nothing at the bottom, so the Dock sat on a flat slab with a
    // visible seam at the top and no hue for its lens to bend. The
    // whole base is the captured backdrop; the Dock overlays it as a
    // sibling, so what the glass refracts is exactly what is seen.
    final base = Stack(
      // The pressed Dock pill grows past the panel by design.
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: BackdropLayer(
            backdrop: _dockBackdrop,
            child: Stack(
              children: [
                if (settings.glassLevel != XushiGlassLevel.none)
                  const Positioned.fill(child: _PageWash()),
                Column(
                  children: [
                    _BrandBar(onSettings: _openThemeCenter),
                    Expanded(
                      child: Padding(
                        // The floating dock overlays the content area
                        // and the content slides under it, so the
                        // glass has something to refract. Only the
                        // system bottom inset stays here; the Dock
                        // clearance moved into the pages' scrollables
                        // (ModulePage). The fixed dock reserves its
                        // own height plus the inset.
                        padding: EdgeInsets.only(
                          bottom: floating ? bottomInset : 64 + bottomInset,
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
                  ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: floating ? 20 : 0,
          right: floating ? 20 : 0,
          bottom: bottomInset + (floating ? 20 : 0),
          child: NavigationDock(
            items: xushiDockItems,
            selectedIndex: _tab,
            onSelect: (i) => setState(() => _tab = i),
            glassLevel: settings.glassLevel,
            backdrop: _dockBackdrop,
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

/// Seed-color wash behind the whole shell (brand bar, pages, and
/// the area under the Dock): the glass surfaces sample a tinted,
/// hue-varying backdrop instead of a flat slab, so refraction reads
/// at rest on otherwise empty pages. Pure background decoration —
/// never a fake glass surface. Rendered only when glass is on;
/// level none leaves the plain surface untouched.
class _PageWash extends StatelessWidget {
  const _PageWash();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    // Diagonal primary -> secondary -> primary field with stronger
    // colour pooled at the bottom corners: a lens bending a uniform
    // tint is invisible, so the region under the Dock carries real
    // hue variation for the panel and pill edges to refract, while
    // the middle stays quiet behind the cards.
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, 0.45, 1],
                colors: [
                  scheme.primary.withValues(
                    alpha: dark
                        ? GlassTokens.pageWashTopAlphaDark
                        : GlassTokens.pageWashTopAlphaLight,
                  ),
                  scheme.secondary.withValues(
                    alpha: dark
                        ? GlassTokens.pageWashMidAlphaDark
                        : GlassTokens.pageWashMidAlphaLight,
                  ),
                  scheme.primary.withValues(
                    alpha: dark
                        ? GlassTokens.pageWashBottomAlphaDark
                        : GlassTokens.pageWashBottomAlphaLight,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: -90,
          bottom: -70,
          width: 300,
          height: 220,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [
                  scheme.primary.withValues(alpha: dark ? 0.30 : 0.22),
                  scheme.primary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          right: -80,
          bottom: -90,
          width: 280,
          height: 230,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [
                  scheme.tertiary.withValues(alpha: dark ? 0.26 : 0.18),
                  scheme.tertiary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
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
            Expanded(
              child: Wrap(
                spacing: 10,
                runSpacing: LayoutTokens.compactGap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '序时',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'SEQUETRA',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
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
  bool _nameMissing = false;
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
    if (title.isEmpty) {
      setState(() => _nameMissing = true);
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
          color: theme.colorScheme.surfaceContainerLow,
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
      color: scheme.surface,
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
                            onChanged: (value) {
                              if (_nameMissing && value.trim().isNotEmpty) {
                                setState(() => _nameMissing = false);
                              }
                            },
                            decoration: InputDecoration(
                              labelText: '任务名称',
                              hintText: '例如：完成每日练习',
                              errorText: _nameMissing ? '请输入任务名称' : null,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: LayoutTokens.relatedGap),
                          TextField(
                            controller: _sub,
                            readOnly: _saving,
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
                      final save = FilledButton(
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(
                            0,
                            LayoutTokens.controlMinHeight,
                          ),
                        ),
                        child: Text(_saving ? '保存中…' : '保存任务'),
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
