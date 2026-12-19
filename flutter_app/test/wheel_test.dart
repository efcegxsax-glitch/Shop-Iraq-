import 'dart:convert';
import 'dart:math' as math;

import 'package:academy_app/data/study_clock.dart';
import 'package:academy_app/screens/wheel_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the wheel day is Baghdad time', () {
    // 2026-12-14 21:30 UTC is 00:30 on the 15th in Baghdad
    final t = DateTime.utc(2026, 12, 14, 21, 30).millisecondsSinceEpoch;
    expect(wheelDay(t).s, '2026-12-15');
    expect(wheelDay(t).n, (t + 10800000) ~/ 86400000);
    expect(StudyClock.rwDay(t), wheelDay(t).n);
  });

  test('the wheel stops on the chosen wedge, at least two turns on', () {
    final r = math.Random(3);
    for (var n = 0; n < 200; n++) {
      final th = r.nextDouble() * 50, idx = r.nextInt(8);
      final jit = (r.nextDouble() - .5) * (math.pi / 4) * .6;
      final a = wheelAim(th, 14, idx, jit);
      expect(a.d, greaterThanOrEqualTo(2 * math.pi * 2 - 1e-9));
      expect(wheelWedgeAt(th + a.d), idx);
      expect(a.t, closeTo(3 * a.d / 14, 1e-9));
    }
  });

  test('the button as the website shows it', () {
    String b({
      bool signedIn = true,
      Map cfg = const {},
      int mins = 0,
      bool busy = false,
      Map? spin,
    }) => wheelUi(
      signedIn: signedIn,
      cfg: cfg,
      mins: mins,
      busy: busy,
      spin: spin,
    ).btn;
    expect(b(signedIn: false), 'سجّل دخول حتى تلف');
    expect(b(cfg: {'on': false}, mins: 90), 'العجلة متوقفة هسه');
    expect(b(mins: 25), 'باقيلك 35 دقيقة دراسة');
    expect(b(mins: 25, cfg: {'min': 30}), 'باقيلك 5 دقيقة دراسة');
    expect(b(mins: 60), 'لفّ العجلة');
    expect(b(mins: 60, spin: {'r': '10'}), 'لفيت اليوم · ترجع باچر');
    expect(b(mins: 60, busy: true), 'تدور...');
  });

  test('phone numbers', () {
    expect(wheelPhone('0770 123 4567'), '07701234567');
    expect(wheelPhone('+964 770 123 4567'), '07701234567');
    expect(wheelPhone('7701234567'), '07701234567');
    expect(wheelPhone('٠٧٧٠١٢٣٤٥٦٧'), '07701234567');
    expect(wheelPhone('0770123'), isNull);
  });

  test('rw: only the minutes that passed, at most 600 a day', () {
    const day = 20000;
    final now = day * 86400000 - 10800000 + 5 * 3600000;
    final v = {'m': 100, 's': 4, 't': now - 3 * 60000, 'd': day, 'dm': 50};
    var r = StudyClock.rwNext(v, 10, now)!;
    // 3 minutes passed since t (+10s of slack): 3 can be added
    expect(r.k, 3);
    expect(r.v['m'], 103);
    expect(r.v['dm'], 53);
    expect(r.v['s'], 4);
    expect(r.v['t'], {'.sv': 'timestamp'});
    // a new day starts dm again
    r = StudyClock.rwNext({...v, 'd': day - 1}, 2, now)!;
    expect(r.v['dm'], 2);
    expect(r.v['d'], day);
    // the day's cap
    expect(StudyClock.rwNext({...v, 'dm': 600}, 5, now), isNull);
    expect(StudyClock.rwNext({...v, 'dm': 598}, 5, now)!.k, 2);
    // too soon
    expect(StudyClock.rwNext({...v, 't': now}, 5, now), isNull);
    // o is kept
    expect(StudyClock.rwNext({...v, 'o': 'x'}, 1, now)!.v['o'], 'x');
  });

  test('a running timer or garden counts as studying', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({});
    expect(await StudyClock.studyingNow(), isFalse);
    SharedPreferences.setMockInitialValues({
      'flutter.isp:tm:flutter:v1': jsonEncode({
        'runs': {
          'focus': {'ph': 'f', 'running': true, 'end': now + 60000},
        },
      }),
    });
    expect(await StudyClock.studyingNow(), isTrue);
    SharedPreferences.setMockInitialValues({
      'flutter.isp:tm:flutter:v1': jsonEncode({
        'runs': {
          'focus': {'ph': 's', 'running': true, 'end': now + 60000},
        },
      }),
    });
    expect(await StudyClock.studyingNow(), isFalse, reason: 'a break');
    SharedPreferences.setMockInitialValues({
      'flutter.isp_garden_session': jsonEncode({'start': now, 'dur': 60000}),
    });
    expect(await StudyClock.studyingNow(), isTrue);
  });

  testWidgets('the page draws and asks a guest to sign in', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: WheelPage(),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('سجّل دخول حتى تلف'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new wheel design fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WheelPage(),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('عجلة الحظ'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('رصيد'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
