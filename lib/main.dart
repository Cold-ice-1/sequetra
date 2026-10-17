import 'package:dynamic_color/dynamic_color.dart';import 'package:flutter/material.dart';

import 'shell.dart';
import 'theme/scheme_factory.dart';
import 'theme/theme_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const XushiLabApp());
}

/// Xushi, rebuilt in Flutter as an independent
/// implementation informed by a source study of FlClash v0.9.1 (GPL-3.0).
/// The native Kotlin app and its data are untouched; this is a standalone
/// demo build (applicationId com.coldice.xushi.lab) with sample data.
class XushiLabApp extends StatefulWidget {
  const XushiLabApp({super.key});

  @override
  State<XushiLabApp> createState() => _XushiLabAppState();
}

class _XushiLabAppState extends State<XushiLabApp> {
  final ThemeStore _store = ThemeStore();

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
              home: ShellPage(store: _store),
            );
          },
        );
      },
    );
  }
}
