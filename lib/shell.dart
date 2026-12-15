import 'dart:async';
import 'dart:ui' as ui;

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
    show fmtDate, kTitleMaxLength, lengthCounter, validateTitle;
import 'pages/focus_page.dart';
import 'pages/schedule_page.dart';
import 'pages/theme_center.dart';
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

  /// Whether the current page has scrolled far enough that content
  /// is passing under the top bar. Drives the progressive scroll-edge
  /// mask: at rest the mask is fully off, so the page's large title
  /// is never blurred by it (see [_ScrollEdgeFade]).
  bool _contentScrolled = false;
  bool _sheetOpen = false;
  StudyKind _sheetKind = StudyKind.task;

  /// Captured backdrops every glass element refracts: the colour
  /// field and the scrolling content, combined for floating chrome.
  late final LiquidBackdropBundle _backdrops =
      widget.backdrops ?? LiquidBackdropBundle();
  late final bool _ownsBackdrops = widget.backdrops == null;
  final GlobalKey<SnapSheetState> _sheetKey = GlobalKey();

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
    // restart page/backdrop work. A fresh tab starts at its own
    // scroll position, so the scroll-edge mask resets with it.
    if (i == _tab) return;
    setState(() {
      _tab = i;
      _contentScrolled = false;
    });
  }

  bool _onContentScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final pixels = notification.metrics.pixels;
    // Hysteresis so the mask does not flicker around one threshold;
    // flip only on crossing, never per scroll frame.
    if (!_contentScrolled && pixels > 28) {
      _setContentScrolled(true);
    } else if (_contentScrolled && pixels < 12) {
      _setContentScrolled(false);
    }
    return false;
  }

  void _setContentScrolled(bool value) {
    // Scroll notifications can arrive during layout (offset
    // restore); defer the rebuild to after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _contentScrolled != value) {
        setState(() => _contentScrolled = value);
      }
    });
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
    final topFloating = settings.topBarStyle == XushiTopBarStyle.floating;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // The bar grows a little with text scaling so title + subtitle
    // never clip inside the capsule; capped, beyond which the text
    // ellipsises instead of the bar eating the page.
    final textFactor = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, 1.5);
    // Grow by the text's own growth (~36px of title + subtitle),
    // not the whole bar, so large fonts don't inflate the capsule.
    final topBarHeight = _TopBar.baseHeight + (textFactor - 1) * 36;
    final now = DateTime.now();
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final topBarSubtitle =
        '${now.month}月${now.day}日 · ${weekdays[now.weekday - 1]}';

    // One captured colour field behind everything, one captured
    // content layer for the scrolling pages. Floating chrome (top
    // bar, Dock, sheet) sits as a sibling over both and refracts the
    // combined backdrop; in-page controls refract the field. Glass
    // never samples itself.
    final content = BackdropLayer(
      backdrop: _backdrops.content,
      child: Padding(
        // The floating dock overlays the content area and the
        // content slides under it, so the glass has something to
        // refract. Only the system bottom inset stays here; the Dock
        // clearance moved into the pages' scrollables (ModulePage).
        // The fixed dock reserves its own height plus the inset.
        padding: EdgeInsets.only(
          bottom: floating ? bottomInset : DockTokens.height + bottomInset,
        ),
        child: NotificationListener<ScrollNotification>(
          onNotification: _onContentScroll,
          child: Stack(
            children: [
              XushiTabView(
                index: _tab,
                animation: settings.tabAnimation,
                children: [
                  TodayPage(onGoTab: _selectTab),
                  PlanPage(onNewTask: _openSheet, onNewEntry: _openSheet),
                  const SchedulePage(),
                  const FocusPage(),
                ],
              ),
              // Scroll-edge fades: scrolling content dissolves as it
              // reaches the chrome instead of ending in a hard line.
              // The top mask lives inside the content area, below the
              // top bar, and only fades in once the page has actually
              // scrolled — it can never blur the bar's title or the
              // page's large title at rest.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _ScrollEdgeFade(
                  top: true,
                  active: _contentScrolled && !_sheetOpen,
                ),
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
    );

    // One morph value drives the whole top-bar style switch: bar
    // margins/radius/shadow and the content's reserved top space
    // interpolate together, so the page glides with the capsule as
    // it expands to the edge bar (or shrinks back). The system
    // insets are added outside the tween so inset changes land
    // instantly. Reduced motion collapses the morph to a cut.
    final base = TweenAnimationBuilder<double>(
      tween: Tween(end: topFloating ? 1 : 0),
      duration: reduceMotion ? Duration.zero : MotionTokens.tabSlide,
      curve: MotionTokens.fadeIn,
      builder: (context, t, child) => Stack(
        // The pressed Dock pill grows past the panel by design.
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: BackdropLayer(
              backdrop: _backdrops.field,
              child: LiquidBackground(level: settings.glassLevel),
            ),
          ),
          // Reserve exactly the bar's footprint: edge bar is flush
          // (inset + height, no gap), floating capsule adds its top
          // margin and a breathing gap below it. Content therefore
          // starts clear of the bar in both styles and at every
          // point of the morph; the glass refracts the colour field
          // (and whatever content reaches its edges) from above.
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(
                top: topInset + topBarHeight + _TopBar.reserveGap * t,
              ),
              child: child,
            ),
          ),
          Positioned(
            top: (topInset + _TopBar.topMargin) * t,
            left: _TopBar.sideMargin * t,
            right: _TopBar.sideMargin * t,
            child: _TopBar(
              key: const ValueKey('chrome-top-bar'),
              t: t,
              height: topBarHeight,
              topInset: topInset,
              title: xushiDockItems[_tab].label,
              subtitle: topBarSubtitle,
              glassLevel: settings.glassLevel,
              backdrop: _backdrops.combined,
              onSettings: _openThemeCenter,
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
      ),
      child: content,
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
/// (pages, dock refraction, top blur) behind it.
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

/// Scroll-edge treatment.
///
/// Top: progressive blur mask that dissolves scrolling content as
/// it reaches the top bar. It is confined to the content area below
/// the bar — the bar (and its title) is a sibling painted above it,
/// so the mask can never blur the title — and it only fades in
/// once the page has actually scrolled ([active], driven by the
/// shell's scroll listener). At rest it is fully transparent, so
/// the page's large title stays crisp instead of sitting under a
/// permanent blur. A gradient ShaderMask feathers a BackdropFilter
/// blur + surface tint from strongest at the very top to clear
/// 56px down. Bottom: plain surface fade under the floating dock.
class _ScrollEdgeFade extends StatelessWidget {
  const _ScrollEdgeFade({required this.top, this.active = true});
  final bool top;

  /// Top mask only: whether the page has scrolled under the bar.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!top) {
      final edge = scheme.surface.withValues(alpha: 0.38);
      return IgnorePointer(
        child: SizedBox(
          height: 72,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [edge, edge.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      );
    }
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: active ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : MotionTokens.controlFade,
        curve: MotionTokens.fadeIn,
        child: SizedBox(
          height: 56,
          child: ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0, 0.4, 1],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.surface.withValues(alpha: 0.55),
                      scheme.surface.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Top navigation bar, morphing between the two [XushiTopBarStyle]s
/// on one value [t] (1 = floating, 0 = edge):
///
/// * floating — a liquid-glass capsule inset from the screen edges,
///   title + subtitle on the left, settings gear on the right,
///   refracting the combined field/content backdrop so what is
///   underneath shows through the glass;
/// * edge — the same bar expanded flush to the top and sides
///   (status inset inside the bar), square corners, no floating
///   shadow, a hairline along the bottom instead.
///
/// Margins, corner radius, shadow and hairline all interpolate on
/// [t], and the shell reserves the matching content space on the
/// same value, so the switch reads as one morph. The title is
/// painted above the glass and outside the scroll-edge mask, so it
/// stays sharp in both styles. At [XushiGlassLevel.none] the bar is
/// a clean solid surface with no backdrop work.
class _TopBar extends StatelessWidget {
  const _TopBar({
    super.key,
    required this.t,
    required this.height,
    required this.topInset,
    required this.title,
    required this.subtitle,
    required this.glassLevel,
    required this.backdrop,
    required this.onSettings,
  });

  /// Morph value: 1 floating capsule, 0 edge bar.
  final double t;

  /// Bar content height (already text-scale adjusted by the shell).
  final double height;

  /// System top inset; inside the bar when edge, above it when
  /// floating (the shell positions the bar accordingly).
  final double topInset;

  final String title;
  final String subtitle;
  final XushiGlassLevel glassLevel;
  final Backdrop backdrop;
  final VoidCallback onSettings;

  // Chrome geometry shared with the Dock (see ChromeGlassTokens):
  // same height, side margin and safe-area gap, so the floating
  // capsules are mirror images and the edge bars match.
  static const double baseHeight = ChromeGlassTokens.height;
  static const double sideMargin = ChromeGlassTokens.sideMargin;
  static const double topMargin = ChromeGlassTokens.safeAreaGap;

  /// Extra content space the floating style reserves beyond
  /// inset + height: [topMargin] above the capsule plus a 16px
  /// breathing gap below it, so the page's large title starts
  /// fully clear of the capsule and its shadow (at 10px the
  /// title's top edge sat in the shadow and read as clipped).
  static const double reserveGap = topMargin + 16;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = ChromeGlassTokens.radiusFor(height, t);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final row = Padding(
      // Edge style swallows the status inset; floating sits below
      // it, so the inset padding morphs out with t.
      padding: EdgeInsets.only(top: topInset * (1 - t)),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            const SizedBox(width: 20),
            Expanded(
              child: AnimatedSwitcher(
                duration: reduceMotion
                    ? Duration.zero
                    : MotionTokens.controlFade,
                switchInCurve: MotionTokens.fadeIn,
                switchOutCurve: MotionTokens.fadeOut,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?current],
                ),
                child: Column(
                  key: ValueKey(title),
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        height: 1.15,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.2,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Toolbar-button treatment: the gear sits in its own
            // tinted circle inside the floating capsule (iOS 27
            // toolbar buttons are glass circles), which anchors
            // the right end of the mostly-empty bar. The tint
            // morphs out with t so the edge bar is unchanged.
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    (scheme.brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black)
                        .withValues(
                          alpha:
                              (scheme.brightness == Brightness.dark
                                  ? 0.10
                                  : 0.05) *
                              t,
                        ),
              ),
              child: IconButton(
                onPressed: onSettings,
                icon: const Icon(CupertinoIcons.gear, size: 22),
                color: scheme.onSurfaceVariant,
                tooltip: '设置',
              ),
            ),
            SizedBox(width: ui.lerpDouble(4, 6, t)),
          ],
        ),
      ),
    );

    // One shared chrome recipe with the Dock panel (see
    // ChromeGlassStyle): identical blur, lens and inner shadow.
    // The floating capsule then separates harder than the Dock
    // (more solid surface, stronger rim and shadow — see
    // ChromeGlassStyle.topBarFloating) because its mostly-empty
    // glass dissolved into the light field at the shared alpha.
    // At t = 0 the recipe is the shared one, so the edge bar is
    // unchanged. The title is painted above the glass and never
    // blurred; blur softens whatever passes beneath it.
    final chrome = ChromeGlassStyle.resolve(
      level: glassLevel,
      scheme: scheme,
      highContrast: MediaQuery.highContrastOf(context),
    ).topBarFloating(t, scheme.brightness);
    final Widget surface;
    if (!chrome.isGlass) {
      // Solid level: fill only — the shared shadow layer and
      // outline overlay below give the floating capsule its
      // separation at every level, glass or not.
      surface = DecoratedBox(
        decoration: BoxDecoration(
          color: chrome.surfaceColor,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: row,
      );
    } else {
      surface = DrawBackdrop(
        backdrop: backdrop,
        // Radius morphs capsule -> rectangle on the same t as the
        // margins; at t=1 the radius is half the height, i.e. a
        // true capsule. Blur + lens only, no vibrancy, no
        // chromatic aberration — quiet, even, colour-neutral
        // refraction, the Dock panel's exact recipe.
        shape: () => RoundedRectangle(radius),
        effects: (scope) => scope
          ..blur(chrome.blur)
          ..lens(chrome.lensHeight, chrome.lensAmount),
        highlight: () =>
            Highlight.standard.copyWith(alpha: chrome.highlightAlpha),
        // Floating capsule casts the light chrome shadow; the
        // edge bar sits flush and casts none.
        shadow: () =>
            GlassShadow.standard.copyWith(alpha: chrome.shadowAlpha * t),
        innerShadow: () => GlassInnerShadow(
          radius: chrome.innerShadowRadius,
          alpha: chrome.innerShadowAlpha,
        ),
        quality: GlassQuality.liquid,
        onDrawSurface: (canvas, size) {
          canvas.drawRect(
            Offset.zero & size,
            Paint()..color = chrome.surfaceColor,
          );
        },
        isolateSurface: false,
        child: row,
      );
    }

    // Separation stack, all interpolated on t:
    // * shadow layer — explicit painted shadows under the
    //   capsule so it visibly floats above the page (the glass
    //   shadow alone was too faint to lift the empty bar);
    // * outline overlay — a full defined rim around the floating
    //   capsule, morphing into the edge bar's bottom hairline
    //   (mirror of the Dock's top hairline) as t -> 0. At t = 0
    //   the sides vanish and only that hairline remains, exactly
    //   the 1.2.3 edge treatment.
    final outlineColor = ChromeGlassTokens.topOutlineColor(scheme.brightness);
    final outlineAlpha = ChromeGlassTokens.topOutlineAlpha(scheme.brightness);
    final side = BorderSide(
      color: outlineColor.withValues(alpha: outlineAlpha * t),
      width: ChromeGlassTokens.topOutlineWidth,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                // Transparent fill: only the shadows paint, and
                // only outside the capsule silhouette.
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(radius),
                boxShadow: ChromeGlassTokens.topFloatingShadows(
                  scheme.brightness,
                  scale: t,
                ),
              ),
            ),
          ),
        ),
        surface,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border(
                  top: side,
                  left: side,
                  right: side,
                  bottom: BorderSide(
                    color: Color.lerp(
                      scheme.outlineVariant.withValues(
                        alpha: ChromeGlassTokens.hairlineAlpha,
                      ),
                      outlineColor.withValues(alpha: outlineAlpha),
                      t,
                    )!,
                    width: ui.lerpDouble(
                      ChromeGlassTokens.hairlineWidth,
                      ChromeGlassTokens.topOutlineWidth,
                      t,
                    )!,
                  ),
                ),
              ),
            ),
          ),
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
