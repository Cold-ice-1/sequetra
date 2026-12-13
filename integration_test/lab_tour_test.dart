import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xushi/main.dart';

/// Guided tour over the real app: the four tabs, with screenshots
/// captured by the driver side for the CI tour artifact.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> shot(String name) async {
    await IntegrationTestWidgetsFlutterBinding.instance
        .convertFlutterSurfaceToImage();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    stdout.writeln('SHOT $name');
  }

  testWidgets('sequetra tour', (tester) async {
    await tester.pumpWidget(const XushiLabApp());
    await settle(tester);
    await shot('01-today');
    for (final tab in ['计划', '日程', '专注', '今天']) {
      final finder = find.text(tab);
      if (finder.evaluate().isNotEmpty) {
        await tester.tap(finder.last);
        await settle(tester);
        await shot('tab-$tab');
      }
    }
  });
}
