import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../theme/theme_settings.dart';
import '../theme/theme_store.dart';
import 'models.dart';

/// SharedPreferences keys owned by the app, in one place so backup,
/// corruption quarantine and the data reset agree on the inventory.
abstract final class AppDataKeys {
  static const days = 'seq.days.v1';
  static const daysSeeded = 'seq.days.seeded';
  static const study = 'seq.study.v1';
  static const studyGoal = 'seq.study.goal';
  static const studySeeded = 'seq.study.seeded';
  static const schedule = 'seq.schedule.v1';
  static const focusDays = 'seq.focus.days';
  static const focusLen = 'seq.focus.len';
  static const focusShort = 'seq.focus.short';
  static const focusLong = 'seq.focus.long';
  static const focusCycles = 'seq.focus.cycles';
  static const focusSession = 'seq.focus.session';
  static const focusJournal = 'seq.focus.settlement.v1';
  static const theme = ThemeStore.prefsKey;

  /// Pre-import snapshot written by [SequetraBackup.importBackup].
  static const backupSnapshot = 'seq.backup.snapshot.v1';

  /// Prefix for quarantined corrupt payloads (see Services.load).
  static const quarantinePrefix = 'seq.quarantine.v1.';

  static String quarantineKeyFor(String key) => '$quarantinePrefix$key';

  /// Business-data keys per module, for per-module quarantine.
  static const Map<String, List<String>> moduleKeys = {
    'days': [days],
    'study': [study, studyGoal],
    'schedule': [schedule],
    'focus': [focusDays, focusLen, focusShort, focusLong, focusCycles],
  };

  /// Every key the data reset removes. The theme key is deliberately
  /// absent: resetting business data preserves the user's appearance.
  static const List<String> resettable = [
    days,
    daysSeeded,
    study,
    studyGoal,
    studySeeded,
    schedule,
    focusDays,
    focusLen,
    focusShort,
    focusLong,
    focusCycles,
    focusSession,
    focusJournal,
    backupSnapshot,
  ];
}

class BackupException implements Exception {
  BackupException(this.message, {this.rolledBack = false});

  final String message;

  /// True when an import failed after writing had begun and the
  /// pre-import snapshot was successfully restored.
  final bool rolledBack;

  @override
  String toString() => message;
}

enum BackupImportMode { merge, replace }

extension BackupImportModeLabel on BackupImportMode {
  String get label => switch (this) {
    BackupImportMode.merge => '合并',
    BackupImportMode.replace => '替换',
  };

  String get detail => switch (this) {
    BackupImportMode.merge => '保留现有数据，备份内容追加进来；id 冲突的记录自动换新 id。专注记录按天累加。',
    BackupImportMode.replace => '用备份内容覆盖现有数据（学习目标与专注设置一并恢复）。',
  };
}

/// Counts shown to the user before an import is confirmed.
class BackupPreview {
  const BackupPreview({
    required this.schemaVersion,
    required this.exportedAt,
    required this.appVersion,
    required this.days,
    required this.studyTasks,
    required this.scheduleEvents,
    required this.focusDays,
    required this.focusSessions,
    required this.focusMinutes,
    required this.hasTheme,
    required this.hasStudyGoal,
    required this.hasFocusSettings,
  });

  final int schemaVersion;
  final DateTime? exportedAt;
  final String? appVersion;
  final int days;
  final int studyTasks;
  final int scheduleEvents;
  final int focusDays;
  final int focusSessions;
  final int focusMinutes;
  final bool hasTheme;
  final bool hasStudyGoal;
  final bool hasFocusSettings;

  int get totalRecords => days + studyTasks + scheduleEvents + focusDays;

  String get summary =>
      '重要日 $days 条 · 学习任务 $studyTasks 条 · 日程 $scheduleEvents 条 · '
      '专注记录 $focusDays 天（$focusSessions 次 / $focusMinutes 分钟）'
      '${hasTheme ? ' · 含主题设置' : ''}';
}

/// A validated backup, ready to import. Produced only by
/// [SequetraBackup.parse]; every record has passed model decoding
/// plus range checks, so import never writes unvalidated payloads.
class ParsedBackup {
  const ParsedBackup({
    required this.preview,
    required this.days,
    required this.study,
    required this.schedule,
    required this.focusDays,
    required this.studyGoal,
    required this.focusSettings,
    required this.theme,
  });

  final BackupPreview preview;
  final List<ImportantDay> days;
  final List<StudyTask> study;
  final List<ScheduleEvent> schedule;
  final Map<String, FocusDay> focusDays;

  /// Null when the backup carries no study goal (kept as-is on import).
  final String? studyGoal;

  /// `{len, short, long, cycles}` in minutes/count, or null when absent.
  final Map<String, int>? focusSettings;
  final ThemeSettings? theme;
}

class BackupImportResult {
  const BackupImportResult({
    required this.mode,
    required this.preview,
    required this.remappedIds,
    required this.themeApplied,
    required this.snapshotCreatedAt,
  });

  final BackupImportMode mode;
  final BackupPreview preview;

  /// How many imported records received a fresh id because theirs
  /// collided with an existing (or earlier imported) record.
  final int remappedIds;
  final bool themeApplied;
  final DateTime snapshotCreatedAt;
}

/// Plaintext JSON backup: export / validate / import.
///
/// Envelope:
/// ```json
/// {
///   "app": "sequetra",
///   "kind": "sequetra-backup",
///   "schemaVersion": 1,
///   "exportedAt": "2026-12-12T20:00:00.000",
///   "appVersion": "1.3.0+33",
///   "data": {
///     "days": [...], "study": [...], "studyGoal": "...",
///     "schedule": [...], "focusDays": {"2026-12-12": {...}},
///     "focusSettings": {"len": 25, "short": 5, "long": 15, "cycles": 4},
///     "theme": {...}
///   }
/// }
/// ```
/// The in-progress focus session and its settlement journal are not
/// exported: they describe a timer running on one device, not data
/// worth restoring onto another. No encryption and no new dependency —
/// the settings page moves this text through the clipboard or a
/// paste dialog, and says so plainly.
abstract final class SequetraBackup {
  static const int schemaVersion = 1;
  static const String kind = 'sequetra-backup';
  static const String appVersion = '1.3.0+33';

  /// Refuse absurd pastes before spending time decoding them.
  static const int maxChars = 5000000;

  /// Record-count ceilings per module. A real library is orders of
  /// magnitude below these; they exist so a crafted paste cannot
  /// turn import (id remapping, JSON re-encode, list rebuilds) into
  /// unbounded work or leave the app with an unusable data set.
  static const int maxRecordsPerModule = 10000;
  static const int maxFocusDays = 3660;
  static const int maxSubtasksPerTask = 200;
  static const int maxCustomColors = 64;

  static int _idCounter = 0;

  // ------------------------------------------------------------ export

  /// Serialises current data. Throws [BackupException] naming the
  /// module when a stored payload cannot be decoded, instead of
  /// silently exporting a partial backup.
  ///
  /// [theme] should be the live settings when called from the UI (the
  /// persisted copy may lag behind the save debounce); when omitted
  /// the persisted theme document is read.
  static String exportJson(
    SharedPreferences prefs, {
    ThemeSettings? theme,
    DateTime? now,
  }) {
    final days = _readList(
      prefs,
      AppDataKeys.days,
      '重要日',
      (j) => ImportantDay.fromJson(j),
    );
    final study = _readList(
      prefs,
      AppDataKeys.study,
      '学习任务',
      (j) => StudyTask.fromJson(j),
    );
    final schedule = _readList(
      prefs,
      AppDataKeys.schedule,
      '日程',
      (j) => ScheduleEvent.fromJson(j),
    );
    final focusDays = _readFocusDays(prefs);

    String? goal;
    try {
      goal = prefs.getString(AppDataKeys.studyGoal);
    } catch (_) {
      throw BackupException('导出失败：学习目标数据损坏，未生成备份。');
    }
    int focusInt(String key, int fallback) {
      try {
        return prefs.getInt(key) ?? fallback;
      } catch (_) {
        throw BackupException('导出失败：专注设置数据损坏，未生成备份。');
      }
    }

    var effectiveTheme = theme;
    if (effectiveTheme == null) {
      String? raw;
      try {
        raw = prefs.getString(AppDataKeys.theme);
      } catch (_) {
        throw BackupException('导出失败：主题设置数据损坏，未生成备份。');
      }
      if (raw != null && raw.isNotEmpty) {
        effectiveTheme = ThemeSettings.tryDecode(raw);
        if (effectiveTheme == null) {
          throw BackupException('导出失败：主题设置数据损坏，未生成备份。');
        }
      }
    }

    final envelope = <String, Object?>{
      'app': 'sequetra',
      'kind': kind,
      'schemaVersion': schemaVersion,
      'exportedAt': (now ?? DateTime.now()).toIso8601String(),
      'appVersion': appVersion,
      'data': <String, Object?>{
        'days': days.map((e) => e.toJson()).toList(),
        'study': study.map((e) => e.toJson()).toList(),
        'studyGoal': goal,
        'schedule': schedule.map((e) => e.toJson()).toList(),
        'focusDays': focusDays.map((k, v) => MapEntry(k, v.toJson())),
        'focusSettings': {
          'len': focusInt(AppDataKeys.focusLen, 25),
          'short': focusInt(AppDataKeys.focusShort, 5),
          'long': focusInt(AppDataKeys.focusLong, 15),
          'cycles': focusInt(AppDataKeys.focusCycles, 4),
        },
        'theme': effectiveTheme?.toJson(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(envelope);
  }

  // ------------------------------------------------------------ parse

  /// Validates [raw] and returns the typed backup plus its preview
  /// counts. Throws [BackupException] with a user-readable reason;
  /// nothing is written by this call.
  static ParsedBackup parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) throw BackupException('备份内容为空，请先粘贴备份文本。');
    if (text.length > maxChars) {
      throw BackupException('备份文本过大（超过 ${maxChars ~/ 1000000} MB），已拒绝导入。');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw BackupException('这不是有效的 JSON 文本，请确认粘贴的是完整的序时备份。');
    }
    if (decoded is! Map<String, dynamic>) {
      throw BackupException('备份格式不正确：顶层应是一个 JSON 对象。');
    }
    final envelopeKind = decoded['kind'];
    if (envelopeKind != null && envelopeKind != kind) {
      throw BackupException('这不是序时备份文件（kind 不匹配）。');
    }
    final version = decoded['schemaVersion'];
    if (version is! int) {
      throw BackupException('备份缺少 schemaVersion，无法确认格式版本，已拒绝导入。');
    }
    if (version > schemaVersion) {
      throw BackupException('备份来自更新版本的序时（schemaVersion $version），请先升级应用再导入。');
    }
    if (version < 1) {
      throw BackupException('备份 schemaVersion 无效（$version），已拒绝导入。');
    }
    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      throw BackupException('备份缺少 data 数据区，已拒绝导入。');
    }

    final days = _parseList(data, 'days', '重要日', _parseDay);
    final study = _parseList(data, 'study', '学习任务', _parseStudyTask);
    final schedule = _parseList(data, 'schedule', '日程', _parseScheduleEvent);
    final focusDays = _parseFocusDays(data['focusDays']);

    final rawGoal = data['studyGoal'];
    if (rawGoal != null && rawGoal is! String) {
      throw BackupException('备份中的学习目标格式不正确。');
    }
    if (rawGoal is String && rawGoal.length > 500) {
      throw BackupException('备份中的学习目标过长，已拒绝导入。');
    }
    final focusSettings = _parseFocusSettings(data['focusSettings']);
    final theme = _parseTheme(data['theme']);

    final exportedRaw = decoded['exportedAt'];
    if (exportedRaw != null && exportedRaw is! String) {
      throw BackupException('备份中的导出时间格式不正确。');
    }
    final appVersionRaw = decoded['appVersion'];
    if (appVersionRaw != null &&
        (appVersionRaw is! String || appVersionRaw.length > 64)) {
      throw BackupException('备份中的版本信息格式不正确。');
    }
    final preview = BackupPreview(
      schemaVersion: version,
      exportedAt: exportedRaw is String ? DateTime.tryParse(exportedRaw) : null,
      appVersion: appVersionRaw as String?,
      days: days.length,
      studyTasks: study.length,
      scheduleEvents: schedule.length,
      focusDays: focusDays.length,
      focusSessions: focusDays.values.fold(0, (sum, d) => sum + d.sessions),
      focusMinutes: focusDays.values.fold(0, (sum, d) => sum + d.minutes),
      hasTheme: theme != null,
      hasStudyGoal: rawGoal is String,
      hasFocusSettings: focusSettings != null,
    );
    return ParsedBackup(
      preview: preview,
      days: days,
      study: study,
      schedule: schedule,
      focusDays: focusDays,
      studyGoal: rawGoal as String?,
      focusSettings: focusSettings,
      theme: theme,
    );
  }

  // ------------------------------------------------------------ import

  /// Imports a validated [backup].
  ///
  /// Before anything is overwritten, the current raw values of every
  /// affected key are stored as a snapshot under
  /// [AppDataKeys.backupSnapshot] (see [restoreSnapshot]). If a write
  /// fails part-way, the snapshot is restored and the thrown
  /// [BackupException] reports whether rollback succeeded.
  ///
  /// In merge mode, records whose id already exists (locally or
  /// earlier in the same backup) are remapped to a fresh id instead
  /// of overwriting or being dropped; [BackupImportResult.remappedIds]
  /// reports how many. The same remapping applies to duplicate ids
  /// inside a replace-mode backup.
  static Future<BackupImportResult> importBackup(
    SharedPreferences prefs,
    ParsedBackup backup, {
    BackupImportMode mode = BackupImportMode.merge,
    bool applyTheme = true,
    String Function(String oldId)? idGenerator,
    DateTime? now,
  }) async {
    // A pending settlement journal pins the exact focus history it
    // will complete; changing that history underneath it would strand
    // the settlement. Refuse before writing anything.
    Object? journal;
    try {
      journal = prefs.get(AppDataKeys.focusJournal);
    } catch (_) {
      journal = null;
    }
    if (journal != null) {
      throw BackupException('有未完成的专注结算，请先打开专注页让它完成，再导入备份。未做任何修改。');
    }

    final generate = idGenerator ?? _freshId;
    var remapped = 0;

    List<T> mergeList<T>(
      List<T> existing,
      List<T> incoming,
      String Function(T) idOf,
      T Function(T, String) withId,
    ) {
      final used = <String>{
        if (mode == BackupImportMode.merge) ...existing.map(idOf),
      };
      final next = <T>[if (mode == BackupImportMode.merge) ...existing];
      for (final item in incoming) {
        var candidate = item;
        if (used.contains(idOf(candidate))) {
          var fresh = generate(idOf(candidate));
          var guard = 0;
          while (used.contains(fresh) && guard++ < 100) {
            fresh = generate(idOf(candidate));
          }
          if (used.contains(fresh)) {
            throw BackupException('无法为冲突记录生成新 id，导入已取消，未做任何修改。');
          }
          candidate = withId(candidate, fresh);
          remapped++;
        }
        used.add(idOf(candidate));
        next.add(candidate);
      }
      return next;
    }

    final existingDays = mode == BackupImportMode.merge
        ? _readList(
            prefs,
            AppDataKeys.days,
            '重要日',
            (j) => ImportantDay.fromJson(j),
          )
        : const <ImportantDay>[];
    final existingStudy = mode == BackupImportMode.merge
        ? _readList(
            prefs,
            AppDataKeys.study,
            '学习任务',
            (j) => StudyTask.fromJson(j),
          )
        : const <StudyTask>[];
    final existingSchedule = mode == BackupImportMode.merge
        ? _readList(
            prefs,
            AppDataKeys.schedule,
            '日程',
            (j) => ScheduleEvent.fromJson(j),
          )
        : const <ScheduleEvent>[];

    final nextDays = mergeList(
      existingDays,
      backup.days,
      (e) => e.id,
      (e, id) => ImportantDay(
        id: id,
        title: e.title,
        date: e.date,
        yearlyRepeat: e.yearlyRepeat,
        lunarRepeat: e.lunarRepeat,
      ),
    );
    final nextStudy = mergeList(
      existingStudy,
      backup.study,
      (e) => e.id,
      (e, id) => StudyTask(
        id: id,
        title: e.title,
        done: e.done,
        due: e.due,
        repeatLabel: e.repeatLabel,
        subtasks: e.subtasks
            .map((s) => SubTask(title: s.title, done: s.done))
            .toList(),
        // 1.3.1: kind/content/review/completedAt/createdAt used to be
        // dropped here (and in _parseStudyTask), so importing a
        // backup silently erased every 记单词/日志 body and its
        // forgetting-curve plan whenever an id collided.
        kind: e.kind,
        content: e.content,
        review: e.review == null
            ? null
            : ReviewPlan.fromJson(e.review!.toJson()),
        completedAt: e.completedAt,
        createdAt: e.createdAt,
      ),
    );
    final nextSchedule = mergeList(
      existingSchedule,
      backup.schedule,
      (e) => e.id,
      (e, id) => ScheduleEvent(
        id: id,
        title: e.title,
        date: e.date,
        startMinutes: e.startMinutes,
        endMinutes: e.endMinutes,
        note: e.note,
      ),
    );

    final nextFocus = <String, FocusDay>{};
    if (mode == BackupImportMode.merge) {
      for (final entry in _readFocusDays(prefs).entries) {
        nextFocus[entry.key] = FocusDay(
          sessions: entry.value.sessions,
          minutes: entry.value.minutes,
        );
      }
    }
    for (final entry in backup.focusDays.entries) {
      final day = nextFocus.putIfAbsent(entry.key, FocusDay.new);
      day.sessions += entry.value.sessions;
      day.minutes += entry.value.minutes;
      if (day.sessions > 1000000 || day.minutes > 10000000) {
        throw BackupException('专注记录数值异常过大，导入已取消，未做任何修改。');
      }
    }

    final themeApplied = applyTheme && backup.theme != null;
    final writes = <String, Object?>{
      AppDataKeys.days: jsonEncode(nextDays.map((e) => e.toJson()).toList()),
      AppDataKeys.daysSeeded: true,
      AppDataKeys.study: jsonEncode(nextStudy.map((e) => e.toJson()).toList()),
      AppDataKeys.studySeeded: true,
      AppDataKeys.schedule: jsonEncode(
        nextSchedule.map((e) => e.toJson()).toList(),
      ),
      AppDataKeys.focusDays: jsonEncode(
        nextFocus.map((k, v) => MapEntry(k, v.toJson())),
      ),
      if (mode == BackupImportMode.replace && backup.studyGoal != null)
        AppDataKeys.studyGoal: backup.studyGoal,
      if (mode == BackupImportMode.replace && backup.focusSettings != null) ...{
        AppDataKeys.focusLen: backup.focusSettings!['len'],
        AppDataKeys.focusShort: backup.focusSettings!['short'],
        AppDataKeys.focusLong: backup.focusSettings!['long'],
        AppDataKeys.focusCycles: backup.focusSettings!['cycles'],
      },
      if (themeApplied) AppDataKeys.theme: backup.theme!.encode(),
    };

    final createdAt = now ?? DateTime.now();
    final snapshot = _captureSnapshot(prefs, writes.keys, createdAt);
    // The snapshot must be durable before the first overwrite; if it
    // cannot be stored, abort with the data untouched.
    if (!await prefs.setString(
      AppDataKeys.backupSnapshot,
      jsonEncode(snapshot),
    )) {
      throw BackupException('无法保存导入前快照，导入已取消，未做任何修改。');
    }

    try {
      for (final entry in writes.entries) {
        if (!await _writeValue(prefs, entry.key, entry.value)) {
          throw BackupException('写入 ${entry.key} 失败');
        }
      }
    } catch (error) {
      final rolledBack = await _restoreValues(prefs, snapshot);
      throw BackupException(
        rolledBack ? '导入失败，已恢复到导入前的状态。' : '导入失败且自动恢复未完全成功，可在设置中手动恢复导入前快照。',
        rolledBack: rolledBack,
      );
    }

    return BackupImportResult(
      mode: mode,
      preview: backup.preview,
      remappedIds: remapped,
      themeApplied: themeApplied,
      snapshotCreatedAt: createdAt,
    );
  }

  /// When the stored pre-import snapshot was taken, or null when
  /// there is no usable snapshot.
  static DateTime? snapshotCreatedAt(SharedPreferences prefs) {
    try {
      final snapshot = _readSnapshot(prefs);
      if (snapshot == null) return null;
      final raw = snapshot['createdAt'];
      return raw is String ? DateTime.tryParse(raw) : null;
    } catch (_) {
      return null;
    }
  }

  /// Restores the pre-import snapshot. The snapshot itself is kept,
  /// so restoring twice is harmless. Only whitelisted app keys are
  /// written, whatever the stored snapshot claims.
  static Future<void> restoreSnapshot(SharedPreferences prefs) async {
    final snapshot = _readSnapshot(prefs);
    if (snapshot == null) {
      throw BackupException('没有可恢复的导入前快照。');
    }
    if (!await _restoreValues(prefs, snapshot)) {
      throw BackupException('恢复快照时部分写入失败，数据可能不完整，请重试。');
    }
  }

  // ------------------------------------------------------------ snapshot

  static Map<String, Object?> _captureSnapshot(
    SharedPreferences prefs,
    Iterable<String> keys,
    DateTime createdAt,
  ) {
    final values = <String, Object?>{};
    for (final key in keys) {
      Object? value;
      try {
        value = prefs.get(key);
      } catch (_) {
        value = null;
      }
      values[key] = switch (value) {
        null => null,
        String v => {'type': 'string', 'value': v},
        bool v => {'type': 'bool', 'value': v},
        int v => {'type': 'int', 'value': v},
        double v => {'type': 'double', 'value': v},
        List<String> v => {'type': 'stringList', 'value': v},
        _ => {'type': 'string', 'value': value.toString()},
      };
    }
    return {
      'kind': 'sequetra-backup-snapshot',
      'schemaVersion': schemaVersion,
      'createdAt': createdAt.toIso8601String(),
      'values': values,
    };
  }

  static Map<String, dynamic>? _readSnapshot(SharedPreferences prefs) {
    String? raw;
    try {
      raw = prefs.getString(AppDataKeys.backupSnapshot);
    } catch (_) {
      return null;
    }
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['kind'] != 'sequetra-backup-snapshot') return null;
      if (decoded['values'] is! Map<String, dynamic>) return null;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  static const _restorableKeys = <String>{
    AppDataKeys.days,
    AppDataKeys.daysSeeded,
    AppDataKeys.study,
    AppDataKeys.studyGoal,
    AppDataKeys.studySeeded,
    AppDataKeys.schedule,
    AppDataKeys.focusDays,
    AppDataKeys.focusLen,
    AppDataKeys.focusShort,
    AppDataKeys.focusLong,
    AppDataKeys.focusCycles,
    AppDataKeys.theme,
  };

  static Future<bool> _restoreValues(
    SharedPreferences prefs,
    Map<String, Object?> snapshot,
  ) async {
    final values = snapshot['values'];
    if (values is! Map) return false;
    var ok = true;
    for (final entry in values.entries) {
      final key = entry.key;
      if (key is! String || !_restorableKeys.contains(key)) continue;
      final cell = entry.value;
      try {
        if (cell == null) {
          if (!await prefs.remove(key)) ok = false;
        } else if (cell is Map) {
          final value = cell['value'];
          final written = switch (cell['type']) {
            'string' when value is String => await prefs.setString(key, value),
            'bool' when value is bool => await prefs.setBool(key, value),
            'int' when value is int => await prefs.setInt(key, value),
            'double' when value is num => await prefs.setDouble(
              key,
              value.toDouble(),
            ),
            'stringList' when value is List => await prefs.setStringList(
              key,
              value.map((e) => e.toString()).toList(),
            ),
            _ => false,
          };
          if (!written) ok = false;
        } else {
          ok = false;
        }
      } catch (_) {
        ok = false;
      }
    }
    return ok;
  }

  static Future<bool> _writeValue(
    SharedPreferences prefs,
    String key,
    Object? value,
  ) {
    return switch (value) {
      String v => prefs.setString(key, v),
      bool v => prefs.setBool(key, v),
      int v => prefs.setInt(key, v),
      null => prefs.remove(key),
      _ => Future.value(false),
    };
  }

  static String _freshId(String oldId) =>
      'imp-${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}-'
      '${math.Random().nextInt(1 << 30)}';

  // ------------------------------------------------------------ reading

  static List<T> _readList<T>(
    SharedPreferences prefs,
    String key,
    String label,
    T Function(Map<String, dynamic>) decode,
  ) {
    try {
      final raw = prefs.getString(key);
      if (raw == null) return [];
      return (jsonDecode(raw) as List)
          .map((e) => decode(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw BackupException('$label 数据损坏，无法继续。请先重启应用让损坏隔离处理，或从备份恢复。');
    }
  }

  static Map<String, FocusDay> _readFocusDays(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(AppDataKeys.focusDays);
      if (raw == null) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, FocusDay.fromJson(v as Map<String, dynamic>)),
      );
    } catch (_) {
      throw BackupException('专注记录数据损坏，无法继续。请先重启应用让损坏隔离处理，或从备份恢复。');
    }
  }

  // ------------------------------------------------------------ validation

  static List<T> _parseList<T>(
    Map<String, dynamic> data,
    String field,
    String label,
    T Function(Map<String, dynamic>, String) parseOne,
  ) {
    final raw = data[field];
    if (raw == null) return [];
    if (raw is! List) throw BackupException('备份中的$label不是列表格式。');
    if (raw.length > maxRecordsPerModule) {
      throw BackupException('备份中的$label条数异常过多（${raw.length} 条），已拒绝导入。');
    }
    return [
      for (var i = 0; i < raw.length; i++)
        if (raw[i] is Map<String, dynamic>)
          parseOne(raw[i] as Map<String, dynamic>, '$label第 ${i + 1} 条')
        else
          throw BackupException('$label第 ${i + 1} 条格式不正确。'),
    ];
  }

  static String _requireId(Map<String, dynamic> j, String where) {
    final id = j['id'];
    if (id is! String || id.isEmpty || id.length > 128) {
      throw BackupException('$where缺少有效 id。');
    }
    return id;
  }

  static String _requireTitle(Map<String, dynamic> j, String where) {
    final title = j['title'];
    if (title is! String || title.trim().isEmpty || title.length > 500) {
      throw BackupException('$where标题无效。');
    }
    return title;
  }

  /// Optional bounded string field; null stays null.
  static String? _optionalText(
    Map<String, dynamic> j,
    String field,
    String where,
    int maxLength,
  ) {
    final value = j[field];
    if (value == null) return null;
    if (value is! String || value.length > maxLength) {
      throw BackupException('$where的 $field 格式不正确。');
    }
    return value;
  }

  /// Strict date parse: [DateTime.tryParse] silently rolls overflow
  /// dates (2026-02-31) into the next month, so the calendar
  /// components of an ISO date prefix must round-trip, and the year
  /// must stay in a range the UI (date pickers 2020-2100, lunar
  /// conversion, heatmaps) can actually present.
  static DateTime? _strictDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    // 1969/1970 is the model's unstamped-epoch sentinel in
    // negative-offset time zones; everything else must be sane.
    if (parsed.year < 1969 || parsed.year > 2200) return null;
    final prefix = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (prefix != null &&
        (parsed.year != int.parse(prefix.group(1)!) ||
            parsed.month != int.parse(prefix.group(2)!) ||
            parsed.day != int.parse(prefix.group(3)!))) {
      return null;
    }
    return parsed;
  }

  static DateTime? _optionalDate(
    Map<String, dynamic> j,
    String field,
    String where,
  ) {
    final raw = j[field];
    if (raw == null) return null;
    final parsed = raw is String ? _strictDate(raw) : null;
    if (parsed == null) throw BackupException('$where的 $field 日期无效。');
    return parsed;
  }

  static DateTime _requireDate(
    Map<String, dynamic> j,
    String field,
    String where,
  ) {
    final raw = j[field];
    final parsed = raw is String ? _strictDate(raw) : null;
    if (parsed == null) throw BackupException('$where的日期无效。');
    return parsed;
  }

  static bool _optionalBool(
    Map<String, dynamic> j,
    String field,
    String where,
  ) {
    final value = j[field];
    if (value == null) return false;
    if (value is! bool) throw BackupException('$where的 $field 不是布尔值。');
    return value;
  }

  static ImportantDay _parseDay(Map<String, dynamic> j, String where) =>
      ImportantDay(
        id: _requireId(j, where),
        title: _requireTitle(j, where),
        date: _requireDate(j, 'date', where),
        yearlyRepeat: _optionalBool(j, 'yearlyRepeat', where),
        lunarRepeat: _optionalBool(j, 'lunarRepeat', where),
      );

  static StudyTask _parseStudyTask(Map<String, dynamic> j, String where) {
    final due = _optionalDate(j, 'due', where);
    final repeat = _optionalText(j, 'repeatLabel', where, 100);
    final content = _optionalText(j, 'content', where, 20000);
    final kindRaw = j['kind'];
    final kind = kindRaw == null
        ? StudyKind.task
        : StudyKind.values.where((k) => k.name == kindRaw).firstOrNull;
    if (kind == null) {
      throw BackupException('$where的类型无效。');
    }
    final subtasks = <SubTask>[];
    final rawSubtasks = j['subtasks'];
    if (rawSubtasks != null) {
      if (rawSubtasks is! List) {
        throw BackupException('$where的子任务不是列表格式。');
      }
      if (rawSubtasks.length > maxSubtasksPerTask) {
        throw BackupException('$where的子任务过多，已拒绝导入。');
      }
      for (var i = 0; i < rawSubtasks.length; i++) {
        final entry = rawSubtasks[i];
        if (entry is! Map<String, dynamic> ||
            entry['title'] is! String ||
            (entry['title'] as String).trim().isEmpty ||
            (entry['title'] as String).length > 500) {
          throw BackupException('$where的第 ${i + 1} 个子任务格式不正确。');
        }
        subtasks.add(
          SubTask(
            title: entry['title'] as String,
            done: _optionalBool(entry, 'done', '$where的子任务'),
          ),
        );
      }
    }
    return StudyTask(
      id: _requireId(j, where),
      title: _requireTitle(j, where),
      done: _optionalBool(j, 'done', where),
      due: due,
      repeatLabel: repeat,
      subtasks: subtasks,
      kind: kind,
      content: content,
      review: _parseReview(j['review'], where),
      completedAt: _optionalDate(j, 'completedAt', where),
      // Epoch means "unstamped" in the model; preserve it exactly.
      createdAt:
          _optionalDate(j, 'createdAt', where) ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  static ReviewPlan? _parseReview(Object? raw, String where) {
    if (raw == null) return null;
    if (raw is! Map<String, dynamic>) {
      throw BackupException('$where的复习计划格式不正确。');
    }
    int boundedInt(String field, int max) {
      final value = raw[field];
      if (value == null) return 0;
      if (value is! int || value < 0 || value > max) {
        throw BackupException('$where的复习计划 $field 无效。');
      }
      return value;
    }

    final learnedAt = _optionalDate(raw, 'learnedAt', where);
    final nextDue = _optionalDate(raw, 'nextDue', where);
    if (learnedAt == null || nextDue == null) {
      throw BackupException('$where的复习计划缺少日期。');
    }
    return ReviewPlan(
      stage: boundedInt('stage', ReviewPlan.intervals.length),
      learnedAt: learnedAt,
      nextDue: nextDue,
      lastReviewedAt: _optionalDate(raw, 'lastReviewedAt', where),
      lapses: boundedInt('lapses', 100000),
      snoozes: boundedInt('snoozes', 100000),
    );
  }

  static ScheduleEvent _parseScheduleEvent(
    Map<String, dynamic> j,
    String where,
  ) {
    final start = j['startMinutes'];
    if (start is! int || start < 0 || start > 1439) {
      throw BackupException('$where的开始时间无效（应为 0–1439 分钟）。');
    }
    final end = j['endMinutes'];
    if (end != null && (end is! int || end < 0 || end > 1440)) {
      throw BackupException('$where的结束时间无效（应为 0–1440 分钟）。');
    }
    if (end is int && end <= start) {
      throw BackupException('$where的结束时间需晚于开始时间。');
    }
    return ScheduleEvent(
      id: _requireId(j, where),
      title: _requireTitle(j, where),
      date: _requireDate(j, 'date', where),
      startMinutes: start,
      endMinutes: end as int?,
      note: _optionalText(j, 'note', where, 2000),
    );
  }

  static final _dayKeyPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static Map<String, FocusDay> _parseFocusDays(Object? raw) {
    if (raw == null) return {};
    if (raw is! Map<String, dynamic>) {
      throw BackupException('备份中的专注记录格式不正确。');
    }
    if (raw.length > maxFocusDays) {
      throw BackupException('备份中的专注记录天数异常过多，已拒绝导入。');
    }
    final result = <String, FocusDay>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final parsed = _dayKeyPattern.hasMatch(key)
          ? DateTime.tryParse(key)
          : null;
      // Reject overflow dates like 2026-02-31 that tryParse rolls over.
      if (parsed == null ||
          parsed.year.toString().padLeft(4, '0') != key.substring(0, 4) ||
          parsed.month != int.parse(key.substring(5, 7)) ||
          parsed.day != int.parse(key.substring(8, 10))) {
        throw BackupException('专注记录的日期键无效：$key。');
      }
      final value = entry.value;
      if (value is! Map<String, dynamic>) {
        throw BackupException('专注记录 $key 格式不正确。');
      }
      final sessions = value['sessions'];
      final minutes = value['minutes'];
      if (sessions is! int ||
          sessions < 0 ||
          sessions > 100000 ||
          minutes is! int ||
          minutes < 0 ||
          minutes > 1000000) {
        throw BackupException('专注记录 $key 的次数/分钟数无效。');
      }
      result[key] = FocusDay(sessions: sessions, minutes: minutes);
    }
    return result;
  }

  static Map<String, int>? _parseFocusSettings(Object? raw) {
    if (raw == null) return null;
    if (raw is! Map<String, dynamic>) {
      throw BackupException('备份中的专注设置格式不正确。');
    }
    int field(String name, int fallback, int max) {
      final value = raw[name];
      if (value == null) return fallback;
      // The steppers never write below 1; a stored 0 would leave the
      // timer with a zero-length phase that can never start.
      if (value is! int || value < 1 || value > max) {
        throw BackupException('专注设置的 $name 无效。');
      }
      return value;
    }

    return {
      'len': field('len', 25, 600),
      'short': field('short', 5, 600),
      'long': field('long', 15, 600),
      'cycles': field('cycles', 4, 99),
    };
  }

  static ThemeSettings? _parseTheme(Object? raw) {
    if (raw == null) return null;
    if (raw is! Map<String, dynamic>) {
      throw BackupException('备份中的主题设置格式不正确。');
    }
    // ThemeSettings.fromJson tolerates legacy/missing fields, but a
    // backup claiming a non-numeric seed or scale is corrupt, not old.
    for (final field in ['seedColor', 'textScale']) {
      final value = raw[field];
      if (value != null && value is! num) {
        throw BackupException('备份中的主题设置 $field 格式不正确。');
      }
    }
    final custom = raw['customColors'];
    if (custom != null &&
        (custom is! List ||
            custom.length > maxCustomColors ||
            custom.any((e) => e is! num))) {
      throw BackupException('备份中的自定义主题色格式不正确。');
    }
    // Enum/bool fields are forgiving in ThemeSettings.fromJson (old
    // documents), but a backup claiming the wrong *type* is corrupt.
    for (final field in [
      'themeMode',
      'colorStyle',
      'navStyle',
      'topBarStyle',
      'tabAnimation',
      'glassLevel',
      'fontFamily',
    ]) {
      final value = raw[field];
      if (value != null && value is! String) {
        throw BackupException('备份中的主题设置 $field 格式不正确。');
      }
    }
    for (final field in ['pureBlack', 'textScaleEnabled']) {
      final value = raw[field];
      if (value != null && value is! bool) {
        throw BackupException('备份中的主题设置 $field 格式不正确。');
      }
    }
    final font = raw['fontFamily'];
    if (font is String &&
        font.isNotEmpty &&
        !xushiFontOptions.values.contains(font)) {
      throw BackupException('备份中的主题字体不受支持。');
    }
    return ThemeSettings.fromJson(raw);
  }
}
