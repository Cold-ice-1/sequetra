import 'dart:convert';

import 'models.dart';

/// A write-ahead record for one focus-history increment.
///
/// The record contains preference payloads and must never be included in logs.
/// A journal is not proof that any platform write has completed.
class FocusSettlementJournal {
  FocusSettlementJournal._({
    required this.session,
    required this.before,
    required this.after,
    required this.day,
    required this.minutes,
    required this.superseded,
    required this.replacementConfirmed,
    required this.replacement,
  });

  final String session;
  final String? before;
  final String after;
  final String day;
  final int minutes;
  final bool superseded;
  final bool replacementConfirmed;
  final String? replacement;

  static FocusSettlementJournal prepare({
    required String session,
    required String? before,
    required String day,
    required int minutes,
    bool superseded = false,
  }) {
    try {
      _validateSession(session);
      return FocusSettlementJournal._(
        session: session,
        before: before,
        after: _increment(before, day, minutes),
        day: day,
        minutes: minutes,
        superseded: superseded,
        replacementConfirmed: false,
        replacement: null,
      );
    } catch (_) {
      throw const FormatException('Invalid focus settlement journal input');
    }
  }

  static FocusSettlementJournal decode(String raw) {
    try {
      final value = jsonDecode(raw) as Map<String, dynamic>;
      if (!value.keys.toSet().containsAll(const {
            'version',
            'session',
            'before',
            'after',
            'day',
            'minutes',
            'superseded',
            'replacementConfirmed',
            'replacement',
          }) ||
          value['version'] is! int ||
          value['version'] != 1 ||
          value['session'] is! String ||
          (value['before'] != null && value['before'] is! String) ||
          value['after'] is! String ||
          value['day'] is! String ||
          value['minutes'] is! int ||
          value['superseded'] is! bool ||
          value['replacementConfirmed'] is! bool ||
          (value['replacement'] != null && value['replacement'] is! String)) {
        throw const FormatException();
      }
      final session = value['session'] as String;
      final before = value['before'] as String?;
      final after = value['after'] as String;
      final day = value['day'] as String;
      final minutes = value['minutes'] as int;
      final superseded = value['superseded'] as bool;
      final confirmed = value['replacementConfirmed'] as bool;
      final replacement = value['replacement'] as String?;
      _validateSession(session);
      if (replacement != null) _validateSession(replacement);
      if ((!superseded && (confirmed || replacement != null)) ||
          (!confirmed && replacement != null) ||
          _increment(before, day, minutes) != after) {
        throw const FormatException();
      }
      return FocusSettlementJournal._(
        session: session,
        before: before,
        after: after,
        day: day,
        minutes: minutes,
        superseded: superseded,
        replacementConfirmed: confirmed,
        replacement: replacement,
      );
    } catch (_) {
      // Do not expose session or history payloads in diagnostics.
      throw const FormatException('Invalid focus settlement journal');
    }
  }

  FocusSettlementJournal markSuperseded() => FocusSettlementJournal._(
        session: session,
        before: before,
        after: after,
        day: day,
        minutes: minutes,
        superseded: true,
        replacementConfirmed: false,
        replacement: null,
      );

  FocusSettlementJournal confirmReplacement(String? raw) {
    if (!superseded) throw StateError('Journal has no replacement intent');
    try {
      if (raw != null) _validateSession(raw);
    } catch (_) {
      throw const FormatException('Invalid focus replacement session');
    }
    return FocusSettlementJournal._(
      session: session,
      before: before,
      after: after,
      day: day,
      minutes: minutes,
      superseded: true,
      replacementConfirmed: true,
      replacement: raw,
    );
  }

  String encode() => jsonEncode({
        'version': 1,
        'session': session,
        'before': before,
        'after': after,
        'day': day,
        'minutes': minutes,
        'superseded': superseded,
        'replacementConfirmed': replacementConfirmed,
        'replacement': replacement,
      });

  static String incrementHistory(String? raw, String day, int minutes) {
    try {
      return _increment(raw, day, minutes);
    } catch (_) {
      throw const FormatException('Invalid focus history');
    }
  }

  static void _validateSession(String raw) {
    final session = jsonDecode(raw) as Map<String, dynamic>;
    for (final key in ['phase', 'cycle', 'remainingMs', 'endAtMs']) {
      final value = session[key];
      if (value != null && value is! int) throw const FormatException();
    }
    final running = session['running'];
    if (running != null && running is! bool) throw const FormatException();
    if (running == true && session['endAtMs'] != null) {
      DateTime.fromMillisecondsSinceEpoch(session['endAtMs'] as int);
    }
  }

  static String _increment(String? raw, String day, int minutes) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
      throw const FormatException();
    }
    final data = raw == null
        ? <String, dynamic>{}
        : jsonDecode(raw) as Map<String, dynamic>;
    // Validate all legacy records, but preserve any fields this version does
    // not understand instead of silently dropping them during settlement.
    for (final value in data.values) {
      FocusDay.fromJson(value as Map<String, dynamic>);
    }
    final original = data[day] as Map<String, dynamic>?;
    final current = original == null ? FocusDay() : FocusDay.fromJson(original);
    final updated = <String, dynamic>{...?original};
    updated['sessions'] = current.sessions + 1;
    updated['minutes'] = current.minutes + minutes;
    data[day] = updated;
    return jsonEncode(data);
  }
}
