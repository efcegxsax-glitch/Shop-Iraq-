import 'dart:math' as math;

import 'package:academy_app/data/cards_store.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/tube_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('cards: rating moves the card through the levels', () {
    final now = DateTime(2026, 5, 10, 15).millisecondsSinceEpoch;
    final start = kdDayStart(now);
    final c = <String, Object>{'id': 'c1', 'box': 0, 'due': now};
    kdRate(c, 'ok', now);
    expect(c['box'], 1);
    expect(c['due'], start + kdDay);
    kdRate(c, 'ok', now);
    kdRate(c, 'ok', now);
    expect(c['box'], 3);
    expect(c['due'], start + 4 * kdDay);
    kdRate(c, 'hard', now);
    expect(c['box'], 3);
    expect(c['due'], start + kdDay);
    kdRate(c, 'bad', now);
    expect(c['box'], 0);
    expect(c['due'], now);
    expect(c['bad'], 1);
    expect(c['ok'], 3);
    expect(c['n'], 5);
    for (var i = 0; i < 12; i++) {
      kdRate(c, 'ok', now);
    }
    expect(c['box'], kdMax);
    // a free round leaves the dates alone
    final d = <String, Object>{'id': 'c2', 'box': 2, 'due': 5};
    kdRate(d, 'bad', now, cram: true);
    expect(d['box'], 2);
    expect(d['due'], 5);
    expect(d['bad'], 1);
  });

  test('cards: decks, due, streak and order', () {
    final now = DateTime(2026, 5, 10, 15);
    final t = now.millisecondsSinceEpoch;
    final x = KdData.parse({
      'decks': {
        'dA': {'n': 'قواعد', 'c': '#EC4899', 'at': 1, 'u': 1},
        'dB': {'x': 1, 'u': 2},
      },
      'cards': {
        'a': {
          'id': 'a',
          'd': 's0',
          'f': 'س',
          'b': 'ج',
          'box': 0,
          'due': t - 1,
          'at': 1,
        },
        'b': {
          'id': 'b',
          'd': 'dA',
          'f': 'س',
          'b': 'ج',
          'box': 3,
          'due': t + kdDay,
          'at': 2,
        },
        'c': {
          'id': 'c',
          'd': 'dB',
          'f': 'س',
          'b': 'ج',
          'box': 0,
          'due': 0,
          'at': 3,
        },
        'z': {'id': 'z', 'x': 1, 'u': 9},
      },
      'days': {
        dayKey(now.subtract(const Duration(days: 1))): 4,
        dayKey(now.subtract(const Duration(days: 2))): 2,
        dayKey(now.subtract(const Duration(days: 4))): 7,
      },
    });
    final ids = [for (final k in x.deckList) k.id];
    expect(ids.contains('dA'), isTrue);
    expect(ids.contains('dB'), isFalse);
    expect(ids.where((i) => i.startsWith('s')).length, kdSubjects.length);
    expect(x.deck('dA')!.name, 'قواعد');
    expect(x.deck('dA')!.fixed, isFalse);
    // the card of a deleted deck and the deleted card don't count
    expect([for (final c in x.cardsOf(null)) c['id']], ['b', 'a']);
    expect([for (final c in x.due(null, t)) c['id']], ['a']);
    expect(x.cardsOf('dA').length, 1);
    // not reviewed today yet: yesterday and the day before still count
    expect(x.streak(now), 2);
    x.days[dayKey(now)] = 1;
    expect(x.streak(now), 3);
    final o = kdOrder(x.cardsOf(null), math.Random(1));
    expect(o.first, 'a');
    expect(o.length, 2);
  });

  test('cards: two phones meet in the middle', () {
    final a = KdData.parse({
      'cards': {
        'p': {'id': 'p', 'd': 's0', 'f': 'old', 'u': 1},
        'q': {'id': 'q', 'd': 's0', 'f': 'mine', 'u': 5},
      },
      'days': {'2026-05-01': 3},
    });
    final m = a.merge({
      'cards': {
        'p': {'id': 'p', 'd': 's0', 'f': 'new', 'u': 3},
        'r': {'id': 'r', 'x': 1, 'u': 4},
      },
      'days': {'2026-05-01': 1, '2026-05-02': 6},
    });
    expect(m.changed, isTrue);
    expect(a.cards['p']!['f'], 'new');
    expect(a.cards['r']!['x'], 1);
    expect(m.up.keys.toSet(), {'cards/q', 'days/2026-05-01'});
    expect(a.days['2026-05-02'], 6);
    final again = a.merge(a.toJson());
    expect(again.changed, isFalse);
    expect(again.up, isEmpty);
  });

  test('tube: clock, views and where to start again', () {
    expect(tubeClock(0), '0:00');
    expect(tubeClock(65.7), '1:05');
    expect(tubeClock(-3), '0:00');
    expect(tubeViews(2500000), '2.5 مليون مشاهدة');
    expect(tubeViews(12400), '12 ألف مشاهدة');
    expect(tubeViews(7), '7 مشاهدة');
    expect(tubeResume(null), 0);
    expect(tubeResume({'p': 120.4, 'd': 600}), 120);
    expect(tubeResume({'p': 590, 'd': 600}), 0);
    expect(tubeResume({'p': 30}), 0);
  });

  test('tube: history, hidden teachers and marks stay on the phone', () async {
    SharedPreferences.setMockInitialValues({});
    await TubeStore.histPut('v1', {'t': 'a', 'p': 10});
    await TubeStore.histPut('v2', {'t': 'b'});
    await TubeStore.histPut('v1', {'p': 40});
    final h = await TubeStore.hist();
    expect([for (final x in h) x['v']], ['v1', 'v2']);
    expect(h.first['t'], 'a');
    expect(h.first['p'], 40);
    for (var i = 0; i < 25; i++) {
      await TubeStore.histPut('x$i', {});
    }
    expect((await TubeStore.hist()).length, 20);
    await TubeStore.histClear();
    expect(await TubeStore.hist(), isEmpty);
    await TubeStore.setHidden({'t1', 't2'});
    expect(await TubeStore.hidden(), {'t1', 't2'});
    await TubeStore.setMarks('v', [
      {'k': 'i', 's': 50},
      {'k': 'q', 's': 10},
    ]);
    expect([for (final m in await TubeStore.marks('v')) m['s']], [10, 50]);
    expect(await TubeStore.marks('other'), isEmpty);
  });
}
