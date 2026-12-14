import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/backup.dart';
import '../data/notifications.dart';
import '../data/services.dart';
import '../theme/design_tokens.dart';
import '../theme/scheme_factory.dart';
import '../theme/theme_settings.dart';
import '../theme/theme_store.dart';
import '../ui/controls.dart';
import '../ui/global_glass.dart';
import 'page_widgets.dart';

/// Settings, iOS grouped-list paradigm: inset groups on the grouped
/// background, hairline separators aligned to the row title, and rows
/// of system-blue outline icon + title + current value + chevron.
/// The accent palette expands in place inside its group.
///
/// Inventory: appearance (follow system / light / dark, pure black,
/// blue accent palette, colour style, dock, tab animation) ·
/// plaintext JSON backup export/import +
/// pre-import snapshot restore + data health · notifications
/// (focus-complete + schedule reminders, real switch + OS
/// permission state) · about (version).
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
  bool? _notifyEnabled;
  bool? _notifyPermission;
  bool _notifyTesting = false;

  ThemeStore get store => widget.store;
  ThemeSettings get s => store.settings;

  @override
  void initState() {
    super.initState();
    _refreshSnapshot();
    _refreshNotifications();
  }

  Future<void> _refreshNotifications() async {
    final service = NotificationService.instance;
    final enabled = await service.isEnabled();
    final permission = await service.permissionGranted();
    if (!mounted) return;
    setState(() {
      _notifyEnabled = enabled;
      _notifyPermission = permission;
    });
  }

  Future<void> _setNotifications(bool enabled) async {
    final service = NotificationService.instance;
    setState(() => _notifyEnabled = enabled);
    await service.setEnabled(enabled);
    if (enabled) {
      // Turning it on is the moment to ask the OS (Android 13+).
      final granted = await service.requestPermission();
      if (mounted && granted != null) {
        setState(() => _notifyPermission = granted);
      }
      // Rebuild schedule reminders under the new switch state.
      try {
        final services = Services.of(context);
        await service.syncScheduleReminders(services.schedule.items);
      } catch (_) {}
    }
    await _refreshNotifications();
  }

  Future<void> _sendTestNotification() async {
    if (_notifyTesting) return;
    setState(() => _notifyTesting = true);
    final service = NotificationService.instance;
    var permission = await service.permissionGranted();
    if (permission == false) {
      permission = await service.requestPermission();
      if (mounted && permission != null) {
        setState(() => _notifyPermission = permission);
      }
    }
    final sent = permission == false
        ? false
        : await service.showTestNotification();
    if (!mounted) return;
    setState(() => _notifyTesting = false);
    _snack(
      context,
      sent
          ? '测试通知已发送，下拉通知栏看看。'
          : permission == false
          ? '系统通知权限未授予，请在系统设置里允许序时发送通知。'
          : '测试通知发送失败，请稍后再试。',
    );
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
                  storageId: 'settings',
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
                              icon: Icon(
                                CupertinoIcons.chevron_back,
                                size: 19,
                                color: accentOf(context),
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
                        _dataGroup(context, services),
                        _notificationGroup(context),
                        _aboutGroup(context),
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
            _SegmentedCell<ThemeMode>(
              icon: CupertinoIcons.circle_lefthalf_fill,
              title: '外观',
              values: ThemeMode.values,
              labels: [for (final m in ThemeMode.values) m.label],
              selected: s.themeMode,
              onChanged: (mode) => store.update(s.copyWith(themeMode: mode)),
            ),
            _SettingsRow(
              icon: CupertinoIcons.moon,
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
              icon: CupertinoIcons.paintbrush,
              title: '主题色',
              value: s.seedColor == null ? '跟随系统' : xushiSeedHex(s.seedColor!),
              chevron: true,
              expanded: _expanded.contains('accent'),
              onTap: () => _toggle('accent'),
            ),
            if (_expanded.contains('accent'))
              _ExpandedCell(child: _accentPalette(context)),
            _popupRow<XushiColorStyle>(
              context,
              icon: CupertinoIcons.color_filter,
              title: '配色风格',
              subtitle: '鲜明 / 着色 / 柔淡 / 单色，改变主题色的浓淡',
              value: s.colorStyle.label,
              values: XushiColorStyle.values,
              labelOf: (v) => v.label,
              selected: s.colorStyle,
              onSelected: (v) => store.update(s.copyWith(colorStyle: v)),
            ),
            _popupRow<XushiNavStyle>(
              context,
              icon: CupertinoIcons.rectangle_dock,
              title: '底栏样式',
              subtitle: '悬浮胶囊或贴边全宽，下方预览实时变化',
              value: s.navStyle.label,
              values: XushiNavStyle.values,
              labelOf: (v) => v.label,
              selected: s.navStyle,
              onSelected: (v) => store.update(s.copyWith(navStyle: v)),
            ),
            _popupRow<XushiTabAnimation>(
              context,
              icon: CupertinoIcons.sparkles,
              title: '选项卡动画',
              subtitle: '切换今天 / 计划 / 日程 / 专注时的过渡',
              value: s.tabAnimation.label,
              values: XushiTabAnimation.values,
              labelOf: (v) => v.label,
              selected: s.tabAnimation,
              onSelected: (v) => store.update(s.copyWith(tabAnimation: v)),
            ),
            _ExpandedCell(child: _AppearancePreview(settings: s)),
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
                icon: const Icon(CupertinoIcons.plus, size: 17),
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
              icon: CupertinoIcons.square_arrow_up,
              title: '导出备份',
              subtitle: '明文 JSON，未加密，请妥善保管',
              value: '复制文本',
              chevron: true,
              onTap: () => _exportBackup(context),
            ),
            _SettingsRow(
              icon: CupertinoIcons.arrow_down_doc,
              title: '导入备份',
              subtitle: '粘贴备份文本，先预览条数再确认',
              value: '粘贴文本',
              chevron: true,
              onTap: () => _importBackup(context, services),
            ),
            _SettingsRow(
              icon: CupertinoIcons.arrow_counterclockwise_circle,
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
                  ? CupertinoIcons.checkmark_circle
                  : CupertinoIcons.exclamationmark_triangle,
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
    // Default off: until the stored switch loads, show off.
    final enabled = _notifyEnabled ?? false;
    final permission = _notifyPermission;
    final subtitle = !enabled
        ? '默认关闭。打开后专注结束与日程开始会提醒。'
        : permission == false
        ? '系统通知权限未授予，点「发送测试通知」重新申请，或去系统设置开启。'
        : '专注结束与日程开始时提醒。';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupHeader('通知'),
        _GroupCard(
          children: [
            _SettingsRow(
              icon: CupertinoIcons.bell,
              title: '通知',
              subtitle: subtitle,
              trailing: Switch(
                value: enabled,
                onChanged: _notifyEnabled == null
                    ? null
                    : (v) => _setNotifications(v),
              ),
            ),
            if (enabled)
              _SettingsRow(
                icon: CupertinoIcons.paperplane,
                title: '发送测试通知',
                subtitle: '真发一条，确认通知能到。',
                value: _notifyTesting ? '发送中' : null,
                chevron: !_notifyTesting,
                enabled: !_notifyTesting,
                onTap: _notifyTesting ? null : _sendTestNotification,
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
              icon: CupertinoIcons.info_circle,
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
                    '导出后请妥善保管。专注结束与日程开始会发系统通知，'
                    '可在设置里关闭。',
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
          ],
        ),
      ],
    );
  }

  Widget _popupRow<T>(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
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
                    CupertinoIcons.checkmark,
                    size: 18,
                    color: accentOf(context),
                  ),
              ],
            ),
          ),
      ],
      child: _SettingsRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        value: value,
        chevron: true,
      ),
    );
  }
}

/// Live appearance preview: a miniature dock that morphs between
/// 悬浮胶囊 and 贴边全宽， tinted by the current 主题色/配色风格， so
/// the effect is visible here instead of only after leaving
/// settings (the real dock is covered by this page).
class _AppearancePreview extends StatelessWidget {
  const _AppearancePreview({required this.settings});
  final ThemeSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final floating = settings.navStyle == XushiNavStyle.floating;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const icons = [
      CupertinoIcons.calendar,
      CupertinoIcons.book,
      CupertinoIcons.list_bullet,
      CupertinoIcons.timer,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '预览 · ${settings.navStyle.label}底栏 · ${settings.tabAnimation.label}切换',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 76,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.bottomCenter,
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 380),
              curve: Curves.easeOutCubic,
              margin: EdgeInsets.fromLTRB(
                floating ? 28 : 0,
                0,
                floating ? 28 : 0,
                floating ? 10 : 0,
              ),
              height: 48,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(floating ? 24 : 0),
                border: floating
                    ? null
                    : Border(top: BorderSide(color: scheme.outlineVariant)),
                boxShadow: floating
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < icons.length; i++)
                    AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      padding: EdgeInsets.symmetric(
                        horizontal: i == 1 ? 18 : 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: i == 1
                            ? scheme.primaryContainer
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Icon(
                        icons[i],
                        size: 20,
                        color: i == 1
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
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
}

// ------------------------------------------------------------ grouped list

/// iOS inset-grouped section header: small secondary label above the group.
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

/// One inset-grouped card: grouped surface, hairline separators
/// inset to the row title between rows.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      // No separator into or out of an expanded cell: it belongs to
      // the row above it, and the next row starts fresh below it.
      if (i > 0 &&
          children[i] is! _ExpandedCell &&
          children[i - 1] is! _ExpandedCell) {
        rows.add(
          const Padding(padding: EdgeInsets.only(left: 57), child: Hairline()),
        );
      }
      rows.add(children[i]);
    }
    return Material(
      color: groupedSurfaceOf(context),
      borderRadius: BorderRadius.circular(LayoutTokens.featuredCardRadius),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

/// Marker wrapper for in-place expanded content inside a group.
class _ExpandedCell extends StatelessWidget {
  const _ExpandedCell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// iOS settings row: system-blue outline icon + title (+ subtitle) +
/// current value + chevron, or a trailing control.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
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
            // System-blue outline icon, no coloured tile: one icon
            // language for every row, status carried by the text.
            SizedBox(
              width: 29,
              child: Icon(icon, size: 22, color: accentOf(context)),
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              // The value column keeps its intrinsic width and never
              // bears layout pressure — the title/subtitle column
              // (Expanded) does. Long subtitles used to squeeze the
              // value into wrapping/truncation (版本号只剩「.0.1+21」)
              // and every row's value started at a different x.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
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
                expanded
                    ? CupertinoIcons.chevron_down
                    : CupertinoIcons.chevron_right,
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
/// (appearance).
class _SegmentedCell<T> extends StatelessWidget {
  const _SegmentedCell({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final IconData icon;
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
        _SettingsRow(icon: icon, title: title, subtitle: subtitle),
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

/// iOS segmented control: neutral track, raised selected segment.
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

// ------------------------------------------------------------ accent palette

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
                    color: selected ? accentOf(context) : scheme.outlineVariant,
                    width: selected ? 2.4 : 0.8,
                  ),
                ),
                child: selected
                    ? const Icon(
                        CupertinoIcons.checkmark,
                        size: 19,
                        color: Colors.white,
                      )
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
                    color: selected
                        ? accentOf(context)
                        : scheme.onSurfaceVariant,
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
/// Visual colour picker: hue / saturation / lightness sliders with
/// a live preview, hex kept as the advanced input. Returns the
/// picked ARGB int.
class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog();

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  HSLColor _hsl = HSLColor.fromColor(const Color(0xFF007AFF));
  final _hex = TextEditingController(text: '#007AFF');
  String? _hexError;

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  Color get _color => _hsl.toColor();

  void _setHsl(HSLColor next) {
    setState(() {
      _hsl = next;
      _hex.text = xushiSeedHex(_color.toARGB32());
      _hexError = null;
    });
  }

  void _applyHex(String raw) {
    var text = raw.trim();
    if (text.startsWith('#')) text = text.substring(1);
    final value = int.tryParse(text, radix: 16);
    if (value == null || text.length != 6) {
      setState(() => _hexError = '请输入 6 位十六进制颜色，例如 #007AFF');
      return;
    }
    setState(() {
      _hsl = HSLColor.fromColor(Color(0xFF000000 | value));
      _hexError = null;
    });
  }

  Widget _slider({
    required String label,
    required double value,
    required double max,
    required ValueChanged<double> onChanged,
    List<Color>? trackColors,
    String? readout,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            const Spacer(),
            Text(
              readout ?? '',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            if (trackColors != null)
              Container(
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: trackColors),
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: trackColors == null
                    ? null
                    : Colors.transparent,
                inactiveTrackColor: trackColors == null
                    ? null
                    : Colors.transparent,
                thumbColor: Colors.white,
                overlayColor: _color.withValues(alpha: 0.18),
              ),
              child: Slider(
                value: value.clamp(0, max),
                max: max,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AlertDialog(
      title: const Text('自定义主题色'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _color,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          xushiSeedHex(_color.toARGB32()),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '拖动滑杆选色，点「使用」后全应用主题色随之变化。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _slider(
                label: '色相',
                value: _hsl.hue,
                max: 360,
                readout: '${_hsl.hue.round()}°',
                trackColors: [
                  for (var h = 0; h <= 360; h += 60)
                    HSLColor.fromAHSL(1, h.toDouble(), 1, 0.5).toColor(),
                ],
                onChanged: (v) => _setHsl(_hsl.withHue(v)),
              ),
              _slider(
                label: '饱和度',
                value: _hsl.saturation,
                max: 1,
                readout: '${(_hsl.saturation * 100).round()}%',
                trackColors: [
                  HSLColor.fromAHSL(1, _hsl.hue, 0, _hsl.lightness).toColor(),
                  HSLColor.fromAHSL(1, _hsl.hue, 1, _hsl.lightness).toColor(),
                ],
                onChanged: (v) => _setHsl(_hsl.withSaturation(v)),
              ),
              _slider(
                label: '明度',
                value: _hsl.lightness,
                max: 1,
                readout: '${(_hsl.lightness * 100).round()}%',
                trackColors: [
                  HSLColor.fromAHSL(
                    1,
                    _hsl.hue,
                    _hsl.saturation,
                    0.08,
                  ).toColor(),
                  HSLColor.fromAHSL(
                    1,
                    _hsl.hue,
                    _hsl.saturation,
                    0.5,
                  ).toColor(),
                  HSLColor.fromAHSL(
                    1,
                    _hsl.hue,
                    _hsl.saturation,
                    0.92,
                  ).toColor(),
                ],
                onChanged: (v) => _setHsl(_hsl.withLightness(v)),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _hex,
                decoration: InputDecoration(
                  labelText: '十六进制（高级）',
                  hintText: '#007AFF',
                  errorText: _hexError,
                ),
                onSubmitted: _applyHex,
                onChanged: (raw) {
                  if (raw.trim().replaceFirst('#', '').length == 6) {
                    _applyHex(raw);
                  }
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _color.toARGB32()),
          child: const Text('使用'),
        ),
      ],
    );
  }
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
                    failed ? '主题设置保存失败，当前设置尚未保存。' : '正在保存主题设置…',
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
