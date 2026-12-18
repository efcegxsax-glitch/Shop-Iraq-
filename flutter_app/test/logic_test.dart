import 'package:academy_app/data/models.dart';
import 'package:academy_app/screens/chat_pages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bad words: same word-boundary rule as the website', () {
    expect(filterBadWords('هناك عكس').filtered, isFalse);
    expect(filterBadWords('انت كلب').clean, 'انت ***');
    expect(filterBadWords('Shit happens').clean, '**** happens');
    expect(filterBadWords('كلبي حلو').filtered, isFalse);
  });

  test('chat id is the two uids sorted', () {
    expect(chatIdOf('b', 'a'), 'a_b');
    expect(chatIdOf('a', 'b'), 'a_b');
  });

  test('day status: admin, holiday, weekend, summer, school', () {
    final hol = Holiday.fromJson('1', {
      'title': 'عيد النصر',
      'startDate': '2026-12-10',
      'endDate': '2026-12-10',
      'governorate': '',
    })!;
    final ds = {
      '2026-12-15': {
        'all': {'s': 'pending', 'reason': ''},
        'بغداد': {'s': 'off', 'reason': 'أمطار'},
      },
    };
    expect(
      dayStatusFor(DateTime(2026, 12, 10), '', ds, [hol]).reason,
      'عيد النصر',
    );
    expect(
      dayStatusFor(DateTime(2026, 12, 15), 'بغداد', ds, []).reason,
      'أمطار',
    );
    expect(
      dayStatusFor(DateTime(2026, 12, 15), 'البصرة', ds, []).isPending,
      isTrue,
    );
    expect(
      dayStatusFor(DateTime(2026, 12, 11), '', ds, []).kind,
      'weekend',
    ); // Friday
    expect(dayStatusFor(DateTime(2026, 8, 3), '', ds, []).kind, 'summer');
    expect(dayStatusFor(DateTime(2026, 12, 14), '', ds, []).s, 'on');
  });

  test('numbers in English digits', () {
    expect(arabicNumber(54794150), '54,794,150');
    expect(arabicDigits(2026), '2026');
    expect(arabicDigits('2026'), '2026');
  });

  test('notification parsing', () {
    expect(AppNotification.fromJson({'title': 'x'}), isNull);
    final n = AppNotification.fromJson({
      'id': 1797192019468,
      'title': ' عطلة ',
      'govs': ['البصره'],
    })!;
    expect(n.title, 'عطلة');
    expect(n.type, 'announcement');
    expect(n.govs, [normalizeGov('البصره')]);
    expect(n.key, '1797192019468');
  });
}
