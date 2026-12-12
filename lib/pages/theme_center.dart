import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/backup.dart';
import '../data/services.dart';
import '../perf/frame_stats.dart';
import '../theme/design_tokens.dart';
import '../theme/scheme_factory.dart';
import '../theme/theme_settings.dart';
import '../theme/theme_store.dart';
import '../ui/controls.dart';
import '../ui/global_glass.dart';
import '../ui/glass_adapter.dart';
import '../ui/liquid_glass.dart';
import '../ui/navigation_dock.dart';
import 'glass_lab_page.dart';
import 'page_widgets.dart';

/// Settings, iOS grouped-list paradigm: inset groups on the grouped
/// background, hairline separators aligned to the row title, and rows
/// of icon + title + current value + chevron. Detail controls
/// (segmented appearance / glass quality, accent palette, text scale,
/// diagnostics) expand in place inside their group.
///
/// Inventory: appearance (follow system / light / dark, pure black,
/// blue accent palette, colour style, dock, tab animation, font, text
/// scale) with a live preview sample · liquid-glass quality + proof +
/// glass-lab entry · plaintext JSON backup export/import + pre-import
/// snapshot restore + data health · notifications (honestly not
/// enabled: no notification plugin is bundled) · about (version
/// 1.0.0+20, licences) · developer frame/glass diagnostics.
class ThemeCenterPage extends StatefulWidget {
  const ThemeCenterPage({super.key, required this.store, required this.onBack});

  final ThemeStore store;
  final VoidCallback onBack;

  @override
  State<ThemeCenterPage> createState() => _ThemeCenterPageState();
}

class _ThemeCenterPageState extends State<ThemeCenterPage> {
  final Set<String> _expanded = {};
  DateTime? _snapshotAt;
  bool _snapshotChecked = false;

  ThemeStore get store => widget.store;
  ThemeSettings get s => store.settings;

  @override
  void initState() {
    super.initState();
    _refreshSnapshot();
  }

  Future<void> _refreshSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final snapshotAt = SequetraBackup.snapshotCreatedAt(prefs);
    // The prefs future can complete during a build phase; defer the
    // setState to after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _snapshotAt = snapshotAt;
        _snapshotChecked = true;
      });
    });
  }

  Brightness _brightness(BuildContext context) =>
      store.brightnessFor(MediaQuery.platformBrightnessOf(context));

  void _toggle(String id) => setState(() {
    if (!_expanded.remove(id)) _expanded.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final services = context
        .dependOnInheritedWidgetOfExactType<ServicesScope>()
        ?.services;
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
                    // Keep this finite set of settings mounted while
                    // scrolling, rather than resetting expansion state
                    // off screen.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: widget.onBack,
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
                                  '设置',
                                  style: theme.textTheme.headlineMedium,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '外观、数据与关于，集中在这里。',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _appearanceGroup(context, brightness),
                        _glassGroup(context),
                        _dataGroup(context, services),
                        _notificationGroup(context),
                        _aboutGroup(context),
                        _developerGroup(context),
                      ],
                    ),
                  ],
                );
                return Column(
                  children: [
                    Expanded(child: page),
                    // Keep write failures reachable even when the changed
                    // option is far down the list. The store owns status
                    // across visits.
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

  // ------------------------------------------------------------ appearance

  Widget _appearanceGroup(BuildContext context, Brightness brightness) {
    final darkActive = brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader('外观'),
        _GroupCard(
          children: [
            _PreviewSample(store: store),
            _SegmentedCell<ThemeMode>(
              icon: Icons.contrast,
              iconColor: const Color(0xFF007AFF),
              title: '外观',
              values: ThemeMode.values,
              labels: [for (final m in ThemeMode.values) m.label],
              selected: s.themeMode,
              onChanged: (mode) => store.update(s.copyWith(themeMode: mode)),
            ),
            _SettingsRow(
              icon: Icons.dark_mode_outlined,
              iconColor: const Color(0xFF3634A3),
              title: '纯黑模式',
              subtitle: darkActive ? '深色背景使用纯黑' : '仅在深色外观下生效',
              enabled: darkActive,
              trailing: Semantics(
                toggled: s.pureBlack,
                label: '纯黑模式',
                child: XushiToggle(
                  value: s.pureBlack,
                  enabled: darkActive,
                  onChanged: (v) => store.update(s.copyWith(pureBlack: v)),
                ),
              ),
            ),
            _SettingsRow(
              icon: Icons.palette_outlined,
              iconColor: const Color(0xFF32ADE6),
              title: '主题色',
              value: s.seedColor == null ? '跟随系统' : xushiSeedHex(s.seedColor!),
              chevron: true,
              expanded: _expanded.contains('accent'),
              onTap: () => _toggle('accent'),
            ),
            if (_expanded.contains('accent')) _accentPalette(context),
            _popupRow<XushiColorStyle>(
              context,
              icon: Icons.color_lens_outlined,
              iconColor: const Color(0xFF5856D6),
              title: '配色风格',
              value: s.colorStyle.label,
              values: XushiColorStyle.values,
              labelOf: (v) => v.label,
              selected: s.colorStyle,
              onSelected: (v) => store.update(s.copyWith(colorStyle: v)),
            ),
            _popupRow<XushiNavStyle>(
              context,
              icon: Icons.view_sidebar_outlined,
              iconColor: const Color(0xFF0057D9),
              title: '底栏样式',
              value: s.navStyle.label,
              values: XushiNavStyle.values,
              labelOf: (v) => v.label,
              selected: s.navStyle,
              onSelected: (v) => store.update(s.copyWith(navStyle: v)),
            ),
            _popupRow<XushiTabAnimation>(
              context,
              icon: Icons.animation_outlined,
              iconColor: const Color(0xFF0A84FF),
              title: '选项卡动画',
              value: s.tabAnimation.label,
              values: XushiTabAnimation.values,
              labelOf: (v) => v.label,
              selected: s.tabAnimation,
              onSelected: (v) => store.update(s.copyWith(tabAnimation: v)),
            ),
            _fontRow(context),
            _SettingsRow(
              icon: Icons.format_size,
              iconColor: const Color(0xFF64D2FF),
              title: '文字缩放',
              value: s.textScaleEnabled
                  ? '${s.textScale.toStringAsFixed(2)}×'
                  : '跟随系统',
              chevron: true,
              expanded: _expanded.contains('textScale'),
              onTap: () => _toggle('textScale'),
            ),
            if (_expanded.contains('textScale')) _textScaleControls(context),
          ],
        ),
      ],
    );
  }

  Widget _accentPalette(BuildContext context) {
    final theme = Theme.of(context);
    final seed = store.seedFor(_brightness(context));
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
    // A seed saved by an older build (warm/green/pink preset or old
    // custom colour) is not in the blue palette; surface it as the
    // current colour instead of pretending it is not selected.
    final legacySeed =
        s.seedColor != null &&
            !xushiPresetColors.contains(s.seedColor) &&
            !s.customColors.contains(s.seedColor)
        ? s.seedColor
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 12,
            children: [
              _ColorDot(
                color: null,
                name: '跟随系统',
                selected: s.seedColor == null,
                onTap: () => store.update(s.copyWith(clearSeed: true)),
              ),
              for (var i = 0; i < xushiPresetColors.length; i++)
                _ColorDot(
                  color: Color(xushiPresetColors[i]),
                  name: xushiPresetColorNames[i],
                  selected: s.seedColor == xushiPresetColors[i],
                  onTap: () =>
                      store.update(s.copyWith(seedColor: xushiPresetColors[i])),
                ),
              if (legacySeed != null)
                _ColorDot(
                  color: Color(legacySeed),
                  name: '当前旧主题色',
                  selected: true,
                  onTap: () {},
                ),
              for (final argb in s.customColors)
                _ColorDot(
                  color: Color(argb),
                  name: xushiSeedHex(argb),
                  selected: s.seedColor == argb,
                  onTap: () => store.update(s.copyWith(seedColor: argb)),
                  onLongPress: () {
                    final next = [...s.customColors]..remove(argb);
                    store.update(
                      s.copyWith(
                        customColors: next,
                        clearSeed: s.seedColor == argb,
                      ),
                    );
                  },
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
                s.seedColor == null ? '当前：跟随系统' : '当前：${xushiSeedHex(seed)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              TextButton.icon(
                onPressed: () => _addCustomColor(context),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('自定义'),
              ),
            ],
          ),
          if (s.customColors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '长按自定义颜色可删除',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addCustomColor(BuildContext context) async {
    final result = await showDialog<int>(
      context: context,
      builder: (_) => const _CustomColorDialog(),
    );
    if (result != null) {
      final colors = {...s.customColors, result}.toList();
      store.update(s.copyWith(customColors: colors, seedColor: result));
    }
  }

  Widget _fontRow(BuildContext context) {
    final current = xushiFontOptions.entries
        .firstWhere(
          (e) => e.value == s.fontFamily,
          orElse: () => xushiFontOptions.entries.first,
        )
        .key;
    return PopupMenuButton<String>(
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
                    color: Theme.of(context).colorScheme.primary,
                  ),
              ],
            ),
          ),
      ],
      child: _SettingsRow(
        icon: Icons.text_fields,
        iconColor: const Color(0xFF00A8A8),
        title: '字体',
        value: current,
        chevron: true,
      ),
    );
  }

  Widget _textScaleControls(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
      ),
    );
  }

  // ------------------------------------------------------------ glass

  Widget _glassGroup(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader('液态玻璃'),
        _GroupCard(
          children: [
            _SegmentedCell<XushiGlassLevel>(
              icon: Icons.diamond_outlined,
              iconColor: const Color(0xFF32ADE6),
              title: '玻璃质量',
              subtitle: s.glassLevel.detail,
              values: XushiGlassLevel.values,
              labels: [for (final l in XushiGlassLevel.values) l.label],
              selected: s.glassLevel,
              onChanged: (level) => store.update(s.copyWith(glassLevel: level)),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: _GlassProofCard(),
            ),
            _SettingsRow(
              icon: Icons.science_outlined,
              iconColor: const Color(0xFF5856D6),
              title: '玻璃验证',
              subtitle: '独立验证页：可滚动彩色内容 + 可拖动折射镜片 + 参数开关',
              chevron: true,
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const GlassLabPage())),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ data

  Widget _dataGroup(BuildContext context, Services? services) {
    final issues = services?.issues ?? const <ModuleLoadIssue>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader('数据与备份'),
        _GroupCard(
          children: [
            _SettingsRow(
              icon: Icons.ios_share,
              iconColor: const Color(0xFF007AFF),
              title: '导出备份',
              subtitle: '明文 JSON，未加密，请妥善保管',
              value: '复制文本',
              chevron: true,
              onTap: () => _exportBackup(context),
            ),
            _SettingsRow(
              icon: Icons.download_outlined,
              iconColor: const Color(0xFF0057D9),
              title: '导入备份',
              subtitle: '粘贴备份文本，先预览条数再确认',
              value: '粘贴文本',
              chevron: true,
              onTap: () => _importBackup(context, services),
            ),
            _SettingsRow(
              icon: Icons.history,
              iconColor: const Color(0xFF3634A3),
              title: '恢复导入前快照',
              subtitle: _snapshotAt == null
                  ? '每次导入前会自动保存一份'
                  : '快照时间 ${_formatTime(_snapshotAt!)}',
              value: !_snapshotChecked
                  ? '检查中'
                  : (_snapshotAt == null ? '无快照' : '可恢复'),
              chevron: _snapshotAt != null,
              enabled: _snapshotAt != null,
              onTap: _snapshotAt == null
                  ? null
                  : () => _restoreSnapshot(context, services),
            ),
            _SettingsRow(
              icon: issues.isEmpty
                  ? Icons.check_circle_outline
                  : Icons.warning_amber_outlined,
              iconColor: issues.isEmpty
                  ? const Color(0xFF32ADE6)
                  : const Color(0xFFFF9500),
              title: '数据状态',
              subtitle: issues.isEmpty
                  ? '全部模块加载正常'
                  : issues.map((i) => i.summary).join('\n'),
              value: issues.isEmpty ? '正常' : '已隔离 ${issues.length} 处',
            ),
          ],
        ),
        const _GroupFooter(
          '备份不含进行中的专注计时；导入前会自动保存快照，'
          '导入失败会回滚到导入前状态。',
        ),
      ],
    );
  }

  String _formatTime(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }

  /// Result feedback as a dialog: the shell has no Scaffold, so a
  /// SnackBar would queue invisibly instead of reaching the user.
  void _snack(BuildContext context, String message) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('好'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportBackup(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return;
    String text;
    try {
      text = SequetraBackup.exportJson(prefs, theme: s);
    } on BackupException catch (e) {
      _snack(context, e.message);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导出备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '明文 JSON，未加密。复制后粘贴到备忘录或文件中保存；'
                '任何人拿到这段文本都能看到你的全部数据。',
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: SelectableText(
                    text,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (context.mounted) _snack(context, '备份已复制到剪贴板');
            },
            child: const Text('复制备份'),
          ),
        ],
      ),
    );
  }

  Future<void> _importBackup(BuildContext context, Services? services) async {
    final parsed = await showDialog<ParsedBackup>(
      context: context,
      builder: (_) => const _ImportBackupDialog(),
    );
    if (parsed == null || !context.mounted) return;

    var mode = BackupImportMode.merge;
    var applyTheme = parsed.theme != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('确认导入'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(parsed.preview.summary),
                if (parsed.preview.exportedAt != null)
                  Text(
                    '导出时间 ${_formatTime(parsed.preview.exportedAt!)}'
                    '${parsed.preview.appVersion == null ? '' : ' · 版本 ${parsed.preview.appVersion}'}',
                  ),
                const SizedBox(height: 12),
                _Segmented<BackupImportMode>(
                  values: BackupImportMode.values,
                  labels: [for (final m in BackupImportMode.values) m.label],
                  selected: mode,
                  onChanged: (m) => setDialogState(() => mode = m),
                ),
                const SizedBox(height: 8),
                Text(mode.detail),
                if (mode == BackupImportMode.merge)
                  const Text('注意：重复导入同一份备份会产生重复记录。'),
                if (parsed.theme != null)
                  SettingRow(
                    title: '同时恢复主题设置',
                    trailing: XushiToggle(
                      value: applyTheme,
                      onChanged: (v) => setDialogState(() => applyTheme = v),
                    ),
                  ),
                const Text('导入前会自动保存快照，失败时回滚。'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('开始导入'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final prefs = await SharedPreferences.getInstance();
    try {
      final result = await SequetraBackup.importBackup(
        prefs,
        parsed,
        mode: mode,
        applyTheme: applyTheme,
      );
      if (result.themeApplied && parsed.theme != null) {
        store.update(parsed.theme!);
      }
      final reloadError = await _reloadRepos(services);
      await _refreshSnapshot();
      if (!context.mounted) return;
      _snack(
        context,
        '导入完成（${result.mode.label}）：${result.preview.summary}'
        '${result.remappedIds > 0 ? '；${result.remappedIds} 条记录 id 冲突已换新 id' : ''}'
        '${reloadError == null ? '' : '；$reloadError'}',
      );
    } on BackupException catch (e) {
      await _refreshSnapshot();
      if (context.mounted) _snack(context, e.message);
    }
  }

  Future<void> _restoreSnapshot(
    BuildContext context,
    Services? services,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('恢复导入前快照？'),
        content: Text(
          '将回到 ${_snapshotAt == null ? '' : _formatTime(_snapshotAt!)} '
          '导入之前的数据状态，当前数据会被覆盖。快照本身会保留，可重复恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('恢复快照'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final prefs = await SharedPreferences.getInstance();
    try {
      await SequetraBackup.restoreSnapshot(prefs);
      final theme = ThemeSettings.tryDecode(prefs.getString(AppDataKeys.theme));
      if (theme != null) store.update(theme);
      final reloadError = await _reloadRepos(services);
      if (!context.mounted) return;
      _snack(context, reloadError == null ? '已恢复导入前快照' : '已恢复快照；$reloadError');
    } on BackupException catch (e) {
      if (context.mounted) _snack(context, e.message);
    }
  }

  /// Re-reads repositories after an import/restore wrote prefs
  /// directly, and nudges their listeners. Returns a warning string
  /// instead of throwing: the stored data is already correct, only
  /// the in-memory view may need an app restart.
  Future<String?> _reloadRepos(Services? services) async {
    if (services == null) return '重启应用后数据生效';
    final failed = <String>[];
    Future<void> reload(
      String label,
      void Function() load,
      Future<void> Function() save,
    ) async {
      try {
        load();
        await save();
      } catch (_) {
        failed.add(label);
      }
    }

    await reload('重要日', services.days.load, services.days.save);
    await reload('学习任务', services.study.load, services.study.save);
    await reload('日程', services.schedule.load, services.schedule.save);
    await reload('专注记录', services.focus.load, services.focus.saveSettings);
    if (failed.isEmpty) return null;
    return '${failed.join('、')}未能即时刷新，重启应用后生效';
  }

  // ------------------------------------------------------------ notification

  Widget _notificationGroup(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GroupHeader('通知'),
        _GroupCard(
          children: [
            _SettingsRow(
              icon: Icons.notifications_outlined,
              iconColor: Color(0xFFFF9500),
              title: '通知',
              subtitle: '当前版本未接入系统通知插件，专注结束与日程提醒不会推送。',
              value: '未启用',
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ about

  Widget _aboutGroup(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader('关于'),
        _GroupCard(
          children: [
            _SettingsRow(
              icon: Icons.info_outline,
              iconColor: const Color(0xFF007AFF),
              title: '关于序时',
              subtitle: '序时 Sequetra · 数据仅保存在本机',
              value: SequetraBackup.appVersion,
              chevron: true,
              onTap: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('关于序时'),
                  content: const Text(
                    '序时 Sequetra\n'
                    '版本 ${SequetraBackup.appVersion}\n\n'
                    '重要日、专注、学习与日程，集中在一处。\n'
                    '数据仅保存在本机；备份为明文 JSON，未加密，'
                    '导出后请妥善保管。当前版本未接入系统通知。',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('好'),
                    ),
                  ],
                ),
              ),
            ),
            _SettingsRow(
              icon: Icons.description_outlined,
              iconColor: const Color(0xFF64D2FF),
              title: '开源许可',
              chevron: true,
              onTap: () => showLicensePage(
                context: context,
                applicationName: '序时 Sequetra',
                applicationVersion: SequetraBackup.appVersion,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ developer

  Widget _developerGroup(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader('开发者'),
        _GroupCard(
          children: [
            _SettingsRow(
              icon: Icons.speed_outlined,
              iconColor: const Color(0xFF3634A3),
              title: '帧耗时与玻璃诊断',
              value: '开发者',
              chevron: true,
              expanded: _expanded.contains('perf'),
              onTap: () => _toggle('perf'),
            ),
            if (_expanded.contains('perf')) _perfControls(context),
          ],
        ),
      ],
    );
  }

  Widget _perfControls(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: AnimatedBuilder(
        animation: Listenable.merge([
          FrameStats.instance,
          GlassDiagnostics.instance,
          PackageGlassDiagnostics.instance,
        ]),
        builder: (context, _) {
          final f = FrameStats.instance;
          final gd = GlassDiagnostics.instance;
          final pgd = PackageGlassDiagnostics.instance;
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
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: FrameStats.instance.reset,
                  child: const Text('重置统计'),
                ),
              ),
              _PerfRow('采样帧（最近 ${f.sampleCount} 帧 / 累计 ${f.totalFrames}）', ''),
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
    );
  }

  Widget _popupRow<T>(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required List<T> values,
    required String Function(T) labelOf,
    required T selected,
    required ValueChanged<T> onSelected,
  }) {
    return PopupMenuButton<T>(
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final v in values)
          PopupMenuItem(
            value: v,
            child: Row(
              children: [
                Expanded(child: Text(labelOf(v))),
                if (v == selected)
                  Icon(
                    Icons.check,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
              ],
            ),
          ),
      ],
      child: _SettingsRow(
        icon: icon,
        iconColor: iconColor,
        title: title,
        value: value,
        chevron: true,
      ),
    );
  }
}

// ------------------------------------------------------------ grouped list

/// iOS inset-grouped section header: small grey label above the group.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _GroupFooter extends StatelessWidget {
  const _GroupFooter(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// One inset-grouped card: white (light) / elevated grey (dark) cell
/// surface, hairline separators inset to the row title between rows.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          const Padding(padding: EdgeInsets.only(left: 57), child: Hairline()),
        );
      }
      rows.add(children[i]);
    }
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

/// iOS settings row: coloured icon tile + title (+ subtitle) +
/// current value + chevron, or a trailing control.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.value,
    this.chevron = false,
    this.expanded = false,
    this.enabled = true,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final String? value;
  final bool chevron;
  final bool expanded;
  final bool enabled;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(
          children: [
            Container(
              width: 29,
              height: 29,
              decoration: BoxDecoration(
                color: iconColor,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 17, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: theme.textTheme.bodyLarge),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron) ...[
              const SizedBox(width: 4),
              Icon(
                expanded ? Icons.expand_more : Icons.chevron_right,
                size: 20,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ],
          ],
        ),
      ),
    );
    final content = Opacity(opacity: enabled ? 1 : 0.45, child: row);
    if (onTap == null) return content;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: value == null ? title : '$title，$value',
        child: InkWell(onTap: enabled ? onTap : null, child: content),
      ),
    );
  }
}

/// A row whose control is a segmented picker under the title
/// (appearance, glass quality).
class _SegmentedCell<T> extends StatelessWidget {
  const _SegmentedCell({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SettingsRow(
          icon: icon,
          iconColor: iconColor,
          title: title,
          subtitle: subtitle,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: _Segmented<T>(
            values: values,
            labels: labels,
            selected: selected,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// iOS segmented control: grey track, raised selected segment.
class _Segmented<T> extends StatelessWidget {
  const _Segmented({
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                enabled: true,
                selected: values[i] == selected,
                label: labels[i],
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onChanged(values[i]),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 34),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: values[i] == selected
                          ? (dark ? scheme.surfaceContainerHigh : Colors.white)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: values[i] == selected
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: dark ? 0.35 : 0.12,
                                ),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        labels[i],
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: values[i] == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: values[i] == selected
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ preview sample

/// Live preview sample: a miniature blue-white home surface that
/// follows appearance, accent and glass quality as they change.
/// Deliberately a sample, not the real pages — cheap to keep mounted
/// and honest about being a preview.
class _PreviewSample extends StatefulWidget {
  const _PreviewSample({required this.store});
  final ThemeStore store;

  @override
  State<_PreviewSample> createState() => _PreviewSampleState();
}

class _PreviewSampleState extends State<_PreviewSample> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = widget.store.settings;
    return Semantics(
      label: '实时外观预览',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
              width: 0.6,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.schedule,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '序时',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'SEQUETRA · 今天也要有秩序',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '开始专注',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '下一个重要日',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            '示例 · 重要日倒计时',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '示例',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              NavigationDock(
                items: const [
                  DockItem(Icons.today_outlined, '今天'),
                  DockItem(Icons.auto_stories_outlined, '计划'),
                  DockItem(Icons.event_note_outlined, '日程'),
                  DockItem(Icons.timer_outlined, '专注'),
                ],
                selectedIndex: _tab,
                onSelect: (i) => setState(() => _tab = i),
                glassLevel: settings.glassLevel,
                floating: settings.navStyle == XushiNavStyle.floating,
                height: 40 + MediaQuery.textScalerOf(context).scale(14),
              ),
              const SizedBox(height: 8),
              Text(
                '实时预览 · ${settings.themeMode.label} · '
                '${settings.seedColor == null ? '跟随系统色' : xushiSeedHex(settings.seedColor!)} · '
                '玻璃${settings.glassLevel.label}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ colour dots

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.name,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final Color? color; // null = follow system
  final String name;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      label: name,
      button: true,
      enabled: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 62,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  gradient: color == null
                      ? const LinearGradient(
                          colors: [Color(0xFF007AFF), Color(0xFF64D2FF)],
                        )
                      : null,
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 2.4 : 0.8,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 19, color: Colors.white)
                    : null,
              ),
              const SizedBox(height: 5),
              ExcludeSemantics(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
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

// ------------------------------------------------------------ dialogs

/// Owns its [TextEditingController] so disposal happens with the
/// dialog route, not while its exit animation is still building.
class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog();

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('自定义主题色'),
    content: TextField(
      controller: _controller,
      decoration: const InputDecoration(
        labelText: '十六进制颜色',
        hintText: '#007AFF',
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
          var raw = _controller.text.trim();
          if (raw.startsWith('#')) raw = raw.substring(1);
          final value = int.tryParse(raw, radix: 16);
          if (value != null && raw.length == 6) {
            Navigator.pop(context, 0xFF000000 | value);
          }
        },
        child: const Text('使用'),
      ),
    ],
  );
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog();

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('导入备份'),
    content: SizedBox(
      width: double.maxFinite,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '粘贴之前导出的备份文本。解析通过后会先显示条数预览，'
            '确认前不会修改任何数据。',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            minLines: 5,
            maxLines: 9,
            decoration: const InputDecoration(
              labelText: '备份文本（JSON）',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: () async {
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          final pasted = data?.text;
          if (!mounted) return;
          setState(() {
            if (pasted == null || pasted.isEmpty) {
              _error = '剪贴板里没有文本。';
            } else {
              _controller.text = pasted;
              _error = null;
            }
          });
        },
        child: const Text('从剪贴板粘贴'),
      ),
      FilledButton(
        onPressed: () {
          try {
            Navigator.pop(context, SequetraBackup.parse(_controller.text));
          } on BackupException catch (e) {
            setState(() => _error = e.message);
          }
        },
        child: const Text('解析预览'),
      ),
    ],
  );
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
