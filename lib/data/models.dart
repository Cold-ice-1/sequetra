import 'lunar.dart';

String _id() =>
    '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
int _counter = 0;

/// A solar date in [year], clamping Feb 29 to Feb 28 in non-leap years
/// (a plain DateTime would overflow to Mar 1).
DateTime _solarDate(int year, int month, int day) {
  if (month == 2 && day == 29 && !_isLeapYear(year)) {
    return DateTime(year, 2, 28);
  }
  return DateTime(year, month, day);
}

bool _isLeapYear(int year) =>
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

/// An important day (anniversary / countdown).
class ImportantDay {
  ImportantDay({
    required this.title,
    required this.date,
    this.yearlyRepeat = false,
    this.lunarRepeat = false,
    String? id,
  }) : id = id ?? _id();

  final String id;
  String title;

  /// The first (or only) occurrence, as a solar date.
  DateTime date;

  /// Repeats every year.
  bool yearlyRepeat;

  /// When repeating, recur on the same *lunar* month/day (the lunar
  /// date corresponding to [date]) instead of the solar date.
  bool lunarRepeat;

  /// The next occurrence on or after [from] (date only).
  DateTime nextOccurrence(DateTime from) {
    final f = DateTime(from.year, from.month, from.day);
    if (!yearlyRepeat) return DateTime(date.year, date.month, date.day);
    if (lunarRepeat) {
      final lunar = LunarCalendar.fromSolar(date);
      if (lunar != null) {
        for (var y = f.year; y <= f.year + 2; y++) {
          final candidate = LunarCalendar.toSolar(
              LunarDate(y, lunar.month, lunar.day, isLeap: lunar.isLeap));
          if (candidate != null) {
            final c = DateTime(candidate.year, candidate.month, candidate.day);
            if (!c.isBefore(f)) return c;
          }
        }
      }
    }
    for (var y = f.year; y <= f.year + 2; y++) {
      final c = _solarDate(y, date.month, date.day);
      if (!c.isBefore(f)) return c;
    }
    return _solarDate(f.year + 1, date.month, date.day);
  }

  int daysUntil(DateTime from) {
    final f = DateTime(from.year, from.month, from.day);
    return nextOccurrence(f).difference(f).inDays;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'yearlyRepeat': yearlyRepeat,
        'lunarRepeat': lunarRepeat,
      };

  factory ImportantDay.fromJson(Map<String, dynamic> j) => ImportantDay(
        id: j['id'] as String,
        title: j['title'] as String,
        date: DateTime.parse(j['date'] as String),
        yearlyRepeat: j['yearlyRepeat'] as bool? ?? false,
        lunarRepeat: j['lunarRepeat'] as bool? ?? false,
      );
}

class SubTask {
  SubTask({required this.title, this.done = false});
  String title;
  bool done;

  Map<String, dynamic> toJson() => {'title': title, 'done': done};
  factory SubTask.fromJson(Map<String, dynamic> j) =>
      SubTask(title: j['title'] as String, done: j['done'] as bool? ?? false);
}

class StudyTask {
  StudyTask({
    required this.title,
    this.done = false,
    this.due,
    this.repeatLabel,
    List<SubTask>? subtasks,
    String? id,
  })  : subtasks = subtasks ?? [],
        id = id ?? _id();

  final String id;
  String title;
  bool done;
  DateTime? due;
  String? repeatLabel;
  final List<SubTask> subtasks;

  /// Overdue by calendar date: a task due today is not overdue, even
  /// after its stored time-of-day has passed.
  bool get overdue {
    if (done || due == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due!.year, due!.month, due!.day);
    return dueDay.isBefore(today);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'done': done,
        'due': due?.toIso8601String(),
        'repeatLabel': repeatLabel,
        'subtasks': subtasks.map((e) => e.toJson()).toList(),
      };

  factory StudyTask.fromJson(Map<String, dynamic> j) => StudyTask(
        id: j['id'] as String,
        title: j['title'] as String,
        done: j['done'] as bool? ?? false,
        due: j['due'] == null ? null : DateTime.parse(j['due'] as String),
        repeatLabel: j['repeatLabel'] as String?,
        subtasks: (j['subtasks'] as List? ?? [])
            .map((e) => SubTask.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ScheduleEvent {
  ScheduleEvent({
    required this.title,
    required this.date,
    required this.startMinutes,
    this.endMinutes,
    this.note,
    String? id,
  }) : id = id ?? _id();

  final String id;
  String title;

  /// Day (date part used).
  DateTime date;
  int startMinutes; // minutes from midnight
  int? endMinutes;
  String? note;

  String get timeLabel {
    String f(int m) =>
        '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    return endMinutes == null
        ? f(startMinutes)
        : '${f(startMinutes)} – ${f(endMinutes!)}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
        'note': note,
      };

  factory ScheduleEvent.fromJson(Map<String, dynamic> j) => ScheduleEvent(
        id: j['id'] as String,
        title: j['title'] as String,
        date: DateTime.parse(j['date'] as String),
        startMinutes: j['startMinutes'] as int,
        endMinutes: j['endMinutes'] as int?,
        note: j['note'] as String?,
      );
}

/// One finished focus block, aggregated per day.
class FocusDay {
  FocusDay({this.sessions = 0, this.minutes = 0});
  int sessions;
  int minutes;

  Map<String, dynamic> toJson() => {'sessions': sessions, 'minutes': minutes};
  factory FocusDay.fromJson(Map<String, dynamic> j) => FocusDay(
        sessions: j['sessions'] as int? ?? 0,
        minutes: j['minutes'] as int? ?? 0,
      );
}
