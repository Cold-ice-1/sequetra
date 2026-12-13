import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';

// Model the plugin's cache-first writes separately from durable storage.
class _Prefs extends Fake implements SharedPreferences {
  _Prefs([Map<String, Object> initial = const {}])
      : cache = Map.of(initial),
        disk = Map.of(initial);
  final Map<String, Object> cache;
  final Map<String, Object> disk;
  final writes = <String>[];
  String? failKey;
  bool throwOnFailure = false;
  Completer<void>? started;
  Future<void>? barrier;
  int active = 0;
  int maxActive = 0;

  @override
  String? getString(String key) => cache[key] as String?;
  @override
  bool? getBool(String key) => cache[key] as bool?;
  @override
  int? getInt(String key) => cache[key] as int?;
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> setBool(String key, bool value) => _write(key, value);
  @override
  Future<bool> setInt(String key, int value) => _write(key, value);

  Future<bool> _write(String key, Object value) async {
    cache[key] = value;
    writes.add(key);
    active++;
    if (active > maxActive) maxActive = active;
    if (started != null && !started!.isCompleted) started!.complete();
    try {
      if (barrier != null) await barrier;
      if (key == failKey) {
        failKey = null;
        if (throwOnFailure) throw StateError('Storage unavailable');
        return false;
      }
      disk[key] = value;
      return true;
    } finally {
      active--;
    }
  }
}

Future<void> _seed(JsonRepo<dynamic> repo) => switch (repo) {
      DaysRepo r => r.seedIfFirstRun(),
      StudyRepo r => r.seedIfFirstRun(),
      _ => throw StateError('Not a seeded repository'),
    };

void main() {
  final cases = <(
    String,
    JsonRepo<dynamic> Function(SharedPreferences),
    Map<String, dynamic>
  )>[
    (
      'seq.days.v1',
      DaysRepo.new,
      ImportantDay(
              id: 'day',
              title: 'Sample',
              date: DateTime(2026, 1, 1),
              yearlyRepeat: true)
          .toJson()
    ),
    (
      'seq.study.v1',
      StudyRepo.new,
      StudyTask(
          id: 'study',
          title: 'Sample',
          done: true,
          subtasks: [SubTask(title: 'Part', done: true)]).toJson()
    ),
    (
      'seq.schedule.v1',
      ScheduleRepo.new,
      ScheduleEvent(
              id: 'event',
              title: 'Sample',
              date: DateTime(2026, 1, 1),
              startMinutes: 60,
              endMinutes: 90,
              note: 'Note')
          .toJson()
    ),
  ];

  for (final (key, create, record) in cases) {
    test('$key loads all fields, rejects partial decoding without overwrites',
        () async {
      final valid = jsonEncode([record]);
      final prefs = _Prefs({key: valid});
      final repo = create(prefs)..load();
      expect(repo.items.map(repo.encode).toList(), [record]);
      final corrupt = jsonEncode([
        record,
        {'title': 123}
      ]);
      prefs.cache[key] = prefs.disk[key] = corrupt;
      expect(repo.load, throwsStateError);
      expect(repo.items.map(repo.encode).toList(), [record]);
      await expectLater(repo.save(), throwsStateError);
      expect(prefs.disk[key], corrupt);
      expect(prefs.writes, isEmpty);
    });
  }

  test('invalid JSON blocks first-run seeding and even an un-loaded save',
      () async {
    final prefs = _Prefs({'seq.days.v1': '{broken'});
    final repo = DaysRepo(prefs);
    expect(repo.load, throwsStateError);
    await expectLater(repo.seedIfFirstRun(), throwsStateError);
    await expectLater(DaysRepo(prefs).save(), throwsStateError);
    expect(prefs.disk, {'seq.days.v1': '{broken'});
    expect(prefs.writes, isEmpty);
  });

  test('focus load validates all records before changing history or settings',
      () async {
    const key = 'seq.focus.days';
    final original = {
      '2026-01-01': {'sessions': 2, 'minutes': 50}
    };
    final prefs = _Prefs({key: jsonEncode(original), 'seq.focus.len': 30});
    final repo = FocusRepo(prefs)..load();
    final corrupt = jsonEncode({
      ...original,
      '2026-01-02': {'minutes': 'bad'}
    });
    prefs.cache[key] = prefs.disk[key] = corrupt;
    prefs.cache['seq.focus.len'] = 45;
    expect(repo.load, throwsStateError);
    expect(repo.focusMinutes, 30);
    expect(repo.days.map((k, v) => MapEntry(k, v.toJson())), original);
    await expectLater(repo.recordSession(25), throwsStateError);
    await expectLater(repo.saveSettings(), throwsStateError);
    expect(prefs.disk[key], corrupt);
    expect(prefs.writes, isEmpty);
  });

  for (final (key, create, record) in cases.take(2)) {
    final marker = key.replaceFirst('.v1', '.seeded');
    test('$key does not reinsert samples into an existing empty collection',
        () async {
      final prefs = _Prefs({key: '[]'});
      final repo = create(prefs)..load();
      await _seed(repo);
      expect(repo.items, isEmpty);
      expect(prefs.disk[key], '[]');
      expect(prefs.disk[marker], true);
    });

    test('$key retries failed seed data without marking or duplicating it',
        () async {
      final prefs = _Prefs()..failKey = key;
      final repo = create(prefs)..load();
      await expectLater(_seed(repo), throwsStateError);
      expect(prefs.disk, isEmpty);
      expect(repo.items, isEmpty);
      // Simulate another launch before retrying the cache-first failed write.
      final reboot = _Prefs(prefs.disk);
      await _seed(create(reboot)..load());
      expect(jsonDecode(reboot.disk[key] as String), hasLength(1));
      await Future.wait([_seed(repo), _seed(repo)]);
      expect(jsonDecode(prefs.disk[key] as String), hasLength(1));
      expect(prefs.disk[marker], true);
      expect(
          prefs.writes.indexOf(marker), greaterThan(prefs.writes.indexOf(key)));
    });

    test('$key preserves user data and retries a failed cached seed marker',
        () async {
      final valid = jsonEncode([record]);
      final prefs = _Prefs({key: valid})..failKey = marker;
      final first = create(prefs)..load();
      final second = create(prefs)..load();
      await expectLater(_seed(first), throwsStateError);
      expect(prefs.cache[marker], true);
      expect(prefs.disk[marker], isNull);
      expect(prefs.disk[key], valid);
      final reboot = _Prefs(prefs.disk);
      await _seed(create(reboot)..load());
      expect(reboot.disk[key], valid);
      await Future.wait([_seed(first), _seed(second)]);
      expect(prefs.disk[marker], true);
      expect(prefs.writes.where((k) => k == marker), hasLength(2));
      expect(first.items.map(first.encode).toList(), [record]);
      expect(second.items.map(second.encode).toList(), [record]);
      expect(prefs.disk[key], valid);
    });
  }

  test('add/remove failures keep memory intact; direct save exposes failure',
      () async {
    const key = 'seq.study.v1';
    final prefs = _Prefs();
    final repo = StudyRepo(prefs)..load();
    var notifications = 0;
    repo.addListener(() => notifications++);
    final task = StudyTask(title: 'Saved');
    prefs.failKey = key;
    await expectLater(repo.add(task), throwsStateError);
    expect(repo.items, isEmpty);
    expect(notifications, 0);
    await repo.add(task);
    final saved = prefs.disk[key];
    prefs.failKey = key;
    prefs.throwOnFailure = true;
    await expectLater(repo.remove(task.id), throwsStateError);
    expect(repo.items.single, same(task));
    task.title = 'Unsaved edit';
    prefs.failKey = key;
    await expectLater(repo.save(), throwsStateError);
    expect(prefs.disk[key], saved);
    expect(notifications, 1);
    await repo.save();
    expect(jsonDecode(prefs.disk[key] as String)[0]['title'], 'Unsaved edit');
  });

  test('queued mutations and rapid saves cannot overwrite newer data',
      () async {
    final prefs = _Prefs();
    final repo = StudyRepo(prefs)..load();
    final gate = Completer<void>();
    prefs.started = Completer<void>();
    prefs.barrier = gate.future;
    final task = StudyTask(title: 'First');
    final adding = repo.add(task);
    await prefs.started!.future;
    task.title = 'Latest';
    final saving = repo.save();
    final addingMore = repo.add(StudyTask(title: 'Second'));
    final savingAgain = repo.save();
    expect(prefs.writes, hasLength(1));
    gate.complete();
    await Future.wait([adding, saving, addingMore, savingAgain]);
    expect(prefs.maxActive, 1);
    final reloaded = StudyRepo(_Prefs(prefs.disk))..load();
    expect(reloaded.items.map((t) => t.title), ['Latest', 'Second']);
  });

  test('focus records survive failures, concurrent saves and reopening',
      () async {
    final prefs = _Prefs()..failKey = 'seq.focus.days';
    final repo = FocusRepo(prefs)..load();
    await expectLater(repo.recordSession(25), throwsStateError);
    expect(repo.days, isEmpty);
    expect(prefs.disk, isEmpty);
    await Future.wait([repo.recordSession(25), repo.recordSession(15)]);
    final reloaded = FocusRepo(_Prefs(prefs.disk))..load();
    expect(reloaded.days.values.fold(0, (n, d) => n + d.sessions), 2);
    expect(reloaded.days.values.fold(0, (n, d) => n + d.minutes), 40);
    expect(prefs.maxActive, 1);
  });

  test('settings report partial failure and serialize complete retries',
      () async {
    final prefs = _Prefs()..failKey = 'seq.focus.short';
    final repo = FocusRepo(prefs)..load();
    var notifications = 0;
    repo.addListener(() => notifications++);
    repo.focusMinutes = 30;
    await expectLater(repo.saveSettings(), throwsStateError);
    expect(notifications, 0);
    final gate = Completer<void>();
    prefs.started = Completer<void>();
    prefs.barrier = gate.future;
    final first = repo.saveSettings();
    await prefs.started!.future;
    repo.focusMinutes = 45;
    repo.shortBreakMinutes = 7;
    final last = repo.saveSettings();
    gate.complete();
    await Future.wait([first, last]);
    final reloaded = FocusRepo(_Prefs(prefs.disk))..load();
    expect(reloaded.focusMinutes, 45);
    expect(reloaded.shortBreakMinutes, 7);
    expect(prefs.maxActive, 1);
    expect(notifications, 2);
  });
}
