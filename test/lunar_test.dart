import 'package:flutter_test/flutter_test.dart';
import 'package:xushi/data/lunar.dart';

void main() {
  group('lunar calendar anchors', () {
    void anchor(int y, int m, int d, int ly, int lm, int ld,
        {bool leap = false}) {
      final lunar = LunarCalendar.fromSolar(DateTime(y, m, d));
      expect(lunar, isNotNull);
      expect((lunar!.year, lunar.month, lunar.day, lunar.isLeap),
          (ly, lm, ld, leap),
          reason: '$y-$m-$d should be lunar $ly-$lm-$ld leap=$leap');
      final back = LunarCalendar.toSolar(lunar);
      expect(back, DateTime.utc(y, m, d));
    }

    test('lunar new years', () {
      anchor(2025, 1, 29, 2025, 1, 1);
      anchor(2024, 2, 10, 2024, 1, 1);
      anchor(2026, 2, 17, 2026, 1, 1);
      anchor(2023, 1, 22, 2023, 1, 1);
    });

    test('mid-autumn festival (validates cumulative month lengths)', () {
      anchor(2025, 10, 6, 2025, 8, 15);
      anchor(2026, 9, 25, 2026, 8, 15);
      anchor(2024, 9, 17, 2024, 8, 15);
    });

    test('2025 leap sixth month', () {
      // 2025 has a leap 6th month starting 2025-07-25.
      anchor(2025, 7, 25, 2025, 6, 1, leap: true);
      anchor(2025, 8, 22, 2025, 6, 29, leap: true);
      anchor(2025, 8, 23, 2025, 7, 1);
    });

    test('roundtrip across a full year of days', () {
      var d = DateTime.utc(2025, 1, 1);
      for (var i = 0; i < 365; i++) {
        final lunar = LunarCalendar.fromSolar(d)!;
        expect(LunarCalendar.toSolar(lunar), d, reason: 'roundtrip $d');
        d = d.add(const Duration(days: 1));
      }
    });
  });
}
