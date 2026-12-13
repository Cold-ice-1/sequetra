import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';

const _historyKey = 'seq.focus.days';
const _sessionKey = 'seq.focus.session';
const _journalKey = 'seq.focus.settlement.v1';

Map<String, dynamic> _session(int cycle) => {
      'phase': 0,
      'running': true,
      'endAtMs': 1,
      'remainingMs': 0,
      'cycle': cycle,
    };

// Exercise the real repository methods with cache-first platform writes.
class _Prefs extends Fake implements SharedPreferences {
  _Prefs(Map<String, Object> initial)
      : cache = Map.of(initial),
        disk = Map.of(initial);

  final Map<String, Object> cache;
  final Map<String, Object> disk;
  final writes = <String>[];
  bool failHistory = false;
  bool throwOnFailure = false;

  @override
  String? getString(String key) => cache[key] as String?;
  @override
  int? getInt(String key) => cache[key] as int?;
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> remove(String key) => _write(key, null);

  Future<bool> _write(String key, Object? value) async {
    value == null ? cache.remove(key) : cache[key] = value;
    writes.add(key);
    if (key == _historyKey && failHistory) {
      failHistory = false;
      if (throwOnFailure) throw StateError('Storage unavailable');
      return false;
    }
    value == null ? disk.remove(key) : disk[key] = value;
    return true;
  }
}

void main() {
  for (final corruptHistory in [true, false]) {
    test(
        '${corruptHistory ? 'history' : 'session'} corruption prevents partial load',
        () async {
      final originalHistory = {
        '2026-01-01': {'sessions': 2, 'minutes': 50},
      };
      final prefs = _Prefs({
        _historyKey: jsonEncode(originalHistory),
        _sessionKey: jsonEncode(_session(2)),
        'seq.focus.len': 30,
      });
      final repo = FocusRepo(prefs)..load();
      final previousSession = repo.session;
      final changed = {
        _historyKey: corruptHistory ? '{' : '{}',
        _sessionKey: corruptHistory ? jsonEncode(_session(3)) : '{',
        'seq.focus.len': 45,
      };
      prefs.cache.addAll(changed);
      prefs.disk.addAll(changed);

      expect(repo.load, throwsStateError);
      expect(repo.session, same(previousSession));
      expect(repo.focusMinutes, 30);
      expect(repo.days.map((k, v) => MapEntry(k, v.toJson())), originalHistory);
      await expectLater(
          repo.settleSession(previousSession, minutes: 30), throwsStateError);
      expect(prefs.disk, changed);
      expect(prefs.writes, isEmpty);
    });
  }

  for (final throws in [false, true]) {
    test(
        'history ${throws ? 'exception' : 'false'} keeps session for safe retry',
        () async {
      final original = jsonEncode(_session(0));
      final prefs = _Prefs({_sessionKey: original})
        ..failHistory = true
        ..throwOnFailure = throws;
      final repo = FocusRepo(prefs)..load();
      final previousSession = repo.session;

      await expectLater(
          repo.settleSession(previousSession, minutes: 25), throwsStateError);
      expect(repo.session, same(previousSession));
      expect(repo.days, isEmpty);
      expect(prefs.disk[_sessionKey], original);
      expect(prefs.disk[_historyKey], isNull);
      expect(prefs.disk[_journalKey], isNotNull);
      expect(prefs.disk.keys, unorderedEquals([_sessionKey, _journalKey]));
      expect(prefs.cache[_historyKey], isNotNull);
      expect(prefs.writes.where((key) => key != _journalKey), [_historyKey]);

      expect(await repo.settleSession(previousSession, minutes: 25), isTrue);
      final reloaded = FocusRepo(_Prefs(prefs.disk))..load();
      expect(reloaded.today.sessions, 1);
      expect(reloaded.today.minutes, 25);
      expect(reloaded.session, isNull);
      expect(prefs.writes.where((key) => key != _journalKey),
          [_historyKey, _historyKey, _sessionKey]);
    });
  }

  test('lazy history load preserves the session being settled', () async {
    final prefs = _Prefs({_sessionKey: jsonEncode(_session(0))});
    final repo = FocusRepo(prefs)..loadSession();

    expect(await repo.settleSession(repo.session, minutes: 25), isTrue);
    expect(repo.session, isNull);
    expect(repo.today.sessions, 1);
    expect(prefs.writes.where((key) => key != _journalKey),
        [_historyKey, _sessionKey]);
    final reloaded = FocusRepo(_Prefs(prefs.disk))..load();
    expect(reloaded.session, isNull);
    expect(reloaded.today.sessions, 1);
  });
}
