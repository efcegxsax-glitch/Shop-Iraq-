import 'dart:math' as math;

import 'package:academy_app/screens/extra_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('polls: valid ones, newest first, counts and status', () {
    final now = DateTime(2026, 5, 10).millisecondsSinceEpoch;
    final l = pollsParse({
      'a': {
        'id': 'p1',
        'q': 'أي مادة أصعب؟',
        'opts': ['فيزياء', 'كيمياء', 'أحياء'],
        'counts': {'0': 3, '2': 1},
        'createdAt': 1,
        'endsAt': now + 30 * 3600000,
      },
      'b': {
        'id': 'p2',
        'q': 'منتهي',
        'opts': ['نعم', 'لا'],
        'counts': [4, 6],
        'createdAt': 2,
        'closed': true,
      },
      'c': {
        'id': 'bad id!',
        'q': 'x',
        'opts': ['1', '2'],
      },
      'd': {
        'id': 'p3',
        'q': 'x',
        'opts': ['1'],
      },
    });
    expect(l.map((p) => p.id), ['p2', 'p1']);
    final p1 = l[1], p2 = l[0];
    expect(p1.total, 4);
    expect(p1.count(1), 0);
    expect(p1.status(now), 'باقي 2 يوم');
    expect(p1.status(now + 25 * 3600000), 'باقي 5 ساعة');
    expect(p2.open(now), false);
    expect(p2.status(now), 'انتهى');
    expect(p2.total, 10);
  });

  test('twin: candidates and the paired page', () {
    final now = DateTime(2026, 5, 10, 18).millisecondsSinceEpoch;
    final q = {
      'me': {'alias': 'أنا', 'at': now},
      'old': {'alias': 'قديم', 'at': now - 9 * 864e5},
      'same': {'alias': 'نفس المحافظة', 'gov': 'بغداد', 'at': now - 1000},
      'taken': {'alias': 'محجوز', 'claimedBy': 'x', 'at': now - 1000},
      'b': {'alias': 'ب', 'gov': 'البصرة', 'at': now - 2000},
      'a': {'alias': 'أ', 'at': now - 5000},
    };
    expect(twinCandidates(q, 'me', 'بغداد', now), ['a', 'b']);
    expect(twinCandidates(q, 'me', '', now), ['a', 'b', 'same']);
    expect(twinNewAlias(math.Random(1)).split(' ').length, 2);

    final today = DateTime(2026, 5, 10, 18);
    String d(int i) {
      final x = DateTime(2026, 5, 10 - i);
      return '${x.year}-${'${x.month}'.padLeft(2, '0')}-${'${x.day}'.padLeft(2, '0')}';
    }

    final v = twinView(
      {
        'created': DateTime(2026, 5, 1).millisecondsSinceEpoch,
        'members': {
          'me': {'alias': 'صقر الهادئ', 'gov': 'بغداد'},
          'him': {'alias': 'نجم الذكي', 'gov': 'نينوى'},
        },
        'days': {
          d(0): {
            'me': {'points': 30, 'sessions': 1},
            'him': {'points': 50, 'sessions': 2},
          },
          d(1): {
            'me': {'points': 5, 'sessions': 1},
          },
          d(2): {
            'me': {'points': 5, 'sessions': 1},
            'him': {'points': 5, 'sessions': 1},
          },
        },
        'cheers': {
          'x': {'from': 'him', 'i': 1, 'at': 5},
          'y': {'from': 'me', 'i': 0, 'at': 6},
          'z': {'from': 'him', 'i': 99, 'at': 7},
        },
      },
      'me',
      today,
    );
    expect(v.otherUid, 'him');
    expect(v.otherAlias, 'نجم الذكي');
    expect(v.me, (p: 30, s: 1));
    expect(v.him, (p: 50, s: 2));
    expect(v.since, 10);
    expect(v.streak, 1);
    expect(v.missed, true);
    expect(v.week.length, 7);
    expect(v.week.last.n, 'اليوم');
    expect(v.week.last.a && v.week.last.b, true);
    expect(v.got.map((c) => c.i), [1]);
  });

  test('auction: names, the next bid', () {
    expect(auName('علي حسين محمد'), 'علي ح.');
    expect(auName(null), 'طالب');
    final none = auState({'id': 'w1', 'minBid': 50}, {});
    expect(none.top, isNull);
    expect(none.minNext, 50);
    expect(none.step, 10);
    final s = auState(
      {'id': 'w1', 'step': 25},
      {
        'top': {'uid': 'u', 'amount': 300},
      },
    );
    expect(s.minNext, 325);
    expect(auState(null, null).minNext, 1);
  });

  testWidgets('poll card: a closed poll shows its results', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = PollStore.instance
      ..polls = pollsParse({
        'a': {
          'id': 'p1',
          'q': 'أي مادة أصعب؟',
          'opts': ['فيزياء', 'كيمياء'],
          'counts': {'0': 3, '1': 1},
          'closed': true,
        },
      })
      ..loaded = true;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(420, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PollCard(p: s.polls.first),
        ),
      ),
    );
    expect(find.text('أي مادة أصعب؟'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.text('4 صوت'), findsOneWidget);
  });
}
