import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xushi/data/models.dart';
import 'package:xushi/data/repos.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('days repo: persistence roundtrip + countdown math', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = DaysRepo(prefs)..load();
    await repo.add(ImportantDay(
      title: '生日',
      date: DateTime(1995, 6, 15),
      yearlyRepeat: true,
    ));
    await repo.add(ImportantDay(
      title: '春节（农历正月初一）',
      date: DateTime(2026, 2, 17),
      yearlyRepeat: true,
      lunarRepeat: true,
    ));
    // Reload from storage: data must survive.
    final repo2 = DaysRepo(prefs)..load();
    expect(repo2.items.length, 2);
    final birthday = repo2.items.firstWhere((e) => e.title == '生日');
    // From 2026-10-18, next birthday is 2027-06-15.
    expect(birthday.nextOccurrence(DateTime(2026, 10, 18)),
        DateTime(2027, 6, 15));
    final spring = repo2.items.firstWhere((e) => e.title.contains('春节'));
    // Lunar Jan 1 2027 falls on 2027-02-06.
    expect(spring.nextOccurrence(DateTime(2026, 10, 18)),
        DateTime(2027, 2, 6));
  });

  test('study + schedule + focus repos persist', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final study = StudyRepo(prefs)..load();
    await study.add(StudyTask(
      title: '数学作业',
      subtasks: [SubTask(title: '第1题')],
    ));
    final study2 = StudyRepo(prefs)..load();
    expect(study2.items.single.subtasks.single.title, '第1题');

    final schedule = ScheduleRepo(prefs)..load();
    await schedule.add(ScheduleEvent(
      title: '英语课',
      date: DateTime(2026, 10, 18),
      startMinutes: 9 * 60,
    ));
    expect(schedule.forDay(DateTime(2026, 10, 18)).length, 1);
    expect(schedule.forDay(DateTime(2026, 10, 19)), isEmpty);
    expect(
        schedule.forDay(DateTime(2026, 10, 18)).single.timeLabel, '09:00');

    final focus = FocusRepo(prefs)..load();
    await focus.recordSession(25);
    final focus2 = FocusRepo(prefs)..load();
    expect(focus2.today.sessions, 1);
    expect(focus2.today.minutes, 25);
  });

  test('yearly Feb 29 clamps to Feb 28 in non-leap years', () {
    final leap = ImportantDay(
      title: '闰日',
      date: DateTime(2024, 2, 29),
      yearlyRepeat: true,
    );
    expect(leap.nextOccurrence(DateTime(2025, 1, 15)),
        DateTime(2025, 2, 28));
    expect(leap.nextOccurrence(DateTime(2025, 3, 1)),
        DateTime(2026, 2, 28));
    expect(leap.nextOccurrence(DateTime(2028, 1, 15)),
        DateTime(2028, 2, 29));
    expect(leap.daysUntil(DateTime(2025, 2, 28)), 0);
  });

  test('overdue is decided by calendar date, not time of day', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    expect(StudyTask(title: '今天到期', due: today).overdue, isFalse);
    expect(
        StudyTask(
          title: '昨天到期',
          due: today.subtract(const Duration(days: 1)),
        ).overdue,
        isTrue);
    expect(
        StudyTask(
          title: '明天到期',
          due: today.add(const Duration(days: 1)),
        ).overdue,
        isFalse);
    expect(
        StudyTask(
          title: '昨天到期但已完成',
          done: true,
          due: today.subtract(const Duration(days: 1)),
        ).overdue,
        isFalse);
  });
}
