import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';

/// Local notifications: focus-complete (immediate) and schedule
/// reminders (inexact, no exact-alarm permission).
///
/// Every entry point is fail-soft: a missing platform implementation
/// (tests, desktop), a denied permission or a plugin error must never
/// break the feature that triggered the notification. The enabled
/// switch lives in SharedPreferences; the OS permission is queried
/// live so the settings row can report the truth.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String enabledKey = 'seq.notifications.enabled';
  static const int _focusId = 1001;
  static const int _testId = 1002;

  /// Schedule reminder ids live in [_scheduleIdBase, +2^30) so a sync
  /// can cancel exactly its own pending requests.
  static const int _scheduleIdBase = 2000;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _available = false;

  /// User switch, default OFF: notifications only start after the
  /// user turns the switch on in settings, which is also the moment
  /// POST_NOTIFICATIONS is requested (Android 13+). A stored value
  /// from an older build is honoured as-is.
  Future<bool> isEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(enabledKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(enabledKey, enabled);
    } catch (_) {}
    if (!enabled) await _cancelScheduleReminders();
  }

  Future<bool> _ensureInit() async {
    if (_initialized) return _available;
    _initialized = true;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return _available = false;
    }
    try {
      // No tz database load: reminders are handed over as UTC
      // instants (see syncScheduleReminders) and tz.UTC is built
      // into the package. Importing data/latest_all.dart compiled
      // the full IANA database (~1.3 MB of Dart source) into the
      // APK and parsed it on first use for zero benefit.
      final ok = await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      return _available = ok ?? false;
    } catch (_) {
      return _available = false;
    }
  }

  /// OS-level permission state; null when unknown/unavailable.
  Future<bool?> permissionGranted() async {
    if (!await _ensureInit()) return null;
    try {
      return await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.areNotificationsEnabled();
    } catch (_) {
      return null;
    }
  }

  /// Ask for POST_NOTIFICATIONS (Android 13+). Returns the grant
  /// state, or null when the platform cannot answer.
  Future<bool?> requestPermission() async {
    if (!await _ensureInit()) return null;
    try {
      return await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (_) {
      return null;
    }
  }

  static const NotificationDetails _focusDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'sequetra_focus',
      '专注完成',
      channelDescription: '专注计时结束时提醒',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static const NotificationDetails _scheduleDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'sequetra_schedule',
      '日程提醒',
      channelDescription: '日程开始时提醒',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  /// 专注/休息结束的即时通知。计时结束时 app 通常存活，直接 show，
  /// 不需要精确闹钟权限。
  Future<void> showFocusFinished({
    required bool wasFocus,
    required int minutes,
  }) async {
    if (!await isEnabled() || !await _ensureInit()) return;
    try {
      await _plugin.show(
        _focusId,
        wasFocus ? '专注完成' : '休息结束',
        wasFocus ? '已专注 $minutes 分钟，休息一下吧。' : '回来继续专注吧。',
        _focusDetails,
      );
    } catch (_) {}
  }

  static const NotificationDetails _testDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'sequetra_test',
      '测试通知',
      channelDescription: '设置页发送的测试通知',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  /// Settings 「发送测试通知」: posts one real notification so the
  /// user can verify permission + channel end to end. Returns false
  /// when the platform is unavailable or the post failed.
  Future<bool> showTestNotification() async {
    if (!await _ensureInit()) return false;
    try {
      await _plugin.show(_testId, '序时通知测试', '能看到这条，说明通知已经通了。', _testDetails);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Stable FNV-1a hash: String.hashCode is not guaranteed stable
  /// across runs, so reminder ids derived from it could differ
  /// after a restart and orphan the previously scheduled request.
  int _scheduleIdFor(String eventId) {
    var hash = 0x811c9dc5;
    for (final unit in eventId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x3fffffff;
    }
    return _scheduleIdBase + hash;
  }

  Future<void> _cancelScheduleReminders() async {
    if (!await _ensureInit()) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final request in pending) {
        if (request.id >= _scheduleIdBase) {
          await _plugin.cancel(request.id);
        }
      }
    } catch (_) {}
  }

  /// Rebuild all schedule reminders from [events]: cancel ours, then
  /// schedule every future event at its start time. Inexact mode —
  /// minute-level drift is acceptable and avoids the exact-alarm
  /// permission entirely.
  ///
  /// The instant is computed from the local wall time and handed to
  /// the plugin as a UTC TZDateTime, so no device time-zone name
  /// lookup is needed and one-off reminders land correctly.
  Future<void> _syncTail = Future<void>.value();

  Future<void> syncScheduleReminders(List<ScheduleEvent> events) {
    // Serialize syncs: schedule edits notify per change, and two
    // interleaved cancel+schedule passes could let an older pass
    // re-schedule an event a newer pass just deleted.
    final snapshot = List<ScheduleEvent>.of(events);
    final run = _syncTail.then((_) => _syncScheduleReminders(snapshot));
    _syncTail = run.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return run;
  }

  Future<void> _syncScheduleReminders(List<ScheduleEvent> events) async {
    // Lazy: with the switch off (the default) startup must not
    // initialise the plugin at all. Turning the switch off cancels
    // pending reminders in setEnabled, so nothing is orphaned by
    // skipping here; if the plugin already ran this session, still
    // clear anything pending.
    if (!await isEnabled()) {
      if (_initialized && _available) await _cancelScheduleReminders();
      return;
    }
    if (!await _ensureInit()) return;
    await _cancelScheduleReminders();
    final now = DateTime.now();
    for (final event in events) {
      final start = DateTime(
        event.date.year,
        event.date.month,
        event.date.day,
      ).add(Duration(minutes: event.startMinutes));
      if (!start.isAfter(now)) continue;
      try {
        await _plugin.zonedSchedule(
          _scheduleIdFor(event.id),
          event.title,
          event.note == null || event.note!.isEmpty
              ? '${event.timeLabel} 开始'
              : event.note,
          tz.TZDateTime.from(start.toUtc(), tz.UTC),
          _scheduleDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (_) {}
    }
  }
}
