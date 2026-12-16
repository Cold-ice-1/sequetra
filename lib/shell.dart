import 'dart:async';

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'data/models.dart';
import 'data/services.dart';
import 'motion/motion.dart';
import 'theme/design_tokens.dart';
import 'theme/theme_settings.dart';
import 'theme/theme_store.dart';
import 'pages/plan_page.dart';
import 'pages/today_page.dart';
import 'pages/page_widgets.dart'
    show
        GlassCircleButton,
        fmtDate,
        kTitleMaxLength,
        lengthCounter,
        validateTitle;
import 'pages/focus_page.dart';
import 'pages/schedule_page.dart';
import 'pages/theme_center.dart';
import 'ui/brand_mark.dart';
import 'ui/global_glass.dart';
import 'ui/navigation_dock.dart';
import 'ui/page_stack.dart';
import 'ui/snap_sheet.dart';
import 'ui/tab_view.dart';

/// Dock glyphs: thin outlined (SF Symbols-style) icons only; the
/// selected one renders in system blue through the droplet lens.
const List<DockItem> xushiDockItems = [
  DockItem(CupertinoIcons.calendar, '今天'),
  DockItem(CupertinoIcons.book, '计划'),
  DockItem(CupertinoIcons.list_bullet, '日程'),
  DockItem(CupertinoIcons.timer, '专注'),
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
  StudyKind _sheetKind = StudyKind.task;

  /// Captured backdrops every glass element refracts: the colour
  /// field and the scrolling content, combined for floating chrome.
  late final LiquidBackdropBundle _backdrops =
      widget.backdrops ?? LiquidBackdropBundle();
  late final bool _ownsBackdrops = widget.backdrops == null;
  final GlobalKey<SnapSheetState> _sheetKey = GlobalKey();

  /// Drives the schedule tab's add button from the fixed header.
  final GlobalKey<SchedulePageState> _scheduleKey = GlobalKey();

  @override
  void dispose() {
    _exitHintTimer?.cancel();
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

  void _selectTab(int i) {
    // Double-tapping the current tab must not rebuild the shell or
    // restart page/backdrop work.
    if (i == _tab) return;
    setState(() => _tab = i);
  }

  void _openSheet([StudyKind kind = StudyKind.task]) => setState(() {
    _sheetKind = kind;
    _sheetOpen = true;
  });

  DateTime? _lastBackAt;
  bool _showExitHint = false;
  Timer? _exitHintTimer;

  /// Back arbitration: sheet first, then pushed pages, then — on a
  /// root tab — double-press within 2s exits to the launcher. The
  /// first press only shows the hint capsule.
  void _handleBack() {
    if (_sheetOpen) {
      _sheetKey.currentState?.close();
      return;
    }
    if (_pages.isUp) {
      _pages.pop();
      return;
    }
    final now = DateTime.now();
    final last = _lastBackAt;
    if (last != null && now.difference(last) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackAt = now;
    setState(() => _showExitHint = true);
    _exitHintTimer?.cancel();
    _exitHintTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showExitHint = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.store.settings;
    final floating = settings.navStyle == XushiNavStyle.floating;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    // One captured colour field behind everything, one captured
    // content layer for the scrolling pages. The Dock sits as a
    // sibling over both and refracts the combined backdrop;
    // in-page controls refract the field. Glass never samples
    // itself.
    // Glass sampling convergence: at level none nothing samples a
    // backdrop, so neither capture layer mounts at all. Otherwise
    // the content capture drops to logical resolution while it is
    // moving (scroll/tab travel) and recaptures sharp at rest —
    // the Dock's blur hides the difference, the capture cost
    // quarters on a 2x+ display.
    final glassOn = settings.glassLevel != XushiGlassLevel.none;
    final contentInner = Padding(
      // The floating dock overlays the content area and the
      // content slides under it, so the glass has something to
      // refract. Only the system bottom inset stays here; the Dock
      // clearance moved into the pages' scrollables (ModulePage).
      // The fixed dock reserves its own height plus the inset.
      padding: EdgeInsets.only(
        bottom: floating ? bottomInset : DockTokens.height + bottomInset,
      ),
      child: XushiTabView(
        index: _tab,
        animation: settings.tabAnimation,
        children: [
          TodayPage(onGoTab: _selectTab),
          PlanPage(onNewTask: _openSheet, onNewEntry: _openSheet),
          SchedulePage(key: _scheduleKey),
          const FocusPage(),
        ],
      ),
    );
    final content = glassOn
        ? BackdropLayer(
            backdrop: _backdrops.content,
            motionPixelRatio: 1.0,
            child: contentInner,
          )
        : contentInner;

    // Fixed header (1.3.0): brand row + settings gear (schedule:
    // add beside the gear) are pinned in the shell and never
    // scroll. The content viewport starts below the header, so
    // scrolled content is clipped at the header's bottom edge
    // instead of sliding through the brand row (the 1.2.9 timer
    // ring crossing 「序时」). No white plate or mask: the colour
    // field runs full-height behind the header, only the brand
    // mark and the circular glass buttons paint.
    final base = Stack(
      // The pressed Dock pill grows past the panel by design.
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          // The colour field is soft radial pools: capturing it at
          // logical resolution is visually identical through the
          // Dock's blur/lens and far cheaper than device pixels.
          child: glassOn
              ? BackdropLayer(
                  backdrop: _backdrops.field,
                  pixelRatio: 1.0,
                  child: LiquidBackground(level: settings.glassLevel),
                )
              : LiquidBackground(level: settings.glassLevel),
        ),
        Positioned(
          top: topInset + _FixedHeader.height,
          left: 0,
          right: 0,
          bottom: 0,
          child: MediaQuery(
            // The header reserve is real layout space now, not a
            // scrollable inset: zero the top padding so pages
            // don't reserve it a second time.
            data: MediaQuery.of(
              context,
            ).copyWith(padding: MediaQuery.paddingOf(context).copyWith(top: 0)),
            child: content,
          ),
        ),
        Positioned(
          top: topInset,
          left: _FixedHeader.sideMargin,
          right: _FixedHeader.sideMargin,
          height: _FixedHeader.height,
          // Isolated: header repaints (tab switch add-button) never
          // dirty the content/dock layers, and vice versa.
          child: RepaintBoundary(
            child: _FixedHeader(
              key: const ValueKey('chrome-fixed-header'),
              showAdd: _tab == 2,
              onSettings: _openThemeCenter,
              onAdd: () => _scheduleKey.currentState?.openNewEvent(),
            ),
          ),
        ),
        // Dock style morph animates the margins on the same
        // chrome geometry as the top bar (side margin and
        // safe-area gap from ChromeGlassTokens); the system inset
        // is added outside the tween so inset changes land
        // instantly. The morph value also drives the Dock's
        // corner radius, shadow and hairline, exactly like the
        // top bar's t, so both bars expand/shrink as one pair.
        // Building the Dock inside the builder rebuilds it per
        // morph frame (300ms, only on a style switch) — the same
        // subtree work its pill travel already does per frame.
        TweenAnimationBuilder<double>(
          tween: Tween(end: floating ? 1 : 0),
          duration: reduceMotion ? Duration.zero : MotionTokens.tabSlide,
          curve: MotionTokens.fadeIn,
          builder: (context, dockT, _) => Positioned(
            left: ChromeGlassTokens.sideMargin * dockT,
            right: ChromeGlassTokens.sideMargin * dockT,
            bottom: bottomInset + ChromeGlassTokens.safeAreaGap * dockT,
            child: NavigationDock(
              items: xushiDockItems,
              selectedIndex: _tab,
              onSelect: _selectTab,
              glassLevel: settings.glassLevel,
              backdrop: _backdrops.combined,
              floating: floating,
              floatingT: dockT,
            ),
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
            if (_showExitHint)
              Positioned(
                left: 0,
                right: 0,
                bottom: bottomInset + DockTokens.height + 28,
                child: Center(
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        '再按一次退出',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ),
                ),
              ),
            if (_sheetOpen) ...[
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => _sheetKey.currentState?.close(),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.28),
                  ),
                ),
              ),
              _KeyboardInset(
                child: SnapSheet(
                  key: _sheetKey,
                  detents: const [0.92],
                  onClosed: () => setState(() => _sheetOpen = false),
                  builder: (context, scroll) => _SheetQuickAdd(
                    key: ValueKey(_sheetKind),
                    initialKind: _sheetKind,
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

/// Reads viewInsets in its own subtree so keyboard animation
/// frames rebuild only the sheet overlay, not the whole shell
/// (pages, dock/top-bar refraction) behind it.
class _KeyboardInset extends StatelessWidget {
  const _KeyboardInset({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: RepaintBoundary(child: child),
    );
  }
}

/// Fixed shell header (1.3.0): brand mark + 「序时」 pinned
/// top-left, circular glass settings gear pinned top-right at
/// the same position on every tab; on the schedule tab the add
/// button sits beside the gear. Symmetric 16px side margins
/// (the 1.2.9 brand row multiplied its margin by the top-bar
/// morph value and sat flush against the edge in edge style).
/// Nothing here scrolls and no backing plate paints: the
/// content viewport below is clipped at this row's bottom edge.
class _FixedHeader extends StatelessWidget {
  const _FixedHeader({
    super.key,
    required this.showAdd,
    required this.onSettings,
    required this.onAdd,
  });

  /// Schedule tab only: add button beside the gear.
  final bool showAdd;
  final VoidCallback onSettings;
  final VoidCallback onAdd;

  static const double height = 56;
  static const double sideMargin = 16;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          key: const ValueKey('fixed-brand-mark'),
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: dark
                ? Colors.white.withValues(alpha: 0.10)
                : Colors.white.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: Colors.white.withValues(alpha: dark ? 0.16 : 0.8),
            ),
          ),
          child: const Center(child: BrandMark(size: 26)),
        ),
        const SizedBox(width: 10),
        Text(
          '序时',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        if (showAdd) ...[
          GlassCircleButton(
            key: const ValueKey('fixed-schedule-add'),
            icon: CupertinoIcons.add,
            tooltip: '新建日程',
            color: scheme.primary,
            onPressed: onAdd,
          ),
          const SizedBox(width: 10),
        ],
        GlassCircleButton(
          key: const ValueKey('fixed-settings'),
          icon: CupertinoIcons.gear,
          tooltip: '设置',
          onPressed: onSettings,
        ),
      ],
    );
  }
}

/// Quick-add sheet content: a real new-task form writing into the
/// study repository (the physical sheet arbitrates its scrolling).
class _SheetQuickAdd extends StatefulWidget {
  const _SheetQuickAdd({
    super.key,
    this.initialKind = StudyKind.task,
    required this.scroll,
    required this.onSaved,
    required this.onCancel,
  });
  final StudyKind initialKind;
  final ScrollController scroll;
  final VoidCallback onSaved;
  final VoidCallback onCancel;

  @override
  State<_SheetQuickAdd> createState() => _SheetQuickAddState();
}

class _SheetQuickAddState extends State<_SheetQuickAdd> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _sub = TextEditingController();
  final TextEditingController _content = TextEditingController();
  late StudyKind _kind = widget.initialKind;
  late bool _reviewOn = widget.initialKind == StudyKind.words;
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
    _content.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _reveal(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || key.currentContext == null) return;
      Scrollable.ensureVisible(
        key.currentContext!,
        alignment: 0.35,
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
        if (_kind == StudyKind.task && _sub.text.trim().isNotEmpty)
          SubTask(title: _sub.text.trim()),
      ],
      kind: _kind,
      content: _kind == StudyKind.task || _content.text.trim().isEmpty
          ? null
          : _content.text.trim(),
      review: _reviewOn ? ReviewPlan.start(DateTime.now()) : null,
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
          // Sticky footer: 保存/取消 always sit above the keyboard,
          // the form scrolls between header and footer (sheet drag
          // arbitration drives the same controller).
          return Column(
            children: [
              Expanded(
                child: ListView(
                  controller: widget.scroll,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    LayoutTokens.compactGap,
                    inset,
                    LayoutTokens.relatedGap,
                  ),
                  children: [
                    // A finite form stays mounted so validation can reveal any field;
                    // the existing SnapSheet still owns all drag/scroll arbitration.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(switch (_kind) {
                            StudyKind.words => '记单词',
                            StudyKind.journal => '写日志',
                            StudyKind.task => '新建学习任务',
                          }, style: theme.textTheme.titleLarge),
                        ),
                        const SizedBox(height: LayoutTokens.compactGap),
                        Text(
                          switch (_kind) {
                            StudyKind.words => '写下今天要记的词，明天开始按遗忘曲线复习。',
                            StudyKind.journal => '记下今天学到了啥，之后也能按曲线复习。',
                            StudyKind.task => '把学习目标拆成今天能完成的一小步。',
                          },
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: LayoutTokens.sectionGap),
                        _section('任务信息', [
                          Padding(
                            padding: const EdgeInsets.all(
                              LayoutTokens.cardInset,
                            ),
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
                                    labelText: switch (_kind) {
                                      StudyKind.words => '这组单词叫什么',
                                      StudyKind.journal => '日志标题',
                                      StudyKind.task => '任务名称',
                                    },
                                    hintText: switch (_kind) {
                                      StudyKind.words => '例如：阅读核心词 20 个',
                                      StudyKind.journal => '例如：今天搞懂了凑微分',
                                      StudyKind.task => '例如：完成每日练习',
                                    },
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
                        _section('类型', [
                          Padding(
                            padding: const EdgeInsets.all(
                              LayoutTokens.cardInset,
                            ),
                            child: Wrap(
                              spacing: LayoutTokens.relatedGap,
                              runSpacing: LayoutTokens.compactGap,
                              children: [
                                for (final kind in StudyKind.values)
                                  ChoiceChip(
                                    label: Text(kind.label),
                                    selected: _kind == kind,
                                    showCheckmark: false,
                                    onSelected: _saving
                                        ? null
                                        : (_) => setState(() {
                                            _kind = kind;
                                            // Words default onto the curve;
                                            // journals default off it.
                                            _reviewOn = kind == StudyKind.words;
                                          }),
                                  ),
                              ],
                            ),
                          ),
                          if (_kind != StudyKind.task) ...[
                            Divider(height: 1, color: scheme.outlineVariant),
                            Padding(
                              padding: const EdgeInsets.all(
                                LayoutTokens.cardInset,
                              ),
                              child: TextField(
                                controller: _content,
                                readOnly: _saving,
                                maxLines: _kind == StudyKind.words ? 4 : 3,
                                minLines: 2,
                                decoration: InputDecoration(
                                  labelText: _kind == StudyKind.words
                                      ? '单词（每行一个）'
                                      : '日志内容',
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
                              _reviewOn
                                  ? '明天第一次复习，之后 2 / 4 / 7 / 15 / 30 天。'
                                  : '打开应用时提醒到期复习，不挂后台。',
                            ),
                            value: _reviewOn,
                            onChanged: _saving
                                ? null
                                : (v) => setState(() => _reviewOn = v),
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
                                              CupertinoIcons.calendar,
                                              color: scheme.primary,
                                            ),
                                            const SizedBox(
                                              width: LayoutTokens.relatedGap,
                                            ),
                                            Expanded(
                                              child: Text(
                                                _due == null
                                                    ? '未设置'
                                                    : fmtDate(_due!),
                                                style:
                                                    theme.textTheme.bodyLarge,
                                              ),
                                            ),
                                            if (_due == null) ...[
                                              const SizedBox(
                                                width: LayoutTokens.relatedGap,
                                              ),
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
                      ],
                    ),
                  ],
                ),
              ),
              if (constraints.maxHeight > 160)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    LayoutTokens.compactGap,
                    inset,
                    LayoutTokens.relatedGap +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final save = LiquidGlassButton(
                        tinted: true,
                        minimumSize: const Size(
                          0,
                          LayoutTokens.controlMinHeight,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_saving ? '保存中…' : '保存任务'),
                        ),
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
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('取消'),
                        ),
                      );
                      return Row(
                        children: [
                          Expanded(child: cancel),
                          const SizedBox(width: LayoutTokens.relatedGap),
                          Expanded(child: save),
                        ],
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
