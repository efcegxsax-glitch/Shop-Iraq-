import 'package:academy_app/screens/forum_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 17, 12).millisecondsSinceEpoch;
  final posts = <Map>[
    {
      'id': now - 3600000,
      'kind': 'q',
      'subject': 'math',
      'title': 'تكامل',
      'authorUid': 'a',
    },
    {
      'id': now - 7200000,
      'kind': 'q',
      'subject': 'physics',
      'title': 'قوة',
      'answersCount': 2,
      'best': 5,
      'authorUid': 'b',
    },
    {
      'id': now - 86400000,
      'kind': 'tip',
      'subject': 'math',
      'body': 'نصيحة',
      'likes': {'x': true, 'y': true, 'z': true},
      'authorUid': 'a',
    },
  ];

  test('tabs, subjects, search and saved (website fmRender)', () {
    expect(fmFilter(posts, subj: 'math').length, 2);
    expect(fmFilter(posts, tab: 'open').map((t) => t['title']), ['تكامل']);
    expect(fmFilter(posts, tab: 'mine', me: 'b').length, 1);
    expect(fmFilter(posts, tab: 'mine').length, 0);
    expect(fmFilter(posts, q: 'نصي').length, 1);
    expect(fmFilter(posts, tab: 'saved', saved: [now - 7200000]).length, 1);
  });

  test('hot score matches the website formula', () {
    // (likes*2 + answers*3 + 1) / (hours+2)^1.2
    expect(fmScore(posts[0], now), closeTo(1 / 3.7371928, 1e-5));
    final hot = fmFilter(posts, tab: 'hot', now: now);
    expect(hot.first['title'], 'قوة');
  });

  test('answers: the best first, then helpful, then oldest', () {
    final t = {'best': 3};
    final ans = <Map>[
      {
        'id': 1,
        'likes': {'a': true},
      },
      {
        'id': 2,
        'likes': {'a': true, 'b': true},
      },
      {'id': 3},
      {
        'id': 4,
        'likes': {'a': true},
      },
    ];
    expect(fmSortAnswers(t, ans).map((a) => a['id']), [3, 2, 1, 4]);
  });

  testWidgets('the feed and a post open without layout errors', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(430, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ForumPage(sample: [for (final p in posts) Map.of(p)]),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('تكامل'), findsOneWidget);
    expect(find.text('بانتظار إجابة'), findsOneWidget);
    expect(find.text('انحلّ'), findsOneWidget);
    await t.tap(find.text('بلا إجابة').last);
    await t.pump();
    expect(find.text('قوة'), findsNothing);
    await t.tap(find.text('الأحدث'));
    await t.pump();
    await t.ensureVisible(find.text('قوة'));
    await t.pump();
    await t.tap(find.text('قوة'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('اكتب جوابك...'), findsOneWidget);
    expect(find.text('الإجابات'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new forum design fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ForumPage(sample: [for (final p in posts) Map.of(p)]),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('منتدى الطلاب'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      await t.tap(find.text('الرياضيات').first);
      await t.pump();
      expect(find.text('قوة'), findsNothing);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}
