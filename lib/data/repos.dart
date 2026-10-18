import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// A JSON-list collection persisted in SharedPreferences. Loads once,
/// saves on every mutation, notifies listeners — deliberately boring
/// storage for the app's four modules.
abstract class JsonRepo<T> extends ChangeNotifier {
  JsonRepo(this.prefs, this.key);
  final SharedPreferences prefs;
  final String key;
  final List<T> items = [];

  Map<String, dynamic> encode(T item);
  T decode(Map<String, dynamic> json);

  void load() {
    final raw = prefs.getString(key);
    if (raw == null) return;
    try {
      final list = jsonDecode(raw) as List;
      items
        ..clear()
        ..addAll(list.map((e) => decode(e as Map<String, dynamic>)));
    } catch (_) {
      // Corrupt payload: start empty rather than crash the module.
      items.clear();
    }
  }

  Future<void> save() async {
    await prefs.setString(
        key, jsonEncode(items.map(encode).toList()));
    notifyListeners();
  }
}

class DaysRepo extends JsonRepo<ImportantDay> {
  DaysRepo(SharedPreferences prefs) : super(prefs, 'seq.days.v1');
  @override
  Map<String, dynamic> encode(ImportantDay e) => e.toJson();
  @override
  ImportantDay decode(Map<String, dynamic> j) => ImportantDay.fromJson(j);

  List<ImportantDay> sorted(DateTime now) {
    final list = [...items];
    list.sort((a, b) => a.daysUntil(now).compareTo(b.daysUntil(now)));
    return list;
  }

  Future<void> add(ImportantDay day) async {
    items.add(day);
    await save();
  }

  Future<void> remove(String id) async {
    items.removeWhere((e) => e.id == id);
    await save();
  }

  Future<void> seedIfFirstRun() async {
    if (prefs.getBool('seq.days.seeded') == true) return;
    await prefs.setBool('seq.days.seeded', true);
    if (items.isEmpty) {
      items.add(ImportantDay(
        title: '新年',
        date: DateTime(DateTime.now().year + 1, 1, 1),
        yearlyRepeat: true,
      ));
      await save();
    }
  }
}

class StudyRepo extends JsonRepo<StudyTask> {
  StudyRepo(SharedPreferences prefs) : super(prefs, 'seq.study.v1');

  String goalTitle = '本学期学习目标';

  @override
  Map<String, dynamic> encode(StudyTask e) => e.toJson();
  @override
  StudyTask decode(Map<String, dynamic> j) => StudyTask.fromJson(j);

  @override
  void load() {
    super.load();
    goalTitle = prefs.getString('seq.study.goal') ?? goalTitle;
  }

  Future<void> setGoal(String title) async {
    goalTitle = title;
    await prefs.setString('seq.study.goal', title);
    notifyListeners();
  }

  int get doneCount => items.where((e) => e.done).length;

  Future<void> add(StudyTask task) async {
    items.add(task);
    await save();
  }

  Future<void> remove(String id) async {
    items.removeWhere((e) => e.id == id);
    await save();
  }

  Future<void> seedIfFirstRun() async {
    if (prefs.getBool('seq.study.seeded') == true) return;
    await prefs.setBool('seq.study.seeded', true);
    if (items.isEmpty) {
      items.add(StudyTask(title: '示例任务：点右上角完成它，再长按删除'));
      await save();
    }
  }
}

class ScheduleRepo extends JsonRepo<ScheduleEvent> {
  ScheduleRepo(SharedPreferences prefs) : super(prefs, 'seq.schedule.v1');
  @override
  Map<String, dynamic> encode(ScheduleEvent e) => e.toJson();
  @override
  ScheduleEvent decode(Map<String, dynamic> j) => ScheduleEvent.fromJson(j);

  List<ScheduleEvent> forDay(DateTime day) {
    final list = items
        .where((e) =>
            e.date.year == day.year &&
            e.date.month == day.month &&
            e.date.day == day.day)
        .toList();
    list.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    return list;
  }

  Future<void> add(ScheduleEvent event) async {
    items.add(event);
    await save();
  }

  Future<void> remove(String id) async {
    items.removeWhere((e) => e.id == id);
    await save();
  }
}

/// Focus history + settings, keyed by day.
class FocusRepo extends ChangeNotifier {
  FocusRepo(this.prefs);
  final SharedPreferences prefs;

  final Map<String, FocusDay> days = {};
  int focusMinutes = 25;
  int shortBreakMinutes = 5;
  int longBreakMinutes = 15;
  int cyclesBeforeLong = 4;

  static String keyOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  FocusDay get today => days[keyOf(DateTime.now())] ?? FocusDay();

  void load() {
    focusMinutes = prefs.getInt('seq.focus.len') ?? 25;
    shortBreakMinutes = prefs.getInt('seq.focus.short') ?? 5;
    longBreakMinutes = prefs.getInt('seq.focus.long') ?? 15;
    cyclesBeforeLong = prefs.getInt('seq.focus.cycles') ?? 4;
    loadSession();
    final raw = prefs.getString('seq.focus.days');
    if (raw != null) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        days
          ..clear()
          ..addAll(map.map((k, v) =>
              MapEntry(k, FocusDay.fromJson(v as Map<String, dynamic>))));
      } catch (_) {
        days.clear();
      }
    }
  }

  Future<void> recordSession(int minutes) async {
    final k = keyOf(DateTime.now());
    final day = days.putIfAbsent(k, FocusDay.new);
    day.sessions++;
    day.minutes += minutes;
    await prefs.setString(
        'seq.focus.days', jsonEncode(days.map((k, v) => MapEntry(k, v.toJson()))));
    notifyListeners();
  }

  Future<void> saveSettings() async {
    await prefs.setInt('seq.focus.len', focusMinutes);
    await prefs.setInt('seq.focus.short', shortBreakMinutes);
    await prefs.setInt('seq.focus.long', longBreakMinutes);
    await prefs.setInt('seq.focus.cycles', cyclesBeforeLong);
    notifyListeners();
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

  // Only seq.focus.session is written here. Share ordering across repositories
  // backed by the same preferences instance, independently of other data keys.
  static final _sessionWrites = Expando<Future<void>>();

  void loadSession() {
    final raw = prefs.getString('seq.focus.session');
    if (raw == null) {
      session = null;
      return;
    }
    try {
      session = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      session = null;
    }
  }

  Future<void> saveSession(Map<String, dynamic>? next) async {
    try {
      final encoded = next == null ? null : jsonEncode(next);
      // Publish intent immediately for the page's completion ownership checks.
      // Never replace it with an older request when that request finishes.
      session = next == null ? null : Map<String, dynamic>.of(next);
      final previous = _sessionWrites[prefs] ?? Future<void>.value();
      final write = previous.then<void>((_) async {
        final saved = encoded == null
            ? await prefs.remove('seq.focus.session')
            : await prefs.setString('seq.focus.session', encoded);
        if (!saved) throw StateError('Preference write rejected');
      });
      // Recover only the queue; the original failure still belongs to its caller.
      _sessionWrites[prefs] = write.then<void>((_) {},
          onError: (Object _, StackTrace __) {});
      await write;
    } catch (error) {
      // Platform errors can contain payloads; expose only the key and error type.
      throw StateError(
          'Cannot save seq.focus.session (${error.runtimeType})');
    }
  }
}
