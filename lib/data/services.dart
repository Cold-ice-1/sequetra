import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';
import 'notifications.dart';
import 'repos.dart';

/// One module that failed to load at startup and was degraded instead
/// of blocking the whole app.
class ModuleLoadIssue {
  const ModuleLoadIssue({
    required this.module,
    required this.label,
    required this.quarantinedKeys,
  });

  /// Stable module id: `days` / `study` / `schedule` / `focus`.
  final String module;
  final String label;

  /// Original keys whose raw payload was moved to a quarantine key
  /// (`seq.quarantine.v1.<key>`). Empty when the payload could not be
  /// quarantined (write failed) or when the data was deliberately
  /// left in place (unresolved focus settlement).
  final List<String> quarantinedKeys;

  String get summary => quarantinedKeys.isEmpty
      ? '$label 数据未能加载，已以空数据启动，原始数据保留在原处。'
      : '$label 数据损坏，已隔离原始数据并以空数据启动，其他模块不受影响。';
}

/// All module repositories, loaded once at startup and provided to the
/// widget tree — pages read them through [Services.of].
///
/// Loading is per-module fault tolerant: one corrupt payload must not
/// brick the app. A module that fails to decode has its raw payload
/// moved verbatim to a quarantine key and restarts empty; the other
/// modules load normally and [issues] records what happened so the
/// settings page can report it honestly.
class Services {
  Services._(this.days, this.study, this.schedule, this.focus, this.issues);

  final DaysRepo days;
  final StudyRepo study;
  final ScheduleRepo schedule;
  final FocusRepo focus;

  /// Modules degraded during [load]; empty on a clean startup.
  final List<ModuleLoadIssue> issues;

  bool get hasIssues => issues.isNotEmpty;

  static Future<Services> load() async {
    final prefs = await SharedPreferences.getInstance();
    final issues = <ModuleLoadIssue>[];

    final days = await _loadModule<DaysRepo>(
      prefs,
      module: 'days',
      label: '重要日',
      create: () => DaysRepo(prefs),
      load: (repo) => repo.load(),
      seedMarkerKey: AppDataKeys.daysSeeded,
      issues: issues,
    );
    final study = await _loadModule<StudyRepo>(
      prefs,
      module: 'study',
      label: '学习任务',
      create: () => StudyRepo(prefs),
      load: (repo) => repo.load(),
      seedMarkerKey: AppDataKeys.studySeeded,
      issues: issues,
    );
    final schedule = await _loadModule<ScheduleRepo>(
      prefs,
      module: 'schedule',
      label: '日程',
      create: () => ScheduleRepo(prefs),
      load: (repo) => repo.load(),
      issues: issues,
    );
    final focus = await _loadFocus(prefs, issues);

    var settlementRecovered = true;
    try {
      await focus.recoverPendingSettlement();
    } on FocusSettlementRecoveryAmbiguous {
      settlementRecovered = false;
      // Keep the checkpoint intact. Other modules can still load; the focus
      // page reports the unresolved settlement when it attempts restoration.
    } catch (_) {
      settlementRecovered = false;
      // A settlement that cannot be recovered must not brick startup
      // either. The journal/history stay exactly as stored so nothing
      // is silently discarded; the focus page surfaces the failure
      // when it tries to restore.
      issues.add(
        const ModuleLoadIssue(
          module: 'focus',
          label: '专注结算',
          quarantinedKeys: [],
        ),
      );
    }

    // Tab pages build lazily now, so settle a session that expired
    // while the app was away here instead of waiting for the focus
    // page to exist. Skipped when journal recovery was unresolved —
    // the focus page then retries with the checkpoint intact.
    if (settlementRecovered) {
      try {
        final completedPhase = await focus.settleExpiredSession();
        if (completedPhase != null) {
          unawaited(
            NotificationService.instance.showFocusFinished(
              wasFocus: completedPhase == 0,
              minutes: focus.focusMinutes,
            ),
          );
        }
      } catch (_) {
        // Session retained; the focus page retries on restore.
      }
    }

    await _seed(
      prefs,
      'days',
      '重要日',
      AppDataKeys.daysSeeded,
      () => days.seedIfFirstRun(),
      issues,
    );
    await _seed(
      prefs,
      'study',
      '学习任务',
      AppDataKeys.studySeeded,
      () => study.seedIfFirstRun(),
      issues,
    );

    // Schedule reminders follow the repo: rebuild on every change
    // (add/edit/delete/undo/import reload all notify). Fail-soft —
    // notifications must never block startup.
    schedule.addListener(() {
      unawaited(
        NotificationService.instance.syncScheduleReminders(schedule.items),
      );
    });
    unawaited(
      NotificationService.instance.syncScheduleReminders(schedule.items),
    );

    return Services._(days, study, schedule, focus, issues);
  }

  /// Loads one module; on decode failure quarantines its raw payload
  /// and retries with a fresh repository over the now-empty keys.
  static Future<T> _loadModule<T>(
    SharedPreferences prefs, {
    required String module,
    required String label,
    required T Function() create,
    required void Function(T repo) load,
    String? seedMarkerKey,
    required List<ModuleLoadIssue> issues,
  }) async {
    final repo = create();
    try {
      load(repo);
      return repo;
    } catch (_) {
      // Quarantine as narrowly as possible: a corrupt study goal
      // should not take the (valid) task list with it.
      var keys = AppDataKeys.moduleKeys[module] ?? const <String>[];
      if (module == 'study' && _isValidJsonList(prefs, AppDataKeys.study)) {
        keys = const [AppDataKeys.studyGoal];
      }
      final quarantined = await _quarantine(prefs, keys);
      if (seedMarkerKey != null && quarantined.isNotEmpty) {
        // The module had real (now quarantined) data; do not inject
        // the first-run sample into the degraded empty module.
        try {
          await prefs.setBool(seedMarkerKey, true);
        } catch (_) {}
      }
      issues.add(
        ModuleLoadIssue(
          module: module,
          label: label,
          quarantinedKeys: quarantined,
        ),
      );
      final fresh = create();
      try {
        load(fresh);
      } catch (_) {
        // Quarantine itself failed (storage unwritable): the fresh
        // repo stays in its load-failed state and blocks saves, but
        // the app still starts and other modules work.
      }
      return fresh;
    }
  }

  /// Focus loads history, settings and the in-progress session
  /// together. A corrupt session alone should not cost the history:
  /// quarantine the session first and retry; only if that still
  /// fails are history/settings quarantined.
  static Future<FocusRepo> _loadFocus(
    SharedPreferences prefs,
    List<ModuleLoadIssue> issues,
  ) async {
    final repo = FocusRepo(prefs);
    try {
      repo.load();
      return repo;
    } catch (_) {
      // Only quarantine the session when it is itself corrupt; a
      // valid in-progress timer survives a history/settings failure.
      final sessionQuarantined = _isValidFocusSession(prefs)
          ? const <String>[]
          : await _quarantine(prefs, const [AppDataKeys.focusSession]);
      if (sessionQuarantined.isNotEmpty) {
        final retry = FocusRepo(prefs);
        try {
          retry.load();
          issues.add(
            ModuleLoadIssue(
              module: 'focus',
              label: '专注计时',
              quarantinedKeys: sessionQuarantined,
            ),
          );
          return retry;
        } catch (_) {
          // Fall through to full focus quarantine.
        }
      }
      final quarantined = await _quarantine(
        prefs,
        AppDataKeys.moduleKeys['focus'] ?? const [],
      );
      issues.add(
        ModuleLoadIssue(
          module: 'focus',
          label: '专注记录',
          quarantinedKeys: [...sessionQuarantined, ...quarantined],
        ),
      );
      final fresh = FocusRepo(prefs);
      try {
        fresh.load();
      } catch (_) {
        // Storage unwritable; see _loadModule.
      }
      return fresh;
    }
  }

  static bool _isValidJsonList(SharedPreferences prefs, String key) {
    try {
      final raw = prefs.getString(key);
      if (raw == null) return true;
      final decoded = jsonDecode(raw);
      return decoded is List && decoded.every((e) => e is Map<String, dynamic>);
    } catch (_) {
      return false;
    }
  }

  static bool _isValidFocusSession(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(AppDataKeys.focusSession);
      if (raw == null) return true;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;
      for (final key in ['phase', 'cycle', 'remainingMs', 'endAtMs']) {
        final value = decoded[key];
        if (value != null && value is! int) return false;
      }
      final running = decoded['running'];
      return running == null || running is bool;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _seed(
    SharedPreferences prefs,
    String module,
    String label,
    String markerKey,
    Future<void> Function() seed,
    List<ModuleLoadIssue> issues,
  ) async {
    try {
      await seed();
    } catch (_) {
      // A corrupt seed marker (wrong type) is the usual cause: move
      // it aside and retry once. The module data itself already
      // loaded (or was quarantined above), so seeding must not be
      // able to brick startup either.
      final quarantined = await _quarantine(prefs, [markerKey]);
      try {
        await seed();
        if (quarantined.isNotEmpty) {
          issues.add(
            ModuleLoadIssue(
              module: module,
              label: label,
              quarantinedKeys: quarantined,
            ),
          );
        }
      } catch (_) {
        issues.add(
          ModuleLoadIssue(
            module: module,
            label: label,
            quarantinedKeys: quarantined,
          ),
        );
      }
    }
  }

  /// Moves each present key's raw value verbatim to
  /// `seq.quarantine.v1.<key>` (as a JSON cell recording the original
  /// key, time and value type) and removes the original. A key is
  /// only removed after its quarantine copy is stored; keys that
  /// could not be quarantined stay put and are not reported.
  static Future<List<String>> _quarantine(
    SharedPreferences prefs,
    List<String> keys,
  ) async {
    final moved = <String>[];
    for (final key in keys) {
      Object? value;
      try {
        value = prefs.get(key);
      } catch (_) {
        continue;
      }
      if (value == null) continue;
      final cell = jsonEncode({
        'key': key,
        'quarantinedAt': DateTime.now().toIso8601String(),
        'valueType': value.runtimeType.toString(),
        'value': value is List
            ? value.map((e) => e.toString()).toList()
            : value,
      });
      try {
        if (!await prefs.setString(AppDataKeys.quarantineKeyFor(key), cell)) {
          continue;
        }
        if (!await prefs.remove(key)) continue;
      } catch (_) {
        continue;
      }
      moved.add(key);
    }
    return moved;
  }

  /// Clears business data key by key. The theme document
  /// (`xushi_theme_v1`) is preserved — resetting data must not reset
  /// the user's appearance — and unrelated keys are never touched
  /// (no blanket `prefs.clear()`). Quarantined payloads are removed
  /// too: this is the explicit "clear everything" action.
  static Future<void> resetAllData() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in AppDataKeys.resettable) {
      await prefs.remove(key);
    }
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(AppDataKeys.quarantinePrefix)) {
        await prefs.remove(key);
      }
    }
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
