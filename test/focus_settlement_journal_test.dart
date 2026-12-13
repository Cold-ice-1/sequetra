import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/data/focus_settlement_journal.dart';

void main() {
  final session = jsonEncode({'phase': 0, 'running': true, 'cycle': 2});
  final before = jsonEncode({
    '2026-11-01': {'sessions': 2, 'minutes': 50},
    '2026-11-02': {'sessions': 1, 'minutes': 15},
  });

  test('journal retains legacy payload and increments exactly one day', () {
    final journal = FocusSettlementJournal.prepare(
        session: session, before: before, day: '2026-11-02', minutes: 25);
    final restored = FocusSettlementJournal.decode(journal.encode());
    expect(restored.session, session);
    expect(restored.before, before);
    expect(jsonDecode(restored.after), {
      '2026-11-01': {'sessions': 2, 'minutes': 50},
      '2026-11-02': {'sessions': 2, 'minutes': 40},
    });
    expect(restored.superseded, isFalse);
    expect(restored.replacementConfirmed, isFalse);
  });

  test('missing history remains distinguishable from an empty history', () {
    final missing = FocusSettlementJournal.prepare(
        session: session, before: null, day: '2026-11-03', minutes: 25);
    final empty = FocusSettlementJournal.prepare(
        session: session, before: '{}', day: '2026-11-03', minutes: 25);
    expect(FocusSettlementJournal.decode(missing.encode()).before, isNull);
    expect(FocusSettlementJournal.decode(empty.encode()).before, '{}');
    expect(missing.after, empty.after);
  });

  test('unknown legacy history fields are retained', () {
    final history = jsonEncode({
      '2026-11-01': {'sessions': 2, 'minutes': 50, 'extra': 'old'},
      '2026-11-02': {
        'sessions': 1,
        'minutes': 15,
        'future': {'a': 1}
      },
    });
    final journal = FocusSettlementJournal.prepare(
        session: session, before: history, day: '2026-11-02', minutes: 25);
    expect(jsonDecode(journal.after), {
      '2026-11-01': {'sessions': 2, 'minutes': 50, 'extra': 'old'},
      '2026-11-02': {
        'sessions': 2,
        'minutes': 40,
        'future': {'a': 1}
      },
    });
    expect(
        FocusSettlementJournal.decode(journal.encode()).after, journal.after);
  });

  test('replacement intent and confirmation remain distinct for equal content',
      () {
    final prepared = FocusSettlementJournal.prepare(
        session: session, before: before, day: '2026-11-02', minutes: 25);
    final pending =
        FocusSettlementJournal.decode(prepared.markSuperseded().encode());
    expect(pending.superseded, isTrue);
    expect(pending.replacementConfirmed, isFalse);
    final confirmed = FocusSettlementJournal.decode(
        pending.confirmReplacement(session).encode());
    expect(confirmed.replacementConfirmed, isTrue);
    expect(confirmed.replacement, session);
    final cleared = FocusSettlementJournal.decode(
        pending.confirmReplacement(null).encode());
    expect(cleared.replacementConfirmed, isTrue);
    expect(cleared.replacement, isNull);
  });

  test('malformed or tampered journal is rejected without exposing payload',
      () {
    final original = FocusSettlementJournal.prepare(
        session: session, before: before, day: '2026-11-02', minutes: 25);
    final data = jsonDecode(original.encode()) as Map<String, dynamic>;
    final missingBefore = Map<String, dynamic>.of(data)..remove('before');
    for (final bad in [
      '{fixture-private',
      jsonEncode(missingBefore),
      jsonEncode({...data, 'version': 1.0}),
      jsonEncode({...data, 'after': '{}'}),
      jsonEncode({...data, 'minutes': 'fixture-private'}),
      jsonEncode({...data, 'superseded': false, 'replacementConfirmed': true}),
      jsonEncode({...data, 'session': 'fixture-private'}),
      jsonEncode({
        ...data,
        'session': jsonEncode({'running': 'fixture-private'})
      }),
      jsonEncode({...data, 'day': 'bad'}),
    ]) {
      expect(
          () => FocusSettlementJournal.decode(bad),
          throwsA(isA<FormatException>().having((e) => e.toString(),
              'safe error', isNot(contains('fixture-private')))));
    }
  });
}
