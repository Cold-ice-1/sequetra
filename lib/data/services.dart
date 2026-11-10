import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'repos.dart';

/// All module repositories, loaded once at startup and provided to the
/// widget tree — pages read them through [Services.of].
class Services {
  Services._(this.days, this.study, this.schedule, this.focus);

  final DaysRepo days;
  final StudyRepo study;
  final ScheduleRepo schedule;
  final FocusRepo focus;

  static Future<Services> load() async {
    final prefs = await SharedPreferences.getInstance();
    final days = DaysRepo(prefs)..load();
    final study = StudyRepo(prefs)..load();
    final schedule = ScheduleRepo(prefs)..load();
    final focus = FocusRepo(prefs)..load();
    try {
      await focus.recoverPendingSettlement();
    } on FocusSettlementRecoveryAmbiguous {
      // Keep the checkpoint intact. Other modules can still load; the focus
      // page reports the unresolved settlement when it attempts restoration.
    }
    await days.seedIfFirstRun();
    await study.seedIfFirstRun();
    return Services._(days, study, schedule, focus);
  }

  /// Clears every locally stored value. All SharedPreferences keys used
  /// by the app belong to the app (seq.*), so a full clear only removes
  /// app data. Used by the startup recovery screen when the stored data
  /// itself is corrupt and cannot be loaded.
  static Future<void> resetAllData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final Services services;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) =>
      services != oldWidget.services;
}
