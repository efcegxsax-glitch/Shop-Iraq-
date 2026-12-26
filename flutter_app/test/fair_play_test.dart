import 'package:academy_app/data/admin_word.dart';
import 'package:academy_app/data/ban.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/invite_page.dart';
import 'package:academy_app/screens/timers_page.dart' show HarvestClock;
import 'package:academy_app/widgets/appeal_sheet.dart';
import 'package:academy_app/widgets/ban_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _min = 60000;

void main() {
  group('the clock', () {
    final p = Points.instance;
    late int wall, steady, server;
    var online = true, jumped = 0;
    Future<void> settle() async {
      p.now();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
    }

    void pass(int ms, {bool asleep = false}) {
      wall += ms;
      server += ms;
      if (!asleep) steady += ms;
    }

    setUp(() async {
      wall = server = 1800000000000;
      steady = 5;
      online = true;
      jumped = 0;
      p.debugClock();
      p.wall = () => wall;
      p.steady = () => steady;
      p.debugServer = () async => online ? server : throw 'offline';
      Points.onClockJump = (ms) => jumped = ms;
      await p.syncClock();
    });
    tearDown(() {
      p.debugClock();
      Points.onClockJump = null;
    });

    test('moving the phone clock forward gives no minutes', () async {
      final t0 = p.now();
      pass(10 * _min);
      expect(p.now() - t0, 10 * _min);
      wall += 60 * _min;
      expect(p.now() - t0, 10 * _min);
      await settle();
      expect(p.now() - t0, 10 * _min);
      expect(jumped, 60 * _min);
      pass(5 * _min);
      expect(p.now() - t0, 15 * _min);
    });

    test('a phone that slept keeps its time, and is not accused', () async {
      final t0 = p.now();
      pass(50 * _min, asleep: true);
      await settle();
      expect(p.now() - t0, 50 * _min);
      expect(jumped, 0);
    });

    test('changed offline: put right once the server answers', () async {
      final t0 = p.now();
      online = false;
      wall += 60 * _min;
      await settle();
      expect(p.now() - t0, 60 * _min);
      online = true;
      await p.syncClock();
      expect(p.now() - t0, 0);
      expect(jumped, 60 * _min);
    });

    test('a clock wrong from the start is only corrected', () async {
      p.debugClock();
      wall = server - 3 * 3600000;
      p.wall = () => wall;
      p.steady = () => steady;
      p.debugServer = () async => server;
      await p.syncClock();
      expect(p.now(), server);
      expect(jumped, 0);
    });

    test('ساعة الحصاد counts by it', () async {
      final h = HarvestClock.instance..reset();
      addTearDown(h.reset);
      h.sink =
          ({
            int points = 0,
            int minutes = 0,
            bool done = false,
          }) async => {};
      h.start(60);
      wall += 45 * _min;
      expect(h.elapsedMs, 0);
      await settle();
      pass(3 * _min);
      expect(h.elapsedMs, 3 * _min);
    });
  });

  test('at most 14 hours of a day go to the ranking', () {
    expect(Points.dayRoom(50, 0), 50);
    expect(Points.dayRoom(50, 820), 20);
    expect(Points.dayRoom(50, 840), 0);
    expect(Points.dayRoom(50, 2000), 0);
    expect(Points.dayRoom(900, 0), 300);
  });

  test('an invited friend counts after 3 hours of study', () {
    expect(inviteStudied(null), isFalse);
    expect(inviteStudied({'2026-12': 179}), isFalse);
    expect(inviteStudied({'2026-11': 100, '2026-12': 80}), isTrue);
  });

  for (final w in [320.0, 390.0, 800.0]) {
    testWidgets('banned: writes an objection at $w', (t) async {
      t.view.physicalSize = Size(w, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final sent = <(String, String)>[];
      debugAppeal = (k, x) async {
        sent.add((k, x));
        return true;
      };
      addTearDown(() => debugAppeal = null);
      BanWatch.instance.debugSet(const BanInfo('غش'));
      addTearDown(() => BanWatch.instance.debugSet(null));
      await t.pumpWidget(
        MaterialApp(
          builder: (_, c) => Directionality(
            textDirection: TextDirection.rtl,
            child: BanLayer(child: c!),
          ),
          home: const Scaffold(),
        ),
      );
      await t.pump(const Duration(seconds: 2));
      await t.ensureVisible(find.text('الحظر غلط؟ اعترض'));
      await t.tap(find.text('الحظر غلط؟ اعترض'));
      await t.pump();
      await t.enterText(find.byType(TextField), 'قصير');
      await t.tap(find.text('أرسل'));
      await t.pump();
      expect(sent, isEmpty);
      await t.enterText(find.byType(TextField), 'ما غشيت، النت فصل عندي');
      await t.tap(find.text('أرسل'));
      await t.pump();
      expect(sent, [('ban', 'ما غشيت، النت فصل عندي')]);
      await t.pump();
      await t.tap(find.text('تمام'));
      await t.pump();
      expect(find.text('تم حظرك'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('warnings fit at $w', (t) async {
      t.view.physicalSize = Size(w, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final k in ['warn', 'zero', 'cheat']) {
        await t.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: AdminWarning(kind: k, message: 'مؤقتين بنفس الوقت ' * 10),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.text('عندي اعتراض'), findsOneWidget);
      }
    });
  }
}
