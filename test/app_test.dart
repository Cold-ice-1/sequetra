import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/main.dart';
import 'package:xushi/theme/scheme_factory.dart';
import 'package:xushi/theme/theme_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ThemeSettings', () {
    test('JSON round trip preserves every field', () {
      const original = ThemeSettings(
        themeMode: ThemeMode.dark,
        pureBlack: true,
        seedColor: 0xFFB3546E,
        customColors: [0xFF123456],
        colorStyle: XushiColorStyle.soft,
        navStyle: XushiNavStyle.fixed,
        tabAnimation: XushiTabAnimation.fade,
        glassLevel: XushiGlassLevel.ultra,
        fontFamily: 'serif',
        textScaleEnabled: true,
        textScale: 1.2,
      );
      final decoded = ThemeSettings.tryDecode(original.encode());
      expect(decoded, isNotNull);
      expect(decoded!.themeMode, ThemeMode.dark);
      expect(decoded.pureBlack, isTrue);
      expect(decoded.seedColor, 0xFFB3546E);
      expect(decoded.customColors, [0xFF123456]);
      expect(decoded.colorStyle, XushiColorStyle.soft);
      expect(decoded.navStyle, XushiNavStyle.fixed);
      expect(decoded.tabAnimation, XushiTabAnimation.fade);
      expect(decoded.glassLevel, XushiGlassLevel.ultra);
      expect(decoded.fontFamily, 'serif');
      expect(decoded.textScaleEnabled, isTrue);
      expect(decoded.textScale, 1.2);
    });
  });

  group('SchemeFactory', () {
    test('pure black dark scheme has true black surfaces', () {
      final scheme = SchemeFactory.generate(
        seedArgb: 0xFF4A6FA5,
        brightness: Brightness.dark,
        style: XushiColorStyle.tinted,
        pureBlack: true,
      );
      expect(scheme.surface, Colors.black);
      expect(scheme.surfaceContainerLowest, Colors.black);
    });

    test('seed drives accent and styles differ visibly', () {
      Color primary(int seed, XushiColorStyle style) => SchemeFactory.generate(
        seedArgb: seed,
        brightness: Brightness.light,
        style: style,
        pureBlack: false,
      ).primary;
      // Different hues -> different accents.
      expect(
        primary(0xFFFF3B30, XushiColorStyle.tinted),
        isNot(primary(0xFF34C759, XushiColorStyle.tinted)),
      );
      // Styles shape the same seed differently; monochrome is grey.
      final seen = {
        for (final style in XushiColorStyle.values)
          primary(0xFFAF52DE, style).toARGB32(),
      };
      expect(seen.length, XushiColorStyle.values.length);
      final mono = primary(0xFFAF52DE, XushiColorStyle.monochrome);
      expect(mono.r, mono.g);
      expect(mono.g, mono.b);
      // Surfaces stay neutral whatever the seed.
      final scheme = SchemeFactory.generate(
        seedArgb: 0xFFFF9500,
        brightness: Brightness.light,
        style: XushiColorStyle.vivid,
        pureBlack: false,
      );
      expect(scheme.surface, const Color(0xFFF2F2F7));
    });
  });

  testWidgets('app boots to the shell with a dock', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const XushiLabApp());
    await tester.pump(const Duration(milliseconds: 100));
    // The 序时 top bar is gone in the iOS 27 shell; tabs carry it.
    expect(find.text('序时'), findsOneWidget);
    expect(find.text('今天'), findsWidgets);
    expect(find.text('计划'), findsWidgets);
    expect(find.text('专注'), findsWidgets);
  });
}
