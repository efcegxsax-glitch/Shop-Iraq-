import 'package:academy_app/data/popularity.dart';
import 'package:academy_app/screens/leaderboard_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map _people() => {
  for (var i = 1; i <= 8; i++)
    'u$i': {
      'name': 'طالب رقم $i',
      'grade': i == 6 ? 'g2m' : (i.isEven ? 'literary' : 'scientific'),
      'points': 1000 * (9 - i),
    },
};

void main() {
  test('five roses a day, renewed at Baghdad midnight', () {
    // 2026-12-18 21:30 UTC is 00:30 the next day in Baghdad
    final late = DateTime.utc(2026, 12, 18, 21, 30);
    final before = DateTime.utc(2026, 12, 18, 20, 59);
    expect(Popularity.today(late), Popularity.today(before) + 1);
    expect(Popularity.nextDay(before).toUtc(), DateTime.utc(2026, 12, 18, 21));
    final d = Popularity.today(before);
    expect(Popularity.leftFrom(null, before), 5);
    expect(Popularity.leftFrom({'d': d, 'n': 2, 't': 'x'}, before), 3);
    expect(Popularity.leftFrom({'d': d, 'n': 5, 't': 'x'}, before), 0);
    // yesterday's count doesn't count today
    expect(Popularity.leftFrom({'d': d - 1, 'n': 5, 't': 'x'}, before), 5);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('the popularity board on a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: LeaderboardPage(
              sample: _people(),
              samplePop: const {'u3': 7, 'u5': 4, 'u1': 2, 'u6': 1},
              popular: true,
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('ورودك اليوم'), findsOneWidget);
      expect(find.text('صدارة الشعبية'), findsOneWidget);
      expect(find.text('باقيلك 5 من 5، اهديها لأصدقائك'), findsOneWidget);
      // the most popular first, with his roses
      expect(find.text('7'), findsWidgets);
      // the fourth one is a row with its year
      expect(find.text('1 · ثاني متوسط'), findsOneWidget);
      // students with no roses yet are listed to receive the first one
      expect(find.text('طلاب ينتظرون أول وردة'), findsOneWidget);
      // give all five roses to the fourth
      // (once it has the most roses it moves up to the top three)
      final give = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.startsWith('give-u6'),
      );
      for (var i = 0; i < 5; i++) {
        await t.ensureVisible(give.first);
        await t.pumpAndSettle();
        await t.tap(give.first);
        await t.pumpAndSettle();
      }
      expect(find.byKey(const ValueKey('give-u6-top')), findsOneWidget);
      await t.ensureVisible(find.text('ورودك اليوم'));
      await t.pumpAndSettle();
      expect(find.textContaining('دزيت كل ورود اليوم'), findsOneWidget);
      // back to the points ranking
      t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await t.pumpAndSettle();
      await t.tap(find.text('الترتيب'));
      await t.pumpAndSettle();
      expect(find.text('ورودك اليوم'), findsNothing);
      expect(find.text('الكل'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
