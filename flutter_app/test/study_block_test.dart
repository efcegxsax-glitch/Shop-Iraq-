import 'dart:convert';

import 'package:academy_app/data/baghdad_clock.dart';
import 'package:academy_app/data/flight_hold.dart';
import 'package:academy_app/data/my_room.dart';
import 'package:academy_app/data/study_block.dart';
import 'package:academy_app/data/study_clock.dart';
import 'package:academy_app/screens/compass_page.dart';
import 'package:academy_app/screens/my_room_page.dart';
import 'package:academy_app/screens/timers_page.dart';
import 'package:academy_app/widgets/my_room_scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Study sessions: nothing counts on and on by itself (study_block.dart).
void main() {
  const min = 60000;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BlockAlarm.debugCalls = [];
    BlockLen.last = blockDefault;
  });
  tearDown(() => BlockAlarm.debugCalls = null);

  test('the lengths, and the one chosen is kept', () async {
    expect(blockLens, [25, 50, 90]);
    expect(blockFix(25), 25);
    expect(blockFix(40), blockDefault);
    expect(blockFix(null), blockDefault);
    await BlockLen.pick(90);
    BlockLen.last = 25;
    expect(await BlockLen.load(), 90);
  });

  test(
    '«كمّل» on the notification is kept for the timer, taken once',
    () async {
      expect(await BlockAlarm.take('room'), isNull);
      await BlockAlarm.pressed(
        'room',
        wall: DateTime.now().millisecondsSinceEpoch - 5 * min,
      );
      await BlockAlarm.pressed('glow');
      final ago = await BlockAlarm.take('room');
      expect(ago! ~/ min, 5);
      expect(await BlockAlarm.take('room'), isNull);
      expect(await BlockAlarm.take('glow'), isNotNull);
      expect(BlockAlarm.isBlockId(7700), isTrue);
      expect(BlockAlarm.isBlockId(5), isFalse);
    },
  );

  test('a room run saved before the sessions keeps its old limit', () {
    final r = RoomRun.fromJson({'start': 1, 'base': 0, 'acc': 100 * min})!;
    expect(r.goal, roomMaxMins);
    expect(r.elapsed(0), 100 * min);
    final n = RoomRun.fromJson({
      ...r.toJson(),
      'len': 25,
      'goal': 25,
      'acc': 100 * min,
    })!;
    expect(n.elapsed(0), 25 * min);
    expect(n.blockDone(n.elapsed(0)), isTrue);
  });

  test('الحصاد: 3 hours stop at 90 and 180 minutes', () async {
    final h = HarvestClock.instance;
    var clock = 1000000;
    h.reset();
    h.now = () => clock;
    var logged = 0;
    h.sink = ({int points = 0, int minutes = 0, bool done = false}) async =>
        logged += minutes;
    addTearDown(h.reset);
    h.start(180);
    expect(BlockAlarm.debugCalls!.last, 'set:harvest:90');
    clock += 5 * 60 * min; // asleep
    h.check();
    expect(h.waiting, isTrue);
    expect(h.running, isFalse);
    expect(h.elapsedMs, 90 * min);
    expect(h.harvested, 90 ~/ harvestBlock);
    clock += 60 * min;
    h.check();
    expect(h.elapsedMs, 90 * min);
    h.resume(); // «كمّل»
    expect(h.hold, 180);
    clock += 30 * min;
    h.check();
    expect(h.elapsedMs, 120 * min);
    clock += 5 * 60 * min;
    h.check();
    expect(h.finished, isTrue);
    expect(h.harvested, 180 ~/ harvestBlock);
    expect(logged, 180);
  });

  test('البوصلة: 2 hours stop at 90, and the stop is kept', () async {
    final h = CompassClock.instance;
    var clock = 5000000;
    h.reset();
    h.now = () => clock;
    h.sink = ({int points = 0, int minutes = 0, bool done = false}) async {};
    addTearDown(h.reset);
    h.start(120);
    clock += 3 * 60 * min;
    h.check();
    expect(h.waiting, isTrue);
    expect(h.elapsedMs, 90 * min);
    await Future<void>.delayed(Duration.zero);
    final saved = jsonDecode(
      (await SharedPreferences.getInstance()).getString(CompassClock.prefsKey)!,
    );
    expect(saved['hold'], 90);
    h.more();
    clock += 60 * min;
    h.check();
    expect(h.finished, isTrue);
  });

  test('مطر بغداد: a study session is at most 90 minutes', () async {
    final c = BaghdadClock(owner: null, now: () => 0);
    await c.load();
    c.choose(180, isRest: false);
    expect(c.focus, blockMax);
    c.choose(120, isRest: true);
    expect(c.breakTime, 120);
    c.dispose();
  });

  test('الطيارة: the plane flies on, its minutes stop every 90', () {
    final h = FlightHold('f1');
    const du = 5 * 60 * min; // a 5-hour flight
    expect(h.waiting(80 * min, du), isFalse);
    expect(h.waiting(90 * min, du), isTrue);
    // asleep to the end: 90 minutes count
    expect(h.counted(du), 90 * min);
    // «كمّل» an hour after the stop: from there, 90 more
    h.more(150 * min);
    expect(h.waiting(200 * min, du), isFalse);
    expect(h.counted(200 * min), 140 * min);
    expect(h.waiting(240 * min, du), isTrue);
    expect(h.counted(du), 180 * min);
    final back = FlightHold.fromJson(h.toJson())!;
    expect(back.counted(du), 180 * min);
    // a short flight never stops
    expect(FlightHold('f2').waiting(60 * min, 60 * min), isFalse);
  });

  test('a stopwatch left running counts only its first 90 minutes', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    Future<bool> sw(int ago) async {
      SharedPreferences.setMockInitialValues({
        'isp:tm:flutter:v1': jsonEncode({
          'runs': {
            'sw': {'ph': 'sw', 'running': true, 'acc': 0, 't0': now - ago},
          },
        }),
      });
      return StudyClock.studyingNow();
    }

    expect(await sw(30 * min), isTrue);
    expect(await sw(5 * 60 * min), isFalse);
  });

  testWidgets('غرفتي: pick the length, the end, «كمّل جلسة ثانية»', (t) async {
    MyRoomScene.debugHour = 22;
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    var now = DateTime(2026, 12, 24, 10).millisecondsSinceEpoch;
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MyRoomPage(clock: () => now, offline: true),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.byKey(const Key('room-len-25')));
    await t.tap(find.byKey(const Key('room-len-25')));
    await t.pump();
    expect(BlockLen.last, 25);
    await t.tap(find.byKey(const Key('room-start')));
    await t.pump(const Duration(milliseconds: 300));
    expect(BlockAlarm.debugCalls!.last, 'set:room:25');
    now += 3 * 60 * min; // asleep
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('خلصت الجلسة'), findsWidgets);
    expect(find.text('استلم نقاطك'), findsOneWidget);
    expect(find.byKey(const Key('room-pause')), findsNothing);
    await t.tap(find.byKey(const Key('room-more')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('room-pause')), findsOneWidget);
    expect(BlockAlarm.debugCalls!.last, 'set:room:25');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
