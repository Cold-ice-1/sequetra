import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/theme/theme_settings.dart';

void main() {
  test('fresh installs default to Ultra glass so the Beta shows Liquid Glass',
      () {
    expect(const ThemeSettings().glassLevel, XushiGlassLevel.ultra);
    expect(
      ThemeSettings.fromJson(<String, dynamic>{}).glassLevel,
      XushiGlassLevel.ultra,
    );
  });
}
