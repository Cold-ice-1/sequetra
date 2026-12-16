import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;

import 'data/services.dart';
import 'pages/page_widgets.dart' show XushiGlassLevelScope;
import 'shell.dart';
import 'theme/scheme_factory.dart';
import 'theme/theme_store.dart';
import 'ui/brand_mark.dart';
import 'ui/global_glass.dart';

void main() {
  // Preload the fluid_glass fragment programs so the Dock's first
  // frame already refracts instead of flashing unrefracted glass.
  // Not awaited: startup must not block on shader compilation, and
  // the elements render without shader effects until it lands.
  unawaited(FluidGlass.ensureInitialized());
  runApp(const XushiLabApp());
}

/// Sequetra （序时） — a Flutter application for important days, focus
/// timing, study plans and schedules, with a full theme design center.
///
/// Startup is deliberately defensive: services load with a timeout
/// and, on failure, the app shows a branded error screen with retry
/// instead of blocking on a blank surface (beta.3.0 shipped a bare
/// dark placeholder that could sit forever if the load future failed).
class XushiLabApp extends StatefulWidget {
  const XushiLabApp({super.key});

  @override
  State<XushiLabApp> createState() => _XushiLabAppState();
}

class _XushiLabAppState extends State<XushiLabApp> {
  final ThemeStore _store = ThemeStore();
  final LiquidBackdropBundle _backdrops = LiquidBackdropBundle();
  Services? _services;
  Object? _loadError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  Future<void> _loadServices() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final services = await Services.load().timeout(
        const Duration(seconds: 12),
      );
      if (!mounted) return;
      setState(() {
        _services = services;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  Future<void> _resetServices() async {
    await Services.resetAllData();
    if (!mounted) return;
    _loadServices();
  }

  @override
  void dispose() {
    _store.dispose();
    _backdrops.dispose();
    super.dispose();
  }

  void _feedDynamicSeeds(ColorScheme? light, ColorScheme? dark) {
    final lightSeed = light?.primary.toARGB32();
    final darkSeed = dark?.primary.toARGB32();
    if (lightSeed == _store.dynamicLightSeed &&
        darkSeed == _store.dynamicDarkSeed) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _store.setDynamicSeeds(lightSeed, darkSeed);
    });
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        _feedDynamicSeeds(lightDynamic, darkDynamic);
        return AnimatedBuilder(
          animation: _store,
          builder: (context, _) {
            final settings = _store.settings;
            final lightScheme = SchemeFactory.generate(
              seedArgb: _store.seedFor(Brightness.light),
              brightness: Brightness.light,
              style: settings.colorStyle,
              pureBlack: false,
            );
            final darkScheme = SchemeFactory.generate(
              seedArgb: _store.seedFor(Brightness.dark),
              brightness: Brightness.dark,
              style: settings.colorStyle,
              pureBlack: settings.pureBlack,
            );
            return MaterialApp(
              title: '序时',
              debugShowCheckedModeBanner: false,
              themeMode: settings.themeMode,
              theme: SchemeFactory.themeData(lightScheme, settings.fontFamily),
              darkTheme: SchemeFactory.themeData(
                darkScheme,
                settings.fontFamily,
              ),
              builder: (context, child) {
                var data = MediaQuery.of(context);
                if (settings.textScaleEnabled) {
                  data = data.copyWith(
                    textScaler: TextScaler.linear(settings.textScale),
                  );
                }
                // The glass-level scope sits above the Navigator so
                // it reaches module pages and bottom-sheet heroes
                // alike; pages without a ThemeStore read it from here.
                return MediaQuery(
                  data: data,
                  child: XushiGlassLevelScope(
                    level: settings.glassLevel,
                    child: LiquidGlassScope(
                      backdrops: _backdrops,
                      level: settings.glassLevel,
                      child: child!,
                    ),
                  ),
                );
              },
              home: _home(),
            );
          },
        );
      },
    );
  }

  Widget _home() {
    if (_services != null) {
      return ServicesScope(
        services: _services!,
        child: ShellPage(store: _store, backdrops: _backdrops),
      );
    }
    if (_loading) return const _Splash();
    return _StartupError(
      error: _loadError,
      onRetry: _loadServices,
      onReset: _resetServices,
    );
  }
}

/// Branded loading screen (never a bare dark box).
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 72),
            const SizedBox(height: 16),
            Text('序时', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'SEQUETRA',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            // Reduced motion: no indeterminate spinner animation.
            if (!MediaQuery.disableAnimationsOf(context))
              const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

/// Shown when service initialization fails: the error is visible and
/// retryable instead of an eternal blank screen.
class _StartupError extends StatelessWidget {
  const _StartupError({
    required this.error,
    required this.onRetry,
    required this.onReset,
  });

  final Object? error;
  final VoidCallback onRetry;
  final VoidCallback onReset;

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清除全部本地数据？'),
        content: const Text(
          '这会删除应用内保存的全部重要日、番茄钟、学习计划与日程数据，'
          '损坏的数据无法恢复。清除后应用会重新开始。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清除并重新开始'),
          ),
        ],
      ),
    );
    if (confirmed == true) onReset();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.exclamationmark_circle,
                size: 44,
                color: scheme.error,
              ),
              const SizedBox(height: 14),
              Text('启动时遇到问题', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                '本地数据加载失败，你的数据不会因此被删除。可以重试，'
                '或重启应用。若反复出现，请把下方错误信息反馈给我们。',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(CupertinoIcons.arrow_clockwise),
                label: const Text('重试'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _confirmReset(context),
                icon: const Icon(CupertinoIcons.trash_fill),
                label: const Text('清除数据并重新开始'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
