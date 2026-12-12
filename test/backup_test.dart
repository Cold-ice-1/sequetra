import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/backup.dart';
import 'package:xushi/data/services.dart';
import 'package:xushi/theme/theme_settings.dart';

Map<String, Object> _seedData() => {
  'seq.days.seeded': true,
  'seq.study.seeded': true,
  'seq.days.v1': jsonEncode([
    {
      'id': 'day-1',
      'title': '生日',
      'date': '2027-05-01T00:00:00.000',
      'yearlyRepeat': true,
      'lunarRepeat': false,
    },
  ]),
  'seq.study.v1': jsonEncode([
    {
      'id': 'task-1',
      'title': '背单词',
      'done': false,
      'due': null,
      'repeatLabel': '每天',
      'subtasks': [
        {'title': '复习', 'done': true},
      ],
    },
  ]),
  'seq.study.goal': '本学期目标',
  'seq.schedule.v1': jsonEncode([
    {
      'id': 'event-1',
      'title': '晨会',
      'date': '2026-12-14T00:00:00.000',
      'startMinutes': 540,
      'endMinutes': 600,
      'note': null,
    },
  ]),
  'seq.focus.days': jsonEncode({
    '2026-12-12': {'sessions': 2, 'minutes': 50},
  }),
  'seq.focus.len': 30,
  'seq.focus.short': 6,
  'seq.focus.long': 18,
  'seq.focus.cycles': 3,
  'xushi_theme_v1': const ThemeSettings(
    themeMode: ThemeMode.dark,
    seedColor: 0xFF0057D9,
  ).encode(),
};

Future<SharedPreferences> _prefs([Map<String, Object>? values]) async {
  SharedPreferences.setMockInitialValues(values ?? _seedData());
  return SharedPreferences.getInstance();
}

String _envelope(
  Map<String, Object?> data, {
  int schemaVersion = 1,
  String kind = 'sequetra-backup',
}) => jsonEncode({
  'app': 'sequetra',
  'kind': kind,
  'schemaVersion': schemaVersion,
  'exportedAt': '2026-12-12T20:00:00.000',
  'appVersion': '1.0.0+20',
  'data': data,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Must run before any setMockInitialValues: that installs an
  // in-memory platform store which would shadow the channel mock
  // used to fail a single write mid-import.
  test('mid-import write failure rolls back to the snapshot', () async {
    const channel = MethodChannel('plugins.flutter.io/shared_preferences');
    final disk = <String, Object>{
      for (final e in _seedData().entries) 'flutter.${e.key}': e.value,
    };
    var failSchedule = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getAll') return Map<String, Object>.of(disk);
          final args = Map<String, Object?>.from(call.arguments as Map);
          final key = args['key']! as String;
          if (failSchedule && key == 'flutter.seq.schedule.v1') {
            failSchedule = false; // transient: rollback write succeeds
            return false;
          }
          if (call.method == 'remove') {
            disk.remove(key);
          } else {
            disk[key] = args['value']!;
          }
          return true;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      SharedPreferences.resetStatic();
    });
    SharedPreferences.resetStatic();
    final prefs = await SharedPreferences.getInstance();
    final beforeDays = prefs.getString('seq.days.v1');
    final beforeTheme = prefs.getString('xushi_theme_v1');

    final incoming = SequetraBackup.parse(
      _envelope({
        'days': [
          {'id': 'new', 'title': '新', 'date': '2028-01-01T00:00:00.000'},
        ],
        'schedule': [
          {
            'id': 'e2',
            'title': '会',
            'date': '2026-12-15T00:00:00.000',
            'startMinutes': 600,
          },
        ],
        'theme': const ThemeSettings(seedColor: 0xFF32ADE6).toJson(),
      }),
    );
    await expectLater(
      SequetraBackup.importBackup(
        prefs,
        incoming,
        mode: BackupImportMode.replace,
      ),
      throwsA(
        isA<BackupException>().having(
          (e) => e.rolledBack,
          'rolledBack',
          isTrue,
        ),
      ),
    );
    failSchedule = false;
    expect(
      prefs.getString('seq.days.v1'),
      beforeDays,
      reason: 'days written before the failure must be rolled back',
    );
    expect(prefs.getString('xushi_theme_v1'), beforeTheme);
    expect(
      SequetraBackup.snapshotCreatedAt(prefs),
      isNotNull,
      reason: 'snapshot remains for manual restore',
    );
  });

  group('export / parse', () {
    test(
      'round trip carries envelope, counts, goal, settings and theme',
      () async {
        final prefs = await _prefs();
        final text = SequetraBackup.exportJson(
          prefs,
          now: DateTime(2026, 12, 12, 20),
        );
        final envelope = jsonDecode(text) as Map<String, dynamic>;
        expect(envelope['kind'], 'sequetra-backup');
        expect(envelope['schemaVersion'], SequetraBackup.schemaVersion);
        expect(envelope['appVersion'], '1.0.0+20');

        final parsed = SequetraBackup.parse(text);
        expect(parsed.preview.days, 1);
        expect(parsed.preview.studyTasks, 1);
        expect(parsed.preview.scheduleEvents, 1);
        expect(parsed.preview.focusDays, 1);
        expect(parsed.preview.focusSessions, 2);
        expect(parsed.preview.focusMinutes, 50);
        expect(parsed.preview.hasTheme, isTrue);
        expect(parsed.preview.totalRecords, 4);
        expect(parsed.studyGoal, '本学期目标');
        expect(parsed.focusSettings, {
          'len': 30,
          'short': 6,
          'long': 18,
          'cycles': 3,
        });
        expect(parsed.theme?.themeMode, ThemeMode.dark);
        expect(parsed.theme?.seedColor, 0xFF0057D9);
        expect(parsed.study.single.subtasks.single.done, isTrue);
      },
    );

    test('live theme overrides the persisted copy on export', () async {
      final prefs = await _prefs();
      final text = SequetraBackup.exportJson(
        prefs,
        theme: const ThemeSettings(seedColor: 0xFF32ADE6),
      );
      expect(SequetraBackup.parse(text).theme?.seedColor, 0xFF32ADE6);
    });

    test(
      'export refuses a corrupt module instead of a partial backup',
      () async {
        final prefs = await _prefs(_seedData()..['seq.days.v1'] = 'not-json');
        expect(
          () => SequetraBackup.exportJson(prefs),
          throwsA(isA<BackupException>()),
        );
      },
    );

    test('parse rejects non-backup and future-schema payloads', () {
      for (final raw in [
        '',
        'hello',
        '[1,2]',
        _envelope({}, kind: 'something-else'),
        jsonEncode({'kind': 'sequetra-backup', 'data': {}}),
        _envelope({}, schemaVersion: 99),
        _envelope({}, schemaVersion: 0),
        jsonEncode({'kind': 'sequetra-backup', 'schemaVersion': 1}),
      ]) {
        expect(
          () => SequetraBackup.parse(raw),
          throwsA(isA<BackupException>()),
          reason: raw,
        );
      }
    });

    test('parse rejects invalid records with the module named', () {
      final cases = <Map<String, Object?>>[
        {
          'days': [
            {'title': '无 id', 'date': '2027-01-01'},
          ],
        },
        {
          'schedule': [
            {
              'id': 'e',
              'title': 'x',
              'date': '2026-12-14',
              'startMinutes': 1500,
            },
          ],
        },
        {
          'focusDays': {
            '2026-02-31': {'sessions': 1, 'minutes': 25},
          },
        },
        {
          'focusDays': {
            '2026-12-12': {'sessions': -1, 'minutes': 25},
          },
        },
        {
          'theme': {'seedColor': 'blue'},
        },
      ];
      for (final data in cases) {
        expect(
          () => SequetraBackup.parse(_envelope(data)),
          throwsA(isA<BackupException>()),
          reason: '$data',
        );
      }
    });

    test('empty data section parses as an empty backup', () {
      final parsed = SequetraBackup.parse(_envelope({}));
      expect(parsed.preview.totalRecords, 0);
      expect(parsed.theme, isNull);
    });
  });

  group('import', () {
    test(
      'merge remaps colliding ids, sums focus, keeps goal/settings',
      () async {
        final prefs = await _prefs();
        final incoming = SequetraBackup.parse(
          _envelope({
            'days': [
              {
                'id': 'day-1', // collides with existing
                'title': '导入的生日',
                'date': '2027-06-01T00:00:00.000',
              },
              {
                'id': 'day-2',
                'title': '新日子',
                'date': '2027-07-01T00:00:00.000',
              },
              {
                'id': 'day-2', // duplicate inside the backup itself
                'title': '重复 id',
                'date': '2027-08-01T00:00:00.000',
              },
            ],
            'studyGoal': '不应覆盖的目标',
            'focusDays': {
              '2026-12-12': {'sessions': 1, 'minutes': 25},
              '2026-12-11': {'sessions': 3, 'minutes': 75},
            },
            'focusSettings': {'len': 45, 'short': 5, 'long': 15, 'cycles': 4},
          }),
        );

        var counter = 0;
        final result = await SequetraBackup.importBackup(
          prefs,
          incoming,
          idGenerator: (old) => 'remapped-${counter++}',
        );
        expect(result.remappedIds, 2);
        expect(result.themeApplied, isFalse);

        final days = jsonDecode(prefs.getString('seq.days.v1')!) as List;
        expect(days, hasLength(4));
        expect(
          days.map((d) => (d as Map)['id']).toSet(),
          hasLength(4),
          reason: 'all ids unique after remapping',
        );
        expect(days.first['title'], '生日', reason: 'existing record kept');

        final focus = jsonDecode(
          prefs.getString('seq.focus.days')!,
        ) as Map<String, dynamic>;
        expect(focus['2026-12-12'], {'sessions': 3, 'minutes': 75});
        expect(focus['2026-12-11'], {'sessions': 3, 'minutes': 75});

        expect(prefs.getString('seq.study.goal'), '本学期目标');
        expect(
          prefs.getInt('seq.focus.len'),
          30,
          reason: 'merge keeps current focus settings',
        );
        expect(SequetraBackup.snapshotCreatedAt(prefs), isNotNull);
      },
    );

    test('replace overwrites data, goal, settings and theme', () async {
      final prefs = await _prefs();
      final incoming = SequetraBackup.parse(
        _envelope({
          'days': [
            {'id': 'only', 'title': '唯一', 'date': '2028-01-01T00:00:00.000'},
          ],
          'study': [],
          'schedule': [],
          'studyGoal': '新目标',
          'focusDays': {},
          'focusSettings': {'len': 45, 'short': 5, 'long': 15, 'cycles': 4},
          'theme': const ThemeSettings(seedColor: 0xFF5856D6).toJson(),
        }),
      );
      final result = await SequetraBackup.importBackup(
        prefs,
        incoming,
        mode: BackupImportMode.replace,
      );
      expect(result.themeApplied, isTrue);
      final days = jsonDecode(prefs.getString('seq.days.v1')!) as List;
      expect(days, hasLength(1));
      expect(prefs.getString('seq.study.v1'), '[]');
      expect(prefs.getString('seq.study.goal'), '新目标');
      expect(prefs.getInt('seq.focus.len'), 45);
      expect(
        ThemeSettings.tryDecode(prefs.getString('xushi_theme_v1'))?.seedColor,
        0xFF5856D6,
      );
    });

    test('snapshot restores pre-import state and can be reused', () async {
      final prefs = await _prefs();
      final before = prefs.getString('seq.days.v1');
      await SequetraBackup.importBackup(
        prefs,
        SequetraBackup.parse(
          _envelope({
            'days': [
              {'id': 'x', 'title': '覆盖', 'date': '2028-01-01T00:00:00.000'},
            ],
          }),
        ),
        mode: BackupImportMode.replace,
      );
      expect(prefs.getString('seq.days.v1'), isNot(before));
      await SequetraBackup.restoreSnapshot(prefs);
      expect(prefs.getString('seq.days.v1'), before);
      await SequetraBackup.restoreSnapshot(prefs);
      expect(prefs.getString('seq.days.v1'), before);
    });

    test('restore without a snapshot fails honestly', () async {
      final prefs = await _prefs();
      expect(SequetraBackup.snapshotCreatedAt(prefs), isNull);
      await expectLater(
        SequetraBackup.restoreSnapshot(prefs),
        throwsA(isA<BackupException>()),
      );
    });

    test('pending focus settlement refuses import before any write', () async {
      final prefs = await _prefs(
        _seedData()..['seq.focus.settlement.v1'] = '{"pending":true}',
      );
      final before = prefs.getString('seq.days.v1');
      await expectLater(
        SequetraBackup.importBackup(
          prefs,
          SequetraBackup.parse(_envelope({'days': []})),
        ),
        throwsA(isA<BackupException>()),
      );
      expect(prefs.getString('seq.days.v1'), before);
      expect(prefs.getString(AppDataKeys.backupSnapshot), isNull);
    });
  });

  group('corruption isolation (Services.load)', () {
    test(
      'one corrupt module degrades, others load, raw payload quarantined',
      () async {
        SharedPreferences.setMockInitialValues(
          _seedData()..['seq.days.v1'] = 'not-json{{{',
        );
        final services = await Services.load();
        addTearDown(() {
          services.days.dispose();
          services.study.dispose();
          services.schedule.dispose();
          services.focus.dispose();
        });
        expect(services.issues.map((i) => i.module), ['days']);
        expect(
          services.days.items,
          isEmpty,
          reason: 'degraded module restarts empty, no sample injected',
        );
        expect(services.study.items, hasLength(1));
        expect(services.schedule.items, hasLength(1));
        expect(services.focus.days['2026-12-12']?.minutes, 50);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('seq.days.v1'), isNull);
        final cell = jsonDecode(
          prefs.getString('seq.quarantine.v1.seq.days.v1')!,
        ) as Map<String, dynamic>;
        expect(cell['key'], 'seq.days.v1');
        expect(
          cell['value'],
          'not-json{{{',
          reason: 'raw payload preserved verbatim in quarantine',
        );
      },
    );

    test(
      'corrupt focus session keeps history; corrupt goal keeps tasks',
      () async {
        SharedPreferences.setMockInitialValues(
          _seedData()
            ..['seq.focus.session'] = '{broken'
            ..['seq.study.goal'] = 42,
        );
        final services = await Services.load();
        addTearDown(() {
          services.days.dispose();
          services.study.dispose();
          services.schedule.dispose();
          services.focus.dispose();
        });
        expect(
          services.focus.days['2026-12-12']?.sessions,
          2,
          reason: 'session quarantine must not cost focus history',
        );
        expect(
          services.study.items,
          hasLength(1),
          reason: 'only the corrupt goal is quarantined, tasks survive',
        );
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('seq.quarantine.v1.seq.focus.session'),
          isNotNull,
        );
        expect(prefs.getString('seq.quarantine.v1.seq.study.goal'), isNotNull);
        expect(
          prefs.getString('seq.study.v1'),
          contains('背单词'),
          reason: 'valid task list stays live',
        );
      },
    );

    test('clean data loads with no issues', () async {
      SharedPreferences.setMockInitialValues(_seedData());
      final services = await Services.load();
      addTearDown(() {
        services.days.dispose();
        services.study.dispose();
        services.schedule.dispose();
        services.focus.dispose();
      });
      expect(services.issues, isEmpty);
      expect(services.days.items, hasLength(1));
    });

    test(
      'reset removes business data and quarantine, preserves theme',
      () async {
        SharedPreferences.setMockInitialValues(
          _seedData()
            ..['seq.quarantine.v1.seq.days.v1'] = '{"value":"x"}'
            ..['unrelated.key'] = 'keep-me',
        );
        await Services.resetAllData();
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('seq.days.v1'), isNull);
        expect(prefs.getString('seq.focus.days'), isNull);
        expect(prefs.getString('seq.quarantine.v1.seq.days.v1'), isNull);
        expect(
          prefs.getString('xushi_theme_v1'),
          isNotNull,
          reason: 'reset preserves the theme',
        );
        expect(
          prefs.getString('unrelated.key'),
          'keep-me',
          reason: 'reset is per-key, never a blanket clear',
        );
      },
    );
  });
}
