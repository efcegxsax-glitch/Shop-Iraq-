import 'package:academy_app/screens/chal_page.dart';
import 'package:flutter_test/flutter_test.dart';

int at(int y, int m, int d, [int h = 12]) =>
    DateTime(y, m, d, h).millisecondsSinceEpoch;

void main() {
  test('goal text', () {
    expect(
      chalGoal({'k': 'streak', 'n': 134, 'm': 59}),
      'ادرس 134 يوم ورا بعض، كل يوم 59 دقيقة',
    );
    expect(
      chalGoal({'k': 'days', 'n': 2, 'm': 60}),
      'ادرس يومين، كل يوم ساعة (مو لازم ورا بعض)',
    );
    expect(chalGoal({'k': 'hours', 'n': 5}), 'ادرس 5 ساعات بالتطبيق');
    expect(chalMinW(120), 'ساعتين');
    expect(chalMinW(180), '3 ساعات');
  });

  test('phone', () {
    expect(chalPhone('07701234567'), '07701234567');
    expect(chalPhone('+964 770 123 4567'), '07701234567');
    expect(chalPhone('00964 7701234567'), '07701234567');
    expect(chalPhone('٠٧٧٠١٢٣٤٥٦٧'), '07701234567');
    expect(chalPhone('7701234567'), '07701234567');
    expect(chalPhone('0770123'), '');
    expect(chalPhone('06701234567'), '');
  });

  test('time left', () {
    final now = at(2026, 12, 14);
    expect(chalLeft(now + 3 * 86400000, now), 'باقي 3 أيام');
    expect(chalLeft(now + 86400000 + 2 * 3600000, now), 'باقي يوم و2 ساعة');
    expect(chalLeft(now + 5 * 3600000, now), 'باقي 5 ساعة');
    expect(chalLeft(now - 1, now), '');
  });

  test('streak: counts days in a row, forgives a missed first day', () {
    final c = {'k': 'streak', 'n': 5, 'm': 30, 's': at(2026, 1, 1)};
    final mine = {'at': at(2026, 12, 10, 22)};
    final act = {
      '2026-12-10': {'minutes': 5}, // joined late: forgiven
      '2026-12-11': {'minutes': 40},
      '2026-12-12': {'cm': 31, 'minutes': 10},
      '2026-12-13': {'minutes': 60},
      '2026-12-14': {'minutes': 10}, // today, not done yet
    };
    final p = chalProg(c, act, mine, at(2026, 12, 14, 18));
    expect(p.val, 3);
    expect(p.lost, false);
    expect(p.todayMin, 10);
    expect(p.dots, ['on', 'on', 'on', 'now', 'off']);
    expect(p.pct, 60);
    expect(chalValText(c, p), '3 من 5 أيام ورا بعض');
  });

  test('streak: a missed day loses it', () {
    final c = {'k': 'streak', 'n': 5, 'm': 30, 's': 0};
    final act = {
      '2026-12-10': {'minutes': 40},
      '2026-12-11': {'minutes': 40},
      '2026-12-13': {'minutes': 40},
    };
    final p = chalProg(c, act, {'at': at(2026, 12, 10, 8)}, at(2026, 12, 14));
    expect(p.lost, true);
    expect(p.lostDay, '2026-12-12');
    expect(p.dots, isEmpty);
  });

  test('days and hours', () {
    final act = {
      '2026-12-10': {'minutes': 40},
      '2026-12-12': {'minutes': 90},
      '2026-12-14': {'cm': 25},
    };
    final mine = {'at': at(2026, 12, 10, 8)};
    final d = chalProg(
      {'k': 'days', 'n': 2, 'm': 30},
      act,
      mine,
      at(2026, 12, 14),
    );
    expect(d.val, 2);
    expect(d.done, true);
    final h = chalProg({'k': 'hours', 'n': 3}, act, mine, at(2026, 12, 14));
    expect(h.val, 155);
    expect(h.goal, 180);
    expect(h.pct, 86);
    expect(
      chalValText({'k': 'hours', 'n': 3}, h),
      '2 ساعة و35 دقيقة من 3 ساعة',
    );
  });

  test('the end date stops the count', () {
    final act = {
      '2026-12-10': {'minutes': 40},
      '2026-12-12': {'minutes': 90},
    };
    final p = chalProg(
      {'k': 'hours', 'n': 3, 'e': at(2026, 12, 11)},
      act,
      {'at': at(2026, 12, 10, 8)},
      at(2026, 12, 14),
    );
    expect(p.val, 40);
  });
}
