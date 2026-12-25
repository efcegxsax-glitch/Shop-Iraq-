import 'package:academy_app/data/app_data.dart';
import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/study_goal.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/screens/sessions_page.dart';
import 'package:academy_app/widgets/study_today_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

StudyLine at(DateTime d, int m) => StudyLine(
  id: 'x${d.millisecondsSinceEpoch}',
  kind: 'timer',
  start: d.millisecondsSinceEpoch - m * 60000,
  end: d.millisecondsSinceEpoch,
  minutes: m,
  points: 0,
);

void main() {
  final today = DateTime(2027, 3, 10, 18);

  test('minutes by day, and the streak', () {
    final days = dayMinutes([
      at(DateTime(2027, 3, 10, 9), 40),
      at(DateTime(2027, 3, 10, 15), 30),
      at(DateTime(2027, 3, 9, 20), 120),
      at(DateTime(2027, 3, 8, 20), 90),
      at(DateTime(2027, 3, 8, 21), 30),
      at(DateTime(2027, 3, 6, 21), 300), // the 7th was missed
    ]);
    expect(days[DateTime(2027, 3, 10)], 70);
    expect(days[DateTime(2027, 3, 8)], 120);
    // today not done yet: counted up to yesterday
    expect(streakDays(days, 120, today), 2);
    // a smaller goal: today counts too
    expect(streakDays(days, 60, today), 3);
    expect(streakDays({}, 60, today), 0);
  });

  test('the exam countdown for each year', () {
    final cd = {'g6': '2027-06-12', 'g3m': '2027-03-10', 'g6p': '2026-01-01'};
    expect(examCountdown(cd, 'scientific', today)!.days, 94);
    expect(examCountdown(cd, 'literary', today)!.name, 'السادس الإعدادي');
    expect(examCountdown(cd, '', today)!.days, 94, reason: 'no year: sixth');
    expect(examCountdown(cd, 'g3m', today)!.days, 0);
    expect(examCountdown(cd, 'g6p', today), isNull, reason: 'passed');
    expect(examCountdown(cd, 'g4s', today), isNull, reason: 'no exam');
    expect(examCountdown({}, 'scientific', today), isNull);
  });

  test('versions', () {
    expect(newerVersion('1.0.74', '1.0.73'), isTrue);
    expect(newerVersion('1.1.0', '1.0.99'), isTrue);
    expect(newerVersion('1.0.73', '1.0.73'), isFalse);
    expect(newerVersion('1.0.9', '1.0.73'), isFalse);
    expect(newerVersion('', '1.0.73'), isFalse);
  });

  testWidgets('signed out: only the countdown', (t) async {
    SharedPreferences.setMockInitialValues({});
    AppData.instance.examCountdown = {'g6': '2099-06-12'};
    addTearDown(() => AppData.instance.examCountdown = {});
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: StudyTodayCard())),
    );
    await t.pump();
    expect(find.byKey(const Key('countdown')), findsOneWidget);
    expect(find.byKey(const Key('goal-text')), findsNothing);
    AppData.instance.examCountdown = {};
    AppData.instance.notifyListeners();
    await t.pump();
    expect(find.byKey(const Key('study-today')), findsNothing);
  });

  testWidgets('the update banner', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(children: [UpdateBanner(force: true), UpdateBanner()]),
        ),
      ),
    );
    expect(find.byKey(const Key('update-banner')), findsOneWidget);
  });

  testWidgets('signed in: the goal, and changing it', (t) async {
    SharedPreferences.setMockInitialValues({'isp_goal_min': 60});
    Auth.instance.uid = 'testUid0000000000000001';
    addTearDown(() => Auth.instance.uid = null);
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: StudyTodayCard())),
    );
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('0 دقيقة من ساعة'), findsOneWidget);
    await t.tap(find.byKey(const Key('goal-edit')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('goal-180')));
    await t.pumpAndSettle();
    expect(find.text('0 دقيقة من 3 ساعات'), findsOneWidget);
    expect(StudyToday.instance.goal, 180);
    expect((await SharedPreferences.getInstance()).getInt('isp_goal_min'), 180);
  });

  for (final w in [320.0, 400.0]) {
    testWidgets('the weekly report at $w', (t) async {
      t.view.physicalSize = Size(w, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final lines = [
        at(DateTime(2027, 3, 10, 9), 95),
        at(DateTime(2027, 3, 9, 9), 300),
        at(DateTime(2027, 3, 5, 9), 40),
        at(DateTime(2027, 3, 1, 9), 100), // the week before
      ];
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SessionsPage(sample: lines, today: today),
          ),
        ),
      );
      await t.pump();
      expect(find.byKey(const Key('sessions-week-chart')), findsOneWidget);
      expect(find.text('▲ أكثر من الأسبوع اللي فات بـ 335٪'), findsOneWidget);
      expect(find.text('1:35'), findsOneWidget);
      expect(find.text('اليوم'), findsWidgets);
    });
  }
}
