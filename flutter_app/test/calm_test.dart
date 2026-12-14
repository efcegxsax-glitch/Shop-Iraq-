import 'dart:convert';

import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/calm_page.dart';
import 'package:academy_app/screens/timer_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget w) => MaterialApp(
  home: Directionality(textDirection: TextDirection.rtl, child: w),
);

void main() {
  test('breathing: 4s in, 2s hold, 6s out, five rounds', () {
    expect(breathAt(0), (0, 1, 4));
    expect(breathAt(3999), (0, 1, 1));
    expect(breathAt(4000), (1, 1, 2));
    expect(breathAt(6500), (2, 1, 6));
    expect(breathAt(12000), (0, 2, 4));
    expect(breathAt(59999), (2, 5, 1));
    expect(breathAt(60000), isNull);
  });

  test('next exam wording and the checklist key', () {
    expect(calmWhen(const Duration(days: 1, hours: 3)), 'باچر');
    expect(calmWhen(const Duration(days: 4)), 'بعد 4 يوم');
    expect(calmWhen(const Duration(hours: 5, minutes: 59)), 'بعد 5 ساعة');
    expect(calmWhen(const Duration(minutes: 40)), 'بعد شوية');
    expect(calmChecksKey(DateTime(2026, 3, 7)), 'isp_calm_checks_2026-3-7');
  });

  test('mood insight needs three study days', () {
    final now = DateTime(2026, 12, 14);
    String k(int i) => dayKey(DateTime(2026, 12, 14 - i));
    final m = {k(0): 'stress', k(1): 'happy', k(2): 'happy', k(40): 'ok'};
    final act = {
      k(0): {'studySessions': 1},
      k(1): {'points': 3},
    };
    expect(moodInsight(m, act, now), isNull);
    act[k(2)] = {'tasksDone': 2};
    expect(moodInsight(m, act, now), 'happy');
  });

  test('moods: today saved, old days dropped, account days adopted', () async {
    final old = dayKey(DateTime.now().subtract(const Duration(days: 61)));
    final y = dayKey(DateTime.now().subtract(const Duration(days: 1)));
    SharedPreferences.setMockInitialValues({
      'flutter.isp_moods': jsonEncode({old: 'ok'}),
    });
    final m = await Moods.instance.set('tired');
    expect(m, {dayKey(DateTime.now()): 'tired'});
    final a = await Moods.instance.adopt({y: 'happy', '2026-01-01': 'bad'});
    expect(a[y], 'happy');
    expect(a.containsKey('2026-01-01'), isFalse);
  });

  testWidgets('the page: mood, checklist and breathing', (t) async {
    SharedPreferences.setMockInitialValues({
      'flutter.isp_calm_checks_2000-1-1': '[1]',
    });
    t.view.physicalSize = const Size(430, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const CalmPage()));
    await t.pumpAndSettle();
    expect(find.text('شلونك اليوم؟  اختار مزاجك'), findsOneWidget);
    await t.tap(find.text('متوتر'));
    await t.pumpAndSettle();
    expect(find.text('مزاجك اليوم: متوتر'), findsOneWidget);
    expect(find.text('تمرين تنفّس دقيقة وحدة'), findsOneWidget);

    await t.tap(find.text('فطرت وشربت ماي'));
    await t.pumpAndSettle();
    expect(find.text('1 من 5'), findsOneWidget);
    final p = await SharedPreferences.getInstance();
    expect(p.getString(calmChecksKey(DateTime.now())), '[1]');
    // yesterday's list is cleared
    expect(p.getString('isp_calm_checks_2000-1-1'), isNull);

    // the mood button starts the exercise
    await t.tap(find.text('تمرين تنفّس دقيقة وحدة'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('شهيق'), findsOneWidget);
    expect(find.text('الجولة 1 من 5'), findsOneWidget);
    await t.tap(find.text('إيقاف'));
    await t.pumpAndSettle();
    expect(find.text('وكفت التمرين'), findsOneWidget);
  });

  testWidgets('a mood opens the timer on its minutes', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_app(const TimerPage(focusMinutes: 45)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('45:00'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });
}
