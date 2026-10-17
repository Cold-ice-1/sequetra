# Changelog

## v0.3.0-beta.3 (unreleased)

A ground-up quality pass driven by real-device feedback on beta.2.

- **Liquid Glass, rebuilt around the moving lens.** The dock's lens is
  now the glass element: it refracts the dock's own glyph row beneath
  it (clipped refraction source), so the bend is visible while it
  travels. The fragment shader gains a wider refraction band, a
  velocity/press-driven specular streak and stronger rim light; all
  uniforms remain physical-pixel correct. The wide dock surface stays
  a cheap blur so the GPU budget is spent where motion is. Glass
  diagnostics now also report the rendering-backend verdict.
- **Page switching.** AnimatedSwitcher (dual-page crossfade, state
  loss, animation queueing) replaced by a PageView with a single
  animation owner for slide mode and an IndexedStack for fade mode;
  page state (scroll positions) survives switches; rapid switching
  retargets instead of queueing.
- **Dock.** Floating dock raised off the bottom edge; tab content
  receives a matching bottom inset so nothing hides beneath it.
  Beta.2's pointer model (single-pointer state machine, direct lens
  tracking) is unchanged.
- **Theme design center, relaid out** after the reference settings
  design: one grouped card per section with compact thumbnail rows
  (mode / pure black / dock / tab animation / glass), dropdown tiles
  for color style and font, swatch card for theme colors, and the
  frame/glass diagnostics moved to a developer section at the end.
  A glass proof card (textured backdrop + draggable ultra pill) makes
  refraction — or a recorded fallback — directly checkable.
- **New launcher icon** (timeline + bars mark) drawn from the approved
  artwork: adaptive icon with monochrome layer, generated
  reproducibly by `tool/generate_icons.dart` in the build; the same
  geometry is drawn in-app as the brand mark.
- **Four real modules.** Important days (solar + lunar yearly
  recurrence, verified lunar conversion), pomodoro (wall-clock
  engine, per-day records, editable durations), study plan (goal,
  tasks, subtasks, due dates, overdue), schedule (day strip, timed
  events) — all with add/edit/delete and SharedPreferences
  persistence. Demo data and demo pages removed.
- Motion tokens remain the single source for durations, curves and
  springs across dock, pages, sheets, menus and controls.

## v0.1.0-beta.2

Systematic rebuild after beta.1 failed real-device acceptance:
dock input rebuilt (single-source geometry, opaque hit region,
single-pointer state machine, lens tracks the finger directly,
commit on release position), unified Motion System, Liquid Glass
with DPR-correct uniforms and recorded (never silent) fallbacks,
frame-budget overrun shares in the diagnostics panel, 18 widget
tests covering dock hit-testing/drag/cancel/multi-touch, sheet
detents and scroll arbitration, glass diagnostics. Release workflow
inputs hardened against script injection.

## v0.1.0-beta.1

First public test build of the Flutter rebuild: theme design center
with live preview, dynamic dock, page transitions with edge
drag-back, draggable sheet, three-level liquid glass, demo data in
all four modules.
