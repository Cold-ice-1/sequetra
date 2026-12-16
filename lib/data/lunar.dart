/// Chinese lunar calendar conversion (solar <-> lunar) for 1900–2100,
/// using the classic packed-bit year table algorithm (public-domain
/// calendar algorithm): each entry encodes the year's leap month and
/// the lengths of its 12/13 months. Validated by unit tests against
/// known anchors (Lunar New Year and Mid-Autumn dates, including the
/// 2025 leap-6th-month year).
class LunarDate {
  const LunarDate(this.year, this.month, this.day, {this.isLeap = false});
  final int year;
  final int month; // 1..12
  final int day; // 1..30
  final bool isLeap;

  String get label =>
      '${isLeap ? '闰' : ''}${_monthNames[month - 1]}${_dayLabel(day)}';

  static const _monthNames = [
    '正月',
    '二月',
    '三月',
    '四月',
    '五月',
    '六月',
    '七月',
    '八月',
    '九月',
    '十月',
    '冬月',
    '腊月',
  ];

  static String _dayLabel(int d) {
    const digits = ['一', '二', '三', '四', '五', '六', '七', '八', '九', '十'];
    if (d <= 10) return '初${digits[d - 1]}';
    if (d < 20) return '十${digits[d - 11]}';
    if (d == 20) return '二十';
    if (d < 30) return '廿${digits[d - 21]}';
    return '三十';
  }
}

class LunarCalendar {
  LunarCalendar._();

  // Packed data for lunar years 1900..2100.
  static const List<int> _info = [
    0x04bd8,
    0x04ae0,
    0x0a570,
    0x054d5,
    0x0d260,
    0x0d950,
    0x16554,
    0x056a0,
    0x09ad0,
    0x055d2,
    0x04ae0,
    0x0a5b6,
    0x0a4d0,
    0x0d250,
    0x1d255,
    0x0b540,
    0x0d6a0,
    0x0ada2,
    0x095b0,
    0x14977,
    0x04970,
    0x0a4b0,
    0x0b4b5,
    0x06a50,
    0x06d40,
    0x1ab54,
    0x02b60,
    0x09570,
    0x052f2,
    0x04970,
    0x06566,
    0x0d4a0,
    0x0ea50,
    0x06e95,
    0x05ad0,
    0x02b60,
    0x186e3,
    0x092e0,
    0x1c8d7,
    0x0c950,
    0x0d4a0,
    0x1d8a6,
    0x0b550,
    0x056a0,
    0x1a5b4,
    0x025d0,
    0x092d0,
    0x0d2b2,
    0x0a950,
    0x0b557,
    0x06ca0,
    0x0b550,
    0x15355,
    0x04da0,
    0x0a5b0,
    0x14573,
    0x052b0,
    0x0a9a8,
    0x0e950,
    0x06aa0,
    0x0aea6,
    0x0ab50,
    0x04b60,
    0x0aae4,
    0x0a570,
    0x05260,
    0x0f263,
    0x0d950,
    0x05b57,
    0x056a0,
    0x096d0,
    0x04dd5,
    0x04ad0,
    0x0a4d0,
    0x0d4d4,
    0x0d250,
    0x0d558,
    0x0b540,
    0x0b6a0,
    0x195a6,
    0x095b0,
    0x049b0,
    0x0a974,
    0x0a4b0,
    0x0b27a,
    0x06a50,
    0x06d40,
    0x0af46,
    0x0ab60,
    0x09570,
    0x04af5,
    0x04970,
    0x064b0,
    0x074a3,
    0x0ea50,
    0x06b58,
    0x055c0,
    0x0ab60,
    0x096d5,
    0x092e0,
    0x0c960,
    0x0d954,
    0x0d4a0,
    0x0da50,
    0x07552,
    0x056a0,
    0x0abb7,
    0x025d0,
    0x092d0,
    0x0cab5,
    0x0a950,
    0x0b4a0,
    0x0baa4,
    0x0ad50,
    0x055d9,
    0x04ba0,
    0x0a5b0,
    0x15176,
    0x052b0,
    0x0a930,
    0x07954,
    0x06aa0,
    0x0ad50,
    0x05b52,
    0x04b60,
    0x0a6e6,
    0x0a4e0,
    0x0d260,
    0x0ea65,
    0x0d530,
    0x05aa0,
    0x076a3,
    0x096d0,
    0x04bd7,
    0x04ad0,
    0x0a4d0,
    0x1d0b6,
    0x0d250,
    0x0d520,
    0x0dd45,
    0x0b5a0,
    0x056d0,
    0x055b2,
    0x049b0,
    0x0a577,
    0x0a4b0,
    0x0aa50,
    0x1b255,
    0x06d20,
    0x0ada0,
    0x14b63,
    0x09370,
    0x049f8,
    0x04970,
    0x064b0,
    0x168a6,
    0x0ea50,
    0x06b20,
    0x1a6c4,
    0x0aae0,
    0x0a2e0,
    0x0d2e3,
    0x0c960,
    0x0d557,
    0x0d4a0,
    0x0da50,
    0x05d55,
    0x056a0,
    0x0a6d0,
    0x055d4,
    0x052d0,
    0x0a9b8,
    0x0a950,
    0x0b4a0,
    0x0b6a6,
    0x0ad50,
    0x055a0,
    0x0aba4,
    0x0a5b0,
    0x052b0,
    0x0b273,
    0x06930,
    0x07337,
    0x06aa0,
    0x0ad50,
    0x14b55,
    0x04b60,
    0x0a570,
    0x054e4,
    0x0d160,
    0x0e968,
    0x0d520,
    0x0daa0,
    0x16aa6,
    0x056d0,
    0x04ae0,
    0x0a9d4,
    0x0a2d0,
    0x0d150,
    0x0f252,
    0x0d520,
  ];

  static int _leapMonth(int year) => _info[year - 1900] & 0xf;

  static int _leapDays(int year) {
    if (_leapMonth(year) == 0) return 0;
    return (_info[year - 1900] & 0x10000) != 0 ? 30 : 29;
  }

  static int _monthDays(int year, int month) =>
      (_info[year - 1900] & (0x10000 >> month)) != 0 ? 30 : 29;

  static int _yearDays(int year) {
    var sum = 348;
    final info = _info[year - 1900];
    for (var i = 0x8000; i > 0x8; i >>= 1) {
      if ((info & i) != 0) sum++;
    }
    return sum + _leapDays(year);
  }

  // Days from 1900-01-31 (lunar 1900-01-01) to the given solar date.
  static int _offset(DateTime solar) {
    final base = DateTime.utc(1900, 1, 31);
    final d = DateTime.utc(solar.year, solar.month, solar.day);
    return d.difference(base).inDays;
  }

  /// Solar -> lunar. Returns null outside 1900-01-31..2100-12-31.
  static LunarDate? fromSolar(DateTime solar) {
    var offset = _offset(solar);
    if (offset < 0) return null;
    var year = 1900;
    while (year <= 2100) {
      final yd = _yearDays(year);
      if (offset < yd) break;
      offset -= yd;
      year++;
    }
    if (year > 2100) return null;
    final leap = _leapMonth(year);
    // Walk the year's explicit month sequence (regular months with the
    // leap month inserted after its namesake) — an explicit sequence
    // cannot re-trigger the leap branch the way a flag-based loop can.
    for (var m = 1; m <= 12; m++) {
      final md = _monthDays(year, m);
      if (offset < md) return LunarDate(year, m, offset + 1);
      offset -= md;
      if (m == leap) {
        final ld = _leapDays(year);
        if (offset < ld) return LunarDate(year, m, offset + 1, isLeap: true);
        offset -= ld;
      }
    }
    return null;
  }

  /// Lunar -> solar. Returns null if the date doesn't exist (e.g. a
  /// 30th day in a 29-day month).
  static DateTime? toSolar(LunarDate lunar) {
    // Outside the packed table the index arithmetic below would
    // throw; callers already fall back to the solar date on null.
    if (lunar.year < 1900 ||
        lunar.year > 2100 ||
        lunar.month < 1 ||
        lunar.month > 12 ||
        lunar.day < 1 ||
        lunar.day > 30) {
      return null;
    }
    var offset = 0;
    for (var y = 1900; y < lunar.year; y++) {
      offset += _yearDays(y);
    }
    final leap = _leapMonth(lunar.year);
    for (var m = 1; m < lunar.month; m++) {
      offset += _monthDays(lunar.year, m);
      if (m == leap) offset += _leapDays(lunar.year);
    }
    if (lunar.isLeap) {
      if (leap != lunar.month) return null;
      offset += _monthDays(lunar.year, lunar.month);
    }
    final maxDay = lunar.isLeap
        ? _leapDays(lunar.year)
        : _monthDays(lunar.year, lunar.month);
    if (lunar.day > maxDay) return null;
    offset += lunar.day - 1;
    return DateTime.utc(1900, 1, 31).add(Duration(days: offset));
  }
}
