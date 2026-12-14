// The Hijri date the way the website gets it (Intl, Umm al-Qura calendar).
// Dart has no such calendar, so the month lengths of 1440 to 1470 AH were
// taken from that same calendar: 9 = 29 days, 0 = 30 days, one character a
// month. 1 Muharram 1440 is day 17785 after 1970-01-01.

const _first = 17785;
const _months =
    '90900090909909090090090990909090090909090909090090900990909090009099099090009009909909000909090990900900909099090900900909099090900900099099009009009909909009009090990909009009090990900909009099090909000909909909000090990990900090099099090090090909909090090909009909090090900990909090009090990990009009099099009000909990900900900990909090900909090990900900909099090090090';

/// (year, month, day) for a date on the phone's calendar, or null outside
/// 1440 to 1470 AH.
({int y, int m, int d})? hijri(DateTime date) {
  final days =
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      86400000;
  var start = _first;
  if (days < start) return null;
  for (var i = 0; i < _months.length; i++) {
    final len = _months[i] == '9' ? 29 : 30;
    if (days < start + len) {
      return (y: 1440 + i ~/ 12, m: i % 12 + 1, d: days - start + 1);
    }
    start += len;
  }
  return null;
}
