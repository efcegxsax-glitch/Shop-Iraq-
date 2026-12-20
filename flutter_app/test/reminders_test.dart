import 'package:academy_app/data/nutrition.dart';
import 'package:academy_app/data/reminders.dart';
import 'package:academy_app/data/timetable.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Sunday 20 Dec 2026, 07:00: a school day (Sunday to Thursday)
  final now = DateTime(2026, 12, 20, 7, 0);

  Timetable table({bool on = true, int before = 10}) {
    final d = Timetable.blank();
    d.cellsMap = {
      for (var g = 0; g < 7; g++)
        '$g': [
          {'s': 's0', 't': 'الفصل 2'},
          null,
          {'s': 's1'},
        ],
    };
    d.rem = {'on': on, 'before': before};
    return d;
  }

  group('lecture reminders (جدولي)', () {
    test('off: none', () {
      expect(lectureReminders(table(on: false), now), isEmpty);
      expect(lectureReminders(null, now), isEmpty);
    });

    test('before every lecture of the school days, today and the next two', () {
      final d = table(), t = d.times;
      final l = lectureReminders(d, now);
      // Sunday, Monday, Tuesday: 2 lectures each
      expect(l.length, 6);
      final m = tbMins(t[0][0]) - 10;
      expect(l.first.at, DateTime(2026, 12, 20, m ~/ 60, m % 60));
      expect(l.first.title, 'محاضرة ${d.sub('s0')!['n']} بعد 10 دقيقة');
      expect(l.first.body, 'الساعة ${t[0][0]} - الفصل 2. جهّز كتابك ودفترك.');
      expect(l.first.go, 'table');
      expect(l.map((r) => r.id).toSet().length, l.length);
    });

    test('no reminder for a lecture already started, nor on a day off', () {
      final d = table();
      // Thursday evening: Friday and Saturday are off, Sunday is 3 days on
      final l = lectureReminders(d, DateTime(2026, 12, 24, 20));
      expect(l, isEmpty);
      final late = lectureReminders(d, DateTime(2026, 12, 20, 12));
      expect(late.every((r) => r.at.day > 20), isTrue);
    });
  });

  group('meal and water reminders (غذائي ومائي)', () {
    test('a quarter before each meal not logged yet', () {
      final o = NutData.parse({
        'set': {'waterOn': false},
        'days': {
          nutDate(now): {
            'm': [
              {'meal': 'breakfast'},
            ],
          },
        },
      });
      final l = nutReminders(o, now);
      // today lunch and dinner, tomorrow all three
      expect(l.map((r) => r.go).toList(), [
        'food:lunch',
        'food:dinner',
        'food:breakfast',
        'food:lunch',
        'food:dinner',
      ]);
      expect(l.first.at, DateTime(2026, 12, 20, 13, 45));
      expect(l.first.title, 'قرب موعد الغدا');
    });

    test('water every 90 minutes inside the hours, up to the goal', () {
      final o = NutData.parse({
        'set': {'mealOn': false, 'goal': 3},
        'days': {
          nutDate(now): {
            'w': [DateTime(2026, 12, 20, 10).millisecondsSinceEpoch],
          },
        },
      });
      final l = nutReminders(o, DateTime(2026, 12, 20, 10, 5));
      final today = l.where((r) => r.at.day == 20).map((r) => r.at).toList();
      // one cup drunk at 10:00: two more to go, 90 minutes apart
      expect(today, [
        DateTime(2026, 12, 20, 11, 30),
        DateTime(2026, 12, 20, 13, 0),
      ]);
      final tomorrow = l.where((r) => r.at.day == 21).toList();
      expect(tomorrow.length, 3);
      expect(tomorrow.first.at, DateTime(2026, 12, 21, 9, 30));
      expect(l.every((r) => r.go == 'water'), isTrue);
    });

    test('the goal reached: no more water today', () {
      final cups = [for (var i = 0; i < 8; i++) now.millisecondsSinceEpoch];
      final o = NutData.parse({
        'set': {'mealOn': false},
        'days': {
          nutDate(now): {'w': cups},
        },
      });
      expect(nutReminders(o, now).where((r) => r.at.day == 20), isEmpty);
    });
  });
}
