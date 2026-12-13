import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';

const _key = 'seq.schedule.v1';

// Keep plugin cache writes separate from the durable snapshot, including a
// cache change on rejection. Holds exercise the repository's real write queue.
class _Prefs extends Fake implements SharedPreferences {
  _Prefs(List<ScheduleEvent> events)
      : disk = {
          _key: jsonEncode(events.map((event) => event.toJson()).toList()),
          'untouched.preference': 'retained',
        } {
    cache.addAll(disk);
  }

  _Prefs.fromDisk(Map<String, Object> initial) : disk = Map.of(initial) {
    cache.addAll(disk);
  }

  final Map<String, Object> disk;
  final cache = <String, Object>{};
  final writes = <String>[];
  final firstWriteStarted = Completer<void>();
  Completer<void>? firstWriteRelease;
  bool rejectNext = false;
  bool throwOnRejection = false;
  int active = 0;
  int maxActive = 0;

  @override
  String? getString(String key) => cache[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    expect(key, _key);
    cache[key] = value;
    writes.add(value);
    active++;
    if (active > maxActive) maxActive = active;
    final first = writes.length == 1;
    if (first) firstWriteStarted.complete();
    try {
      if (first && firstWriteRelease != null) await firstWriteRelease!.future;
      if (rejectNext) {
        rejectNext = false;
        if (throwOnRejection) throw StateError('Storage unavailable');
        return false;
      }
      disk[key] = value;
      return true;
    } finally {
      active--;
    }
  }
}

ScheduleEvent _event(String id, String title) => ScheduleEvent(
      id: id,
      title: title,
      date: DateTime(2025, 1, 29),
      startMinutes: 9 * 60,
      endMinutes: 10 * 60,
      note: '原备注',
    );

List<Map<String, dynamic>> _json(Iterable<ScheduleEvent> events) =>
    events.map((event) => event.toJson()).toList();

ScheduleRepo _load(_Prefs prefs) {
  final repo = ScheduleRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  for (final throwing in [false, true]) {
    test(
        'rejected update ${throwing ? 'exception' : 'false'} retains memory and disk until retry',
        () async {
      final original = _event('edited', '原日程');
      final other = _event('other', '其他记录');
      final prefs = _Prefs([original, other])
        ..rejectNext = true
        ..throwOnRejection = throwing;
      final before = Map<String, Object>.of(prefs.disk);
      final repo = _load(prefs);
      final originalObject = repo.items.first;
      final otherObject = repo.items.last;
      var notifications = 0;
      repo.addListener(() => notifications++);
      final draft = ScheduleEvent(
        id: original.id,
        title: '已修改日程',
        date: DateTime(2026, 10, 1),
        startMinutes: 23 * 60 + 59,
        endMinutes: null,
        note: null,
      );

      await expectLater(repo.update(draft), throwsStateError);
      expect(repo.items.first, same(originalObject));
      expect(repo.items.last, same(otherObject));
      expect(_json(repo.items), _json([original, other]));
      expect(prefs.disk, before);
      expect(prefs.cache[_key], isNot(before[_key]));
      expect(notifications, 0);

      await repo.update(draft);
      expect(_json(repo.items), _json([draft, other]));
      expect(repo.items.last, same(otherObject));
      expect(originalObject.toJson(), original.toJson());
      expect(jsonDecode(prefs.disk[_key]! as String), _json([draft, other]));
      expect(prefs.disk['untouched.preference'], 'retained');
      expect(notifications, 1);
      final reread = _load(_Prefs.fromDisk(prefs.disk));
      expect(_json(reread.items), _json([draft, other]));
    });
  }

  test('queued add, update and remove preserve neighbours and frozen draft',
      () async {
    final original = _event('edited', '原记录');
    final removed = _event('removed', '待删除记录');
    final added = _event('added', '新增记录');
    final prefs = _Prefs([original, removed]);
    final release = Completer<void>();
    prefs.firstWriteRelease = release;
    final repo = _load(prefs);
    final add = repo.add(added);
    await prefs.firstWriteStarted.future;
    final draft = _event(original.id, '提交时的草稿');
    final expected = draft.toJson();
    final update = repo.update(draft);
    draft
      ..title = '提交后改变的草稿'
      ..date = DateTime(2090, 1, 1)
      ..startMinutes = 0
      ..endMinutes = null
      ..note = '提交后改变的备注';
    final remove = repo.remove(removed.id);
    expect(_json(repo.items), _json([original, removed]));
    expect(prefs.writes, hasLength(1));
    release.complete();
    await Future.wait([add, update, remove]);

    expect(_json(repo.items), [expected, added.toJson()]);
    expect(jsonDecode(prefs.writes[0]), _json([original, removed, added]));
    expect(jsonDecode(prefs.writes[1]),
        [expected, removed.toJson(), added.toJson()]);
    expect(jsonDecode(prefs.disk[_key]! as String), [expected, added.toJson()]);
    expect(prefs.maxActive, 1);
  });

  test('a queued deletion prevents stale update from recreating the record',
      () async {
    final original = _event('deleted', '被删除记录');
    final other = _event('other', '保留记录');
    final prefs = _Prefs([original, other]);
    final release = Completer<void>();
    prefs.firstWriteRelease = release;
    final repo = _load(prefs);
    final deletion = repo.remove(original.id);
    await prefs.firstWriteStarted.future;
    final rejection =
        expectLater(repo.update(_event(original.id, '过期编辑')), throwsStateError);
    release.complete();
    await deletion;
    await rejection;

    expect(_json(repo.items), _json([other]));
    expect(jsonDecode(prefs.disk[_key]! as String), _json([other]));
    expect(prefs.writes, hasLength(1));
    final added = _event('after-failure', '后续新增');
    await repo.add(added);
    expect(_json(repo.items), _json([other, added]));
    expect(prefs.writes, hasLength(2));
  });

  test('rapid updates to the same identity persist the latest full snapshot',
      () async {
    final original = _event('edited', '原记录');
    final other = _event('other', '其他记录');
    final prefs = _Prefs([original, other]);
    final release = Completer<void>();
    prefs.firstWriteRelease = release;
    final repo = _load(prefs);
    final firstDraft = _event(original.id, '第一次修改');
    final first = repo.update(firstDraft);
    await prefs.firstWriteStarted.future;
    final lastDraft = ScheduleEvent(
        id: original.id,
        title: '最终修改',
        date: DateTime(2026, 9, 25),
        startMinutes: 0,
        endMinutes: 23 * 60 + 59,
        note: '最终备注');
    final expected = lastDraft.toJson();
    final last = repo.update(lastDraft);
    lastDraft.title = '已提交后改变的文字';
    release.complete();
    await Future.wait([first, last]);

    expect(_json(repo.items), [expected, other.toJson()]);
    expect(jsonDecode(prefs.disk[_key]! as String), [expected, other.toJson()]);
    expect(prefs.writes, hasLength(2));
    expect(prefs.maxActive, 1);
    final reread = _load(_Prefs.fromDisk(prefs.disk));
    expect(_json(reread.items), [expected, other.toJson()]);
    expect(reread.forDay(lastDraft.date).single.id, original.id);
  });
}
