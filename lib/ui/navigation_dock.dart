import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../motion/motion.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import 'glass_adapter.dart';

class DockItem {
  const DockItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// The dock's single geometry source: layout, hit testing and the lens
/// all derive from these numbers, so what the user sees is exactly what
/// they can touch — by construction, not by calibration.
class DockGeometry {
  const DockGeometry({required this.width, required this.count});

  final double width;
  final int count;

  double get cellWidth => width / count;

  /// Index of the cell that *contains* [dx] — the same cell the Row lays
  /// out at that position.
  int indexForDx(double dx) =>
      (dx / cellWidth).floor().clamp(0, count - 1).toInt();

  /// Continuous lens position (in index space) whose center sits exactly
  /// under [dx].
  double fractionalForDx(double dx) =>
      ((dx - cellWidth / 2) / cellWidth).clamp(0.0, (count - 1).toDouble());

  /// Lens rect (visual) for a continuous position: the cell inset by the
  /// lens margins.
  Rect lensRectFor(double pos, double height) => Rect.fromLTWH(
        pos * cellWidth + 5,
        6,
        cellWidth - 10,
        height - 12,
      );
}

enum _DockPhase { idle, pressed, dragging, cancelled, settling }

// Raw events drive the plain bar's lens; arena decisions only keep
// horizontal dragging separate from ancestor scrolling. Resolve each
// pointer independently so an ignored second finger cannot make an
// ancestor claim the owner's gesture.
//
// This recognizer is deliberately KEPT after the liquid_glass_widgets
// migration: the library replaces the glass bar's drag physics, but the
// plain (level none) bar still owns its own pointer handling, and only
// this recognizer consumes an ignored second contact — without it, a
// second finger dragging vertically on a dock that sits inside a
// scrollable (theme-center preview) would scroll the page under it
// (see dock_scroll_intent_test.dart, 'an ignored contact cannot
// scroll or inherit a released owner').
class _DockDragRecognizer extends OneSequenceGestureRecognizer {
  bool Function(int)? isOwner;
  _DockPhase Function()? phase;
  VoidCallback? onOwnerRejected;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (isOwner?.call(event.pointer) != true) {
      // Consume this ignored contact without accepting the owner's arena.
      resolvePointer(event.pointer, GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && isOwner?.call(event.pointer) == true) {
      if (phase?.call() == _DockPhase.cancelled) {
        resolvePointer(event.pointer, GestureDisposition.rejected);
      } else if (phase?.call() == _DockPhase.dragging) {
        resolvePointer(event.pointer, GestureDisposition.accepted);
      }
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      resolvePointer(event.pointer, GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (isOwner?.call(pointer) == true) onOwnerRejected?.call();
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'dock drag';

  @override
  void dispose() {
    onOwnerRejected = null;
    super.dispose();
  }
}

/// The Dock's glass theme for liquid_glass_widgets: ios27 presets with
/// FlClash-tuned overrides (see
/// sequetra-redesign/flclash-research/code-study.md §6.2):
///
/// * Light saturation stays at the preset 2.1 (FlClash pill, light).
/// * Dark saturation is raised 1.4 -> [GlassTokens.dockDarkSaturation]
///   (FlClash pill, dark).
/// * Shadows follow FlClash: light 0.08/24/(0,8) + 0.04/3/(0,1);
///   dark x3. The ios27 presets ship a faint 0.04/10/(0,7) (light)
///   and no shadow at all (dark).
/// * The bar itself keeps the preset's zero dispersion: the pill has
///   no chromatic aberration in FlClash — the rainbow lives only on
///   the lens edge. Dispersion is set on the indicator lens only
///   ([GlassTokens.dockIndicatorChromaticAberration], library scale;
///   the FlClash-equivalent scale is unknown, tune on a real device).
GlassThemeData xushiDockGlassTheme() {
  return GlassThemeData(
    light: GlassThemeVariant.light.copyWith(
      settings: GlassThemeSettings.ios27Light.copyWith(
        shadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      indicatorSettings: const GlassThemeSettings(
        chromaticAberration: GlassTokens.dockIndicatorChromaticAberration,
      ),
    ),
    dark: GlassThemeVariant.dark.copyWith(
      settings: GlassThemeSettings.ios27Dark.copyWith(
        saturation: GlassTokens.dockDarkSaturation,
        shadow: const [
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      indicatorSettings: const GlassThemeSettings(
        chromaticAberration: GlassTokens.dockIndicatorChromaticAberration,
      ),
    ),
  );
}

/// Sequetra's navigation dock, rebuilt on liquid_glass_widgets (MIT).
///
/// Two renderers behind one public API, so the shell and the theme
/// center need no changes:
///
/// * Level [XushiGlassLevel.none] — [_PlainDockBar]: a plain themed
///   bar with the proven motion core (one owner pointer, explicit
///   state machine, direct-follow lens, release commits the cell under
///   the release position, cancel never commits). No backdrop filter
///   is mounted at all; the lens is the tint + rim highlight
///   ([XushiLensHighlight]).
/// * Levels standard/ultra — [_GlassDockBar]: a
///   [GlassTabBar.bottom] from liquid_glass_widgets with the
///   FlClash-style flat HCT chassis ([GlassTokens.dockChassisColor])
///   under the selected tab. The library owns the drag physics,
///   jelly and springs there; selection sync, height and the
///   floating/fixed styles are wired to the same inputs as before.
///
/// The old dock glass is gone: no flutter_liquid_glasses body or lens
/// surface in this file, no outline/sheens pretending to be refraction.
/// The glass adapter keeps serving the lab page and the hero cards
/// (see glass_adapter.dart); the theme center's own shader proof card
/// is untouched. Selection semantics differ by renderer on a cancelled
/// drag — the plain bar never commits, the library settles on the
/// nearest tab (see dock_glass_semantics_test.dart).
class NavigationDock extends StatelessWidget {
  const NavigationDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    this.floating = true,
    this.height = 64,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;
  final bool floating;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (glassLevel == XushiGlassLevel.none) {
      return _PlainDockBar(
        items: items,
        selectedIndex: selectedIndex,
        onSelect: onSelect,
        floating: floating,
        height: height,
      );
    }
    return _GlassDockBar(
      items: items,
      selectedIndex: selectedIndex,
      onSelect: onSelect,
      glassLevel: glassLevel,
      floating: floating,
      height: height,
    );
  }
}

/// The plain bar: no glass, no filter. Its motion core is the old
/// dock's, unchanged — one pointer at a time, explicit state machine,
/// press feedback in the same frame the finger lands, direct-follow
/// lens while dragging, release commits the cell under the release
/// position, cancel never commits.
class _PlainDockBar extends StatefulWidget {
  const _PlainDockBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.floating,
    required this.height,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final bool floating;
  final double height;

  @override
  State<_PlainDockBar> createState() => _PlainDockBarState();
}

class _PlainDockBarState extends State<_PlainDockBar>
    with TickerProviderStateMixin {
  // A single fast pointer sample can imply hundreds of cells per second.
  // Bound spring input, not pointer tracking, to reduce extreme overshoot
  // while preserving a spring return.
  static const double _maxSpringVelocity = 12;

  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: MotionTokens.pressIn,
    reverseDuration: MotionTokens.pressOut,
  );

  _DockPhase _phase = _DockPhase.idle;
  int? _activePointer;
  int _hitIndex = 0;
  Offset _downPosition = Offset.zero;
  double _lastDx = 0;
  Duration _lastStamp = Duration.zero;
  double _velocityCells = 0; // index-space velocity, cells per second

  bool get _isPressed =>
      _activePointer != null && _phase != _DockPhase.cancelled;

  bool _isVerticalIntent(Offset position) {
    final delta = position - _downPosition;
    return delta.dy.abs() > kTouchSlop && delta.dy.abs() >= delta.dx.abs();
  }

  void _cancelSelection() {
    if (_activePointer == null || _phase == _DockPhase.cancelled) return;
    _press.reverse();
    _velocityCells = 0;
    _settleTo(widget.selectedIndex.toDouble());
    // Keep the owner until Up/Cancel; a second finger cannot revive selection.
    _phase = _DockPhase.cancelled;
    setState(() {});
  }

  @override
  void didUpdateWidget(_PlainDockBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activePointer == null &&
        widget.selectedIndex != oldWidget.selectedIndex) {
      _phase = _DockPhase.settling;
      _position.animateWith(SpringSimulation(
          MotionSprings.dockTravel,
          _position.value,
          widget.selectedIndex.toDouble(),
          _position.velocity.clamp(-_maxSpringVelocity, _maxSpringVelocity)));
    }
  }

  @override
  void dispose() {
    // An in-flight pointer retains its old hit-test path after unmounting.
    _activePointer = null;
    _position.dispose();
    _press.dispose();
    super.dispose();
  }

  void _settleTo(double target) {
    _phase = _DockPhase.settling;
    _position.animateWith(SpringSimulation(
        MotionSprings.dockSettle,
        _position.value,
        target,
        _velocityCells.clamp(-_maxSpringVelocity, _maxSpringVelocity)));
  }

  void _onDown(PointerDownEvent e, DockGeometry g) {
    if (_activePointer != null) return; // one owner pointer only
    _activePointer = e.pointer;
    _position.stop();
    _phase = _DockPhase.pressed;
    _downPosition = e.position;
    _lastDx = e.localPosition.dx;
    _lastStamp = e.timeStamp;
    _velocityCells = 0;
    _hitIndex = g.indexForDx(e.localPosition.dx);
    _press.forward();
    setState(() {});
  }

  void _onMove(PointerMoveEvent e, DockGeometry g) {
    if (e.pointer != _activePointer || _phase == _DockPhase.cancelled) return;
    if (_phase == _DockPhase.pressed && _isVerticalIntent(e.position)) {
      _cancelSelection();
      return;
    }
    final dx = e.localPosition.dx;
    final dt = (e.timeStamp - _lastStamp).inMicroseconds / 1e6;
    if (dt > 0) {
      final v = (dx - _lastDx) / dt / g.cellWidth;
      _velocityCells = _velocityCells * 0.6 + v * 0.4;
    }
    _lastDx = dx;
    _lastStamp = e.timeStamp;
    if (_phase == _DockPhase.pressed &&
        (e.position.dx - _downPosition.dx).abs() > kTouchSlop) {
      _phase = _DockPhase.dragging;
    }
    if (_phase == _DockPhase.dragging) {
      // Direct follow: the lens center is the finger. No simulation here.
      _position.value = g.fractionalForDx(dx);
      final hit = g.indexForDx(dx);
      if (hit != _hitIndex) {
        _hitIndex = hit;
        setState(() {});
      }
    }
  }

  void _onUp(PointerUpEvent e, DockGeometry g) {
    if (e.pointer != _activePointer) return;
    if (_phase == _DockPhase.pressed && _isVerticalIntent(e.position)) {
      _cancelSelection();
    }
    if (_phase == _DockPhase.cancelled) {
      _onCancel(e);
      return;
    }
    _activePointer = null;
    _press.reverse();
    // Up may have a newer position than the last move; the dock may also
    // have resized. Resolve the final hit and lens using the current geometry.
    if (_phase == _DockPhase.dragging) {
      _position.value = g.fractionalForDx(e.localPosition.dx);
    }
    final commit = g.indexForDx(e.localPosition.dx);
    _settleTo(commit.toDouble());
    setState(() {});
    if (commit != widget.selectedIndex) {
      HapticFeedback.selectionClick();
      widget.onSelect(commit);
    }
  }

  void _onCancel(PointerEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _press.reverse();
    _velocityCells = 0;
    _settleTo(widget.selectedIndex.toDouble());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(widget.floating ? 32 : 0);
    return LayoutBuilder(builder: (context, constraints) {
      final g =
          DockGeometry(width: constraints.maxWidth, count: widget.items.length);
      final content = SizedBox(
        height: widget.height,
        child: RawGestureDetector(
          gestures: {
            _DockDragRecognizer:
                GestureRecognizerFactoryWithHandlers<_DockDragRecognizer>(
              _DockDragRecognizer.new,
              (recognizer) {
                recognizer.isOwner = (pointer) => pointer == _activePointer;
                recognizer.phase = () => _phase;
                recognizer.onOwnerRejected = _cancelSelection;
              },
            ),
          },
          child: Listener(
            // Opaque: the whole dock rectangle must hit-test. With the
            // default deferToChild behavior, taps landing between glyphs
            // (most of each cell's area) were swallowed entirely — a real
            // cause of "I tapped it and nothing happened".
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _onDown(e, g),
            onPointerMove: (e) => _onMove(e, g),
            onPointerUp: (e) => _onUp(e, g),
            onPointerCancel: _onCancel,
            child: AnimatedBuilder(
              animation: Listenable.merge([_position, _press]),
              builder: (context, _) {
                final pos = _position.value;
                final press = Curves.easeOut.transform(_press.value);
                final stretch =
                    (_position.velocity * 0.02).clamp(-0.10, 0.18).toDouble();
                final baseLensRect = g.lensRectFor(pos, widget.height);
                // The floating surface has rounded corners; a small inset
                // keeps the scaled lens inside that contour as it settles.
                final edgeInset = widget.floating ? 5.0 : 0.0;
                // Preserve the exact cell center while pressed: reduce the
                // horizontal stretch near an edge before shifting the lens.
                final targetCenter = baseLensRect.center.dx
                    .clamp(g.cellWidth / 2, g.width - g.cellWidth / 2);
                final availableHalf = targetCenter < g.width / 2
                    ? targetCenter
                    : g.width - targetCenter;
                final scaleX = ((1 + stretch) * (1 + 0.05 * press)).clamp(
                    0.0, 2 * (availableHalf - edgeInset) / baseLensRect.width);
                final scaleY = ((1 - stretch * 0.35) * (1 + 0.08 * press))
                    .clamp(0.0, widget.height / baseLensRect.height);
                // The spring can overshoot the end cell while the pressed
                // lens is stretched. Keep the entire transformed lens in
                // the dock without changing pointer or spring state.
                final halfWidth = baseLensRect.width * scaleX / 2;
                final centerX = baseLensRect.center.dx
                    .clamp(
                        halfWidth + edgeInset, g.width - halfWidth - edgeInset)
                    .toDouble();
                final lensRect = baseLensRect
                    .shift(Offset(centerX - baseLensRect.center.dx, 0));
                return Stack(
                  children: [
                    Positioned.fromRect(
                      rect: lensRect,
                      child: RepaintBoundary(
                        child: Transform.scale(
                          key: const ValueKey('dock-lens'),
                          scaleX: scaleX,
                          scaleY: scaleY,
                          // Plain bar: the lens stays the cheap tint +
                          // rim highlight with no filter mounted. The
                          // velocity-driven sheen is gone; press
                          // feedback now comes from the glyph proximity
                          // lighting.
                          child: XushiLensHighlight(
                            borderRadius: BorderRadius.circular(26),
                            tint: scheme.primaryContainer,
                            highlightX: (0.5 + _position.velocity * 0.05)
                                .clamp(0.15, 0.85),
                            highlightStrength: 0.55 + 0.45 * press,
                          ),
                        ),
                      ),
                    ),
                    // Background-independent edge cues for the floating
                    // Dock (2026-11-18): on a flat light page the
                    // refraction bend and the package rim are invisible,
                    // so the Dock reads as nothing at all. A 0.5px
                    // outline and a top-weighted specular sheen sit
                    // above the lens and below the glyphs. 高光 ≠ 折射:
                    // the sheen is pure decoration — it bends nothing
                    // and must never be presented as refraction; it only
                    // keeps the edge readable where the backdrop is a
                    // flat solid.
                    if (widget.floating)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            border: Border.all(
                              color: scheme.outlineVariant,
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    if (widget.floating)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.12),
                                Colors.white.withValues(alpha: 0),
                              ],
                              stops: const [0.0, 0.5],
                            ),
                          ),
                        ),
                      ),
                    _glyphRow(pos, press, scheme, interactive: true),
                  ],
                );
              },
            ),
          ),
        ),
      );
      if (!widget.floating) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(
              top: BorderSide(color: scheme.outlineVariant, width: 0.5),
            ),
          ),
          child: content,
        );
      }
      return DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: radius,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 0.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 28,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: content,
      );
    });
  }

  Widget _glyphRow(double pos, double press, ColorScheme scheme,
      {bool interactive = false}) {
    return Row(
      children: [
        for (var i = 0; i < widget.items.length; i++)
          Expanded(
            child: Semantics(
              excludeSemantics: true,
              button: true,
              selected: i == widget.selectedIndex,
              label: widget.items[i].label,
              onTap: interactive ? () => widget.onSelect(i) : null,
              child: Container(
                key: interactive ? ValueKey('dock-item-$i') : null,
                child: _DockGlyph(
                  item: widget.items[i],
                  proximity: _proximityFor(i, pos, press),
                  pressed: _isPressed && i == _hitIndex,
                  pressValue: press,
                  scheme: scheme,
                ),
              ),
            ),
          ),
      ],
    );
  }

  double _proximityFor(int i, double pos, double press) {
    final base = (1 - (pos - i).abs()).clamp(0, 1).toDouble();
    if (_isPressed && i == _hitIndex) {
      // The cell under the finger lights fully while touched, even before
      // the lens travels — press feedback must not wait for motion.
      return base > press ? base : press;
    }
    return base;
  }
}

/// The glass bar: a liquid_glass_widgets [GlassTabBar.bottom].
///
/// FlClash's three layers map onto the library like this: the pill is
/// the bar itself (zero dispersion — the preset's chromatic aberration
/// is 0), the raised transparent lens is the library's indicator (its
/// dispersion comes from the theme's indicatorSettings), and the flat
/// HCT chassis is [GlassTokens.dockChassisColor], passed as
/// [GlassTabBar.indicatorColor] — the library renders a custom
/// indicator color as a plain pill, which is exactly the chassis: at
/// rest the selected tab is the flat chassis pill, and as the drag
/// spring rises the lens fades in over it.
///
/// The library reports taps on the current tab too (it selects on
/// tap-down); the app's contract only fires on a real change, so
/// same-index reports are filtered here before the haptic + callback.
/// Selection haptics are re-added here: the library has no
/// HapticFeedback of its own.
class _GlassDockBar extends StatelessWidget {
  const _GlassDockBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.glassLevel,
    required this.floating,
    required this.height,
  });

  final List<DockItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final XushiGlassLevel glassLevel;
  final bool floating;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final quality = glassLevel == XushiGlassLevel.ultra
        ? GlassQuality.premium
        : GlassQuality.standard;
    return GlassTabBar.bottom(
      tabs: [
        for (final item in items)
          GlassTab(icon: Icon(item.icon, size: 21), label: item.label),
      ],
      selectedIndex: selectedIndex,
      onTabSelected: (i) {
        if (i == selectedIndex) return;
        HapticFeedback.selectionClick();
        onSelect(i);
      },
      barHeight: height,
      // The shell already insets the floating dock by 20; the bar
      // itself takes the full width it is given, no inner padding.
      barBorderRadius: floating ? 32 : 0,
      // The indicator keeps the old 28px nested-arc pill in both
      // styles (the library would derive 28 from a 32 bar, but a
      // square fixed bar would derive 0).
      indicatorBorderRadius: 28,
      spacing: 0,
      horizontalPadding: 0,
      verticalPadding: 0,
      iconSize: 21,
      labelFontSize: 11,
      iconLabelSpacing: 2,
      selectedIconColor: scheme.onPrimaryContainer,
      unselectedIconColor: scheme.onSurfaceVariant,
      selectedLabelColor: scheme.onPrimaryContainer,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorColor: GlassTokens.dockChassisColor(scheme),
      indicatorPinchStrength: 0.4,
      pressScale: 1.04,
      // FlClash magnifies the lens content 16%.
      magnification: 1.16,
      quality: quality,
      backgroundQuality: quality,
      adaptiveBrightness: false,
    );
  }
}

class _DockGlyph extends StatelessWidget {
  const _DockGlyph({
    required this.item,
    required this.proximity,
    required this.pressed,
    required this.pressValue,
    required this.scheme,
  });

  final DockItem item;
  final double proximity;
  final bool pressed;
  final double pressValue;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(
      scheme.onSurfaceVariant,
      scheme.onPrimaryContainer,
      proximity,
    )!;
    final textTheme = Theme.of(context).textTheme;
    final scale = pressed ? 1 + 0.13 * pressValue : 1.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Transform.scale(
          scale: scale,
          child: Icon(item.icon, size: 21, color: color),
        ),
        const SizedBox(height: 2),
        Text(
          item.label,
          style: textTheme.labelMedium?.copyWith(color: color, fontSize: 11),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
