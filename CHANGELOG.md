# Changelog

## 0.1.0-beta.2 (rebuild after real-device rejection of beta.1)

- Navigation dock rebuilt for input correctness: one shared geometry
  source for layout, hit testing and the lens; opaque hit area across
  the whole dock; explicit pointer state machine (one owner pointer);
  immediate press feedback on the touched cell; while dragging the lens
  center is written directly from the finger (no chase spring); release
  commits by the release position / nearest cell and settles with a
  single velocity-seeded spring; cancel never commits.
- Project-wide motion system (lib/motion): all durations, curves and
  springs are tokens; page edge-drag state moved into a StatefulWidget
  (it previously lived in build() locals and reset mid-drag); sheet and
  dock track a single owner pointer and use event-timestamp velocity.
- Liquid glass: shared shader-program state across surfaces (no more
  per-widget desync); shader uniforms are now scaled by the device
  pixel ratio (physical pixels), fixing the effect collapsing on
  high-density screens; ImageFilter.shader failures on non-Impeller
  engines degrade to the standard material with a recorded reason;
  glass diagnostics (program state, fallback + reason, DPR) are shown
  in the theme center performance section and the tour log. Fallbacks
  are never silent anymore.
- Frame stats: jank share over the 16.7 ms / 8.3 ms frame budgets is
  reported alongside averages (raw measurements, no FPS claims).
- Sheet surface rebuilt on a Stack (no flex overflow at small extents).
- Tests: dock hit/drag/cancel/multi-pointer/press/shell-sync, sheet
  detents and scroll arbitration, glass diagnostics — 18 widget tests.

## 0.1.0-beta.1 (first public-baseline build in this repository)

- Flutter rebuild baseline of Sequetra （序时）: theme design center with
  live preview, dynamic floating dock, page stack with edge back-drag,
  physical snap sheet, three-level Liquid Glass, demo data pages.
- Debug-signed test build; applicationId com.coldice.xushi.
