import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';
import '../theme/theme_settings.dart';
import '../ui/glass_adapter.dart';
import '../ui/liquid_glass.dart';

/// Standalone verification page for the package glass (opened from the
/// theme center's glass section).
///
/// What it proves, in one screenshot: a scrollable, high-frequency colour
/// backdrop passes under a draggable refractive lens. Real refraction bends
/// the content under the lens and the bend follows the drag; the
/// "refraction off" switch turns the same lens into a frosted blur so the
/// two are comparable side by side instead of claimed.
///
/// Honest limits, shown on the page itself: the package refracts only on
/// Impeller (`ImageFilter.shader`); elsewhere it degrades to blur + tint.
/// The emulator runs swiftshader software rendering, so its pixels are not
/// proof of true-GPU behaviour — confirm on a real device.
class GlassLabPage extends StatefulWidget {
  const GlassLabPage({super.key});

  @override
  State<GlassLabPage> createState() => _GlassLabPageState();
}

class _GlassLabPageState extends State<GlassLabPage> {
  static const _lensSize = Size(200, 120);

  Offset _lensOffset = const Offset(24, 48);
  bool _refractionOn = true;
  double _refractionAmount = GlassTokens.dockRefractionAmount;
  double _refractionHeight = GlassTokens.dockRefractionHeight;
  double _chromatic = 2.0;
  double _depthEffect = 1;
  double _blurSigma = 2;

  // Own Dock shader knobs (spec section A): they drive the live
  // lens preview below (fix record C) — every slider feeds the
  // preview's shader through XushiDockUniformOverrides, and the
  // proof card shows the slider values, not the fixed table.
  // The Dock itself never takes overrides; it always renders the
  // table recipe.
  double _dockRefraction = GlassTokens.dockLensRefraction;
  double _dockDispersion = GlassTokens.dockLensDispersion;
  double _dockBevel = GlassTokens.dockLensBevel;
  double _dockHaze = GlassTokens.dockHaze;
  double _dockHazeBlur = GlassTokens.dockHazeBlur;
  double _dockSaturation = GlassTokens.dockLensSaturation;
  double _dockRim = GlassTokens.dockLensRimLight;
  double _dockBrightness = 1.0;
  double _dockContrast = GlassTokens.dockLensContrast;
  double _dockHairline = GlassTokens.dockLensHairline;
  double _dockGlow = GlassTokens.dockGlowPeak;
  double _dockJelly = GlassTokens.dockJellyMaxStretch;
  bool _dockLensBend = true;

  XushiGlassOptics get _optics => _refractionOn
      ? XushiGlassOptics(
          refractionHeight: _refractionHeight,
          refractionAmount: _refractionAmount,
          depthEffect: _depthEffect,
          chromatic: _chromatic,
          blurSigma: _blurSigma,
        )
      : XushiGlassOptics(
          refractionHeight: 0,
          refractionAmount: 0,
          depthEffect: 0,
          chromatic: 0,
          blurSigma: _blurSigma,
        );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dockTable =
        DockGlassUniformTable.forBrightness(scheme.brightness, scheme);
    // Report the lens switch for the package-glass diagnostics: the
    // lens path is shader only while refraction is switched on and the
    // program probe has succeeded.
    PackageGlassDiagnostics.instance.labLensRefractionOn = _refractionOn;
    return Scaffold(
      appBar: AppBar(title: const Text('玻璃验证')),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(builder: (context, constraints) {
              final maxDx =
                  (constraints.maxWidth - _lensSize.width).clamp(0.0, 1e6);
              final maxDy =
                  (constraints.maxHeight - _lensSize.height).clamp(0.0, 1e6);
              final lensOffset = Offset(
                _lensOffset.dx.clamp(0.0, maxDx),
                _lensOffset.dy.clamp(0.0, maxDy),
              );
              return Stack(
                fit: StackFit.expand,
                children: [
                  ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: 24,
                    itemBuilder: (context, i) => _LabTile(index: i),
                  ),
                  Positioned(
                    left: lensOffset.dx,
                    top: lensOffset.dy,
                    child: GestureDetector(
                      // Horizontal drags only in the automated tour: a
                      // vertical drag would also scroll the list under
                      // the lens and fight the lens gesture.
                      onPanUpdate: (d) => setState(() {
                        _lensOffset = Offset(
                          (_lensOffset.dx + d.delta.dx).clamp(0.0, maxDx),
                          (_lensOffset.dy + d.delta.dy).clamp(0.0, maxDy),
                        );
                      }),
                      child: XushiGlassSurface(
                        key: const ValueKey('glass-lab-lens'),
                        level: XushiGlassLevel.ultra,
                        cornerRadius: 24,
                        optics: _optics,
                        child: SizedBox(
                          width: _lensSize.width,
                          height: _lensSize.height,
                          child: Center(
                            child: Text(
                              '折射镜片 · 可拖动',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: XushiGlassSurface(
                      key: const ValueKey('glass-lab-standard-pill'),
                      level: XushiGlassLevel.standard,
                      cornerRadius: 20,
                      child: SizedBox(
                        width: 150,
                        height: 48,
                        child: Center(
                          child: Text(
                            '标准 · 磨砂',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
          const Divider(height: 1),
          SizedBox(
            height: 320,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    key: const ValueKey('glass-lab-refraction-switch'),
                    title: const Text('真实折射'),
                    subtitle: const Text('关闭后为磨砂对比（无折射，只模糊）'),
                    value: _refractionOn,
                    onChanged: (v) => setState(() => _refractionOn = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-refraction-slider'),
                    label: '折射量',
                    value: _refractionAmount,
                    min: -60,
                    max: 0,
                    divisions: 12,
                    onChanged: (v) =>
                        setState(() => _refractionAmount = v),
                  ),
                  // Max 48: the Dock-strength default is 44 and the
                  // slider range must contain it (a value above max
                  // trips a Slider assertion). Step stays 2.
                  _LabSlider(
                    key: const ValueKey('glass-lab-height-slider'),
                    label: '折射高度',
                    value: _refractionHeight,
                    min: 0,
                    max: 48,
                    divisions: 24,
                    onChanged: (v) =>
                        setState(() => _refractionHeight = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-chromatic-slider'),
                    label: '色散',
                    value: _chromatic,
                    min: 0,
                    max: 4,
                    divisions: 16,
                    onChanged: (v) => setState(() => _chromatic = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-depth-slider'),
                    label: '深度',
                    value: _depthEffect,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    onChanged: (v) => setState(() => _depthEffect = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-blur-slider'),
                    label: '背景模糊',
                    value: _blurSigma,
                    min: 0,
                    max: 12,
                    divisions: 12,
                    onChanged: (v) => setState(() => _blurSigma = v),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '后端：${PackageGlassBackend.backendLabel}',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '减透明信号：highContrast=${MediaQuery.highContrastOf(context)}，'
                    'accessibleNavigation=${MediaQuery.accessibleNavigationOf(context)}。'
                    '任一为 true 时，旧版玻璃会被整面切为不透明；本页已按所选级别强制渲染。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ListenableBuilder(
                    listenable: PackageGlassDiagnostics.instance,
                    builder: (context, _) {
                      final pgd = PackageGlassDiagnostics.instance;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '包 Shader 程序：${pgd.packageProgramState.name}'
                            '${pgd.packageProgramFailureReason == null ? '' : '，失败：${pgd.packageProgramFailureReason}'}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '镜片路径：${pgd.labLensPath.label} · '
                            '标准 pill 路径：${pgd.labPillPath.label} · '
                            'Dock：自有实现（standard = whole-frost / ultra = 自有 shader + 透镜内弯曲 / none = 纯色条）',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '判断方法：拖动镜片，镜片下的色块与文字边缘弯曲并跟随移动 = '
                    '真实折射；只变模糊不变形 = 降级磨砂。模拟器为软件渲染 '
                    '（swiftshader），与真机 GPU 可能有差异，请在真机确认。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('自有 Dock Shader（实验）',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '以下滑块实时驱动下方的透镜预览（自有 shader，lift=1）：'
                    '透镜 refraction / dispersion / bevel / haze / 饱和度 / '
                    'rim / brightness / contrast / hairline / glow / jelly。'
                    '改动立即在预览上可见；程序未加载或无 shader filter 时'
                    '只磨砂、不弯曲。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-refraction-slider'),
                    label: '透镜折射',
                    value: _dockRefraction,
                    min: -10,
                    max: 0,
                    divisions: 20,
                    onChanged: (v) =>
                        setState(() => _dockRefraction = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-dispersion-slider'),
                    label: '透镜色散',
                    value: _dockDispersion,
                    min: 0,
                    max: 10,
                    divisions: 20,
                    onChanged: (v) =>
                        setState(() => _dockDispersion = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-bevel-slider'),
                    label: '透镜 bevel',
                    value: _dockBevel,
                    min: 0,
                    max: 20,
                    divisions: 20,
                    onChanged: (v) => setState(() => _dockBevel = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-haze-slider'),
                    label: 'haze',
                    value: _dockHaze,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    onChanged: (v) => setState(() => _dockHaze = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-haze-blur-slider'),
                    label: 'haze 模糊',
                    value: _dockHazeBlur,
                    min: 0,
                    max: 24,
                    divisions: 12,
                    onChanged: (v) =>
                        setState(() => _dockHazeBlur = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-saturation-slider'),
                    label: '饱和度',
                    value: _dockSaturation,
                    min: 0,
                    max: 3,
                    divisions: 12,
                    onChanged: (v) =>
                        setState(() => _dockSaturation = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-rim-slider'),
                    label: 'rim',
                    value: _dockRim,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    onChanged: (v) => setState(() => _dockRim = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-brightness-slider'),
                    label: '亮度',
                    value: _dockBrightness,
                    min: 0.5,
                    max: 2,
                    divisions: 15,
                    onChanged: (v) =>
                        setState(() => _dockBrightness = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-contrast-slider'),
                    label: '对比度',
                    value: _dockContrast,
                    min: -1,
                    max: 1,
                    divisions: 20,
                    onChanged: (v) =>
                        setState(() => _dockContrast = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-hairline-slider'),
                    label: 'hairline',
                    value: _dockHairline,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    onChanged: (v) =>
                        setState(() => _dockHairline = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-glow-slider'),
                    label: '辉光峰值',
                    value: _dockGlow,
                    min: 0,
                    max: 0.2,
                    divisions: 10,
                    onChanged: (v) => setState(() => _dockGlow = v),
                  ),
                  _LabSlider(
                    key: const ValueKey('glass-lab-dock-jelly-slider'),
                    label: 'jelly 上限',
                    value: _dockJelly,
                    min: 0,
                    max: 0.3,
                    divisions: 12,
                    onChanged: (v) => setState(() => _dockJelly = v),
                  ),
                  SwitchListTile(
                    key: const ValueKey('glass-lab-dock-bend-switch'),
                    title: const Text('透镜内弯曲（Ultra）'),
                    subtitle: const Text('关闭后只裁剪、不弯曲（Standard 行为）'),
                    value: _dockLensBend,
                    onChanged: (v) => setState(() => _dockLensBend = v),
                  ),
                  const SizedBox(height: 8),
                  Text('自有透镜实时预览（滑块驱动）',
                      style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 120,
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: _DockPreviewBackdrop(),
                        ),
                        Center(
                          child: SizedBox(
                            key: const ValueKey('glass-lab-dock-preview'),
                            // Jelly is a geometry stretch, not a shader
                            // value: the slider stretches the preview
                            // lens width by (1 + jelly), showing the
                            // stretch上限 the Dock applies at speed.
                            width: 200 * (1 + _dockJelly),
                            height: 96,
                            child: XushiDockGlassFilter(
                              level: XushiGlassLevel.ultra,
                              table: dockTable,
                              lift: 1,
                              glowX: 0.5,
                              // The filter multiplies glowStrength by
                              // the peak (0.06); the slider IS the
                              // peak, so divide it back out.
                              glowStrength: _dockGlow /
                                  GlassTokens.dockGlowPeak,
                              overrides: XushiDockUniformOverrides(
                                refraction: _dockRefraction,
                                dispersion: _dockDispersion,
                                bevel: _dockBevel,
                                haze: _dockHaze,
                                hazeBlur: _dockHazeBlur,
                                saturation: _dockSaturation,
                                rim: _dockRim,
                                brightness: _dockBrightness,
                                contrast: _dockContrast,
                                hairline: _dockHairline,
                              ),
                              child: Center(
                                child: Text(
                                  '透镜预览 · 滑块驱动',
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'jelly 滑块拉伸预览透镜宽度（模拟速度拉伸上限）；'
                    '程序未加载或无 shader filter 时预览只磨砂、不弯曲。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<XushiDockGlassProgramState>(
                    valueListenable: XushiDockGlassProgram.state,
                    builder: (context, dockState, _) {
                      final table =
                          DockGlassUniformTable.forBrightness(
                              scheme.brightness, scheme);
                      final bending = dockState ==
                              XushiDockGlassProgramState.ready &&
                          XushiDockGlassProgram.dockProgram != null &&
                          !XushiDockGlassProgram.usageFailed;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '自有 Shader 程序：${dockState.name}'
                            '${XushiDockGlassProgram.failureReason == null ? '' : '，失败：${XushiDockGlassProgram.failureReason}'}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '渲染引擎：${PackageGlassBackend.backendLabel} · '
                            'uniform 表：${table.brightness.name} · '
                            // Slider values actually fed to the live
                            // preview above (fix record C) — not the
                            // fixed table values.
                            '折射 ${_dockRefraction.toStringAsFixed(1)} / '
                            '色散 ${_dockDispersion.toStringAsFixed(1)} / '
                            'bevel ${_dockBevel.toStringAsFixed(1)} / '
                            'haze ${_dockHaze.toStringAsFixed(2)} / '
                            '饱和度 ${_dockSaturation.toStringAsFixed(2)} / '
                            'rim ${_dockRim.toStringAsFixed(2)} / '
                            '亮度 ${_dockBrightness.toStringAsFixed(2)} / '
                            '对比度 ${_dockContrast.toStringAsFixed(2)} / '
                            'hairline ${_dockHairline.toStringAsFixed(2)} / '
                            '辉光 ${_dockGlow.toStringAsFixed(2)} / '
                            'jelly ${_dockJelly.toStringAsFixed(2)} · '
                            '${bending ? '在弯曲' : '只磨砂（未加载/无 shader filter）'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('透镜内副本最小验证（ImageFiltered）',
                      style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _DockLensVerifyCell(
                          key: const ValueKey(
                              'glass-lab-lens-content-bent'),
                          label: _dockLensBend ? '弯曲副本' : '裁剪副本',
                          bend: _dockLensBend,
                          lift: 1,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: _DockLensVerifyCell(
                          key: ValueKey('glass-lab-lens-content-clipped'),
                          label: 'Standard 对照',
                          bend: false,
                          lift: 1,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One high-frequency colour tile: saturated gradient, hard colour edges
/// and mixed-colour text, so a refractive lens visibly bends something
/// wherever it sits. The tiles scroll under the fixed lens.
class _LabTile extends StatelessWidget {
  const _LabTile({required this.index});

  final int index;

  static const _palettes = [
    [Color(0xFF2B6CDE), Color(0xFF18B7B0)],
    [Color(0xFFF2A93B), Color(0xFFE5484D)],
    [Color(0xFF7A68B0), Color(0xFF2F7FC4)],
    [Color(0xFF3E8E7E), Color(0xFFB3546E)],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = _palettes[index % _palettes.length];
    final label = '折射对照 ${index + 1}';
    return Container(
      height: 72,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(right: 8),
              color: i.isEven ? Colors.white : Colors.black,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label · ABCDEFG 1234567 折射弯曲对照',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _LabSlider extends StatelessWidget {
  const _LabSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 76,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            value.toStringAsFixed(1),
            style: theme.textTheme.labelLarge,
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}

/// High-frequency colour backdrop for the live Dock-lens preview:
/// saturated gradient, hard colour edges and mixed-colour text, so
/// the preview lens visibly bends something wherever it sits.
class _DockPreviewBackdrop extends StatelessWidget {
  const _DockPreviewBackdrop();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF2B6CDE), Color(0xFF18B7B0)],
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(right: 8),
              color: i.isEven ? Colors.white : Colors.black,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '透镜预览对照 · ABCDEFG 1234567 折射弯曲对照',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimal ImageFiltered verification cell (spec §C.4): one icon
/// copy through the lens-content shader (bent) next to the plain
/// clipped copy (standard对照). If the shader is unavailable the
/// bent cell degrades to the clipped copy — never a crash, never an
/// opaque bar.
class _DockLensVerifyCell extends StatelessWidget {
  const _DockLensVerifyCell({
    super.key,
    required this.label,
    required this.bend,
    required this.lift,
  });

  final String label;
  final bool bend;
  final double lift;

  @override
  Widget build(BuildContext context) {
    final copy = Container(
      height: 64,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(28),
      ),
      child: const Center(
        child: Icon(Icons.calendar_month, size: 28, color: Colors.white),
      ),
    );
    final child = bend
        ? XushiDockLensContentFilter(lift: lift, child: copy)
        : ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: copy,
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        const SizedBox(height: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
