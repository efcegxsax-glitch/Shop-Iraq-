import 'package:academy_app/data/glow.dart';
import 'package:academy_app/data/models.dart';
import 'package:academy_app/screens/glow_page.dart';
import 'package:academy_app/screens/moodmap_page.dart' show IraqGeo;
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const min = 60000;

  test('points: a point per 15 minutes, one more per full hour', () {
    expect(glowDue(14 * min), 0);
    expect(glowDue(15 * min), 1);
    expect(glowDue(59 * min), 3);
    expect(glowDue(60 * min), 5);
    expect(glowDue(120 * min), 10);
    // one session counts at most 4 hours
    expect(glowDue(10 * 60 * min), glowDue(glowMaxMins * min));
    expect(glowToNext(16 * min), 14 * min);
    expect(glowLevel(0), 0);
    expect(glowLevel(45), 2);
    expect(glowLevel(500), glowLevels.length - 1);
    expect(glowClock(3725000), '\u206601:02:05\u2069');
  });

  test('the timer counts while away, pauses, pays within the day', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 20, 21).millisecondsSinceEpoch;
    final t = GlowTimer(clock: () => now);
    await t.load();
    await t.start('بغداد', minutes: 90);
    expect(t.run!.running, isTrue);

    // away from the app for 30 minutes: still counted
    now += 30 * min;
    t.debugTick();
    expect(t.elapsed, 30 * min);
    // 2 blocks + the first-of-day gift
    expect(t.dayPts, 2 + glowFirstBonus);

    await t.pause();
    now += 50 * min; // a paused break doesn't count
    t.debugTick();
    expect(t.elapsed, 30 * min);
    await t.resume();
    now += 30 * min;
    await t.finish();
    expect(t.run, isNull);
    expect(t.last!.mins, 60);
    expect(t.last!.pts, 5 + glowFirstBonus);
    expect(t.dayMins, 60);

    // a fresh timer sees the same day (kept on the phone)
    final t2 = GlowTimer(clock: () => now);
    await t2.load();
    expect(t2.dayPts, 5 + glowFirstBonus);
    expect(t2.firstGiven, isTrue);
    t.dispose();
    t2.dispose();
  });

  test('the timer survives closing the app', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 20, 22).millisecondsSinceEpoch;
    final t = GlowTimer(clock: () => now);
    await t.load();
    await t.start('البصرة');
    t.dispose();
    now += 20 * min;
    final t2 = GlowTimer(clock: () => now);
    await t2.load();
    expect(t2.run!.gov, 'البصرة');
    expect(t2.elapsed, 20 * min);
    // asleep: it stops at the session's end (50 minutes)
    now += 10 * 60 * min;
    t2.debugTick();
    expect(t2.elapsed, 50 * min);
    expect(t2.ended, isTrue);
    expect(t2.run!.running, isFalse);
    // «كمّل» each time: the cap, 4 hours at most
    for (var i = 0; i < 6; i++) {
      await t2.resume();
      now += 10 * 60 * min;
      t2.debugTick();
    }
    expect(t2.elapsed, glowMaxMins * min);
    expect(t2.full, isTrue);
    expect(t2.dayPts, lessThanOrEqualTo(glowDayCap));
    await t2.finish();
    t2.dispose();
  });

  test('real GPS: every city is in its governorate', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final g = IraqGeo.parse(
      await rootBundle.loadString('assets/geo/iraq_geo.json'),
    );
    expect(glowCities.keys.toSet(), iraqGovernorates.toSet());
    for (final e in glowCities.entries) {
      expect(govAt(g, e.value.$1, e.value.$2), e.key, reason: e.key);
    }
    // Amman is not in Iraq
    expect(govAt(g, 31.95, 35.93), '');
  });

  test('locations are shared rounded, others placed near their city', () {
    expect(glowRound(33.3172), 33.3);
    expect(glowRound(44.3861), 44.4);
    expect(glowLL([33.3, 44.4]), (33.3, 44.4));
    expect(glowLL([51.5, -0.1]), isNull);
    expect(glowLL('x'), isNull);
    const now = 2000000000000;
    final d = glowDots(
      {
        'a': {
          'gov': 'البصرة',
          'until': now + 1000,
          'll': [30.5, 47.8],
          't': 'glow',
        },
        'b': {
          'gov': 'أربيل',
          'until': now + 1000,
          't': 'glow',
          'n': 'زينب علي',
          's': now - 37 * 60000,
        },
        'c': {'gov': 'أربيل', 'until': now - 1, 't': 'glow'},
        'me': {'gov': 'بغداد', 'until': now + 1000, 't': 'glow'},
        'x': {'gov': 'لندن', 'until': now + 1000, 't': 'glow'},
        // studying in the forest or the war: not on this map
        'f': {'gov': 'بغداد', 'until': now + 1000},
      },
      now,
      'me',
    );
    expect(d.length, 2);
    expect((d[0].lat, d[0].lon), (30.5, 47.8));
    final b = d[1];
    expect(b.gov, 'أربيل');
    expect(b.name, 'زينب');
    expect(glowFor(now - b.since!), 'صارله 37 دقيقة يدرس');
    expect(glowFor(20000), 'هسه بدا يدرس');
    expect(glowFor(65 * 60000), 'صارله 1 ساعة و 5 دقيقة يدرس');
    expect(glowFor(120 * 60000), 'صارله 2 ساعة يدرس');
    expect(d[0].name, '');
    expect((b.lat - 36.191).abs(), lessThan(.1));
    // the same spot on every phone
    expect(glowNear('أربيل', 'b'), (b.lat, b.lon));
  });

  testWidgets('tapping a light tells who studies there', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    GlowDot? got;
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlowScene(
            dots: const [
              (
                lat: 33.3,
                lon: 44.4,
                gov: 'بغداد',
                me: false,
                name: 'زينب',
                since: 1,
              ),
            ],
            counts: const {'بغداد': 1},
            mine: '',
            me: null,
            on: false,
            level: 0,
            tiles: false,
            onDot: (d) {
              tapped = true;
              got = d;
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(
      find
          .descendant(
            of: find.byType(MarkerLayer),
            matching: find.byType(GestureDetector),
          )
          .first,
    );
    expect(tapped, isTrue);
    expect(got?.name, 'زينب');
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(1024, 768)]) {
    testWidgets('the page: pick a governorate, start, pause, finish '
        '(${size.width.toInt()})', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 12, 20, 23).millisecondsSinceEpoch;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: GlowPage(clock: () => now, offline: true),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ضوّي العراق'), findsOneWidget);
      expect(find.text('العراق نايم.. كون أول ضوّ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('glow-start')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 1));
      // no governorate yet: the picker
      await tester.ensureVisible(find.text('كربلاء'));
      await tester.pump();
      await tester.tap(find.text('كربلاء'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('glow-clock')), findsOneWidget);
      expect(find.textContaining('كربلاء'), findsWidgets);
      expect(find.text('طالب واحد يدرس هسه بـكربلاء'), findsOneWidget);
      now += 16 * min;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('هالجلسة: 1 نقطة'), findsOneWidget);
      // my light: who and how long
      await tester.tap(
        find
            .descendant(
              of: find.byType(MarkerLayer),
              matching: find.byType(GestureDetector),
            )
            .last,
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const Key('glow-who')), findsOneWidget);
      expect(find.text('انت'), findsOneWidget);
      expect(find.text('صارلك 16 دقيقة تدرس 🔆'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const Key('glow-pause')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('كمّل'), findsOneWidget);
      await tester.tap(find.byKey(const Key('glow-finish')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('ضوّيت 16 دقيقة'), findsOneWidget);
      await tester.tap(find.text('تمام'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('glow-start')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
