import 'dart:convert';

import 'package:academy_app/data/rtdb.dart';
import 'package:academy_app/data/spots.dart';
import 'package:academy_app/screens/spots_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _run(WidgetTester t, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('hours, distance and the open state', () {
    expect(spHm12('08:00'), '8:00 ص');
    expect(spHm12('22:30'), '10:30 م');
    expect(spHm12('12:05'), '12:05 م');
    expect(spFmtKm(456), '460 م');
    expect(spFmtKm(2345), '2.3 كم');
    expect(spFmtKm(12345), '12 كم');
    // Baghdad to Basra is about 450 km
    final d = spHav(spGovC['بغداد']!, spGovC['البصرة']!);
    expect(d, inInclusiveRange(440000, 460000));
    expect(spNearestGov((33.31, 44.37)).$1, 'بغداد');

    final wed = DateTime(2026, 12, 16, 10, 0); // a Wednesday
    final fri = DateTime(2026, 12, 18, 10, 0);
    final h = {'o': '08:00', 'c': '22:00'};
    expect(spOpenState(h, wed)!.txt, 'مفتوح هسه · يسد 10:00 م');
    expect(
      spOpenState(h, DateTime(2026, 12, 16, 21, 30))!.txt,
      'يسد قريب · 10:00 م',
    );
    expect(
      spOpenState(h, DateTime(2026, 12, 16, 7, 30))!.txt,
      'يفتح قريب · 8:00 ص',
    );
    expect(spOpenState(h, DateTime(2026, 12, 16, 23, 0))!.open, false);
    expect(spOpenState({...h, 'fri': true}, fri)!.txt, 'مسدود اليوم (الجمعة)');
    expect(spOpenState({'a24': true}, wed)!.open, true);
    // past midnight
    expect(
      spOpenState({
        'o': '18:00',
        'c': '02:00',
      }, DateTime(2026, 12, 16, 1, 0))!.open,
      true,
    );
    expect(spOpenState(null, wed), null);
  });

  final now = DateTime.now().millisecondsSinceEpoch;
  final sample = {
    'a': {
      'n': 'مكتبة ألف',
      't': 'lib',
      'g': 'بغداد',
      'lat': 33.3,
      'lng': 44.4,
      'by': 'u',
      'at': 1,
      'f': {'wifi': true},
      'h': {'a24': true},
    },
    'b': {
      'n': 'مقهى باء',
      't': 'cafe',
      'g': 'بغداد',
      'lat': 33.32,
      'lng': 44.38,
      'by': 'u',
      'at': 1,
      'feat': true,
      'sex': 'f',
    },
    'c': {
      'n': 'قاعة جيم',
      't': 'hall',
      'g': 'البصرة',
      'lat': 30.5,
      'lng': 47.8,
      'by': 'u',
      'at': 1,
    },
    'bad': {'n': 'x', 'g': 'مكان', 'lat': 1, 'lng': 2},
  };
  final rates = {
    'a': {
      'u1': {'s': 5, 'n': 'علي', 'at': 2, 'c': 'هادئ'},
      'u2': {'s': 4, 'n': 'سارة', 'at': 3},
      'u3': {'s': 9},
    },
  };
  final here = {
    'a': {
      'u1': {'n': 'علي', 't': now},
      'u9': {'n': 'قديم', 't': now - spHereMs - 1000},
    },
  };

  test('the list: parse, rate, here, filters, order', () {
    final s = SpotsStore.instance..setSample(sample, r: rates, h: here);
    expect(s.spots.keys.toSet(), {'a', 'b', 'c'});
    final r = s.rate('a');
    expect(r.n, 2);
    expect(r.avg, 4.5);
    expect(r.list.first['n'], 'سارة');
    expect(s.hereAt('a').length, 1);
    final wed = DateTime(2026, 12, 16, 10);
    // featured first
    expect(s.filtered('بغداد', {}, null, wed).map((x) => x.id), ['b', 'a']);
    expect(s.filtered('بغداد', {'f_wifi': true}, null, wed).map((x) => x.id), [
      'a',
    ]);
    expect(s.filtered('بغداد', {'s_m': true}, null, wed).map((x) => x.id), [
      'a',
    ]);
    expect(s.filtered('بغداد', {'t_cafe': true}, null, wed).map((x) => x.id), [
      'b',
    ]);
    // b has no hours: not "open now"
    expect(s.filtered('بغداد', {'open': true}, null, wed).map((x) => x.id), [
      'a',
    ]);
  });

  testWidgets('the page: students\' places and one place', (t) async {
    SharedPreferences.setMockInitialValues({
      'isp_sp_gov': 'بغداد',
      'rtdb:${Rtdb.baseUrl}/spots.json': jsonEncode(sample),
      'rtdb:${Rtdb.baseUrl}/spotRates.json': jsonEncode(rates),
      'rtdb:${Rtdb.baseUrl}/spotHere.json': jsonEncode(here),
    });
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SpotsStore.instance.setSample(sample, r: rates, h: here);
    await t.pumpWidget(const MaterialApp(home: SpotsPage(showTiles: false)));
    await _run(t);
    expect(find.textContaining('أماكن أضافها الطلاب بـبغداد'), findsOneWidget);
    await t.tap(find.textContaining('أماكن الطلاب'));
    await _run(t);
    expect(find.text('2 أماكن للدراسة بـبغداد'), findsOneWidget);
    expect(find.text('1 يدرسون هسه'), findsOneWidget);
    expect(find.text('مكتبة ألف'), findsOneWidget);
    await t.tap(find.text('مكتبة ألف'));
    await _run(t);
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('1 طالب يدرس هنا هسه'), findsOneWidget);
    expect(find.text('هادئ'), findsWidgets);
    expect(find.text('مفتوح 24 ساعة'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new design fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({
        'isp_sp_gov': 'بغداد',
        'rtdb:${Rtdb.baseUrl}/spots.json': jsonEncode(sample),
        'rtdb:${Rtdb.baseUrl}/spotRates.json': jsonEncode(rates),
        'rtdb:${Rtdb.baseUrl}/spotHere.json': jsonEncode(here),
      });
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      SpotsStore.instance.setSample(sample, r: rates, h: here);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SpotsPage(showTiles: false),
          ),
        ),
      );
      await _run(t);
      expect(find.text('أماكن الدراسة'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      expect(find.byTooltip('ضيف مكان'), findsOneWidget);
      await t.tap(find.textContaining('أماكن الطلاب'));
      await _run(t);
      expect(find.text('مكتبة ألف'), findsOneWidget);
      await t.tap(find.text('مفتوح هسه'));
      await _run(t);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
