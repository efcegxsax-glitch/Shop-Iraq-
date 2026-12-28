import 'dart:convert';

import 'package:academy_app/data/daily_review.dart';
import 'package:academy_app/screens/daily_review_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const now = 1000000000000;
  Map<String, dynamic> m(
    String id, {
    int due = 0,
    int miss = 1,
    bool done = false,
    String s = '',
  }) => {'id': id, 'due': due, 'miss': miss, 's': s, if (done) 'done': 1};
  Map c(String id, {int due = 0, int box = 0, bool gone = false}) => {
    'id': id,
    'due': due,
    'box': box,
    if (gone) 'x': 1,
  };

  group('picking the round', () {
    test('due mistakes and cards in turns, at most 10', () {
      final l = drPick(
        [for (var i = 0; i < 8; i++) m('m$i', due: i)],
        [for (var i = 0; i < 8; i++) c('c$i', box: i)],
        now,
      );
      expect(l.length, 10);
      expect(l.take(4).map((x) => x.id), ['m0', 'c0', 'm1', 'c1']);
    });
    test('skips what is not due, done or deleted', () {
      final l = drPick(
        [m('a'), m('b', due: now + 1), m('c', done: true)],
        [c('x'), c('y', due: now + 1), c('z', gone: true)],
        now,
      );
      expect(l.map((x) => x.id), ['a', 'x']);
    });
    test('fills with one kind when the other runs out', () {
      final l = drPick([m('a')], [for (var i = 0; i < 5; i++) c('c$i')], now);
      expect(l.map((x) => x.kind), ['mk', 'kd', 'kd', 'kd', 'kd', 'kd']);
    });
    test('the most missed first on the same day', () {
      final l = drPick([m('a', miss: 1), m('b', miss: 4)], [], now);
      expect(l.first.id, 'b');
    });
  });

  test('streak: same day keeps, next day adds, a gap starts again', () {
    expect(drStreakAfter('d2', 3, 'd2', 'd1'), 3);
    expect(drStreakAfter('d1', 3, 'd2', 'd1'), 4);
    expect(drStreakAfter('d0', 3, 'd2', 'd1'), 1);
    expect(drStreakAfter(null, 0, 'd2', 'd1'), 1);
    expect(drStreakNow('d1', 3, 'd2', 'd1'), 3);
    expect(drStreakNow('d0', 3, 'd2', 'd1'), 0);
  });

  test('weak subjects and minutes', () {
    final w = drWeak([
      m('1', s: 'الفيزياء', miss: 3),
      m('2', s: 'الكيمياء'),
      m('3', s: 'الكيمياء'),
      m('4', s: 'العربي', done: true, miss: 9),
      m('5'),
    ]);
    expect(w.map((x) => x.name), ['الفيزياء', 'الكيمياء']);
    expect(drMinutes(0), 0);
    expect(drMinutes(10), 7);
  });

  group('the page', () {
    final day = DateTime.now().millisecondsSinceEpoch - 86400000;
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'isp_mistakes_guest': jsonEncode([
          {
            'id': 'q1',
            'at': day - 2 * 86400000,
            'due': day,
            'ok': 0,
            'miss': 1,
            'src': 'quiz',
            's': 'الفيزياء',
            'q': 'جسم كتلته 4 كغم، أثرت عليه قوة 20 نيوتن. شكد تعجيله؟',
            'ch': ['80', '5', '16', '0.2'],
            'a': 1,
          },
        ]),
        'isp_cards_guest': jsonEncode({
          'decks': {},
          'cards': {
            'k1': {
              'id': 'k1',
              'd': 's5',
              'f': 'العدد الذري للكاربون؟',
              'b': '6',
              'box': 0,
              'due': day,
              'at': day,
              'u': day,
            },
          },
          'days': {},
        }),
      });
    });

    Widget app(Widget w) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: w),
      ),
    );

    testWidgets('the home card counts what is due', (t) async {
      await t.pumpWidget(app(const DailyReviewCard()));
      await t.pumpAndSettle();
      expect(find.text('مراجعة اليوم'), findsOneWidget);
      expect(find.text('1 من غلطاتك'), findsOneWidget);
      expect(find.text('1 بطاقة'), findsOneWidget);
      expect(find.text('ابدي المراجعة'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a whole round: a question, a card, the end', (t) async {
      t.view.physicalSize = const Size(390, 844) * 3;
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(const DailyReviewPage()));
      await t.pumpAndSettle();
      expect(find.text('من دفتر غلطاتك'), findsOneWidget);
      expect(find.text('غلطت بيه قبل 3 أيام'), findsOneWidget);
      await t.tap(find.byKey(const Key('dr-opt-1')));
      await t.pumpAndSettle();
      expect(find.textContaining('صح!'), findsOneWidget);
      expect(find.textContaining('يرجعلك بعد 3 أيام'), findsOneWidget);
      await t.tap(find.byKey(const Key('dr-next')));
      await t.pumpAndSettle();
      expect(find.text('من بطاقاتك'), findsOneWidget);
      expect(find.text('العدد الذري للكاربون؟'), findsOneWidget);
      await t.tap(find.byKey(const Key('dr-card')));
      await t.pumpAndSettle();
      expect(find.text('6'), findsOneWidget);
      await t.tap(find.byKey(const Key('dr-ok')));
      await t.pumpAndSettle();
      expect(find.text('خلصت مراجعة اليوم'), findsOneWidget);
      expect(find.text('2 من 2 صح · 1 دقيقة'), findsOneWidget);
      expect(find.text('ركز عليها هالأسبوع'), findsOneWidget);
      expect(t.takeException(), isNull);
      // the same mistake and card changed, and the streak started
      final p = await SharedPreferences.getInstance();
      final mk =
          (jsonDecode(p.getString('isp_mistakes_guest')!) as List).first as Map;
      expect(mk['ok'], 1);
      final kd = jsonDecode(p.getString('isp_cards_guest')!) as Map;
      expect(kd['cards']['k1']['box'], 1);
      expect(jsonDecode(p.getString('isp_dr_guest')!)['n'], 1);
    });

    testWidgets('a wrong pick shows the right one and fits a small phone', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 640) * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(const DailyReviewPage()));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('dr-opt-0')));
      await t.pumpAndSettle();
      expect(find.text('مو هذا'), findsOneWidget);
      expect(find.textContaining('يرجعلك باجر'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
