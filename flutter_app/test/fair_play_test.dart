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
      h.sink = ({int points = 0, int minutes = 0, bool done = false}) async =>
          {};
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

  test('ranking minutes never run faster than the clock', () {
    const t = 1000 * 60000;
    expect(Points.clockRoom(50, t, null), 50);
    expect(Points.clockRoom(300, t, null), 180);
    // right at 20 minutes, 5 s are kept for the clocks: the minute left
    // over goes with the next write (oweOf)
    expect(Points.clockRoom(50, t, t - 20 * 60000), 19);
    expect(Points.clockRoom(50, t, t - 20 * 60000 - 59000), 20);
    expect(Points.clockRoom(50, t, t - 20 * 60000 + 1000), 19);
    expect(Points.clockRoom(50, t, t), 0);
    expect(Points.clockRoom(50, t, t - 3 * 3600000), 50);
  });

  test('minutes the clock held back are owed to the same account and week', () {
    expect(Points.oweOf('u1|2026-12-26|3', 'u1', '2026-12-26'), 3);
    // held-back minutes are sent again once the clock lets them all in
    final n = DateTime.utc(2026, 12, 27, 20).millisecondsSinceEpoch;
    expect(
      Points.flushWait(40, n, n),
      const Duration(minutes: 40, seconds: 15),
    );
    expect(
      Points.flushWait(40, n, n - 30 * 60000),
      const Duration(minutes: 10, seconds: 15),
    );
    expect(
      Points.flushWait(5, n, n - 3 * 3600000),
      const Duration(seconds: 15),
    );
    expect(Points.flushWait(5, n, null), const Duration(seconds: 15));
    // and at that moment the clock does let them all in
    final w = n - 30 * 60000;
    expect(Points.clockRoom(40, w + 40 * 60000 + 15000, w), 40);
    expect(Points.oweOf('u1|2026-12-26|3', 'u2', '2026-12-26'), 0);
    expect(Points.oweOf('u1|2026-12-19|3', 'u1', '2026-12-26'), 0);
    expect(Points.oweOf('u1|2026-12-26|999', 'u1', '2026-12-26'), 300);
    expect(Points.oweOf(null, 'u1', '2026-12-26'), 0);
    expect(Points.oweOf('junk', 'u1', '2026-12-26'), 0);
  });

  test('the ranking write: one minute bump, old keys dropped', () {
    final up = Points.bumpMinutes(
      'leaderboard/u/wm',
      {'2026-12-26': 40, '2026-12-19': 9, '2026-12-12': 8, '2026-12-05': 7},
      '2026-12-26',
      20,
      3,
    );
    expect(up, {
      'leaderboard/u/wm/2026-12-26': 60,
      'leaderboard/u/wm/2026-12-05': null,
    });
    expect(Points.bumpMinutes('n', null, 'k', 5, 6), {'n/k': 5});
  });

  test('points have a 24-hour limit', () {
    const day = 86400000, t = 100 * day;
    var w = Points.dayWindow(add: 200, now: t, pw: null, pn: 0, cap: 1500)!;
    expect((w.add, w.pn, w.fresh), (200, 200, true));
    w = Points.dayWindow(
      add: 200,
      now: t,
      pw: t - 3600000,
      pn: 1400,
      cap: 1500,
    )!;
    expect((w.add, w.pn, w.fresh), (100, 1500, false));
    w = Points.dayWindow(
      add: 200,
      now: t,
      pw: t - 3600000,
      pn: 1500,
      cap: 1500,
    )!;
    expect(w.add, 0);
    w = Points.dayWindow(
      add: 200,
      now: t,
      pw: t - day - 60000,
      pn: 1500,
      cap: 1500,
    )!;
    expect((w.add, w.pn, w.fresh), (200, 200, true));
    // right at the turn the server may see it either way: wait
    expect(
      Points.dayWindow(add: 200, now: t, pw: t - day + 2000, pn: 9, cap: 1500),
      isNull,
    );
    w = Points.dayWindow(add: 600, now: t, pw: t - 60000, pn: 4000, cap: 4500)!;
    expect(w.add, 500);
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
