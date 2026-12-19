import 'dart:convert';
import 'dart:io';

import 'package:academy_app/data/nutrition.dart';
import 'package:academy_app/screens/food_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ref = jsonDecode(File('test/food_ref.json').readAsStringSync()) as Map;

  test('localRate matches the website', () {
    for (final c in ref['rate'] as List) {
      final r = nutLocalRate(c['t']);
      final w = c['r'] as Map;
      expect(r['score'], w['score'], reason: c['t']);
      expect(r['items'], w['items'], reason: c['t']);
      expect(r['brain'], w['brain'], reason: c['t']);
      expect(r['tip'], w['tip'], reason: c['t']);
    }
  });

  test('daily ideas match the website', () {
    for (final d in ref['days'] as List) {
      expect(nutDailyIdeas(d['d']).map((x) => x.$1).toList(), d['ideas']);
    }
  });

  test('defaults, water, reminders and the tutor summary', () async {
    SharedPreferences.setMockInitialValues({});
    final s = NutStore.instance;
    var o = await s.load();
    expect(o.goal, 8);
    expect(o.meals['lunch'], '14:00');
    final now = DateTime.now();
    await s.drink(1);
    await s.drink(1);
    await s.drink(-1);
    o = await s.load();
    expect(NutData.cupsOf(o.peek(nutDate(now))).length, 1);
    expect(nutSummary(o, now), startsWith('شرب ماي اليوم: 1 من 8'));

    // a meal reminder 10 minutes before lunch, once
    final notes = <String>[];
    final at = DateTime(now.year, now.month, now.day, 13, 50);
    await s.tick(at, (k, m, t, b) => notes.add('$k:$m'));
    await s.tick(at, (k, m, t, b) => notes.add('$k:$m'));
    expect(notes.first, 'meal:lunch');
    expect(notes.where((x) => x == 'meal:lunch').length, 1);
  });

  testWidgets('the page: a cup, a meal rated by the built-in list', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1200, 2600);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: FoodPage(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('ماي اليوم'), findsOneWidget);
    await t.tap(find.text('شربت كوب'));
    await t.pumpAndSettle();
    expect(find.textContaining('باقيلك 7 أكواب'), findsOneWidget);
    await t.tap(find.text('سجّل').first);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'بيضتين وخبز');
    await t.tap(find.text('شاي'));
    await t.tap(find.text('قيّم أكلي'));
    await t.pumpAndSettle();
    expect(find.text('7/10'), findsWidgets);
    expect(find.textContaining('المعلم ما كان متاح'), findsOneWidget);
    await t.tap(find.text('تمام'));
    await t.pumpAndSettle();
    expect(find.text('بيضتين وخبز، شاي'), findsOneWidget);
    expect(find.text('معدل أكلك 7/10'), findsOneWidget);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('the new look fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await NutStore.instance.drink(1);
      await NutStore.instance.addMeal({
        'id': 'x1',
        'meal': 'breakfast',
        'text': 'بيض مسلوق وخبز أسمر وشاي بدون سكر',
        'r': {
          'score': 8,
          'brain': 'البيض يقوي الذاكرة',
          'items': [
            {'name': 'بيض', 'v': 'good'},
            {'name': 'شاي', 'v': 'ok'},
          ],
        },
      });
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: FoodPage(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('غذائي ومائي'), findsOneWidget);
      for (var i = 0; i < 6; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -300));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });
  }
}
