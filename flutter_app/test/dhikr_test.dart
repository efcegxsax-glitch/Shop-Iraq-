import 'package:flutter_test/flutter_test.dart';
import 'package:academy_app/data/hijri.dart';
import 'package:academy_app/screens/dhikr_page.dart';

void main() {
  test('Hijri dates match the website (Umm al-Qura via Intl)', () {
    // [days since 1970, y, m, d] from node's Intl islamic-umalqura
    const cases = [
      [20502, 1447, 9, 1],
      [20501, 1447, 8, 29],
      [20801, 1448, 7, 5],
      [21919, 1451, 9, 1],
      [20887, 1448, 10, 2],
    ];
    for (final c in cases) {
      final d = DateTime.fromMillisecondsSinceEpoch(
        c[0] * 86400000,
        isUtc: true,
      );
      final h = hijri(DateTime(d.year, d.month, d.day))!;
      expect([h.y, h.m, h.d], [c[1], c[2], c[3]], reason: '$d');
    }
    expect(hijri(DateTime(2010)), isNull);
  });

  test('beads: rounds, totals, days, streak and the saved shape', () {
    final o = DhikrData.fromJson({
      'mode': 'subhan',
      'cur': 31,
      'days': {
        '2026-12-13': {'hamd': 3},
      },
    });
    expect(o.target, 33);
    expect(o.count('2026-12-14'), isFalse);
    expect(o.count('2026-12-14'), isTrue);
    expect(o.rounds, 1);
    expect(o.total['subhan'], 2);
    expect(o.streak(DateTime(2026, 12, 14)), 2);
    o.setMode('akbar');
    expect([o.cur, o.rounds, o.target], [0, 0, 34]);
    final back = DhikrData.fromJson(o.toJson());
    expect(back.days['2026-12-14']!['subhan'], 2);
    expect(DhikrData.fromJson({'mode': 'nope'}).mode, 'istighfar');
  });
}
