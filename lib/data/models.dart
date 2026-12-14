import 'lunar.dart';

String _id() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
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
            LunarDate(y, lunar.month, lunar.day, isLeap: lunar.isLeap),
          );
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

/// What a study entry is: a plain task, a word list to memorise, or
/// a journal note. Words/journal carry their text in
/// [StudyTask.content].
enum StudyKind { task, words, journal }

extension StudyKindLabel on StudyKind {
  String get label => switch (this) {
    StudyKind.task => '任务',
    StudyKind.words => '记单词',
    StudyKind.journal => '日志',
  };
}

/// Ebbinghaus review plan attached to a study entry.
///
/// Pure date arithmetic, no background work: the app scans
/// [nextDue] on open and surfaces due entries for review.
/// Intervals (days): 1, 2, 4, 7, 15, 30 — six stages, then the
/// entry is consolidated and no longer scheduled.
class ReviewPlan {
  ReviewPlan({
    this.stage = 0,
    required this.learnedAt,
    required this.nextDue,
    this.lastReviewedAt,
    this.lapses = 0,
    this.snoozes = 0,
  });

  /// Completed review stages, 0..[intervals.length].
  int stage;
  DateTime learnedAt;

  /// Next review day (date granularity, local).
  DateTime nextDue;
  DateTime? lastReviewedAt;

  /// Times the user answered 忘了.
  int lapses;

  /// Consecutive 明天再说 count, reset on a real judgement.
  int snoozes;

  static const List<int> intervals = [1, 2, 4, 7, 15, 30];

  bool get consolidated => stage >= intervals.length;

  static DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  /// A fresh plan for something learned [today]: first review
  /// tomorrow.
  factory ReviewPlan.start(DateTime today) {
    final day = dayOf(today);
    return ReviewPlan(
      learnedAt: day,
      nextDue: day.add(Duration(days: intervals[0])),
    );
  }

  bool isDue(DateTime today) =>
      !consolidated && !dayOf(nextDue).isAfter(dayOf(today));

  /// 记住了: advance one stage, anchored on the actual review day
  /// (late reviews are not punished and never skip stages).
  void markRemembered(DateTime today) {
    final day = dayOf(today);
    lastReviewedAt = day;
    snoozes = 0;
    if (stage < intervals.length) stage++;
    nextDue = consolidated ? day : day.add(Duration(days: intervals[stage]));
  }

  /// 忘了: drop one stage (never below 0, never a full reset),
  /// review again tomorrow.
  void markForgotten(DateTime today) {
    final day = dayOf(today);
    lastReviewedAt = day;
    snoozes = 0;
    lapses++;
    if (stage > 0) stage--;
    nextDue = day.add(const Duration(days: 1));
  }

  /// 明天再说: push one day, stage unchanged. Returns false when
  /// the snooze cap is hit so the UI can insist on a judgement.
  bool snooze(DateTime today) {
    if (snoozes >= 3) return false;
    snoozes++;
    final day = dayOf(today);
    nextDue = (dayOf(nextDue).isAfter(day) ? dayOf(nextDue) : day).add(
      const Duration(days: 1),
    );
    return true;
  }

  String statusLabel(DateTime today) {
    if (consolidated) return '已巩固';
    final due = dayOf(nextDue);
    final day = dayOf(today);
    final diff = due.difference(day).inDays;
    final when = diff <= 0
        ? '今天复习'
        : diff == 1
        ? '明天复习'
        : '$diff 天后复习';
    return '$when · 第 ${stage + 1}/${intervals.length} 档';
  }

  Map<String, dynamic> toJson() => {
    'stage': stage,
    'learnedAt': learnedAt.toIso8601String(),
    'nextDue': nextDue.toIso8601String(),
    'lastReviewedAt': lastReviewedAt?.toIso8601String(),
    'lapses': lapses,
    'snoozes': snoozes,
  };

  factory ReviewPlan.fromJson(Map<String, dynamic> j) => ReviewPlan(
    stage: (j['stage'] as int? ?? 0).clamp(0, intervals.length),
    learnedAt: DateTime.parse(j['learnedAt'] as String),
    nextDue: DateTime.parse(j['nextDue'] as String),
    lastReviewedAt: j['lastReviewedAt'] == null
        ? null
        : DateTime.parse(j['lastReviewedAt'] as String),
    lapses: j['lapses'] as int? ?? 0,
    snoozes: j['snoozes'] as int? ?? 0,
  );
}

class StudyTask {
  StudyTask({
    required this.title,
    this.done = false,
    this.due,
    this.repeatLabel,
    List<SubTask>? subtasks,
    this.kind = StudyKind.task,
    this.content,
    this.review,
    this.completedAt,
    DateTime? createdAt,
    String? id,
  }) : subtasks = subtasks ?? [],
       createdAt = createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
       id = id ?? _id();

  final String id;
  String title;
  bool done;
  DateTime? due;
  String? repeatLabel;
  final List<SubTask> subtasks;

  /// Entry kind; old JSON without it decodes as [StudyKind.task].
  StudyKind kind;

  /// Word list / journal body for words & journal entries.
  String? content;

  /// Forgetting-curve plan; null = not on the curve.
  ReviewPlan? review;

  /// Creation time, for the 今天记了啥 summary. Epoch means
  /// unstamped (old entries, drafts); StudyRepo.add stamps it.
  DateTime createdAt;

  /// When the task was last marked done (null = not done, or done
  /// before 1.2.1 started stamping). Feeds the study heatmap.
  DateTime? completedAt;

  bool get reviewDue => review?.isDue(DateTime.now()) ?? false;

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
    'kind': kind.name,
    'content': content,
    'review': review?.toJson(),
    'completedAt': completedAt?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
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
    kind: StudyKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => StudyKind.task,
    ),
    content: j['content'] as String?,
    review: j['review'] == null
        ? null
        : ReviewPlan.fromJson(j['review'] as Map<String, dynamic>),
    completedAt: j['completedAt'] == null
        ? null
        : DateTime.parse(j['completedAt'] as String),
    createdAt: j['createdAt'] == null
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : DateTime.parse(j['createdAt'] as String),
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
