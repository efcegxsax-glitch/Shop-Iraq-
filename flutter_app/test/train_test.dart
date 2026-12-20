import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/train.dart';
import 'package:academy_app/screens/train_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const now = 2000000000000;

  Map rider(String n, int car, String st, {int age = 1000, int m = 0}) => {
    'n': n,
    'car': car,
    'st': st,
    'at': now - age,
    'm': m,
  };

  test('riders: silent ones count as out, long-gone ones got off', () {
    final r = trainRiders({
      'b': rider('سارة', 1, 's'),
      'a': rider('علي', 0, 's', age: 60000),
      'c': rider('حسن', 2, 's', age: trainGone + 1),
      'x': 'bad',
    }, now);
    expect(r.map((x) => x.uid), ['a', 'b']);
    expect(r.first.st, 'p');
    expect(r.first.fresh, isFalse);
    expect(trainRatio(r), .5);
    expect(trainDriver(r), 'b');
    expect(trainRatio(const []), 0);
  });

  test('speed, place on the line, stations and seats', () {
    final r = trainRoute('bgbs');
    expect(r.km, 545);
    expect(trainSpeed(r, 45), closeTo(545 / 2700, 1e-9));
    final k = trainKmNow(
      km: 100,
      at: now - 10000,
      speed: 1,
      ratio: .5,
      now: now,
      total: r.km,
    );
    expect(k, 105);
    // never more than 20 seconds' worth since the last save
    expect(
      trainKmNow(km: 0, at: 0, speed: 1, ratio: 1, now: now, total: r.km),
      20,
    );
    expect(
      trainKmNow(
        km: 540,
        at: now - 20000,
        speed: 1,
        ratio: 1,
        now: now,
        total: 545,
      ),
      545,
    );
    expect(trainStopIndex(r, 0), 0);
    expect(trainStopIndex(r, 100), 1);
    expect(trainStopIndex(r, 545), 5);
    expect(trainFreeCar({'a': rider('x', 0, 's'), 'b': rider('y', 2, 's')}), 1);
    expect(
      trainFreeCar({for (var i = 0; i < 8; i++) 'u$i': rider('x', i, 's')}),
      isNull,
    );
    expect(trainRoute('nope').id, 'bgbs');
  });

  test(
    'points: one per 20 minutes at a station, a bonus arriving together',
    () {
      Auth.instance.uid = 'a';
      addTearDown(() => Auth.instance.uid = null);
      var t = now;
      final s = TrainSession(
        '123456',
        clock: () => t,
        seed: {
          'meta': {'host': 'a', 'r': 'bgkb', 'mins': 25, 'at': now, 'go': now},
          'members': {'a': rider('علي', 0, 's'), 'b': rider('سارة', 1, 's')},
          'run': {'km': 29.5, 'at': now, 'by': 'a'},
        },
      );
      expect(s.started, isTrue);
      expect(s.ratio, 1);
      s.studySecs = 41 * 60;
      // ten seconds on, the train passes المحمودية (30 km)
      t = now + 10000;
      expect(trainStopIndex(s.route, s.km), 1);
      s.debugTick();
      expect(s.reached, 'المحمودية');
      expect(s.points, 2);
      s.run = {'km': 105, 'at': t, 'by': 'a'};
      s.debugTick();
      expect(s.arrived, isTrue);
      expect(s.reached, 'كربلاء');
      expect(s.points, 3);
      s.dispose();
    },
  );

  Future<void> show(WidgetTester t, Widget page, double w) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = Size(w * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: page),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
  }

  for (final w in [320.0, 390.0]) {
    testWidgets('lobby fits at $w', (t) async {
      await show(t, const TrainPage(), w);
      expect(t.takeException(), isNull);
      expect(find.text('قطار الدراسة'), findsOneWidget);
      expect(find.text('بغداد ← البصرة'), findsOneWidget);
      await t.tap(find.text('بغداد ← الموصل'));
      await t.tap(find.text('90 دقيقة'));
      await t.pump();
      expect(find.text('اركب'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a moving train with one rider out at $w', (t) async {
      Auth.instance.uid = 'a';
      addTearDown(() => Auth.instance.uid = null);
      final real = DateTime.now().millisecondsSinceEpoch;
      final s = TrainSession(
        '123456',
        seed: {
          'meta': {
            'host': 'a',
            'r': 'bgbs',
            'mins': 45,
            'at': real,
            'go': real,
          },
          'members': {
            'a': {'n': 'علي حسن', 'car': 0, 'st': 's', 'at': real, 'm': 12},
            'b': {'n': 'سارة', 'car': 1, 'st': 'p', 'at': real, 'm': 10},
            'c': {'n': 'زينب', 'car': 2, 'st': 's', 'at': real, 'm': 11},
            for (var i = 3; i < 8; i++)
              'u$i': {'n': 'طالب $i', 'car': i, 'st': 's', 'at': real, 'm': 9},
          },
          'run': {'km': 120, 'at': real, 'by': 'a'},
        },
        clock: () => real,
      );
      await show(t, TrainRidePage(tid: '123456', session: s), w);
      expect(t.takeException(), isNull);
      expect(find.textContaining('سارة برّه الدراسة'), findsOneWidget);
      expect(find.textContaining('المحطة الجاية: الديوانية'), findsOneWidget);
      expect(find.text('استراحة'), findsOneWidget);
      expect(find.text('الركاب (8/8)'), findsOneWidget);
      await t.ensureVisible(find.text('استراحة'));
      await t.pump();
      await t.tap(find.text('استراحة'));
      await t.pump();
      expect(s.myState, 'p');
      expect(find.text('رجعت أدرس'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('waiting and arrived trains at $w', (t) async {
      Auth.instance.uid = 'a';
      addTearDown(() => Auth.instance.uid = null);
      final real = DateTime.now().millisecondsSinceEpoch;
      final wait = TrainSession(
        '654321',
        seed: {
          'meta': {'host': 'a', 'r': 'bger', 'mins': 25, 'at': real},
          'members': {
            'a': {'n': 'علي', 'car': 0, 'st': 'w', 'at': real},
          },
        },
        clock: () => real,
      );
      await show(t, TrainRidePage(tid: '654321', session: wait), w);
      expect(t.takeException(), isNull);
      expect(find.text('انطلق 🚂'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      wait.dispose();
      final done = TrainSession(
        '654322',
        seed: {
          'meta': {
            'host': 'b',
            'r': 'bger',
            'mins': 25,
            'at': real,
            'go': real,
          },
          'members': {
            'a': {'n': 'علي', 'car': 0, 'st': 's', 'at': real},
          },
          'run': {'km': 340, 'at': real, 'by': 'b'},
        },
        clock: () => real,
      );
      await show(t, TrainRidePage(tid: '654322', session: done), w);
      expect(t.takeException(), isNull);
      expect(find.textContaining('وصلتوا أربيل'), findsOneWidget);
      expect(find.text('استراحة'), findsNothing);
      await t.pumpWidget(const SizedBox());
      done.dispose();
    });
  }
}
