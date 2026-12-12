import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/main.dart';
import 'package:xushi/shell.dart';
import 'package:xushi/theme/theme_settings.dart';

const _themeKey = 'xushi_theme_v1';
const _savedTheme = ThemeSettings(
  themeMode: ThemeMode.dark,
  pureBlack: true,
  seedColor: 0xFF123456,
  navStyle: XushiNavStyle.fixed,
);

Map<String, Object> _businessData() => {
  'seq.days.seeded': true,
  'seq.study.seeded': true,
  'seq.days.v1': jsonEncode([
    ImportantDay(
      id: 'fixture-day',
      title: 'Saved day',
      date: DateTime(2027, 1, 1),
    ).toJson(),
  ]),
  'seq.study.v1': '[]',
  'seq.schedule.v1': '[]',
  'seq.focus.session': jsonEncode({
    'phase': 0,
    'running': false,
    'endAtMs': null,
    'remainingMs': 600000,
    'cycle': 2,
  }),
};

Map<String, Object?> _readBusinessData(SharedPreferences prefs) => {
  for (final key in prefs.getKeys())
    if (key != _themeKey) key: prefs.get(key),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'app restores theme and data, then saves final choice on teardown',
    (tester) async {
      final business = _businessData();
      SharedPreferences.setMockInitialValues({
        ...business,
        _themeKey: _savedTheme.encode(),
      });
      await tester.pumpWidget(const XushiLabApp());
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      final shell = tester.widget<ShellPage>(find.byType(ShellPage));
      expect(shell.store.settings.encode(), _savedTheme.encode());
      final services = Services.of(tester.element(find.byType(ShellPage)));
      expect(services.days.items.single.id, 'fixture-day');
      expect(services.focus.session?['remainingMs'], 600000);

      const latest = ThemeSettings(
        themeMode: ThemeMode.light,
        seedColor: 0xFF654321,
        navStyle: XushiNavStyle.fixed,
        textScaleEnabled: true,
        textScale: 1.1,
      );
      shell.store.update(latest);
      // Tear down the actual owner before its 250 ms debounce fires.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.getString(_themeKey), latest.encode());
      expect(_readBusinessData(prefs), business);

      await tester.pumpWidget(const XushiLabApp());
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      expect(
        tester
            .widget<ShellPage>(find.byType(ShellPage))
            .store
            .settings
            .encode(),
        latest.encode(),
      );
      expect(_readBusinessData(prefs), business);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'corrupt business module degrades without bricking, theme preserved',
    (tester) async {
      final business = _businessData()..['seq.days.v1'] = '{not-json';
      SharedPreferences.setMockInitialValues({
        ...business,
        _themeKey: _savedTheme.encode(),
      });
      await tester.pumpWidget(const XushiLabApp());
      await tester.pump(const Duration(milliseconds: 600));
      // Per-module degradation: the shell loads, no startup error screen.
      expect(find.text('启动时遇到问题'), findsNothing);
      expect(find.byType(ShellPage), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      final services = Services.of(tester.element(find.byType(ShellPage)));
      expect(services.issues.map((i) => i.module), contains('days'));
      expect(services.days.items, isEmpty);
      expect(
        services.issues,
        hasLength(1),
        reason: 'only the corrupt module degraded',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.getString(_themeKey), _savedTheme.encode());
      expect(
        prefs.getString('seq.days.v1'),
        isNull,
        reason: 'corrupt payload moved out of the live key',
      );
      final cell = prefs.getString('seq.quarantine.v1.seq.days.v1');
      expect(cell, isNotNull);
      expect(
        cell,
        contains('{not-json'),
        reason: 'raw corrupt payload preserved in quarantine',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
