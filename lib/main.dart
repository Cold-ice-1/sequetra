import 'package:dynamic_color/dynamic_color.dart';import 'package:flutter/material.dart';

import 'data/services.dart';
import 'shell.dart';
import 'theme/scheme_factory.dart';
import 'theme/theme_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const XushiLabApp());
}

/// Sequetra （序时） — a Flutter application for important days, focus
/// timing, study plans and schedules, with a full theme design center.
class XushiLabApp extends StatefulWidget {
  const XushiLabApp({super.key});

  @override
  State<XushiLabApp> createState() => _XushiLabAppState();
}

class _XushiLabAppState extends State<XushiLabApp> {
  final ThemeStore _store = ThemeStore();
  Services? _services;

  @override
  void initState() {
    super.initState();
    Services.load().then((services) {
      if (mounted) setState(() => _services = services);
    });
  }

  @override
  void dispose() {
    _store.dispose();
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
              darkTheme:
                  SchemeFactory.themeData(darkScheme, settings.fontFamily),
              builder: (context, child) {
                var data = MediaQuery.of(context);
                if (settings.textScaleEnabled) {
                  data = data.copyWith(
                    textScaler: TextScaler.linear(settings.textScale),
                  );
                }
                return MediaQuery(data: data, child: child!);
              },
              home: _services == null
                  ? const ColoredBox(color: Color(0xFF0E0F12))
                  : ServicesScope(
                      services: _services!,
                      child: ShellPage(store: _store),
                    ),
            );
          },
        );
      },
    );
  }
}
