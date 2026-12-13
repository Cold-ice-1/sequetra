import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/repos.dart';

const _key = 'seq.focus.days';

class _Prefs extends Fake implements SharedPreferences {
  _Prefs([Map<String, Object> initial = const {}])
      : cache = Map.of(initial),
        disk = Map.of(initial);
  final Map<String, Object> cache;
  final Map<String, Object> disk;
  bool failNext = false;
  bool throwNext = false;
  String errorMessage = 'write failed';
  Completer<void>? started;
  Completer<void>? release;

  @override
  String? getString(String key) => cache[key] as String?;
  @override
  int? getInt(String key) => cache[key] as int?;
  @override
  Future<bool> setString(String key, String value) async {
    cache[key] =
        value; // The plugin updates its cache before platform acknowledgment.
    if (key == _key) {
      final gate = release;
      release = null;
      started?.complete();
      started = null;
      if (gate != null) await gate.future;
      if (failNext) {
        failNext = false;
        if (throwNext) throw StateError(errorMessage);
        return false;
      }
    }
    disk[key] = value;
    return true;
  }
}

Map<String, dynamic> _history(int sessions, int minutes) => {
      FocusRepo.keyOf(DateTime.now()): {
        'sessions': sessions,
        'minutes': minutes
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('two repositories serialize records from the latest committed history',
      () async {
    final prefs = _Prefs();
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    var firstNotifications = 0;
    var secondNotifications = 0;
    first.addListener(() => firstNotifications++);
    second.addListener(() => secondNotifications++);
    await Future.wait([first.recordSession(25), second.recordSession(15)]);
    expect(first.today.sessions, 2);
    expect(second.today.minutes, 40);
    expect(firstNotifications, 2);
    expect(secondNotifications, 2);
    final reopened = FocusRepo(_Prefs(prefs.disk))..load();
    expect(reopened.today.sessions, 2);
    expect(reopened.today.minutes, 40);
  });

  for (final throws in [false, true]) {
    test(
        'a failed ${throws ? 'exception' : 'false'} write is not imported from cache',
        () async {
      final original = jsonEncode(_history(2, 50));
      final prefs = _Prefs({_key: original})..throwNext = throws;
      final first = FocusRepo(prefs)..load();
      final second = FocusRepo(prefs)..load();
      prefs.failNext = true;
      await expectLater(first.recordSession(25), throwsStateError);
      expect(prefs.disk[_key], original);
      await second.recordSession(15);
      final reopened = FocusRepo(_Prefs(prefs.disk))..load();
      expect(reopened.today.sessions, 3);
      expect(reopened.today.minutes, 65);
    });
  }

  test('a new repository cannot load unacknowledged cache', () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    final started = Completer<void>();
    final release = Completer<void>();
    prefs
      ..started = started
      ..release = release;
    final pending = first.recordSession(25);
    await started.future;
    final other = FocusRepo(prefs);
    try {
      expect(other.load, throwsStateError);
      expect(prefs.disk[_key], original);
    } finally {
      release.complete();
      await pending;
    }
    other.load();
    expect(other.today.sessions, 3);
    expect(other.today.minutes, 75);
  });

  test('failed cache cannot be loaded until a successful retry', () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    prefs.failNext = true;
    await expectLater(first.recordSession(25), throwsStateError);
    final other = FocusRepo(prefs);
    expect(other.load, throwsStateError);
    expect(prefs.disk[_key], original);
    await first.recordSession(25);
    other.load();
    expect(other.today.sessions, 3);
    expect(other.today.minutes, 75);
  });

  test('explicit successful reload becomes the base for future records',
      () async {
    final prefs = _Prefs({_key: jsonEncode(_history(2, 50))});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    await prefs.setString(_key, jsonEncode(_history(3, 75)));
    second.load();
    await first.recordSession(15);
    final reopened = FocusRepo(_Prefs(prefs.disk))..load();
    expect(reopened.today.sessions, 4);
    expect(reopened.today.minutes, 90);
  });
  test('a disposed writer still saves and updates another live repository',
      () async {
    final prefs = _Prefs();
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    final started = Completer<void>();
    final release = Completer<void>();
    prefs
      ..started = started
      ..release = release;
    var notifications = 0;
    second.addListener(() => notifications++);
    final pending = first.recordSession(25);
    await started.future;
    first.dispose();
    release.complete();
    await pending;
    expect(second.today.sessions, 1);
    expect(second.today.minutes, 25);
    expect(notifications, 1);
    second.dispose();
  });
  test(
      'a failed reload blocks every repository from overwriting corrupt history',
      () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    prefs.cache[_key] = prefs.disk[_key] = '{broken';
    expect(second.load, throwsStateError);
    await expectLater(first.recordSession(25), throwsStateError);
    expect(prefs.disk[_key], '{broken');
    expect(prefs.cache[_key], '{broken');
    // Simulate an explicit external recovery, then reload and retry.
    prefs.cache[_key] = prefs.disk[_key] = original;
    second.load();
    await first.recordSession(25);
    expect(first.today.sessions, 3);
    expect(first.today.minutes, 75);
  });

  test(
      'a queued write is invalidated by another repository detecting corruption',
      () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    final queued = first.recordSession(25);
    prefs.cache[_key] = prefs.disk[_key] = '{broken';
    expect(second.load, throwsStateError);
    // Recover before the queued action runs; the older request must remain invalid.
    prefs.cache[_key] = prefs.disk[_key] = original;
    second.load();
    await expectLater(queued, throwsStateError);
    expect(prefs.disk[_key], original);
    await first.recordSession(15);
    expect(first.today.sessions, 3);
    expect(first.today.minutes, 65);
  });
  test('out-of-band corruption cannot be overwritten by a loaded repository',
      () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    prefs.cache[_key] = prefs.disk[_key] = '{broken';
    await expectLater(first.recordSession(25), throwsStateError);
    expect(prefs.cache[_key], '{broken');
    expect(prefs.disk[_key], '{broken');
    await expectLater(second.recordSession(15), throwsStateError);
    expect(prefs.disk[_key], '{broken');
  });

  test('valid out-of-band updates require reload before another record',
      () async {
    final prefs = _Prefs({_key: jsonEncode(_history(2, 50))});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    final external = jsonEncode(_history(3, 75));
    await prefs.setString(_key, external);
    await expectLater(first.recordSession(15), throwsStateError);
    expect(prefs.disk[_key], external);
    second.load();
    await first.recordSession(15);
    expect(first.today.sessions, 4);
    expect(first.today.minutes, 90);
  });
  test(
      'queued write after another repository failure excludes the failed intent',
      () async {
    final prefs = _Prefs()..failNext = true;
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    final failed = first.recordSession(25);
    final succeeding = second.recordSession(15);
    await expectLater(failed, throwsStateError);
    await succeeding;
    final reopened = FocusRepo(_Prefs(prefs.disk))..load();
    expect(reopened.today.sessions, 1);
    expect(reopened.today.minutes, 15);
  });

  test('explicit cache restoration permits a new repository to load', () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    prefs.failNext = true;
    await expectLater(first.recordSession(25), throwsStateError);
    // Model an explicit reload from durable storage, not a data reset.
    prefs.cache[_key] = prefs.disk[_key]!;
    final other = FocusRepo(prefs)..load();
    expect(other.today.sessions, 2);
    expect(other.today.minutes, 50);
    await other.recordSession(15);
    expect(other.today.sessions, 3);
    expect(other.today.minutes, 65);
  });

  test('real SharedPreferences facade preserves both repository records',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    await Future.wait([first.recordSession(25), second.recordSession(15)]);
    await prefs.reload();
    final reopened = FocusRepo(prefs)..load();
    expect(reopened.today.sessions, 2);
    expect(reopened.today.minutes, 40);
  });
  test('unexpected corruption after a failed write is never overwritten',
      () async {
    final original = jsonEncode(_history(2, 50));
    final prefs = _Prefs({_key: original});
    final first = FocusRepo(prefs)..load();
    final second = FocusRepo(prefs)..load();
    prefs.failNext = true;
    await expectLater(first.recordSession(25), throwsStateError);
    prefs.cache[_key] = prefs.disk[_key] = '{broken';
    await expectLater(second.recordSession(15), throwsStateError);
    expect(prefs.cache[_key], '{broken');
    expect(prefs.disk[_key], '{broken');
  });
  test('platform write errors expose no payload', () async {
    const sensitiveFixture = 'fixture-private-value';
    final prefs = _Prefs()
      ..failNext = true
      ..throwNext = true
      ..errorMessage = sensitiveFixture;
    final repo = FocusRepo(prefs)..load();
    await expectLater(
      repo.recordSession(25),
      throwsA(isA<StateError>().having(
        (error) => error.toString(),
        'sanitized diagnostic',
        allOf(contains(_key), isNot(contains(sensitiveFixture))),
      )),
    );
    expect(prefs.disk, isEmpty);
    expect(repo.days, isEmpty);
  });
  test('shared notifications follow listener attachment and disposal',
      () async {
    final prefs = _Prefs();
    final writer = FocusRepo(prefs)..load();
    final reader = FocusRepo(prefs)..load();
    var notifications = 0;
    void listener() => notifications++;
    reader.addListener(listener);
    reader.removeListener(listener);
    await writer.recordSession(10);
    expect(notifications, 0);
    expect(reader.today.sessions, 1);
    reader.addListener(listener);
    await writer.recordSession(15);
    expect(notifications, 1);
    expect(reader.today.sessions, 2);
    reader.dispose();
    await writer.recordSession(20);
    expect(notifications, 1);
    expect(writer.today.sessions, 3);
    writer.dispose();
  });
  test('a listener can unsubscribe during shared notification', () async {
    final prefs = _Prefs();
    final writer = FocusRepo(prefs)..load();
    final reader = FocusRepo(prefs)..load();
    var notifications = 0;
    void listener() {
      notifications++;
      reader.removeListener(listener);
    }

    reader.addListener(listener);
    await writer.recordSession(10);
    await writer.recordSession(15);
    expect(notifications, 1);
    reader.addListener(listener);
    await writer.recordSession(20);
    expect(notifications, 2);
    expect(reader.today.minutes, 45);
    reader.dispose();
    writer.dispose();
  });
}
