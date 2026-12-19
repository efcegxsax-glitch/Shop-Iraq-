import 'package:academy_app/data/mods.dart';
import 'package:academy_app/screens/leaderboard_page.dart';
import 'package:academy_app/widgets/vip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map _sample() => {
  for (var i = 1; i <= 8; i++)
    'u$i': {
      'name': i == 5 ? 'حيدر سلام عبد الكريم العبيدي' : 'طالب رقم $i',
      'grade': i.isEven ? 'literary' : 'scientific',
      'points': 1000 * (9 - i),
      'sm': {'2020-01': 30 * i},
    },
};

void main() {
  tearDown(() => ModStore.instance.apply(null, false));

  testWidgets('a moderator gets the gold name, VIP and مشرف; others not', (
    t,
  ) async {
    ModStore.instance.apply({
      'm': {'on': true},
      'off': {'on': false},
    }, false);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: [
                ModName(uid: 'm', name: 'مشرف المنصة', tag: true),
                ModName(uid: 'off', name: 'طالب عادي', tag: true),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(VipBadge), findsOneWidget);
    expect(find.byType(GoldName), findsOneWidget);
    expect(find.byType(ModTag), findsOneWidget);
    expect(find.text('طالب عادي'), findsOneWidget);
    // the animation keeps going (no settle), and nothing breaks over a cycle
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(t.takeException(), isNull);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('leaderboard with moderators on a ${w.toInt()} phone', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      ModStore.instance.apply({
        'u1': {'on': true},
        'u5': {'on': true},
      }, false);
      t.view.physicalSize = Size(w * 3, h * 3);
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
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(VipBadge), findsWidgets);
      // scroll down through the rows: number 5 is a moderator too
      for (var i = 0; i < 8; i++) {
        await t.drag(find.byType(ListView), const Offset(0, -250));
        await t.pump(const Duration(milliseconds: 200));
        expect(t.takeException(), isNull);
      }
      expect(find.byType(ModTag), findsWidgets);
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
