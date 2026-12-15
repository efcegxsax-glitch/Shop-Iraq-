import 'dart:math' as math;

import 'package:academy_app/screens/room_page.dart';
import 'package:academy_app/widgets/anime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('codes and links', () {
    final c = rmCode(math.Random(1));
    expect(c, matches(RegExp(r'^[a-hj-km-np-z2-9]{6}$')));
    expect(rmCodeOf(' AbC234 '), 'abc234');
    expect(rmCodeOf('https://x.github.io/Shop-Iraq-/?rm=k7m2pq'), 'k7m2pq');
    expect(rmCodeOf('ab'), isNull);
    expect(rmCodeOf('hello world'), isNull);
    expect(rmNewId(), hasLength(10));
  });

  test('clock, seats and daylight', () {
    expect(rmClock(25 * 60000), '25:00');
    expect(rmClock(61499), '01:01');
    expect(rmClock(-3000), '00:00');
    expect(rmFreeSeat([0, 1, 3]), 2);
    expect(rmFreeSeat([]), 0);
    expect(rmFreeSeat([0, 1, 2, 3, 4, 5, 6, 7]), 7);
    expect(rmDaylight(DateTime(2026, 1, 1, 12)), 1);
    expect(rmDaylight(DateTime(2026, 1, 1, 23)), 0);
    expect(rmDaylight(DateTime(2026, 1, 1, 18, 30)), closeTo(.65, .01));
  });

  test('characters unlock by minutes', () {
    expect(animeChars, hasLength(11));
    expect(charById('nope').id, 'lulu');
    expect(animeChars.where((c) => c.unlock <= 30).map((c) => c.id), [
      'lulu',
      'rio',
      'mimi',
      'soma',
    ]);
    expect(tone(const Color(0xFF808080), .1), const Color(0xFF9A9A9A));
    // the same colours as the website's tone()
    expect(tone(hexColor('#F6C3D2'), -0.28, 0.05), hexColor('#e94273'));
    expect(tone(hexColor('#5B6CF2'), -0.34), hexColor('#0c1b94'));
    expect(tone(hexColor('#FFE9DE'), -0.3, 0.15), hexColor('#ff8345'));
    expect(tone(hexColor('#2D2433'), 0.04), hexColor('#382c3f'));
  });

  test('members keep their seats; reactions follow the website', () {
    final m = RoomModel();
    m.setMembers([
      {'uid': 'a', 'name': 'علي', 'char': 'rio', 'state': 'study', 'seat': 2},
      {'uid': 'b', 'name': 'زهراء', 'char': 'lulu', 'state': 'rest', 'seat': 2},
    ]);
    expect(m.chars['a']!.seat, 2);
    expect(m.chars['b']!.seat, isNot(2));
    m.react('a', 'poke');
    expect(m.chars['a']!.mood, 'surprised');
    m.react('a', 'poke');
    expect(m.chars['a']!.mood, 'angry');
    m.react('a', 'pet');
    expect(m.chars['a']!.mood, 'cute');
    expect(m.chars['a']!.pokes, 0);
    m.shake(1);
    expect(m.papers, hasLength(18));
    expect(m.chars['b']!.mood, 'scared');
    for (var i = 0; i < 700; i++) {
      m.step(1 / 60);
    }
    expect(m.chars['b']!.mood, '');
    expect(m.papers.every((p) => p.life < 0.5), isTrue);
    m.setMembers([
      {
        'uid': 'b',
        'name': 'زهراء',
        'char': 'mimi',
        'state': 'sleep',
        'seat': 1,
      },
    ]);
    expect(m.chars.keys, ['b']);
    expect(m.chars['b']!.def.id, 'mimi');
    expect(m.chars['b']!.seat, 1);
  });

  testWidgets('every character paints every face', (t) async {
    for (final c in animeChars) {
      for (final ex in [
        'norm',
        'blink',
        'happy',
        'wink',
        'cute',
        'angry',
        'surprised',
        'sad',
        'sleepy',
      ]) {
        await t.pumpWidget(AnimePortrait(c, size: 64, ex: ex));
      }
    }
    expect(t.takeException(), isNull);
  });
}
