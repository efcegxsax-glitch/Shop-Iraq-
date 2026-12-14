import 'package:flutter_test/flutter_test.dart';
import 'package:academy_app/data/points.dart';

void main() {
  test('golden hour matches the website', () {
    const cases = [
      [1767225600000, 1767286200000],
      [1768021200000, 1768062300000],
      [1768816800000, 1768831500000],
      [1769612400000, 1769621700000],
      [1770408000000, 1770400800000],
      [1771203600000, 1771266900000],
      [1771999200000, 1772025300000],
      [1772794800000, 1772804100000],
      [1773590400000, 1773594300000],
      [1774386000000, 1774445100000],
      [1775181600000, 1775241300000],
      [1775977200000, 1776004800000],
      [1776772800000, 1776796500000],
      [1777568400000, 1777566600000],
      [1778364000000, 1778424000000],
      [1779159600000, 1779215700000],
      [1779955200000, 1779983700000],
      [1780750800000, 1780754100000],
      [1781546400000, 1781541600000],
      [1782342000000, 1782394500000],
      [1783137600000, 1783175700000],
      [1783933200000, 1783956900000],
      [1784728800000, 1784745900000],
      [1785524400000, 1785509100000],
      [1786320000000, 1786372200000],
      [1787115600000, 1787151900000],
      [1787911200000, 1787926500000],
      [1788706800000, 1788708900000],
      [1789502400000, 1789490400000],
      [1790298000000, 1790353200000],
      [1791093600000, 1791130800000],
      [1791889200000, 1791909600000],
      [1792684800000, 1792693800000],
      [1793480400000, 1793552100000],
      [1794276000000, 1794324300000],
      [1795071600000, 1795099800000],
      [1795867200000, 1795881900000],
      [1796662800000, 1796654400000],
      [1797458400000, 1797533700000],
      [1798254000000, 1798304700000],
    ];
    for (final c in cases) {
      expect(goldenWindow(c[0]).start, c[1], reason: '${c[0]}');
    }
  });

  test('golden minutes only for 25+ minute sessions', () {
    final w = goldenWindow(DateTime.utc(2026, 3, 1, 12).millisecondsSinceEpoch);
    expect(goldenMinutes(w.start, w.start + 20 * 60000, 20), 0);
    expect(goldenMinutes(w.start - 10 * 60000, w.start + 20 * 60000, 30), 20);
    expect(goldenMinutes(w.start + 30 * 60000, w.start + 90 * 60000, 60), 30);
  });

  test('study time is counted once', () {
    const end = 1800000000000;
    var (got, list) = studyCredit(30, end, []);
    expect(got, 30);
    // a second timer over the last 10 of the same minutes, plus 20 new ones
    (got, list) = studyCredit(30, end + 20 * 60000, list);
    expect(got, 20);
    (got, list) = studyCredit(50, end + 20 * 60000, list);
    expect(got, 0);
    expect(list.length, 3);
  });

  test('server date header', () {
    expect(
      httpDateMs('Mon, 14 Dec 2026 10:20:30 GMT'),
      DateTime.utc(2026, 12, 14, 10, 20, 30).millisecondsSinceEpoch,
    );
    expect(httpDateMs('nonsense'), null);
  });

  test('week starts on Saturday', () {
    expect(weekKey(DateTime(2026, 12, 12)), '2026-12-12'); // Saturday
    expect(weekKey(DateTime(2026, 12, 14, 23)), '2026-12-12'); // Monday
    expect(weekKey(DateTime(2026, 12, 18)), '2026-12-12'); // Friday
    expect(weekKey(DateTime(2026, 12, 19)), '2026-12-19');
    expect(seasonKey(DateTime(2026, 3, 9)), '2026-03');
  });
}
