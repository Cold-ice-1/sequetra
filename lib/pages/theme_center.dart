import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../perf/frame_stats.dart';
import '../shell.dart' show xushiDockItems;
import '../theme/scheme_factory.dart';
import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import '../theme/theme_store.dart';
import '../ui/controls.dart';
import '../ui/global_glass.dart';
import '../ui/glass_adapter.dart';
import '../ui/liquid_glass.dart';
import '../ui/navigation_dock.dart';
import 'days_page.dart';
import 'focus_page.dart';
import 'glass_lab_page.dart';
import 'page_widgets.dart';
import 'schedule_page.dart';
import 'study_page.dart';

/// The complete theme design center. Every control is live: changes apply
/// to the whole app instantly (including this page's real-component
/// preview), and persist through [ThemeStore].
///
/// Item inventory (mirrors the reference design center):
/// live preview · theme mode · pure black · accent colors (follow system /
/// presets / custom hex, light+dark scheme readout) · color style ·
/// dock style · tab animation · liquid glass · font family · text scaling ·
/// frame-timing measurements.
class ThemeCenterPage extends StatelessWidget {
  const ThemeCenterPage({super.key, required this.store, required this.onBack});

  final ThemeStore store;
  final VoidCallback onBack;

  ThemeSettings get s => store.settings;

  Brightness _brightness(BuildContext context) =>
      store.brightnessFor(MediaQuery.platformBrightnessOf(context));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Stack(
      children: [
        Positioned.fill(child: LiquidBackground(level: s.glassLevel)),
        Material(
          color: Colors.transparent,
          child: SafeArea(
            child: AnimatedBuilder(
              animation: store,
              builder: (context, _) {
                final brightness = _brightness(context);
                final page = ModulePage(
                  children: [
                    // Keep the preview and this finite set of settings mounted
                    // while scrolling, rather than resetting them off screen.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: onBack,
                              icon: const Icon(
                                Icons.arrow_back_ios_new,
                                size: 19,
                              ),
                              tooltip: '返回',
                            ),
                            Text('设置', style: theme.textTheme.titleMedium),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  '主题设计',
                                  style: theme.textTheme.headlineMedium,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '颜色、材质与布局，随你喜欢。',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        _LivePreview(store: store),
                        _modeSection(context, brightness),
                        _pureBlackSection(context, brightness),
                        _accentSection(context, brightness),
                        _styleSection(context, brightness),
                        _navSection(context),
                        _tabAnimSection(context),
                        _glassSection(context),
                        _fontSection(context),
                        _textScaleSection(context),
                        _perfSection(context),
                      ],
                    ),
                  ],
                );
                return Column(
                  children: [
                    Expanded(child: page),
                    // Keep write failures reachable even when the changed option
                    // is far down the list. The store owns status across visits.
                    if (store.saveStatus != ThemeSaveStatus.saved)
                      _ThemeSaveFeedback(store: store),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ preview

  // ------------------------------------------------------------ mode

  Widget _modeSection(BuildContext context, Brightness brightness) {
    final modes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];
    final labels = ['自动', '浅色', '深色'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('主题模式'),
        _GroupCard(
          children: [
            for (var i = 0; i < 3; i++)
              _OptionRow(
                label: labels[i],
                thumb: _ModeThumb(mode: modes[i]),
                selected: s.themeMode == modes[i],
                onTap: () => store.update(s.copyWith(themeMode: modes[i])),
                last: i == 2,
              ),
          ],
        ),
      ],
    );
  }

  Widget _pureBlackSection(BuildContext context, Brightness brightness) {
    final darkActive = brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('纯黑模式'),
        _GroupCard(
          children: [
            _OptionRow(
              label: '标准',
              thumb: const _ScreenThumb(
                bg: Color(0xFF17181C),
                block: Color(0xFF26272C),
                line: Color(0xFF3A3B42),
              ),
              selected: !s.pureBlack,
              enabled: darkActive,
              onTap: () => store.update(s.copyWith(pureBlack: false)),
            ),
            _OptionRow(
              label: '纯黑',
              thumb: const _ScreenThumb(
                bg: Colors.black,
                block: Color(0xFF121214),
                line: Color(0xFF26262A),
              ),
              selected: s.pureBlack,
              enabled: darkActive,
              onTap: () => store.update(s.copyWith(pureBlack: true)),
              last: true,
            ),
          ],
        ),
        if (!darkActive)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              '仅在深色外观下生效',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------ accents

  Widget _accentSection(BuildContext context, Brightness brightness) {
    final theme = Theme.of(context);
    final seed = store.seedFor(brightness);
    final lightScheme = SchemeFactory.generate(
      seedArgb: seed,
      brightness: Brightness.light,
      style: s.colorStyle,
      pureBlack: false,
    );
    final darkScheme = SchemeFactory.generate(
      seedArgb: seed,
      brightness: Brightness.dark,
      style: s.colorStyle,
      pureBlack: s.pureBlack,
    );
    final allColors = [...xushiPresetColors, ...s.customColors];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          '主题色彩',
          trailing: TextButton.icon(
            onPressed: () => _addCustomColor(context),
            icon: const Icon(Icons.add, size: 17),
            label: const Text('自定义'),
          ),
        ),
        _GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _ColorDot(
                        color: null,
                        label: '跟随系统',
                        selected: s.seedColor == null,
                        onTap: () => store.update(s.copyWith(clearSeed: true)),
                      ),
                      for (final argb in allColors)
                        _ColorDot(
                          color: Color(argb),
                          label:
                              '#${argb.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                          selected: s.seedColor == argb,
                          onTap: () =>
                              store.update(s.copyWith(seedColor: argb)),
                          onLongPress: s.customColors.contains(argb)
                              ? () {
                                  final next = [...s.customColors]
                                    ..remove(argb);
                                  store.update(
                                    s.copyWith(
                                      customColors: next,
                                      clearSeed: s.seedColor == argb,
                                    ),
                                  );
                                }
                              : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: LayoutTokens.relatedGap,
                    runSpacing: LayoutTokens.relatedGap,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _SchemeChip(label: '浅色主色', color: lightScheme.primary),
                      _SchemeChip(label: '深色主色', color: darkScheme.primary),
                      Text(
                        s.seedColor == null
                            ? '当前：跟随系统'
                            : '当前：#${seed.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (s.customColors.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 4),
                      child: Text(
                        '长按自定义颜色可删除',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _addCustomColor(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('自定义主题色'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: '十六进制颜色',
            hintText: '#4A6FA5',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              var raw = controller.text.trim();
              if (raw.startsWith('#')) raw = raw.substring(1);
              final value = int.tryParse(raw, radix: 16);
              if (value != null && raw.length == 6) {
                Navigator.pop(context, 0xFF000000 | value);
              }
            },
            child: const Text('使用'),
          ),
        ],
      ),
    );
    if (result != null) {
      final colors = {...s.customColors, result}.toList();
      store.update(s.copyWith(customColors: colors, seedColor: result));
    }
  }

  // ------------------------------------------------------------ style

  Widget _styleSection(BuildContext context, Brightness brightness) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('配色风格'),
        _GroupCard(
          children: [
            PopupMenuButton<XushiColorStyle>(
              onSelected: (style) =>
                  store.update(s.copyWith(colorStyle: style)),
              itemBuilder: (context) => [
                for (final style in XushiColorStyle.values)
                  PopupMenuItem(
                    value: style,
                    child: Row(
                      children: [
                        Expanded(child: Text(style.label)),
                        if (s.colorStyle == style)
                          Icon(
                            Icons.check,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: LayoutTokens.relatedGap,
                  runSpacing: LayoutTokens.compactGap,
                  children: [
                    Text('配色风格', style: theme.textTheme.bodyLarge),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.colorStyle.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.unfold_more,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ dock

  Widget _navSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('底栏'),
        _GroupCard(
          children: [
            _OptionRow(
              label: '悬浮',
              thumb: _DockThumb(floating: true, glass: s.glassLevel),
              selected: s.navStyle == XushiNavStyle.floating,
              onTap: () =>
                  store.update(s.copyWith(navStyle: XushiNavStyle.floating)),
            ),
            _OptionRow(
              label: '固定',
              thumb: _DockThumb(floating: false, glass: s.glassLevel),
              selected: s.navStyle == XushiNavStyle.fixed,
              onTap: () =>
                  store.update(s.copyWith(navStyle: XushiNavStyle.fixed)),
              last: true,
            ),
          ],
        ),
      ],
    );
  }

  Widget _tabAnimSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('选项卡动画'),
        _GroupCard(
          children: [
            _OptionRow(
              label: '滑动',
              thumb: const _TabAnimThumb(style: XushiTabAnimation.slide),
              selected: s.tabAnimation == XushiTabAnimation.slide,
              onTap: () => store.update(
                s.copyWith(tabAnimation: XushiTabAnimation.slide),
              ),
            ),
            _OptionRow(
              label: '淡入',
              thumb: const _TabAnimThumb(style: XushiTabAnimation.fade),
              selected: s.tabAnimation == XushiTabAnimation.fade,
              onTap: () => store.update(
                s.copyWith(tabAnimation: XushiTabAnimation.fade),
              ),
              last: true,
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ glass

  Widget _glassSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('液态玻璃'),
        _GroupCard(
          children: [
            for (var i = 0; i < XushiGlassLevel.values.length; i++)
              _OptionRow(
                label: XushiGlassLevel.values[i].label,
                thumb: _GlassThumb(level: XushiGlassLevel.values[i]),
                selected: s.glassLevel == XushiGlassLevel.values[i],
                onTap: () => store.update(
                  s.copyWith(glassLevel: XushiGlassLevel.values[i]),
                ),
                last: i == XushiGlassLevel.values.length - 1,
              ),
          ],
        ),
        const SizedBox(height: 12),
        const _GlassProofCard(),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const GlassLabPage())),
          icon: const Icon(Icons.science_outlined),
          label: const Text('打开玻璃验证页'),
        ),
        const SizedBox(height: 6),
        Text(
          '独立验证页：可滚动彩色内容 + 可拖动折射镜片 + 参数开关，'
          '用于在模拟器截图中区分真实折射与磨砂降级。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ font

  Widget _fontSection(BuildContext context) {
    final theme = Theme.of(context);
    final current = xushiFontOptions.entries
        .firstWhere(
          (e) => e.value == s.fontFamily,
          orElse: () => xushiFontOptions.entries.first,
        )
        .key;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('字体'),
        _GroupCard(
          children: [
            PopupMenuButton<String>(
              onSelected: (key) {
                final value = xushiFontOptions[key];
                store.update(
                  value == null
                      ? s.copyWith(clearFont: true)
                      : s.copyWith(fontFamily: value),
                );
              },
              itemBuilder: (context) => [
                for (final entry in xushiFontOptions.entries)
                  PopupMenuItem(
                    value: entry.key,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            style: TextStyle(fontFamily: entry.value),
                          ),
                        ),
                        if (s.fontFamily == entry.value)
                          Icon(
                            Icons.check,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Text(
                      'Aa',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontFamily: s.fontFamily,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(current, style: theme.textTheme.bodyLarge),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ text scale

  Widget _textScaleSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('文字缩放'),
        _GroupCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(LayoutTokens.cardInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SettingRow(
                    title: '自定义文字大小',
                    subtitle: '关闭时跟随系统字体大小',
                    trailing: XushiToggle(
                      value: s.textScaleEnabled,
                      onChanged: (v) =>
                          store.update(s.copyWith(textScaleEnabled: v)),
                    ),
                  ),
                  Opacity(
                    opacity: s.textScaleEnabled ? 1 : 0.4,
                    child: IgnorePointer(
                      ignoring: !s.textScaleEnabled,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Slider(
                                  value: s.textScale,
                                  min: 0.8,
                                  max: 1.4,
                                  divisions: 12,
                                  onChanged: (v) =>
                                      store.update(s.copyWith(textScale: v)),
                                ),
                              ),
                              Text(
                                '${s.textScale.toStringAsFixed(2)}×',
                                style: theme.textTheme.labelLarge,
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              '序时，让每一天都有秩序。',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize:
                                    (theme.textTheme.bodyLarge?.fontSize ??
                                        16) *
                                    (s.textScaleEnabled ? s.textScale : 1.0),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ perf

  Widget _perfSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          '开发者 · 帧耗时与玻璃诊断',
          trailing: TextButton(
            onPressed: FrameStats.instance.reset,
            child: const Text('重置统计'),
          ),
        ),
        AnimatedBuilder(
          animation: Listenable.merge([
            FrameStats.instance,
            GlassDiagnostics.instance,
            PackageGlassDiagnostics.instance,
          ]),
          builder: (context, _) {
            final f = FrameStats.instance;
            final gd = GlassDiagnostics.instance;
            final pgd = PackageGlassDiagnostics.instance;
            // The Dock is Kyant-style liquid glass: standard/ultra
            // both refract the captured page; ultra adds the full
            // lens recipe and chromatic aberration.
            final brightness = _brightness(context);
            final level = s.glassLevel;
            final dockQuality = switch (level) {
              XushiGlassLevel.none => '纯色条（无滤镜）',
              XushiGlassLevel.standard => '液态玻璃 · 真折射（弱透镜，无色散）',
              XushiGlassLevel.ultra => '液态玻璃 · Kyant 全配方（折射 + 色散）',
            };
            final hasSamples = f.sampleCount > 0;
            String ms(double v) => '${v.toStringAsFixed(2)} ms';
            String pair(double a, double b) =>
                hasSamples ? '${ms(a)} / ${ms(b)}' : '暂无样本';
            String single(double v) => hasSamples ? ms(v) : '暂无样本';
            String percentage(double v) =>
                hasSamples ? '${v.toStringAsFixed(1)}%' : '暂无样本';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PerfRow(
                  '采样帧（最近 ${f.sampleCount} 帧 / 累计 ${f.totalFrames}）',
                  '',
                ),
                _PerfRow('构建耗时 平均 / P95', pair(f.avgBuildMs, f.p95BuildMs)),
                _PerfRow('光栅耗时 平均 / P95', pair(f.avgRasterMs, f.p95RasterMs)),
                _PerfRow('单帧总耗时 P95 / P99', pair(f.p95TotalMs, f.p99TotalMs)),
                _PerfRow('最差单帧总耗时', single(f.worstTotalMs)),
                _PerfRow('超 16.7ms 帧预算占比（60Hz）', percentage(f.overBudget60)),
                _PerfRow('超 11.1ms 帧预算占比（90Hz）', percentage(f.overBudget90)),
                _PerfRow('超 8.3ms 帧预算占比（120Hz）', percentage(f.overBudget120)),
                const SizedBox(height: 6),
                _PerfRow('玻璃渲染后端', gd.backendLabel),
                _PerfRow('Package 玻璃后端', PackageGlassBackend.backendLabel),
                _PerfRow('玻璃 Shader 状态', gd.programState.name),
                _PerfRow(
                  '玻璃降级中',
                  gd.fallbackActive ? '是 — ${gd.fallbackReason ?? ''}' : '否',
                ),
                if (gd.failureReason != null)
                  _PerfRow('Shader 失败原因', gd.failureReason!),
                _PerfRow('Package Shader 程序状态', pgd.packageProgramState.name),
                _PerfRow(
                  '减透明信号',
                  'highContrast=${MediaQuery.highContrastOf(context)}, '
                      'accessibleNavigation=${MediaQuery.accessibleNavigationOf(context)}'
                      '（已强制渲染）',
                ),
                _PerfRow(
                  '生效玻璃级别与 Dock 实现',
                  '${level.label} · $dockQuality · '
                      '${brightness == Brightness.dark ? '深色' : '浅色'}',
                ),
                if (pgd.packageProgramFailureReason != null)
                  _PerfRow(
                    'Package Shader 失败原因',
                    pgd.packageProgramFailureReason!,
                  ),
                const SizedBox(height: 6),
                Text(
                  '数据来自当前正在运行的这台设备/模拟器（FrameTiming 实测）。'
                  '模拟器软件渲染的数值不代表真机，本应用不作刷新率宣称。'
                  '总耗时阈值占比不等于实际掉帧率。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ThemeSaveFeedback extends StatelessWidget {
  const _ThemeSaveFeedback({required this.store});

  final ThemeStore store;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failed = store.saveStatus == ThemeSaveStatus.failed;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: LayoutTokens.pageInset,
        vertical: LayoutTokens.compactGap,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LayoutTokens.pageContentMaxWidth,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(LayoutTokens.relatedGap),
            decoration: BoxDecoration(
              color: failed
                  ? scheme.errorContainer
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    failed ? '主题设置保存失败，当前预览尚未保存。' : '正在保存主题设置…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: failed
                          ? scheme.onErrorContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (failed)
                  TextButton(
                    onPressed: store.retrySave,
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onErrorContainer,
                      minimumSize: const Size(0, LayoutTokens.controlMinHeight),
                    ),
                    child: const Text('重试保存'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PerfRow extends StatelessWidget {
  const _PerfRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: LayoutTokens.relatedGap,
        runSpacing: LayoutTokens.compactGap,
        children: [
          Text(label, style: theme.textTheme.bodyMedium),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ preview

class _LivePreview extends StatefulWidget {
  const _LivePreview({required this.store});
  final ThemeStore store;

  @override
  State<_LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<_LivePreview> {
  int _tab = 0;
  final LayerBackdrop _previewBackdrop = LayerBackdrop();

  @override
  void dispose() {
    _previewBackdrop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = widget.store.settings;
    final pages = <Widget>[
      const DaysPage(),
      const FocusPage(),
      StudyPage(onNewTask: () {}),
      const SchedulePage(),
    ];
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        children: [
          Center(
            child: SizedBox(
              width: 300,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: ColoredBox(
                  color: scheme.surface,
                  child: LayoutBuilder(
                    builder: (context, constraints) => SizedBox(
                      height: 380,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: BackdropLayer(
                              backdrop: _previewBackdrop,
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      10,
                                      14,
                                      2,
                                    ),
                                    child: Wrap(
                                      spacing: LayoutTokens.compactGap,
                                      runSpacing: LayoutTokens.compactGap,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: scheme.primaryContainer,
                                          ),
                                        ),
                                        Text(
                                          '序时',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        Text(
                                          'SEQUETRA',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                        Icon(
                                          Icons.tune_outlined,
                                          size: 17,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: ClipRect(
                                      child: OverflowBox(
                                        alignment: Alignment.topCenter,
                                        minWidth: 360,
                                        maxWidth: 360,
                                        minHeight: 640,
                                        maxHeight: 640,
                                        child: Transform.scale(
                                          scale: constraints.maxWidth / 360,
                                          alignment: Alignment.topCenter,
                                          child: SizedBox(
                                            width: 360,
                                            height: 640,
                                            child: IgnorePointer(
                                              child: pages[_tab],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: settings.navStyle == XushiNavStyle.floating
                                ? 12
                                : 0,
                            right: settings.navStyle == XushiNavStyle.floating
                                ? 12
                                : 0,
                            bottom: settings.navStyle == XushiNavStyle.floating
                                ? 10
                                : 0,
                            child: NavigationDock(
                              items: xushiDockItems,
                              selectedIndex: _tab,
                              onSelect: (i) => setState(() => _tab = i),
                              glassLevel: settings.glassLevel,
                              backdrop: _previewBackdrop,
                              floating:
                                  settings.navStyle == XushiNavStyle.floating,
                              height:
                                  40 +
                                  MediaQuery.textScalerOf(context).scale(14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '实时外观预览 · 预览里的 Dock 是真实组件，可点按切换',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ thumbs

class _ModeThumb extends StatelessWidget {
  const _ModeThumb({required this.mode});
  final ThemeMode mode;

  @override
  Widget build(BuildContext context) {
    if (mode == ThemeMode.system) {
      return const Row(
        children: [
          Expanded(
            child: _ScreenThumb(
              bg: Color(0xFFFAF9F6),
              block: Color(0xFFF0EFEB),
              line: Color(0xFFD8D5D0),
            ),
          ),
          Expanded(
            child: _ScreenThumb(
              bg: Color(0xFF17181C),
              block: Color(0xFF26272C),
              line: Color(0xFF3A3B42),
            ),
          ),
        ],
      );
    }
    return mode == ThemeMode.light
        ? const _ScreenThumb(
            bg: Color(0xFFFAF9F6),
            block: Color(0xFFF0EFEB),
            line: Color(0xFFD8D5D0),
          )
        : const _ScreenThumb(
            bg: Color(0xFF17181C),
            block: Color(0xFF26272C),
            line: Color(0xFF3A3B42),
          );
  }
}

class _ScreenThumb extends StatelessWidget {
  const _ScreenThumb({
    required this.bg,
    required this.block,
    required this.line,
  });

  final Color bg;
  final Color block;
  final Color line;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      color: bg,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 26, height: 6, color: line),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: block,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Container(width: 40, height: 5, color: line),
        ],
      ),
    );
  }
}

class _DockThumb extends StatelessWidget {
  const _DockThumb({required this.floating, required this.glass});
  final bool floating;
  final XushiGlassLevel glass;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 64,
      color: scheme.surface,
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: floating
            ? const EdgeInsets.fromLTRB(10, 0, 10, 8)
            : EdgeInsets.zero,
        child: IgnorePointer(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: 300,
              child: NavigationDock(
                items: xushiDockItems,
                selectedIndex: 0,
                onSelect: (_) {},
                glassLevel: glass,
                floating: floating,
                height: 40 + MediaQuery.textScalerOf(context).scale(14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabAnimThumb extends StatefulWidget {
  const _TabAnimThumb({required this.style});
  final XushiTabAnimation style;

  @override
  State<_TabAnimThumb> createState() => _TabAnimThumbState();
}

class _TabAnimThumbState extends State<_TabAnimThumb> {
  bool _alt = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => setState(() => _alt = !_alt),
      child: Container(
        height: 64,
        color: scheme.surface,
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: MotionTokens.tabSlide,
          transitionBuilder: (child, animation) {
            if (widget.style == XushiTabAnimation.fade) {
              return FadeTransition(opacity: animation, child: child);
            }
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.25, 0),
                end: Offset.zero,
              ).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: Container(
            key: ValueKey(_alt),
            width: 74,
            height: 34,
            decoration: BoxDecoration(
              color: _alt ? scheme.tertiaryContainer : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(
              _alt ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              size: 17,
              color: scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassThumb extends StatelessWidget {
  const _GlassThumb({required this.level});
  final XushiGlassLevel level;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF7FA8D9),
                  Color(0xFFE3B7A0),
                  Color(0xFF9CC5A5),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Center(
            child: LiquidGlassSurface(
              level: level,
              borderRadius: BorderRadius.circular(14),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Icon(Icons.diamond_outlined, size: 18),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final Color? color; // null = follow system
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            gradient: color == null
                ? LinearGradient(colors: [scheme.primary, scheme.tertiary])
                : null,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2.2 : 0.8,
            ),
          ),
          child: color == null
              ? Icon(
                  Icons.wallpaper_outlined,
                  size: 20,
                  color: scheme.onPrimary,
                )
              : (selected
                    ? const Icon(Icons.check, size: 19, color: Colors.white)
                    : null),
          // label kept for accessibility / future caption use
        ),
      ),
    );
  }
}

class _SchemeChip extends StatelessWidget {
  const _SchemeChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// One grouped settings card (beta.3 layout system): a single rounded
/// surface per section, compact rows inside — the information density
/// of the reference settings design, without a card per option.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(LayoutTokens.cardRadius),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// A compact option row: schematic thumbnail, label, check when
/// selected. Shared by mode / pure-black / dock / tab-animation /
/// glass sections.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.thumb,
    required this.selected,
    required this.onTap,
    this.enabled = true,
    this.last = false,
  });

  final String label;
  final Widget thumb;
  final bool selected;
  final VoidCallback onTap;
  final bool enabled;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: LayoutTokens.cardInset,
                vertical: LayoutTokens.compactGap,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: SizedBox(
                            width: 56,
                            height: 40,
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width: 84,
                                height: 64,
                                child: thumb,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: LayoutTokens.relatedGap),
                      Expanded(
                        child: Text(label, style: theme.textTheme.bodyLarge),
                      ),
                      if (selected)
                        Icon(Icons.check, size: 21, color: scheme.primary),
                    ],
                  ),
                  if (!last)
                    Padding(
                      padding: const EdgeInsets.only(left: 70, top: 9),
                      child: Hairline(),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass proof surface: a vivid, textured backdrop with a standard and
/// an ultra glass pill over it — the ultra pill is draggable, so the
/// refraction (or a recorded fallback) is directly visible instead of
/// a matter of faith. Static pages with flat backgrounds are exactly
/// where glass goes invisible; this card exists to make it checkable.
class _GlassProofCard extends StatefulWidget {
  const _GlassProofCard();

  @override
  State<_GlassProofCard> createState() => _GlassProofCardState();
}

class _GlassProofCardState extends State<_GlassProofCard> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 148,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxDx = (constraints.maxWidth - 16 - 118 - 16).clamp(
                  0.0,
                  190.0,
                );
                final dx = _dx.clamp(0.0, maxDx);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF2B6CDE),
                            Color(0xFF18B7B0),
                            Color(0xFFF2A93B),
                            Color(0xFFE5484D),
                          ],
                        ),
                      ),
                    ),
                    const IgnorePointer(
                      child: CustomPaint(painter: _GlassProofTexture()),
                    ),
                    Positioned(
                      left: 16,
                      top: 12,
                      child: Text(
                        '序时 SEQUETRA · 折射对比',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      bottom: 12,
                      child: Text(
                        '纹理背景上的玻璃才看得出折射',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const Positioned(
                      right: 16,
                      top: 52,
                      child: LiquidGlassSurface(
                        level: XushiGlassLevel.standard,
                        borderRadius: BorderRadius.all(Radius.circular(20)),
                        child: SizedBox(
                          width: 118,
                          height: 46,
                          child: Center(
                            child: Text(
                              '标准',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16 + dx,
                      top: 52,
                      child: GestureDetector(
                        onPanUpdate: (d) => setState(() {
                          _dx = (_dx.clamp(0.0, maxDx) + d.delta.dx).clamp(
                            0.0,
                            maxDx,
                          );
                        }),
                        child: const LiquidGlassSurface(
                          level: XushiGlassLevel.ultra,
                          borderRadius: BorderRadius.all(Radius.circular(20)),
                          child: SizedBox(
                            width: 118,
                            height: 46,
                            child: Center(
                              child: Text(
                                '极致 · 可拖动',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '把「极致」切换到上方选项后，拖动左侧药丸对比边缘折射；无效果时请看下方开发者区的降级原因。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Fine diagonal markers make displacement observable without obscuring the
/// card's labels. This is a static vector layer, not another backdrop filter.
class _GlassProofTexture extends CustomPainter {
  const _GlassProofTexture();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 44, size.width, 60));
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..strokeWidth = 1.2;
    final highlight = Paint()
      ..color = Colors.white.withValues(alpha: 0.38)
      ..strokeWidth = 1.5;
    for (var x = -48.0; x < size.width + 24; x += 24) {
      canvas.drawLine(Offset(x + 3, 44), Offset(x + 39, 104), shadow);
      canvas.drawLine(Offset(x, 44), Offset(x + 36, 104), highlight);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassProofTexture oldDelegate) => false;
}
