import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';

const _key = 'seq.study.v1';

// Keep plugin cache writes separate from the durable snapshot, including a
// cache change on rejection. Holds exercise the repository's real write queue.
class _Prefs extends Fake implements SharedPreferences {
  _Prefs(List<StudyTask> tasks)
      : disk = {
          _key: jsonEncode(tasks.map((task) => task.toJson()).toList()),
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
  final secondWriteStarted = Completer<void>();
  Completer<void>? firstWriteRelease;
  Completer<void>? secondWriteRelease;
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
    final second = writes.length == 2;
    if (second) secondWriteStarted.complete();
    try {
      if (first && firstWriteRelease != null) await firstWriteRelease!.future;
      if (second && secondWriteRelease != null)
        await secondWriteRelease!.future;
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

StudyTask _task(String id, String title) => StudyTask(
      id: id,
      title: title,
      done: true,
      due: DateTime(2030, 1, 29),
      repeatLabel: '每周',
      subtasks: [
        SubTask(title: '已完成步骤', done: true),
        SubTask(title: '待完成步骤'),
      ],
    );

List<Map<String, dynamic>> _json(Iterable<StudyTask> tasks) =>
    tasks.map((task) => task.toJson()).toList();

StudyRepo _load(_Prefs prefs) {
  final repo = StudyRepo(prefs)..load();
  addTearDown(repo.dispose);
  return repo;
}

void main() {
  for (final throwing in [false, true]) {
    test(
        'rejected update ${throwing ? 'exception' : 'false'} retains memory and disk until retry',
        () async {
      final original = _task('edited', '原任务');
      final other = _task('other', '其他记录');
      final prefs = _Prefs([original, other])
        ..rejectNext = true
        ..throwOnRejection = throwing;
      final before = Map<String, Object>.of(prefs.disk);
      final repo = _load(prefs);
      final originalObject = repo.items.first;
      final otherObject = repo.items.last;
      final originalSubtask = originalObject.subtasks.first;
      final notifiedData = <List<Map<String, dynamic>>>[];
      repo.addListener(() => notifiedData.add(_json(repo.items)));
      final draft = StudyTask(
        id: original.id,
        title: '已修改任务',
        done: original.done,
        due: DateTime(2031, 10, 1),
        repeatLabel: '每天',
        subtasks: [
          SubTask(title: '修改后的步骤', done: true),
          SubTask(title: '新增步骤'),
        ],
      );

      await expectLater(repo.update(draft), throwsStateError);
      expect(repo.items.first, same(originalObject));
      expect(repo.items.last, same(otherObject));
      expect(repo.items.first.subtasks.first, same(originalSubtask));
      expect(_json(repo.items), _json([original, other]));
      expect(prefs.disk, before);
      expect(prefs.cache[_key], isNot(before[_key]));
      expect(repo.isUpdating(original.id), isFalse);
      expect(notifiedData, isNotEmpty);
      expect(notifiedData, everyElement(_json([original, other])));

      await repo.update(draft);
      expect(_json(repo.items), _json([draft, other]));
      expect(repo.items.last, same(otherObject));
      expect(originalObject.toJson(), original.toJson());
      expect(jsonDecode(prefs.disk[_key]! as String), _json([draft, other]));
      expect(prefs.disk['untouched.preference'], 'retained');
      expect(repo.isUpdating(original.id), isFalse);
      expect(notifiedData.last, _json([draft, other]));
      final reread = _load(_Prefs.fromDisk(prefs.disk));
      expect(_json(reread.items), _json([draft, other]));
    });
  }

  test('queued add, update and remove preserve neighbours and frozen draft',
      () async {
    final original = _task('edited', '原记录');
    final removed = _task('removed', '待删除记录');
    final added = _task('added', '新增记录');
    final prefs = _Prefs([original, removed]);
    final release = Completer<void>();
    prefs.firstWriteRelease = release;
    final repo = _load(prefs);
    final add = repo.add(added);
    await prefs.firstWriteStarted.future;
    final draft = _task(original.id, '提交时的草稿');
    final expected = draft.toJson();
    final update = repo.update(draft);
    draft
      ..title = '提交后改变的草稿'
      ..done = false
      ..due = DateTime(2090, 1, 1)
      ..repeatLabel = null;
    draft.subtasks.first
      ..title = '提交后改变的子任务'
      ..done = false;
    draft.subtasks.removeLast();
    draft.subtasks.add(SubTask(title: '提交后新增'));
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
    final original = _task('deleted', '被删除记录');
    final other = _task('other', '保留记录');
    final prefs = _Prefs([original, other]);
    final release = Completer<void>();
    prefs.firstWriteRelease = release;
    final repo = _load(prefs);
    final deletion = repo.remove(original.id);
    await prefs.firstWriteStarted.future;
    final rejection =
        expectLater(repo.update(_task(original.id, '过期编辑')), throwsStateError);
    release.complete();
    await deletion;
    await rejection;

    expect(_json(repo.items), _json([other]));
    expect(jsonDecode(prefs.disk[_key]! as String), _json([other]));
    expect(prefs.writes, hasLength(1));
    final added = _task('after-failure', '后续新增');
    await repo.add(added);
    expect(_json(repo.items), _json([other, added]));
    expect(prefs.writes, hasLength(2));
  });

  test('rapid updates to the same identity persist the latest full snapshot',
      () async {
    final original = _task('edited', '原记录');
    final other = _task('other', '其他记录');
    final prefs = _Prefs([original, other]);
    final release = Completer<void>();
    prefs.firstWriteRelease = release;
    final repo = _load(prefs);
    final firstDraft = _task(original.id, '第一次修改');
    final first = repo.update(firstDraft);
    await prefs.firstWriteStarted.future;
    final lastDraft = StudyTask(
        id: original.id,
        title: '最终修改',
        done: false,
        due: null,
        repeatLabel: null,
        subtasks: [SubTask(title: '最终步骤', done: true)]);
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
  });
  test('pending edit remains active through queued failure and later success',
      () async {
    final original = _task('edited', '原记录');
    final other = _task('other', '其他记录');
    final firstRelease = Completer<void>();
    final secondRelease = Completer<void>();
    final prefs = _Prefs([original, other])
      ..firstWriteRelease = firstRelease
      ..secondWriteRelease = secondRelease
      ..rejectNext = true;
    final repo = _load(prefs);
    final states = <bool>[];
    repo.addListener(() => states.add(repo.isUpdating(original.id)));
    expect(repo.isUpdating(original.id), isFalse);
    final first = repo.update(_task(original.id, '失败编辑'));
    final failure = expectLater(first, throwsStateError);
    expect(repo.isUpdating(original.id), isTrue);
    expect(repo.isUpdating(other.id), isFalse);
    await prefs.firstWriteStarted.future;

    final lastDraft = _task(original.id, '后续编辑');
    final second = repo.update(lastDraft);
    expect(repo.isUpdating(original.id), isTrue);
    firstRelease.complete();
    await failure;
    await prefs.secondWriteStarted.future;
    expect(repo.isUpdating(original.id), isTrue);
    expect(states, everyElement(isTrue));
    expect(_json(repo.items), _json([original, other]));
    expect(jsonDecode(prefs.disk[_key]! as String), _json([original, other]));

    secondRelease.complete();
    await second;
    expect(repo.isUpdating(original.id), isFalse);
    expect(states.last, isFalse);
    expect(_json(repo.items), _json([lastDraft, other]));
    final reread = _load(_Prefs.fromDisk(prefs.disk));
    expect(_json(reread.items), _json([lastDraft, other]));
  });
}
