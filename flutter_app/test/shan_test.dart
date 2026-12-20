import 'package:academy_app/data/shan.dart';
import 'package:academy_app/screens/shan_page.dart';
import 'package:academy_app/widgets/shan_scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const min = 60000;

  test('stages, styles and the sky', () {
    expect(shanStage(0), 'الأساس والطابق الأرضي');
    expect(shanStage(.5), 'الطابق الثاني');
    expect(shanStage(.7), 'الشناشيل');
    expect(shanStage(.95), 'السطح والفانوس');
    expect(shanStyleOf(0).name, 'البيت البغدادي');
    expect(shanStyleOf(1).name, 'البيت البصراوي');
    expect(shanStyleOf(3).name, 'البيت البغدادي');
    expect(shanSky(23).night, greaterThan(.9));
    expect(shanSky(12).night, 0);
    expect(shanClock(3725000), '\u206601:02:05\u2069');
  });

  test(
    'a brick every 10 minutes, counted while away; pause stops it',
    () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 21, 10).millisecondsSinceEpoch;
      final t = ShanTimer(clock: () => now, sync: false);
      await t.load();
      expect(t.all, 0);
      await t.start();
      now += 35 * min; // away from the app
      t.debugTick();
      expect(t.run!.laid, 3);
      expect(t.all, 3);
      expect(t.dayPts, 3);
      await t.pause();
      now += 60 * min;
      t.debugTick();
      expect(t.all, 3);
      await t.resume();
      now += 5 * min;
      await t.finish();
      expect(t.all, 4);
      expect(t.last!.mins, 40);
      expect(t.last!.bricks, 4);
      expect(t.last!.pts, 4);
      // kept on the phone
      final t2 = ShanTimer(clock: () => now, sync: false);
      await t2.load();
      expect(t2.all, 4);
      expect(t2.dayPts, 4);
      t.dispose();
      t2.dispose();
    },
  );

  test('a finished house: the bonus, the next style', () async {
    SharedPreferences.setMockInitialValues({shanKey: shanHouse - 2});
    var now = DateTime(2026, 12, 21, 8).millisecondsSinceEpoch;
    final t = ShanTimer(clock: () => now, sync: false);
    await t.load();
    expect(t.house, 0);
    await t.start();
    now += 25 * min;
    t.debugTick();
    expect(t.house, 1);
    expect(t.inHouse, 0);
    expect(t.finished, 1);
    expect(t.style.name, 'البيت البصراوي');
    expect(t.run!.got, 2 + shanHouseBonus);
    t.seen();
    expect(t.finished, isNull);
    // the session closes with the app and comes back still counting
    t.dispose();
    now += 10 * min;
    final t2 = ShanTimer(clock: () => now, sync: false);
    await t2.load();
    expect(t2.run, isNotNull);
    expect(t2.all, shanHouse + 1);
    // at most 4 hours a session
    now += 10 * 60 * min;
    t2.debugTick();
    expect(t2.full, isTrue);
    expect(t2.run!.laid, shanMaxMins ~/ shanBrickMins);
    // the day's points: one per brick (a session can't pass the cap)
    expect(t2.dayPts, shanMaxMins ~/ shanBrickMins);
    expect(t2.dayPts, lessThanOrEqualTo(shanDayCap));
    await t2.finish();
    t2.dispose();
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(1024, 768)]) {
    testWidgets('the page: build, pause, finish (${size.width.toInt()})', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      ShanScene.debugHour = 10;
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 12, 21, 10).millisecondsSinceEpoch;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ShanPage(clock: () => now, offline: true),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('شناشيل'), findsOneWidget);
      expect(find.text('ابدأ البناء'), findsOneWidget);
      await tester.tap(find.byKey(const Key('shan-start')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('shan-clock')), findsOneWidget);
      now += 21 * min;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('هالجلسة: 2 طابوقة'), findsOneWidget);
      expect(find.text('البيت البغدادي · 2/$shanHouse طابوقة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('shan-pause')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('كمّل'), findsOneWidget);
      await tester.tap(find.byKey(const Key('shan-finish')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('درست 21 دقيقة'), findsOneWidget);
      await tester.tap(find.text('تمام'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('كمّل البناء'), findsOneWidget);
      // the street
      await tester.tap(find.byKey(const Key('shan-street')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('شارعي'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
