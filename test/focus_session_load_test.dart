import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';

const _key = 'seq.focus.session';
const _valid = {
  'phase': 0,
  'running': true,
  'endAtMs': 123,
  'remainingMs': 60000,
  'cycle': 2,
};

class _Prefs extends Fake implements SharedPreferences {
  _Prefs(Object? raw) : values = {if (raw != null) _key: raw};
  final Map<String, Object> values;
  int writes = 0;
  Completer<void>? started;
  Future<void>? acknowledge;

  @override
  String? getString(String key) => values[key] as String?;
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> remove(String key) => _write(key, null);

  Future<bool> _write(String key, String? value) async {
    writes++;
    value == null ? values.remove(key) : values[key] = value;
    // The write has happened, but its acknowledgment may still be pending.
    final wait = acknowledge;
    acknowledge = null;
    started?.complete();
    started = null;
    if (wait != null) await wait;
    return true;
  }
}

void main() {
  test(
      'invalid session data preserves memory and storage and blocks all writers',
      () async {
    final invalid = <Object>[
      'fixture-secret: broken JSON',
      '[]',
      'null',
      17,
      for (final field in [
        'phase',
        'cycle',
        'remainingMs',
        'endAtMs',
        'running'
      ])
        jsonEncode({..._valid, field: 'fixture-secret'}),
      jsonEncode({..._valid, 'endAtMs': 8640000000000001}),
    ];
    for (final raw in invalid) {
      final prefs = _Prefs(jsonEncode(_valid));
      final repo = FocusRepo(prefs)..loadSession();
      final other = FocusRepo(prefs)..loadSession();
      final original = repo.session;
      prefs.values[_key] = raw;
      expect(
          repo.loadSession,
          throwsA(isA<StateError>().having(
              (e) => e.toString(),
              'safe diagnostic',
              allOf(contains(_key), isNot(contains('fixture-secret'))))));
      expect(repo.session, same(original));
      for (final writer in [repo, other]) {
        await expectLater(writer.saveSession(null), throwsStateError);
        await expectLater(writer.saveSession(Map.of(_valid)), throwsStateError);
      }
      expect(prefs.values[_key], raw);
      expect(prefs.writes, 0);
    }
  });

  test('first save validates unread data; only explicit reload unlocks writes',
      () async {
    for (final next in [null, Map<String, dynamic>.of(_valid)]) {
      final prefs = _Prefs('{broken');
      final repo = FocusRepo(prefs);
      await expectLater(repo.saveSession(next), throwsStateError);
      expect(repo.session, isNull);
      expect(prefs.values[_key], '{broken');
      prefs.values[_key] = jsonEncode(_valid);
      await expectLater(repo.saveSession(next), throwsStateError);
      expect(prefs.writes, 0);
      repo.loadSession();
      await repo.saveSession(next);
      expect(prefs.values[_key], next == null ? null : jsonEncode(next));
      expect(prefs.writes, 1);
    }
  });

  test('valid and legacy optional fields load without rewriting storage', () {
    final cases = <Map<String, dynamic>>[
      Map.of(_valid),
      {},
      {
        'phase': null,
        'cycle': null,
        'remainingMs': null,
        'running': null,
        'endAtMs': null,
        'extension': 'retained'
      },
      {'phase': 99, 'running': true, 'endAtMs': null},
    ];
    for (final value in cases) {
      final raw = jsonEncode(value);
      final prefs = _Prefs(raw);
      final repo = FocusRepo(prefs)..loadSession();
      expect(repo.session, value);
      expect(prefs.values[_key], raw);
      expect(prefs.writes, 0);
    }
  });

  test('explicit reload of a missing key clears old memory and failure lock',
      () async {
    final prefs = _Prefs(jsonEncode(_valid));
    final repo = FocusRepo(prefs)..loadSession();
    prefs.values[_key] = '{broken';
    expect(repo.loadSession, throwsStateError);
    prefs.values
        .remove(_key); // Simulate an external recovery, not repo cleanup.
    repo.loadSession();
    expect(repo.session, isNull);
    await repo.saveSession(Map.of(_valid));
    expect(prefs.values[_key], jsonEncode(_valid));
  });

  for (final reloadEarly in [false, true]) {
    test(
        'queued write stays invalidated after read failure; reloadEarly=$reloadEarly',
        () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final prefs = _Prefs(jsonEncode(_valid))
        ..started = started
        ..acknowledge = release.future;
      final first = FocusRepo(prefs).saveSession(Map.of(_valid));
      await started.future;
      final other = FocusRepo(prefs)..loadSession();
      final queued = other.saveSession(null);
      final outcome = queued.then<Object?>((_) => null,
          onError: (Object error, StackTrace _) => error);
      final reader = FocusRepo(prefs);
      prefs.values[_key] = '{broken';
      Object? loadError;
      try {
        reader.loadSession();
      } catch (error) {
        loadError = error;
      }
      if (reloadEarly) {
        prefs.values[_key] = jsonEncode(_valid);
        reader.loadSession();
      }
      release.complete();
      await first;
      final writeError = await outcome;
      expect(loadError, isStateError);
      expect(writeError, isStateError);
      expect(prefs.writes, 1);
      expect(prefs.values[_key], reloadEarly ? jsonEncode(_valid) : '{broken');
      prefs.values[_key] = jsonEncode(_valid);
      reader.loadSession();
      await reader.saveSession(Map.of(_valid));
      expect(prefs.writes, 2);
    });
  }
}
