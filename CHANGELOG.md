# Changelog

章节标题与 tag 一致，使用 `vX.Y.Z` 格式。0.3.3–0.4.5 为内部
迭代版本，未逐版记录，内容并入 v1.0.0 / v1.0.1。

## v1.1.0 — 2026-12-13 (build 22)

- 文档一致性收尾：许可证口径统一为 Apache-2.0，发布/签名规范
  （docs/RELEASE.md）、贡献授权与第三方声明对齐。
- 首个正式签名版：固定 release key 签名并校验指纹；仓库公开。
- 从 v1.0.1 升级需备份后卸载重装再导入；此后可覆盖升级。

## v1.0.1 — 2026-12-13 (build 21, debug-signed)

- iOS 27 精修风全量 UI 重构：蓝白灰语义色、安静清透的 Liquid
  Glass 底栏（均匀折射、无色散彩虹边）、苹果式控件（胶囊按钮 /
  分段控件 / 圆勾选 / 步进器）、刻度母题（倒计时刻度尺、专注表盘）。
- 四个 tab：今天 / 计划 / 日程 / 专注；重要日并入计划；设置精简，
  玻璃质量写死最高档，不再提供切换。
- 双击底栏透镜卡顿修复（被动吸收 + 持久 Ticker 手工步进）。
- 数据可靠性：JSON 备份导出 / 导入、损坏记录隔离、删除撤销。
- 本版为调试签名（每包证书不同），换版需导出备份、卸载、重装、
  导入；项目许可证定版为 Apache License 2.0。

## v1.0.0 — 2026-12-12

- 首个正式版号：功能完善与设置重构（备份 / 关于归位），
  专注表盘与主按钮视觉修复。

## v0.3.2 — 2026-10-18（未单独发布，内容并入后续版本）

Release-integrity overhaul after beta.3/beta.3.1 failed on-device:

- Root cause found and fixed: shared_preferences_android 2.5.x
  resolves its Kotlin suspend APIs from Dart via JNI by exact JVM
  signature, but R8 renamed kotlin.coroutines.Continuation in
  release builds, so every release APK threw NoSuchMethodError on
  startup (debug builds and widget tests cannot see this). The
  scaffold now installs tool/proguard-rules.pro keeping the Kotlin
  runtime and plugin classes, and CI runs tool/verify_dex.py on
  every release APK to prove the packaged signatures are the ones
  the JNI layer looks up.
- Release workflow asserts the built APK's versionName matches the
  requested release version (beta.3.1 shipped mis-versioned as
  0.3.0+3 because a version bump never landed; the gate makes that
  impossible to repeat).
- Startup regression now boots RELEASE builds on the emulator.


## v0.3.0-beta.3（未单独发布，内容并入后续版本）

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
