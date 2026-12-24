import 'package:academy_app/data/shan.dart';
import 'package:academy_app/data/shan_street.dart';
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
    // asleep: it stops at the session's end (50 minutes)
    now += 2 * 60 * min;
    t2.debugTick();
    expect(t2.ended, isTrue);
    expect(t2.elapsed, 50 * min);
    // «كمّل» each time: at most 4 hours a sitting
    for (var i = 0; i < 6; i++) {
      await t2.resume();
      now += 60 * min;
      t2.debugTick();
    }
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
      expect(find.text('شارع الأصدقاء'), findsOneWidget);
      expect(find.text('بيوتي'), findsOneWidget);
      expect(find.byKey(const Key('shan-street-new')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('the week starts on Saturday (Baghdad time)', () {
    int at(int d, int h) =>
        DateTime.utc(2026, 12, d, h).millisecondsSinceEpoch - 3 * 3600000;
    // Saturday 19 Dec 2026 to Friday 25 Dec: one week
    expect(shanWeek(at(19, 0)), shanWeek(at(25, 23)));
    expect(shanWeek(at(26, 0)), shanWeek(at(19, 0)) + 7);
    expect(shanWeek(at(18, 23)), shanWeek(at(19, 0)) - 7);
  });

  test(
    'this week\'s bricks: counted, kept, and a new week starts at 0',
    () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 24, 10).millisecondsSinceEpoch; // Thursday
      final t = ShanTimer(clock: () => now, sync: false);
      await t.load();
      await t.start();
      now += 31 * min;
      t.debugTick();
      expect(t.thisWeek, 3);
      await t.finish();
      final t2 = ShanTimer(clock: () => now, sync: false);
      await t2.load();
      expect(t2.thisWeek, 3);
      now += 2 * 86400000; // Saturday
      expect(t2.thisWeek, 0);
      await t2.start();
      now += 10 * min;
      t2.debugTick();
      expect(t2.thisWeek, 1);
      await t2.finish();
      t.dispose();
      t2.dispose();
    },
  );

  test('the week ranking', () {
    const now = 1798000000000;
    final w = shanWeek(now);
    final mates = shanMates({
      'a': {
        'n': 'علي',
        'all': 300,
        'on': false,
        'at': now,
        'w': w - 7,
        'wb': 90,
      },
      'b': {'n': 'سارة', 'all': 20, 'on': false, 'at': now, 'w': w, 'wb': 12},
      'c': {'n': 'زيد', 'all': 50, 'on': false, 'at': now, 'w': w, 'wb': 4},
    });
    // last week's 90 bricks do not count this week
    expect(shanWeekRank(mates, now).map((m) => m.uid), ['b', 'c', 'a']);
    expect(mates.firstWhere((m) => m.uid == 'a').weekAt(now), 0);
  });

  test('the street: who lives there, who is building now', () {
    const now = 10000000;
    final mates = shanMates({
      'a': {'n': 'علي حسن', 'all': 70, 'on': true, 'at': now - 60000},
      'b': {'n': 'سارة', 'all': 130, 'on': true, 'at': now - 5 * 60000},
      'c': {'n': '', 'all': 5, 'on': false, 'at': now},
      'x': 'junk',
    });
    expect(mates.map((m) => m.uid), ['b', 'a', 'c']);
    expect(mates[2].name, 'طالب');
    expect(mates[1].workingAt(now), isTrue);
    // said so, but not heard from in 5 minutes: not building any more
    expect(mates[0].workingAt(now), isFalse);
    expect(mates[1].house, 1);
    expect(mates[1].progress, closeTo(10 / shanHouse, 1e-9));
    final n = shanNeighbors(mates, 'c', now);
    expect(n.first, (name: 'علي', all: 70, working: true));
    expect(n.length, 2);
    expect(shanNeighbors(mates, 'c', now, max: 1).length, 1);
  });

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    testWidgets('a shared street: friends build live (${size.width.toInt()})', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      ShanScene.debugHour = 21;
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 12, 21, 10).millisecondsSinceEpoch;
      final st = ShanStreet(
        '654321',
        clock: () => now,
        meUid: 'me',
        seed: {
          'meta': {'host': 'me', 'name': 'شارع الأصدقاء', 'at': now},
          'members': {
            'me': {'n': 'أنا', 'all': 0, 'on': false, 'at': now},
            'f1': {'n': 'سارة علي', 'all': 75, 'on': true, 'at': now},
            'f2': {'n': 'زيد', 'all': 30, 'on': false, 'at': now},
          },
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ShanPage(clock: () => now, offline: true, street: st),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('🏘️ شارع الأصدقاء · 3 بيوت · 🔨 1 يبنون هسه'),
        findsOneWidget,
      );
      final scene = tester.widget<ShanScene>(find.byType(ShanScene).first);
      expect(scene.neighbors.first, (name: 'سارة', all: 75, working: true));
      expect(st.sent.last['on'], isFalse);
      // I start: the street sees me building
      await tester.tap(find.byKey(const Key('shan-start')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.sent.last['on'], isTrue);
      expect(find.textContaining('🔨 2 يبنون هسه'), findsOneWidget);
      now += 11 * min;
      await tester.pump(const Duration(seconds: 1));
      expect(st.sent.last['all'], 1);
      expect(st.sent.last['wb'], 1);
      await tester.tap(find.byKey(const Key('shan-pause')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(st.sent.last['on'], isFalse);
      // the sheet: the number, the neighbours, and leaving
      st.members['f1'] = {'n': 'سارة علي', 'all': 76, 'on': true, 'at': now};
      await tester.tap(find.byKey(const Key('shan-street-pill')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('654321'), findsOneWidget);
      expect(find.byKey(const Key('shan-week-rank')), findsOneWidget);
      expect(find.text('ترتيب هالأسبوع'), findsOneWidget);
      expect(find.text('1 🧱'), findsOneWidget);
      expect(find.textContaining('سارة علي'), findsNWidgets(2));
      expect(find.text('🔨 يبني هسه'), findsOneWidget);
      expect(find.textContaining('أنا (أنت)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('shan-street-leave')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('shan-street-leave')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('shan-leave-yes')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('shan-street-new')), findsOneWidget);
      expect(find.byKey(const Key('shan-street-pill')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      st.dispose();
    });
  }
}
