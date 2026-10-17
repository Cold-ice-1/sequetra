import 'package:flutter/material.dart';

import '../motion/motion.dart';
import '../perf/frame_stats.dart';
import '../shell.dart' show xushiDockItems;
import '../theme/scheme_factory.dart';
import '../theme/theme_settings.dart';
import '../theme/theme_store.dart';
import '../ui/controls.dart';
import '../ui/liquid_glass.dart';
import '../ui/navigation_dock.dart';
import 'demo_pages.dart';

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
  const ThemeCenterPage({
    super.key,
    required this.store,
    required this.onBack,
  });

  final ThemeStore store;
  final VoidCallback onBack;

  ThemeSettings get s => store.settings;

  Brightness _brightness(BuildContext context) =>
      store.brightnessFor(MediaQuery.platformBrightnessOf(context));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: SafeArea(
        child: AnimatedBuilder(
          animation: store,
          builder: (context, _) {
            final brightness = _brightness(context);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 48),
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back_ios_new, size: 19),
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
                      Text('主题设计', style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 6),
                      Text('颜色、材质与布局，随你喜欢。',
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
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
                const SizedBox(height: 28),
                Text(
                  '本应用为独立实现：交互原理与参数取自对 FlClash v0.9.1（GPL-3.0）的源码研究，'
                  '代码与 Shader 均为原创，未复制其代码、Shader 源码与品牌资产。',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            );
          },
        ),
      ),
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
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              Expanded(
                child: OptionCard(
                  selected: s.themeMode == modes[i],
                  onTap: () =>
                      store.update(s.copyWith(themeMode: modes[i])),
                  label: labels[i],
                  thumb: _ModeThumb(mode: modes[i]),
                ),
              ),
              if (i < 2) const SizedBox(width: 10),
            ],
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
        Row(
          children: [
            Expanded(
              child: OptionCard(
                selected: !s.pureBlack,
                enabled: darkActive,
                onTap: () => store.update(s.copyWith(pureBlack: false)),
                label: '标准深色',
                thumb: const _ScreenThumb(
                  bg: Color(0xFF17181C),
                  block: Color(0xFF26272C),
                  line: Color(0xFF3A3B42),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OptionCard(
                selected: s.pureBlack,
                enabled: darkActive,
                onTap: () => store.update(s.copyWith(pureBlack: true)),
                label: 'OLED 纯黑',
                thumb: const _ScreenThumb(
                  bg: Colors.black,
                  block: Color(0xFF121214),
                  line: Color(0xFF26262A),
                ),
              ),
            ),
          ],
        ),
        if (!darkActive)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text('仅在深色外观下生效',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
        SectionTitle('主题配色',
            trailing: TextButton.icon(
              onPressed: () => _addCustomColor(context),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('自定义'),
            )),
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
                label: '#${argb.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                selected: s.seedColor == argb,
                onTap: () => store.update(s.copyWith(seedColor: argb)),
                onLongPress: s.customColors.contains(argb)
                    ? () {
                        final next = [...s.customColors]..remove(argb);
                        store.update(s.copyWith(
                          customColors: next,
                          clearSeed: s.seedColor == argb,
                        ));
                      }
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _SchemeChip(label: '浅色主色', color: lightScheme.primary),
            const SizedBox(width: 10),
            _SchemeChip(label: '深色主色', color: darkScheme.primary),
            const Spacer(),
            Text(
              s.seedColor == null
                  ? '当前：跟随系统'
                  : '当前：#${seed.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        if (s.customColors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text('长按自定义颜色可删除',
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant)),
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
    final seed = store.seedFor(brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('颜色风格'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            for (final style in XushiColorStyle.values)
              OptionCard(
                selected: s.colorStyle == style,
                onTap: () => store.update(s.copyWith(colorStyle: style)),
                label: style.label,
                thumb: _SwatchStrip(
                  scheme: SchemeFactory.generate(
                    seedArgb: seed,
                    brightness: brightness,
                    style: style,
                    pureBlack: false,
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
        const SectionTitle('底栏样式'),
        Row(
          children: [
            Expanded(
              child: OptionCard(
                selected: s.navStyle == XushiNavStyle.floating,
                onTap: () =>
                    store.update(s.copyWith(navStyle: XushiNavStyle.floating)),
                label: '悬浮',
                thumb: _DockThumb(floating: true, glass: s.glassLevel),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OptionCard(
                selected: s.navStyle == XushiNavStyle.fixed,
                onTap: () =>
                    store.update(s.copyWith(navStyle: XushiNavStyle.fixed)),
                label: '固定',
                thumb: _DockThumb(floating: false, glass: s.glassLevel),
              ),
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
        Row(
          children: [
            Expanded(
              child: OptionCard(
                selected: s.tabAnimation == XushiTabAnimation.slide,
                onTap: () => store
                    .update(s.copyWith(tabAnimation: XushiTabAnimation.slide)),
                label: '自然滑动',
                thumb: const _TabAnimThumb(style: XushiTabAnimation.slide),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OptionCard(
                selected: s.tabAnimation == XushiTabAnimation.fade,
                onTap: () => store
                    .update(s.copyWith(tabAnimation: XushiTabAnimation.fade)),
                label: '柔和淡入',
                thumb: const _TabAnimThumb(style: XushiTabAnimation.fade),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ glass

  Widget _glassSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Liquid Glass'),
        Row(
          children: [
            for (final level in XushiGlassLevel.values) ...[
              Expanded(
                child: OptionCard(
                  selected: s.glassLevel == level,
                  onTap: () => store.update(s.copyWith(glassLevel: level)),
                  label: level.label,
                  thumb: _GlassThumb(level: level),
                ),
              ),
              if (level != XushiGlassLevel.ultra) const SizedBox(width: 10),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 4),
          child: Text('应用于悬浮底栏等玻璃表面；Ultra 使用原创折射 Shader，加载失败自动降级为标准。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ font

  Widget _fontSection(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('字体'),
        for (final entry in xushiFontOptions.entries)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => store.update(entry.value == null
                ? s.copyWith(clearFont: true)
                : s.copyWith(fontFamily: entry.value)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    s.fontFamily == entry.value
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: s.fontFamily == entry.value
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(entry.key, style: theme.textTheme.bodyLarge)),
                  Text('序时 Xushi 09:30',
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontFamily: entry.value)),
                ],
              ),
            ),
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
        SettingRow(
          title: '自定义文字大小',
          subtitle: '关闭时跟随系统字体大小',
          trailing: XushiToggle(
            value: s.textScaleEnabled,
            onChanged: (v) => store.update(s.copyWith(textScaleEnabled: v)),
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
                    SizedBox(
                      width: 44,
                      child: Text('${s.textScale.toStringAsFixed(2)}×',
                          style: theme.textTheme.labelLarge),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '序时，让每一天都有秩序。',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontSize:
                          (theme.textTheme.bodyLarge?.fontSize ?? 16) *
                              (s.textScaleEnabled ? s.textScale : 1.0),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
        SectionTitle('帧耗时（实测）',
            trailing: TextButton(
              onPressed: FrameStats.instance.reset,
              child: const Text('重置统计'),
            )),
        AnimatedBuilder(
          animation:
              Listenable.merge([FrameStats.instance, GlassDiagnostics.instance]),
          builder: (context, _) {
            final f = FrameStats.instance;
            final gd = GlassDiagnostics.instance;
            String ms(double v) => '${v.toStringAsFixed(2)} ms';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PerfRow('采样帧（最近 ${f.sampleCount} 帧 / 累计 ${f.totalFrames}）', ''),
                _PerfRow('构建耗时 平均 / P95', '${ms(f.avgBuildMs)} / ${ms(f.p95BuildMs)}'),
                _PerfRow('光栅耗时 平均 / P95', '${ms(f.avgRasterMs)} / ${ms(f.p95RasterMs)}'),
                _PerfRow('最差单帧总耗时', ms(f.worstTotalMs)),
                _PerfRow('超 16.7ms 帧预算占比（60Hz）',
                    '${f.overBudget60.toStringAsFixed(1)}%'),
                _PerfRow('超 8.3ms 帧预算占比（120Hz）',
                    '${f.overBudget120.toStringAsFixed(1)}%'),
                const SizedBox(height: 6),
                _PerfRow('玻璃 Shader 状态', gd.programState.name),
                _PerfRow('玻璃降级中',
                    gd.fallbackActive ? '是 — ${gd.fallbackReason ?? ''}' : '否'),
                if (gd.failureReason != null)
                  _PerfRow('Shader 失败原因', gd.failureReason!),
                const SizedBox(height: 6),
                Text(
                  '数据来自当前正在运行的这台设备/模拟器（FrameTiming 实测）。'
                  '模拟器软件渲染的数值不代表真机，本应用不作刷新率宣称。',
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            );
          },
        ),
      ],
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
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          Text(value,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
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
                  child: SizedBox(
                    height: 380,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: scheme.primaryContainer,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text('序时',
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600)),
                              const SizedBox(width: 7),
                              Text('SEQUETRA',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant)),
                              const Spacer(),
                              Icon(Icons.tune_outlined,
                                  size: 17, color: scheme.onSurfaceVariant),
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
                                scale: 300 / 360,
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: 360,
                                  height: 640,
                                  child: IgnorePointer(child: pages[_tab]),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: settings.navStyle == XushiNavStyle.floating
                              ? const EdgeInsets.fromLTRB(12, 4, 12, 10)
                              : EdgeInsets.zero,
                          child: NavigationDock(
                            items: xushiDockItems,
                            selectedIndex: _tab,
                            onSelect: (i) => setState(() => _tab = i),
                            glassLevel: settings.glassLevel,
                            floating:
                                settings.navStyle == XushiNavStyle.floating,
                            height: 52,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('实时外观预览 · 预览里的 Dock 是真实组件，可点按切换',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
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
                  line: Color(0xFFD8D5D0))),
          Expanded(
              child: _ScreenThumb(
                  bg: Color(0xFF17181C),
                  block: Color(0xFF26272C),
                  line: Color(0xFF3A3B42))),
        ],
      );
    }
    return mode == ThemeMode.light
        ? const _ScreenThumb(
            bg: Color(0xFFFAF9F6),
            block: Color(0xFFF0EFEB),
            line: Color(0xFFD8D5D0))
        : const _ScreenThumb(
            bg: Color(0xFF17181C),
            block: Color(0xFF26272C),
            line: Color(0xFF3A3B42));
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

class _SwatchStrip extends StatelessWidget {
  const _SwatchStrip({required this.scheme});
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final colors = [
      scheme.primary,
      scheme.primaryContainer,
      scheme.secondary,
      scheme.tertiary,
    ];
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          for (final c in colors)
            Expanded(
              child: Container(
                color: c,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
              ),
            ),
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
          child: NavigationDock(
            items: xushiDockItems,
            selectedIndex: 0,
            onSelect: (_) {},
            glassLevel: glass,
            floating: floating,
            height: 34,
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
                colors: [Color(0xFF7FA8D9), Color(0xFFE3B7A0), Color(0xFF9CC5A5)],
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
    return GestureDetector(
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
            ? Icon(Icons.wallpaper_outlined, size: 20, color: scheme.onPrimary)
            : (selected
                ? const Icon(Icons.check, size: 19, color: Colors.white)
                : null),
        // label kept for accessibility / future caption use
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
