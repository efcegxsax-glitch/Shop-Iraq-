import 'package:academy_app/screens/leaderboard_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map _sample() => {
  for (var i = 1; i <= 8; i++)
    'u$i': {
      'name': 'طالب رقم $i',
      'grade': i.isEven ? 'literary' : 'scientific',
      'points': 1000 * (9 - i),
      'weeklyChange': i == 7 ? 500 : (i == 2 ? -20 : 0),
      'sm': {'2020-01': 30 * i},
    },
};

void main() {
  test('counts and minutes read like the website', () {
    expect(lbCount(1), 'طالب واحد');
    expect(lbCount(2), 'طالبين');
    expect(lbCount(7), '7 طلاب');
    expect(lbCount(655), '655 طالب');
    expect(lbFmtMin(45), '45 د');
    expect(lbFmtMin(125), '2 س 5 د');
    expect(lbFmtMin(120), '2 س');
  });

  {
    testWidgets('lays out, sorts and searches', (t) async {
      t.view.physicalSize = const Size(390 * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: LeaderboardPage(sample: _sample()),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
      // podium: the top three, stage counts in the tabs
      expect(find.text('طالب رقم 1'), findsOneWidget);
      expect(find.text('8,000 نقطة'), findsOneWidget);
      expect(find.text('8'), findsWidgets);
      // only the literary students
      await t.tap(find.text('أدبي').first);
      await t.pump();
      expect(find.text('طالب رقم 1'), findsNothing);
      await t.tap(find.text('الكل'));
      await t.pump();
      // the list starts at 4 (the podium holds 1-3)
      await t.dragUntilVisible(
        find.text('باقي الترتيب'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      expect(find.text('باقي الترتيب'), findsOneWidget);
      // most improved: number 7 jumps to the top of the list
      await t.ensureVisible(find.text('الأكثر تحسناً هذا الأسبوع'));
      await t.tap(find.text('الأكثر تحسناً هذا الأسبوع'));
      await t.pump();
      expect(find.text('▲ 500'), findsOneWidget);
      // search
      await t.enterText(find.byType(TextField), 'رقم 5');
      await t.pump();
      expect(find.text('نتائج البحث'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
