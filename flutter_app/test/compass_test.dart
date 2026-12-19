import 'dart:convert';

import 'package:academy_app/screens/compass_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final h = CompassClock.instance;
  late int clock;
  late List<(int, int, bool)> sent;
  const min = 60000;

  void fresh() {
    h.reset();
    h.now = () => clock;
    h.sink = ({int points = 0, int minutes = 0, bool done = false}) async =>
        sent.add((points, minutes, done));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clock = 5000000;
    sent = [];
    fresh();
  });
  tearDown(h.reset);

  test('a star and a point every 20 minutes; pauses do not count', () {
    final got = <int>[];
    h.onPoint = got.add;
    h.start(60);
    expect(h.total, 3);
    clock += 19 * min;
    h.check();
    expect(h.harvested, 0);
    clock += 1 * min;
    h.check();
    expect(h.harvested, 1);
    expect(got, [1]);
    h.pause();
    clock += 45 * min;
    h.check();
    expect(h.harvested, 1);
    h.resume();
    clock += 40 * min;
    h.check();
    expect(h.finished, isTrue);
    expect(h.harvested, 3);
    expect(sent.fold<int>(0, (a, x) => a + x.$1), 3);
    expect(sent.fold<int>(0, (a, x) => a + x.$2), 60);
    expect(sent.last.$3, isTrue);
  });

  test('it keeps counting with the app closed, and pays on return', () async {
    h.start(80);
    clock += 10 * min;
    h.check();
    await Future<void>.delayed(Duration.zero);
    final saved = (await SharedPreferences.getInstance()).getString(
      CompassClock.prefsKey,
    );
    expect(jsonDecode(saved!)['goal'], 80);
    // the app is closed for 35 minutes and opened again
    fresh();
    clock += 35 * min;
    await h.restore();
    expect(h.goal, 80);
    expect(h.running, isTrue);
    expect(h.harvested, 2);
    expect(sent.fold<int>(0, (a, x) => a + x.$1), 2);
    await h.stop();
    expect(sent.fold<int>(0, (a, x) => a + x.$2), 45);
    expect(h.goal, 0);
  });

  test('the Qibla from Baghdad is to the south-west', () {
    final q = qiblaFrom(33.31, 44.36);
    expect(q, greaterThan(190));
    expect(q, lessThan(210));
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('compass page fits at $w and runs a session', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CompassPage(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('ابدأ 60 دقيقة'), findsOneWidget);
      await t.tap(find.text('40 د'));
      await t.pump();
      expect(find.text('ابدأ 40 دقيقة'), findsOneWidget);
      await t.tap(find.text('ابدأ 40 دقيقة'));
      await t.pump();
      expect(find.text('0/2'), findsOneWidget);
      clock += 21 * min;
      h.check();
      await t.pump();
      expect(find.text('1/2'), findsOneWidget);
      await t.tap(find.text('وقّف شوية'));
      await t.pump();
      expect(find.text('كمّل'), findsOneWidget);
      await t.tap(find.text('كمّل'));
      clock += 20 * min;
      h.check();
      await t.pump();
      expect(find.text('رحلة جديدة'), findsOneWidget);
      expect(t.takeException(), isNull);
      h.clear();
      await t.pump(const Duration(seconds: 2));
    });
  }
}
