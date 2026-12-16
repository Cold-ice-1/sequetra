import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'focus_settlement_journal.dart';

const _focusJournalKey = 'seq.focus.settlement.v1';
final _focusSettlementContextKey = Object();

/// A persisted replacement cannot safely be distinguished from the old
/// session. Preserve the journal and session until the ambiguity is resolved.
class FocusSettlementRecoveryAmbiguous extends StateError {
  FocusSettlementRecoveryAmbiguous()
    : super('Focus settlement ownership is ambiguous; data retained');
}

// SharedPreferences updates its cache before a platform write completes. Keep
// writes (including seed data + marker pairs) ordered for each preferences instance.
final _writeQueues = Expando<_WriteQueue>();

class _WriteQueue {
  Future<void> _tail = Future<void>.value();

  Future<void> run(Future<void> Function() action) {
    final result = _tail.then((_) => action());
    // A failure belongs to its caller; it must not poison subsequent writes.
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }
}

_WriteQueue _queueFor(SharedPreferences prefs) =>
    _writeQueues[prefs] ??= _WriteQueue();

Future<void> _checkWrite(String key, Future<bool> write) async {
  if (!await write) throw StateError('Failed to save preferences: $key');
}

/// A JSON-list collection persisted in SharedPreferences. Loads once,
/// saves on every mutation, notifies listeners — deliberately boring
/// storage for the app's four modules.
abstract class JsonRepo<T> extends ChangeNotifier {
  JsonRepo(this.prefs, this.key);
  final SharedPreferences prefs;
  final String key;
  final List<T> items = [];
  bool _loaded = false;
  bool _loadFailed = false;
  bool _seedMarkerFailed = false;

  Map<String, dynamic> encode(T item);
  T decode(Map<String, dynamic> json);

  void load() {
    final decoded = _readItems();
    items
      ..clear()
      ..addAll(decoded);
    _loaded = true;
    _loadFailed = false;
  }

  List<T> _readItems() {
    try {
      final raw = prefs.getString(key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List)
          .map((e) => decode(e as Map<String, dynamic>))
          .toList();
    } catch (error) {
      _loadFailed = true;
      // Do not include the JSON payload in diagnostics.
      throw StateError(
        'Cannot decode $key (${error.runtimeType}); data retained',
      );
    }
  }

  void _ensureLoaded() {
    if (_loadFailed)
      throw StateError('Saving $key blocked after a failed load');
    if (!_loaded) load();
  }

  Future<void> _writeItems(List<T> next) => _checkWrite(
    key,
    prefs.setString(key, jsonEncode(next.map(encode).toList())),
  );

  Future<void> save() async {
    await _queueFor(prefs).run(() async {
      _ensureLoaded();
      // Include earlier queued mutations, then freeze before the storage await.
      final encoded = jsonEncode(items.map(encode).toList());
      await _checkWrite(key, prefs.setString(key, encoded));
      notifyListeners();
    });
  }

  Future<void> _changeItems(void Function(List<T>) change) =>
      _queueFor(prefs).run(() async {
        _ensureLoaded();
        final next = List<T>.of(items);
        change(next);
        await _writeItems(next);
        items
          ..clear()
          ..addAll(next);
        notifyListeners();
      });

  /// Re-inserts a deleted item at its original position (delete undo).
  /// No-op when an item with the same id is already present, so a
  /// double undo or a re-added record can never duplicate it.
  Future<void> _restoreAt(T item, int index, String Function(T) idOf) =>
      _changeItems((next) {
        if (next.any((e) => idOf(e) == idOf(item))) return;
        next.insert(index.clamp(0, next.length), item);
      });

  Future<void> _seedIfFirstRun(String marker, T Function() sample) =>
      _queueFor(prefs).run(() async {
        _ensureLoaded();
        // A failed marker write may still be visible in the plugin's cache.
        if (!_seedMarkerFailed && prefs.getBool(marker) == true) {
          final stored = _readItems();
          items
            ..clear()
            ..addAll(stored);
          return;
        }
        // Another repository may have saved data while this call was queued.
        final stored = _readItems();
        final next = stored.isNotEmpty ? stored : List<T>.of(items);
        // An existing empty collection can be an intentional user deletion.
        if (next.isEmpty && prefs.getString(key) == null) next.add(sample());
        // Also re-save a cached seed from an earlier failed platform write.
        await _writeItems(next);
        items
          ..clear()
          ..addAll(next);
        _seedMarkerFailed = true;
        await _checkWrite(marker, prefs.setBool(marker, true));
        _seedMarkerFailed = false;
        notifyListeners();
      });
}

class DaysRepo extends JsonRepo<ImportantDay> {
  DaysRepo(SharedPreferences prefs) : super(prefs, 'seq.days.v1');
  @override
  Map<String, dynamic> encode(ImportantDay e) => e.toJson();
  @override
  ImportantDay decode(Map<String, dynamic> j) => ImportantDay.fromJson(j);

  List<ImportantDay> sorted(DateTime now) {
    // Precompute: daysUntil runs lunar conversion, and a sort
    // comparator would recompute it O(n log n) times per build.
    final keyed = [for (final day in items) (day.daysUntil(now), day)]
      ..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final entry in keyed) entry.$2];
  }

  Future<void> add(ImportantDay day) => _changeItems((next) => next.add(day));

  Future<void> update(ImportantDay day) {
    final snapshot = ImportantDay.fromJson(day.toJson());
    return _changeItems((next) {
      final index = next.indexWhere((item) => item.id == snapshot.id);
      if (index < 0) throw StateError('Cannot update a missing important day');
      next[index] = snapshot;
    });
  }

  Future<void> remove(String id) =>
      _changeItems((next) => next.removeWhere((e) => e.id == id));

  /// Undo for [remove]: restores a snapshot at its original index.
  Future<void> restore(ImportantDay day, int index) =>
      _restoreAt(ImportantDay.fromJson(day.toJson()), index, (e) => e.id);

  Future<void> seedIfFirstRun() => _seedIfFirstRun(
    'seq.days.seeded',
    () => ImportantDay(
      title: '新年',
      date: DateTime(DateTime.now().year + 1, 1, 1),
      yearlyRepeat: true,
    ),
  );
}

class StudyRepo extends JsonRepo<StudyTask> {
  StudyRepo(SharedPreferences prefs) : super(prefs, 'seq.study.v1');

  String goalTitle = '本学期学习目标';
  final _pendingUpdates = <String, int>{};

  // A dismissed editor can leave a write queued. Prevent card actions from
  // mutating the old task while that edit is replacing it.
  bool isUpdating(String id) => _pendingUpdates.containsKey(id);

  @override
  Map<String, dynamic> encode(StudyTask e) => e.toJson();
  @override
  StudyTask decode(Map<String, dynamic> j) => StudyTask.fromJson(j);

  @override
  void load() {
    try {
      final goal = prefs.getString('seq.study.goal') ?? goalTitle;
      super.load();
      goalTitle = goal;
    } catch (_) {
      _loadFailed = true;
      throw StateError('Cannot load study preferences; data retained');
    }
  }

  Future<void> setGoal(String title) => _queueFor(prefs).run(() async {
    _ensureLoaded();
    await _checkWrite(
      'seq.study.goal',
      prefs.setString('seq.study.goal', title),
    );
    goalTitle = title;
    notifyListeners();
  });

  int get doneCount => items.where((e) => e.done).length;

  /// Entries whose forgetting-curve review is due today or earlier,
  /// most overdue first. Computed on open — no background work.
  List<StudyTask> dueReviews([DateTime? today]) {
    final day = ReviewPlan.dayOf(today ?? DateTime.now());
    final due =
        items.where((t) => !t.done && (t.review?.isDue(day) ?? false)).toList()
          ..sort((a, b) => a.review!.nextDue.compareTo(b.review!.nextDue));
    return due;
  }

  /// 今天记了啥: entries created today, newest first.
  List<StudyTask> createdToday([DateTime? today]) {
    final day = ReviewPlan.dayOf(today ?? DateTime.now());
    return items.where((t) => ReviewPlan.dayOf(t.createdAt) == day).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> add(StudyTask task) {
    if (task.createdAt.millisecondsSinceEpoch == 0) {
      task.createdAt = DateTime.now();
    }
    if (task.done && task.completedAt == null) {
      task.completedAt = DateTime.now();
    }
    return _changeItems((next) => next.add(task));
  }

  /// Per-day study activity for the heatmap: completed tasks +
  /// review judgements + new 记单词/日志 entries, keyed by local
  /// calendar day. Only the latest review judgement per entry is
  /// retained by the model, so older review days are not invented.
  Map<DateTime, int> activityByDay() {
    final counts = <DateTime, int>{};
    void bump(DateTime? at) {
      if (at == null || at.millisecondsSinceEpoch == 0) return;
      final day = ReviewPlan.dayOf(at);
      counts[day] = (counts[day] ?? 0) + 1;
    }

    for (final task in items) {
      bump(task.completedAt);
      bump(task.review?.lastReviewedAt);
      if (task.kind != StudyKind.task) bump(task.createdAt);
    }
    return counts;
  }

  Future<void> update(StudyTask task) async {
    final snapshot = StudyTask.fromJson(task.toJson());
    _pendingUpdates[snapshot.id] = (_pendingUpdates[snapshot.id] ?? 0) + 1;
    notifyListeners();
    try {
      await _changeItems((next) {
        final index = next.indexWhere((item) => item.id == snapshot.id);
        if (index < 0) throw StateError('Cannot update a missing study task');
        // Stamp/clear completion time on the done transition so the
        // heatmap records the day the work actually finished.
        final wasDone = next[index].done;
        if (snapshot.done && !wasDone) {
          snapshot.completedAt = DateTime.now();
        } else if (!snapshot.done && wasDone) {
          snapshot.completedAt = null;
        }
        next[index] = snapshot;
      });
    } finally {
      final remaining = _pendingUpdates[snapshot.id]! - 1;
      if (remaining == 0) {
        _pendingUpdates.remove(snapshot.id);
      } else {
        _pendingUpdates[snapshot.id] = remaining;
      }
      notifyListeners();
    }
  }

  Future<void> remove(String id) =>
      _changeItems((next) => next.removeWhere((e) => e.id == id));

  /// Undo for [remove]: restores a snapshot at its original index.
  Future<void> restore(StudyTask task, int index) =>
      _restoreAt(StudyTask.fromJson(task.toJson()), index, (e) => e.id);

  Future<void> seedIfFirstRun() => _seedIfFirstRun(
    'seq.study.seeded',
    () => StudyTask(title: '示例任务：点圆圈完成它'),
  );
}

class ScheduleRepo extends JsonRepo<ScheduleEvent> {
  ScheduleRepo(SharedPreferences prefs) : super(prefs, 'seq.schedule.v1');
  @override
  Map<String, dynamic> encode(ScheduleEvent e) => e.toJson();
  @override
  ScheduleEvent decode(Map<String, dynamic> j) => ScheduleEvent.fromJson(j);

  List<ScheduleEvent> forDay(DateTime day) {
    final list = items
        .where(
          (e) =>
              e.date.year == day.year &&
              e.date.month == day.month &&
              e.date.day == day.day,
        )
        .toList();
    list.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return list;
  }

  Future<void> add(ScheduleEvent event) =>
      _changeItems((next) => next.add(event));

  Future<void> update(ScheduleEvent event) {
    final snapshot = ScheduleEvent.fromJson(event.toJson());
    return _changeItems((next) {
      final index = next.indexWhere((item) => item.id == snapshot.id);
      if (index < 0) throw StateError('Cannot update a missing schedule event');
      next[index] = snapshot;
    });
  }

  Future<void> remove(String id) =>
      _changeItems((next) => next.removeWhere((e) => e.id == id));

  /// Undo for [remove]: restores a snapshot at its original index.
  Future<void> restore(ScheduleEvent event, int index) =>
      _restoreAt(ScheduleEvent.fromJson(event.toJson()), index, (e) => e.id);
}

/// Focus history + settings, keyed by day.
class FocusRepo extends ChangeNotifier {
  FocusRepo(this.prefs);
  final SharedPreferences prefs;
  bool _loaded = false;
  bool _loadFailed = false;

  // SharedPreferences exposes cache-first writes. Repositories using the same
  // instance must base queued increments on an acknowledged snapshot, not a
  // stale per-repository copy or a cache value from a failed write.
  static final _historyStates = Expando<_FocusHistoryState>();
  _FocusHistoryState get _historyState =>
      _historyStates[prefs] ??= _FocusHistoryState();

  static Map<String, FocusDay> _copyHistory(Map<String, FocusDay> source) =>
      source.map(
        (key, day) => MapEntry(
          key,
          FocusDay(sessions: day.sessions, minutes: day.minutes),
        ),
      );

  Map<String, FocusDay> get days => _historyState.visible;

  bool _historySubscribed = false;

  void _onSharedHistoryChanged() {
    notifyListeners();
    // A listener can remove itself during notification; ChangeNotifier only
    // updates hasListeners after the notification stack has unwound.
    _unsubscribeHistoryIfIdle();
  }

  void _unsubscribeHistoryIfIdle() {
    if (_historySubscribed && !hasListeners) {
      _historyState.removeListener(_onSharedHistoryChanged);
      _historySubscribed = false;
    }
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (!_historySubscribed) {
      _historyState.addListener(_onSharedHistoryChanged);
      _historySubscribed = true;
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _unsubscribeHistoryIfIdle();
  }

  @override
  void dispose() {
    if (_historySubscribed) {
      _historyState.removeListener(_onSharedHistoryChanged);
      _historySubscribed = false;
    }
    super.dispose();
  }

  /// Next phase/cycle after [settleExpiredSession] settled a session at
  /// startup, consumed once by the focus page on first restore so it
  /// opens on the break (or focus) the expired phase advanced to.
  ({int phase, int cycle})? _settledAdvance;

  ({int phase, int cycle})? takeSettledAdvance() {
    final advance = _settledAdvance;
    _settledAdvance = null;
    return advance;
  }

  int focusMinutes = 25;
  int shortBreakMinutes = 5;
  int longBreakMinutes = 15;
  int cyclesBeforeLong = 4;

  static String keyOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  FocusDay get today => days[keyOf(DateTime.now())] ?? FocusDay();

  String? _readFocusJournal() {
    try {
      return prefs.getString(_focusJournalKey);
    } catch (error) {
      throw StateError(
        'Cannot read focus settlement checkpoint (${error.runtimeType})',
      );
    }
  }

  Future<T> _sessionOperation<T>(Future<T> Function() action) async {
    final state = _sessionState;
    state.writesPending++;
    final operation = state.tail.then<T>((_) => action());
    state.tail = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    try {
      return await operation;
    } catch (error) {
      if (error is FocusSettlementRecoveryAmbiguous) rethrow;
      throw StateError(
        'Cannot process focus settlement checkpoint (${error.runtimeType})',
      );
    } finally {
      state.writesPending--;
    }
  }

  Future<void> _writeFocusJournal(
    String? raw, {
    String? requiredHistory,
  }) async {
    final state = _sessionState;
    if (raw == null) {
      if (requiredHistory == null) {
        throw StateError(
          'Cannot remove a focus checkpoint without its history',
        );
      }
      _verifyCheckpointHistory(requiredHistory);
    }
    state.journalUncertain = true;
    state.attemptedJournalRaw = raw;
    state.attemptedJournalHistory = requiredHistory;
    final saved = raw == null
        ? await prefs.remove(_focusJournalKey)
        : await prefs.setString(_focusJournalKey, raw);
    if (!saved) throw StateError('Focus settlement checkpoint write rejected');
    state.journalUncertain = false;
    state.attemptedJournalRaw = null;
    state.attemptedJournalHistory = null;
  }

  Future<void> _ensureFocusJournalConfirmed() async {
    final state = _sessionState;
    if (state.journalUncertain) {
      await _writeFocusJournal(
        state.attemptedJournalRaw,
        requiredHistory: state.attemptedJournalHistory,
      );
    }
  }

  void _verifyCheckpointHistory(String expected) {
    final state = _historyState;
    try {
      if (!state.cacheUncertain &&
          state.committedRaw == expected &&
          prefs.getString('seq.focus.days') == expected)
        return;
    } catch (_) {
      // A failed read is treated as a conflict, without exposing its payload.
    }
    state.loadFailed = true;
    state.failureRevision++;
    throw StateError('Focus history changed during settlement; data retained');
  }

  Future<void> _removeFocusJournal(String sessionRaw, String expectedHistory) =>
      _sessionOperation(() async {
        _verifyCheckpointHistory(expectedHistory);
        await _ensureFocusJournalConfirmed();
        _verifyCheckpointHistory(expectedHistory);
        final raw = _readFocusJournal();
        if (raw != null) {
          final journal = FocusSettlementJournal.decode(raw);
          if (journal.session != sessionRaw || journal.superseded) {
            throw StateError('Focus settlement journal ownership changed');
          }
        }
        await _writeFocusJournal(null, requiredHistory: expectedHistory);
      });

  Future<FocusSettlementJournal> _prepareFocusJournal(
    _FocusSettlementContext context,
    String? before,
    String day,
    int minutes,
  ) => _sessionOperation(() async {
    await _ensureFocusJournalConfirmed();
    final existing = _readFocusJournal();
    if (existing != null) return FocusSettlementJournal.decode(existing);
    final state = _sessionState;
    final current = prefs.getString('seq.focus.session');
    final replaced =
        current != context.sessionRaw ||
        state.changeRevision != context.changeRevision;
    var journal = FocusSettlementJournal.prepare(
      session: context.sessionRaw,
      before: before,
      day: day,
      minutes: minutes,
      superseded: replaced,
    );
    if (replaced &&
        state.confirmedChangeRevision == state.changeRevision &&
        current == state.observedRaw) {
      journal = journal.confirmReplacement(current);
    }
    await _writeFocusJournal(journal.encode());
    return journal;
  });

  void load() => _load(reloadSession: true);

  void _load({required bool reloadSession}) {
    try {
      final historyState = _historyState;
      final raw = prefs.getString('seq.focus.days');
      if (historyState.writePending) {
        throw const _UnconfirmedFocusHistory();
      }
      var recoveringJournal = false;
      if (historyState.cacheUncertain && raw != historyState.committedRaw) {
        final journalRaw = _readFocusJournal();
        if (journalRaw == null ||
            (_sessionState.journalUncertain &&
                _sessionState.attemptedJournalRaw != journalRaw)) {
          throw const _UnconfirmedFocusHistory();
        }
        final journal = FocusSettlementJournal.decode(journalRaw);
        if (historyState.committed == null ||
            journal.before != historyState.committedRaw ||
            journal.after != historyState.failedRaw ||
            raw != historyState.failedRaw) {
          throw const _UnconfirmedFocusHistory();
        }
        recoveringJournal = true;
      }
      final focus = prefs.getInt('seq.focus.len') ?? 25;
      final short = prefs.getInt('seq.focus.short') ?? 5;
      final long = prefs.getInt('seq.focus.long') ?? 15;
      final cycles = prefs.getInt('seq.focus.cycles') ?? 4;
      final confirmedRaw = recoveringJournal ? historyState.committedRaw : raw;
      final map = confirmedRaw == null
          ? <String, dynamic>{}
          : jsonDecode(confirmedRaw) as Map<String, dynamic>;
      final decoded = map.map(
        (k, v) => MapEntry(k, FocusDay.fromJson(v as Map<String, dynamic>)),
      );
      if (reloadSession) loadSession();
      // Commit memory only after every field and record has decoded successfully.
      days
        ..clear()
        ..addAll(decoded);
      historyState.committed = _copyHistory(decoded);
      historyState.committedRaw = confirmedRaw;
      if (!recoveringJournal) {
        historyState.cacheUncertain = false;
        historyState.failedRaw = null;
      }
      historyState.loadFailed = false;
      // Clamp to the stepper range: a corrupt/imported 0 or
      // negative would leave a phase that can never start, and a
      // huge value breaks the dial layout.
      focusMinutes = focus.clamp(1, 180);
      shortBreakMinutes = short.clamp(1, 180);
      longBreakMinutes = long.clamp(1, 180);
      cyclesBeforeLong = cycles.clamp(1, 99);
      _loaded = true;
      _loadFailed = false;
    } catch (error) {
      _loadFailed = true;
      if (error is! _UnconfirmedFocusHistory) {
        _historyState.loadFailed = true;
        _historyState.failureRevision++;
      }
      throw StateError(
        'Cannot decode focus preferences (${error.runtimeType}); data retained',
      );
    }
  }

  void _ensureLoaded() {
    if (_loadFailed)
      throw StateError('Saving focus preferences blocked after a failed load');
    // Lazy history/settings loading must not replace an already loaded session
    // (or a newer save intent) while settlement is checking its identity.
    if (!_loaded) _load(reloadSession: !_sessionLoaded);
  }

  Future<void> recordSession(int minutes) {
    final key = keyOf(DateTime.now());
    final historyState = _historyState;
    final revision = historyState.failureRevision;
    final context =
        Zone.current[_focusSettlementContextKey] as _FocusSettlementContext?;
    return _queueFor(prefs).run(() async {
      if (historyState.loadFailed || historyState.failureRevision != revision) {
        throw StateError('Focus history write blocked after a failed load');
      }
      _ensureLoaded();
      if (_sessionState.journalUncertain) {
        await _sessionOperation(_ensureFocusJournalConfirmed);
      }
      try {
        final cached = prefs.getString('seq.focus.days');
        if (cached != historyState.committedRaw &&
            !(historyState.cacheUncertain &&
                cached == historyState.failedRaw)) {
          throw StateError('Focus history changed outside this repository');
        }
      } catch (_) {
        historyState.loadFailed = true;
        historyState.failureRevision++;
        throw StateError('Focus history must be reloaded before saving');
      }
      final rawJournal = _readFocusJournal();
      if (rawJournal != null) {
        if (context == null) {
          throw StateError('Pending focus settlement requires recovery');
        }
        final journal = FocusSettlementJournal.decode(rawJournal);
        await _sessionOperation(() async {
          await _ensureFocusJournalConfirmed();
          if (_readFocusJournal() != rawJournal) {
            throw StateError('Focus settlement journal changed; data retained');
          }
          // Cache-first failures can leave an unacknowledged journal visible.
          await _writeFocusJournal(rawJournal);
        });
        final sameSession = journal.session == context.sessionRaw;
        if (journal.superseded &&
            sameSession &&
            !journal.replacementConfirmed) {
          throw FocusSettlementRecoveryAmbiguous();
        }
        if (journal.superseded &&
            sameSession &&
            journal.replacementConfirmed &&
            journal.replacement != context.sessionRaw) {
          throw FocusSettlementRecoveryAmbiguous();
        }
        await _applyJournalHistory(journal);
        if (sameSession && !journal.superseded) {
          context.state.journalHistory = journal.after;
          return;
        }
        await _discardReplacedJournal(journal, context);
      }
      final next = _copyHistory(historyState.committed ?? days);
      final day = next.putIfAbsent(key, FocusDay.new);
      day.sessions++;
      day.minutes += minutes;
      final encoded = FocusSettlementJournal.incrementHistory(
        historyState.committedRaw,
        key,
        minutes,
      );
      if (context != null) {
        final journal = await _prepareFocusJournal(
          context,
          historyState.committedRaw,
          key,
          minutes,
        );
        if (journal.session != context.sessionRaw || journal.after != encoded) {
          throw StateError('Focus settlement journal changed; data retained');
        }
        context.state.journalHistory = journal.after;
      }
      await _commitFocusHistory(next, encoded);
    });
  }

  Future<void> _commitFocusHistory(
    Map<String, FocusDay> next,
    String encoded,
  ) async {
    final historyState = _historyState;
    historyState.writePending = true;
    try {
      await _checkWrite(
        'seq.focus.days',
        prefs.setString('seq.focus.days', encoded),
      );
    } catch (error) {
      historyState.cacheUncertain = true;
      historyState.failedRaw = encoded;
      throw StateError('Cannot save seq.focus.days (${error.runtimeType})');
    } finally {
      historyState.writePending = false;
    }
    historyState.committed = _copyHistory(next);
    historyState.committedRaw = encoded;
    historyState.cacheUncertain = false;
    historyState.failedRaw = null;
    days
      ..clear()
      ..addAll(next);
    historyState.publish();
  }

  Future<void> _applyJournalHistory(FocusSettlementJournal journal) async {
    final state = _historyState;
    if (state.committedRaw == journal.after && !state.cacheUncertain) return;
    if (state.committedRaw != journal.before ||
        (state.cacheUncertain && state.failedRaw != journal.after)) {
      throw StateError(
        'Focus history conflicts with settlement journal; data retained',
      );
    }
    final decoded = jsonDecode(journal.after) as Map<String, dynamic>;
    final next = decoded.map(
      (key, value) =>
          MapEntry(key, FocusDay.fromJson(value as Map<String, dynamic>)),
    );
    await _commitFocusHistory(next, journal.after);
  }

  Future<void> _discardReplacedJournal(
    FocusSettlementJournal expected,
    _FocusSettlementContext context,
  ) => _sessionOperation(() async {
    await _ensureFocusJournalConfirmed();
    if (!context.repo.canRetrySettlement(context.session) ||
        prefs.getString('seq.focus.session') != context.sessionRaw) {
      throw StateError('Focus session changed during journal recovery');
    }
    final current = _readFocusJournal();
    if (current != expected.encode()) {
      throw StateError('Focus settlement journal changed during recovery');
    }
    _verifyCheckpointHistory(expected.after);
    await _writeFocusJournal(null, requiredHistory: expected.after);
  });

  /// Completes a durable history increment after an interrupted settlement.
  /// An active original session is left for the page to settle and advance.
  Future<void> recoverPendingSettlement() async {
    try {
      await _queueFor(prefs).run(() async {
        _ensureLoaded();
        if (_sessionState.journalUncertain) {
          await _sessionOperation(_ensureFocusJournalConfirmed);
        }
        final raw = _readFocusJournal();
        if (raw == null) return;
        final journal = FocusSettlementJournal.decode(raw);
        final cached = prefs.getString('seq.focus.days');
        if (cached != _historyState.committedRaw &&
            !(_historyState.cacheUncertain &&
                cached == _historyState.failedRaw)) {
          throw StateError('Focus history changed during settlement recovery');
        }
        await _sessionOperation(() async {
          await _ensureFocusJournalConfirmed();
          if (_readFocusJournal() != raw) {
            throw StateError(
              'Focus settlement journal changed during recovery',
            );
          }
          await _writeFocusJournal(raw);
          final revision = _sessionState.intentRevision;
          await _applyJournalHistory(journal);
          _verifyCheckpointHistory(journal.after);
          if (_sessionState.intentRevision != revision) return;
          final current = prefs.getString('seq.focus.session');
          if (_sessionState.unconfirmedChangeRevision ==
              _sessionState.changeRevision) {
            throw FocusSettlementRecoveryAmbiguous();
          }
          if (journal.superseded &&
              current == journal.session &&
              (!journal.replacementConfirmed ||
                  journal.replacement != current)) {
            throw FocusSettlementRecoveryAmbiguous();
          }
          if (current != journal.session ||
              (journal.superseded && journal.replacementConfirmed)) {
            await _writeFocusJournal(null, requiredHistory: journal.after);
          }
        });
      });
    } catch (error) {
      if (error is FocusSettlementRecoveryAmbiguous) rethrow;
      throw StateError(
        'Cannot recover focus settlement (${error.runtimeType}); data retained',
      );
    }
  }

  /// Settles a running session whose end time passed while the app was
  /// away, without waiting for the focus page to be built (tab pages now
  /// build lazily, so an expired session must not sit unsettled until
  /// the user opens 专注）. Returns the completed phase (0 focus, 1/2
  /// break) or null when nothing settled. Errors propagate; the stored
  /// session is retained by [settleSession] for a later retry.
  Future<int?> settleExpiredSession() async {
    _ensureLoaded();
    final snapshot = session;
    if (snapshot == null) return null;
    if (snapshot['running'] != true) return null;
    final endAtMs = snapshot['endAtMs'];
    if (endAtMs is! int) return null;
    if (endAtMs > DateTime.now().millisecondsSinceEpoch) return null;
    final phase = ((snapshot['phase'] as int?) ?? 0).clamp(0, 2);
    final cycle = ((snapshot['cycle'] as int?) ?? 0).clamp(0, 100000);
    final settled = await settleSession(
      snapshot,
      minutes: phase == 0 ? focusMinutes : null,
    );
    if (!settled) return null;
    final nextCycle = cycle + (phase == 0 ? 1 : 0);
    final nextPhase = phase == 0
        ? (nextCycle % effectiveCycles == 0 ? 2 : 1)
        : 0;
    _settledAdvance = (phase: nextPhase, cycle: nextCycle);
    return phase;
  }

  Future<void> saveSettings() async {
    _ensureLoaded();
    final snapshot = {
      'seq.focus.len': focusMinutes,
      'seq.focus.short': shortBreakMinutes,
      'seq.focus.long': longBreakMinutes,
      'seq.focus.cycles': cyclesBeforeLong,
    };
    await _queueFor(prefs).run(() async {
      _ensureLoaded();
      // SharedPreferences has no multi-key transaction. On partial failure the
      // caller receives an error and can retry the complete settings snapshot.
      for (final entry in snapshot.entries) {
        await _checkWrite(entry.key, prefs.setInt(entry.key, entry.value));
      }
      notifyListeners();
    });
  }

  /// Effective cycle count, guarded against corrupt persisted data
  /// (a stored 0 used to divide by zero when a session finished).
  int get effectiveCycles => cyclesBeforeLong < 1 ? 1 : cyclesBeforeLong;

  /// The in-progress pomodoro session, persisted so a killed app
  /// resumes (or settles) it instead of silently dropping it.
  /// Shape: {phase:int, running:bool, endAtMs:int?, remainingMs:int,
  /// cycle:int}.
  /// This is the latest requested state; await saveSession to confirm storage.
  Map<String, dynamic>? session;

  // Serialize session and checkpoint writes across repositories sharing the
  // same preferences instance, independently of other data keys.
  static final _sessionStates = Expando<_FocusSessionState>();
  _FocusSessionState get _sessionState =>
      _sessionStates[prefs] ??= _FocusSessionState();
  bool _sessionLoaded = false;
  int? _localSessionChangeRevision;
  final _settlements = Expando<_FocusSettlement>();
  Map<String, dynamic>? _pendingClearSession;

  /// A session whose history step finished but clear is pending or failed.
  /// Restore the page without rolling back the latest session intent.
  Map<String, dynamic>? get pendingSettlementSession {
    final pending = _pendingClearSession;
    return pending != null && _ownsPendingClear(_settlements[pending]!)
        ? pending
        : null;
  }

  bool _ownsPendingClear(_FocusSettlement settlement) =>
      session == null &&
      settlement.clearRevision == _sessionState.intentRevision;

  /// Whether this snapshot still owns the current session intent.
  /// Another repository sharing these preferences can replace the session while
  /// this repository's in-memory snapshot remains unchanged.
  bool canRetrySettlement(Map<String, dynamic> snapshot) =>
      (identical(session, snapshot) &&
          _localSessionChangeRevision == _sessionState.changeRevision) ||
      identical(pendingSettlementSession, snapshot);

  /// Share an in-flight settlement across pages using this repository. After
  /// history succeeds, an explicit retry only clears the same session intent.
  /// False means the session was superseded; errors propagate to every waiter.
  /// Checkpoint recovery protects interrupted writes on a single active writer;
  /// it does not provide simultaneous multi-process locking.
  Future<bool> settleSession(
    Map<String, dynamic>? completedSession, {
    int? minutes,
  }) {
    if (completedSession == null) return Future<bool>.value(false);
    final settlement = _settlements[completedSession] ??= _FocusSettlement();
    final pending = settlement.pending;
    if (pending != null) return pending;
    final attempt = _settleSession(completedSession, minutes, settlement)
        .whenComplete(() {
          settlement.pending = null;
        });
    settlement.pending = attempt;
    return attempt;
  }

  Future<bool> _settleSession(
    Map<String, dynamic> completedSession,
    int? minutes,
    _FocusSettlement settlement,
  ) async {
    _ensureSessionLoaded();
    // The preferences cache is updated by writers outside this repository too.
    // First let our own queued session writes finish so their cache reflects
    // the latest intent, then reject unobserved changes before touching history.
    if (_sessionState.writesPending > 0) await _sessionState.tail;
    bool ownsSession() => canRetrySettlement(completedSession);
    if (!ownsSession()) return false;
    _verifySessionCache(_sessionState.observedRaw);
    if (session != null &&
        _sessionState.unconfirmedChangeRevision ==
            _localSessionChangeRevision) {
      // The cache may have changed even though the platform rejected the write.
      // Report the first failure; only an explicit retry may re-save the same
      // snapshot before history is recorded or the stored session is cleared.
      if (!settlement.confirmationRetry) {
        settlement.confirmationRetry = true;
        throw StateError('Focus session write is unconfirmed; data retained');
      }
      if (!await _confirmSessionSnapshot(completedSession)) return false;
      if (!ownsSession()) return false;
      _verifySessionCache(_sessionState.observedRaw);
    }
    if (!settlement.historyComplete) {
      if (minutes != null) {
        final raw = _sessionState.observedRaw;
        if (raw == null) {
          throw StateError('Cannot checkpoint an absent focus session');
        }
        final context = _FocusSettlementContext(
          this,
          completedSession,
          raw,
          settlement,
        );
        await runZoned(
          () => recordSession(minutes),
          zoneValues: {_focusSettlementContextKey: context},
        );
        if (settlement.journalHistory == null) {
          throw StateError('Focus settlement history was not checkpointed');
        }
        settlement.journalSession = raw;
      }
      settlement.historyComplete = true;
    }
    if (_sessionState.writesPending > 0) await _sessionState.tail;
    if (!ownsSession()) return false;
    _verifySessionCache(_sessionState.observedRaw);
    // saveSession publishes this revision synchronously. A later intent,
    // including null -> null or a reload, must invalidate this clear's retry.
    settlement.clearRevision = _sessionState.intentRevision + 1;
    _pendingClearSession = completedSession;
    // Persist even after disposal, but do not clear a replacement session.
    await saveSession(null);
    final stillOwned = _ownsPendingClear(settlement);
    if (stillOwned && settlement.journalSession != null) {
      await _removeFocusJournal(
        settlement.journalSession!,
        settlement.journalHistory!,
      );
    }
    settlement.clearRevision = null;
    if (identical(_pendingClearSession, completedSession)) {
      _pendingClearSession = null;
    }
    return stillOwned;
  }

  Future<bool> _confirmSessionSnapshot(Map<String, dynamic> snapshot) async {
    final state = _sessionState;
    final change = _localSessionChangeRevision;
    final revision = state.failureRevision;
    final encoded = state.observedRaw;
    if (encoded == null || change == null || !canRetrySettlement(snapshot)) {
      return false;
    }
    state.writesPending++;
    final write = state.tail.then<bool>((_) async {
      await _ensureFocusJournalConfirmed();
      if (state.loadFailed || state.failureRevision != revision) {
        throw StateError('Session confirmation invalidated by a failed load');
      }
      if (!canRetrySettlement(snapshot)) return false;
      _verifySessionCache(encoded);
      final rawJournal = _readFocusJournal();
      FocusSettlementJournal? journal;
      if (rawJournal != null) {
        journal = FocusSettlementJournal.decode(rawJournal);
        if (journal.superseded) {
          // A previous replacement-intent write may itself be unconfirmed.
          await _writeFocusJournal(rawJournal);
        }
      }
      if (!await prefs.setString('seq.focus.session', encoded)) {
        throw StateError('Preference write rejected');
      }
      if (journal != null && journal.superseded) {
        await _writeFocusJournal(journal.confirmReplacement(encoded).encode());
      }
      if (state.unconfirmedChangeRevision == change) {
        state.unconfirmedChangeRevision = null;
      }
      if (state.changeRevision == change)
        state.confirmedChangeRevision = change;
      return canRetrySettlement(snapshot);
    });
    state.tail = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    try {
      return await write;
    } catch (error) {
      throw StateError(
        'Cannot confirm seq.focus.session (${error.runtimeType})',
      );
    } finally {
      state.writesPending--;
    }
  }

  void _verifySessionCache(String? expectedRaw) {
    final state = _sessionState;
    try {
      if (prefs.getString('seq.focus.session') == expectedRaw) return;
    } catch (_) {
      // Treat an unreadable cache like an unobserved change; never expose it.
    }
    state.loadFailed = true;
    state.failureRevision++;
    state.intentRevision++;
    state.changeRevision++;
    throw StateError(
      'Focus session changed outside the repository; data retained',
    );
  }

  void loadSession() {
    final state = _sessionState;
    try {
      final raw = prefs.getString('seq.focus.session');
      final decoded = raw == null
          ? null
          : jsonDecode(raw) as Map<String, dynamic>;
      if (decoded != null) {
        // Preserve the page's legacy defaults, nullable fields and phase clamp.
        for (final key in ['phase', 'cycle', 'remainingMs', 'endAtMs']) {
          final value = decoded[key];
          if (value != null && value is! int) {
            throw const FormatException('Invalid session integer field');
          }
        }
        final running = decoded['running'];
        if (running != null && running is! bool) {
          throw const FormatException('Invalid session running field');
        }
        if (running == true && decoded['endAtMs'] != null) {
          DateTime.fromMillisecondsSinceEpoch(decoded['endAtMs'] as int);
        }
      }
      // No memory or storage changes until the entire record is validated.
      state.intentRevision++;
      // A read of the same session is not a replacement. An observed change,
      // including one made outside this repository, invalidates old snapshots.
      if (!state.hasObservedRaw || state.observedRaw != raw) {
        state.changeRevision++;
      }
      state.observedRaw = raw;
      state.hasObservedRaw = true;
      _localSessionChangeRevision = state.changeRevision;
      session = decoded;
      _sessionLoaded = true;
      state.loadFailed = false;
    } catch (error) {
      state.loadFailed = true;
      state.failureRevision++;
      throw StateError(
        'Cannot decode seq.focus.session (${error.runtimeType}); data retained',
      );
    }
  }

  void _ensureSessionLoaded() {
    if (_sessionState.loadFailed) {
      throw StateError('Saving seq.focus.session blocked after a failed load');
    }
    if (!_sessionLoaded) loadSession();
  }

  Future<void> saveSession(Map<String, dynamic>? next) async {
    try {
      _ensureSessionLoaded();
      final state = _sessionState;
      final revision = state.failureRevision;
      final encoded = next == null ? null : jsonEncode(next);
      final pending = _pendingClearSession;
      final guardedClear =
          encoded == null &&
          pending != null &&
          _settlements[pending]?.clearRevision == state.intentRevision + 1;
      final expectedBeforeClear = state.observedRaw;
      // Publish intent immediately for the page's completion ownership checks.
      // Never replace it with an older request when that request finishes.
      state.intentRevision++;
      final intentRevision = state.intentRevision;
      state.changeRevision++;
      final changeRevision = state.changeRevision;
      state.observedRaw = encoded;
      state.hasObservedRaw = true;
      _localSessionChangeRevision = state.changeRevision;
      state.unconfirmedChangeRevision = changeRevision;
      session = next == null ? null : Map<String, dynamic>.of(next);
      state.writesPending++;
      final write = state.tail.then<void>((_) async {
        await _ensureFocusJournalConfirmed();
        // A later explicit reload may unlock new requests, but must not revive
        // requests queued before corruption was detected by any repository.
        if (state.loadFailed || state.failureRevision != revision) {
          throw StateError('Session write invalidated by a failed load');
        }
        if (guardedClear) {
          // A newer intent supersedes this clear. Verify again in the queue,
          // immediately before touching the cache, to catch external writes
          // that arrived after the settlement's earlier ownership check.
          if (state.intentRevision != intentRevision) return;
          _verifySessionCache(expectedBeforeClear);
        }
        FocusSettlementJournal? supersededJournal;
        if (!guardedClear) {
          final rawJournal = _readFocusJournal();
          if (rawJournal != null) {
            supersededJournal = FocusSettlementJournal.decode(rawJournal)
                .markSuperseded();
            await _writeFocusJournal(supersededJournal.encode());
          }
        }
        final saved = encoded == null
            ? await prefs.remove('seq.focus.session')
            : await prefs.setString('seq.focus.session', encoded);
        if (!saved) throw StateError('Preference write rejected');
        if (state.unconfirmedChangeRevision == changeRevision) {
          state.unconfirmedChangeRevision = null;
        }
        if (state.changeRevision == changeRevision) {
          state.confirmedChangeRevision = changeRevision;
        }
        if (supersededJournal != null) {
          final confirmed = supersededJournal.confirmReplacement(encoded);
          await _writeFocusJournal(confirmed.encode());
        }
      });
      // Recover only the queue; the original failure still belongs to its caller.
      state.tail = write.then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {},
      );
      try {
        await write;
      } finally {
        state.writesPending--;
      }
    } catch (error) {
      // Platform errors can contain payloads; expose only the key and error type.
      throw StateError('Cannot save seq.focus.session (${error.runtimeType})');
    }
  }
}

class _FocusHistoryState extends ChangeNotifier {
  final Map<String, FocusDay> visible = {};
  Map<String, FocusDay>? committed;
  String? committedRaw;
  String? failedRaw;
  bool writePending = false;
  bool cacheUncertain = false;
  bool loadFailed = false;
  int failureRevision = 0;

  void publish() => notifyListeners();
}

class _UnconfirmedFocusHistory implements Exception {
  const _UnconfirmedFocusHistory();
}

class _FocusSessionState {
  Future<void> tail = Future<void>.value();
  bool loadFailed = false;
  int failureRevision = 0;
  int intentRevision = 0;
  int changeRevision = 0;
  bool hasObservedRaw = false;
  String? observedRaw;
  int writesPending = 0;
  int? unconfirmedChangeRevision;
  int? confirmedChangeRevision;
  bool journalUncertain = false;
  String? attemptedJournalRaw;
  String? attemptedJournalHistory;
}

class _FocusSettlement {
  Future<bool>? pending;
  bool historyComplete = false;
  bool confirmationRetry = false;
  int? clearRevision;
  String? journalSession;
  String? journalHistory;
}

class _FocusSettlementContext {
  _FocusSettlementContext(this.repo, this.session, this.sessionRaw, this.state)
    : changeRevision = repo._sessionState.changeRevision;
  final FocusRepo repo;
  final Map<String, dynamic> session;
  final String sessionRaw;
  final _FocusSettlement state;
  final int changeRevision;
}
