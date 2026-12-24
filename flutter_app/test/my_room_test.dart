import 'dart:typed_data';

import 'package:academy_app/data/my_room.dart';
import 'package:academy_app/data/study_block.dart';
import 'package:academy_app/data/room_hall.dart';
import 'package:academy_app/screens/my_room_page.dart';
import 'package:academy_app/widgets/my_room_scene.dart';
import 'package:academy_app/widgets/my_room_sound/room_wav.dart';
import 'package:academy_app/widgets/room_people.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const min = 60000;

  test('the room fills with the minutes', () {
    expect(roomHas(0), {'desk'});
    expect(roomHas(30), {'desk', 'tea'});
    expect(roomHas(125).contains('cat'), isTrue);
    expect(roomHas(100000).length, roomItems.length);
    expect(roomNext(0)!.id, 'tea');
    expect(roomNext(125)!.id, 'shelf');
    expect(roomNext(100000), isNull);
    // every item comes later than the one before
    for (var i = 1; i < roomItems.length; i++) {
      expect(roomItems[i].at, greaterThan(roomItems[i - 1].at));
    }
    expect(roomSpan(45), '45 دقيقة');
    expect(roomSpan(60), 'ساعة');
    expect(roomSpan(150), 'ساعتين و30 دقيقة');
    expect(roomSpan(300), '5 ساعات');
    expect(roomClock(3725000), '\u206601:02:05\u2069');
  });

  test('the sounds loop: a WAV of the right length, never silent', () {
    for (final w in [
      roomRainWav(rate: 8000),
      roomNightWav(rate: 8000),
      roomStormWav(rate: 8000),
      roomDayWav(rate: 8000),
    ]) {
      expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
      expect(w.length, 44 + 8000 * roomLoopMs ~/ 1000 * 2);
      expect(w.sublist(44).any((b) => b != 0), isTrue);
    }
    // thunder: a few seconds, loud near, softer far
    int peak(Uint8List w) {
      final pcm = Int16List.sublistView(w, 44);
      var p = 0;
      for (final v in pcm) {
        if (v.abs() > p) p = v.abs();
      }
      return p;
    }

    final near = roomThunderWav(rate: 8000);
    final far = roomThunderWav(rate: 8000, near: false, seed: 2);
    expect(near.length, greaterThan(44 + 8000 * 4 * 2));
    expect(peak(near), greaterThan(peak(far)));
    expect(roomLoopWav('storm').length, roomStormWav().length);
  });

  test('a look: boy or girl, its style and colours, kept as a short code', () {
    const l = RoomLook(girl: true, style: 0, hair: 3, top: 2, skin: 1);
    expect(l.code, 'g0-3-2-1');
    expect(RoomLook.parse(l.code), l);
    expect(l.hijab, isTrue);
    expect(l.hairColor, roomHijabs[3]);
    expect(RoomLook.parse('b1-2-9-9').hijab, isFalse);
    expect(RoomLook.parse('nonsense'), const RoomLook());
    expect(RoomLook.parse('').girl, isFalse);
  });

  test('the big room: who is here, the chat, the bubbles, the host', () async {
    var now = DateTime(2026, 12, 21, 20).millisecondsSinceEpoch;
    final h = RoomHall(
      '246810',
      meUid: 'me',
      clock: () => now,
      seed: {
        'meta': {'host': 'me', 'at': now},
        'members': {
          'me': {'n': 'أنا', 'k': 'b0-0-0-1', 'on': false, 'at': now},
          'z': {'n': 'زهراء علي', 'k': 'g0-1-2-1', 'on': true, 'at': now},
          'a': {'n': 'علي', 'k': '', 'on': true, 'at': now - 10 * 60000},
        },
        'chat': {
          'x1': {'u': 'z', 'n': 'زهراء', 'm': 'هلو 👋', 'at': now - 2000},
        },
      },
    );
    expect(h.inside, isTrue);
    expect(h.isHost, isTrue);
    // علي went quiet ten minutes ago: not at the table now
    expect(h.here.map((m) => m.uid), ['me', 'z']);
    expect(h.studying, 1);
    expect(h.mates.firstWhere((m) => m.uid == 'z').short, 'زهراء');
    expect(h.sayOf('z'), 'هلو 👋');
    now += roomSayMs + 1;
    expect(h.sayOf('z'), isNull);
    // the words are checked before they go
    expect(hallCheck('   '), '');
    expect(hallCheck('x' * (roomMsgMax + 1)), contains('طويلة'));
    expect(await h.send('انت كلب', 'أنا'), contains('مو زين'));
    expect(h.chat, hasLength(1));
    expect(await h.send('  خلصت الفصل الثاني  ', 'أنا'), isNull);
    expect(h.chat.last.text, 'خلصت الفصل الثاني');
    expect(h.sayOf('me'), 'خلصت الفصل الثاني');
    await h.beat(name: 'أنا', look: 'b2-1-1-1', on: true);
    expect(h.sent.last['on'], isTrue);
    expect(h.mates.firstWhere((m) => m.uid == 'me').look, 'b2-1-1-1');
    await h.remove('z');
    expect(h.mates.map((m) => m.uid), isNot(contains('z')));
    h.dispose();
  });

  test(
    'points every 10 minutes, a new item brings its bonus, counted while away',
    () async {
      SharedPreferences.setMockInitialValues({roomKey: 25});
      BlockAlarm.debugCalls = [];
      addTearDown(() => BlockAlarm.debugCalls = null);
      var now = DateTime(2026, 12, 21, 10).millisecondsSinceEpoch;
      final t = RoomTimer(clock: () => now, sync: false);
      await t.load();
      expect(t.has, {'desk'});
      await t.start();
      expect(t.running, isTrue);
      now += 11 * min;
      t.debugTick();
      expect(t.mins, 36);
      expect(t.arrived?.id, 'tea');
      expect(t.run!.got, 1 + roomItemBonus);
      t.seen();
      // closed and opened again: it kept counting
      final t2 = RoomTimer(clock: () => now, sync: false);
      now += 20 * min;
      await t2.load();
      expect(t2.run!.got, 3 + roomItemBonus);
      await t2.pause();
      now += 60 * min; // paused: nothing counts
      t2.debugTick();
      expect(t2.mins, 25 + 31);
      await t2.resume();
      now += 300 * min; // the session (50 minutes) is over: it stops there
      expect(t2.ended, isTrue);
      expect(t2.running, isFalse);
      expect(t2.elapsed, 50 * min);
      expect(BlockAlarm.debugCalls, contains('clear:room'));
      // «كمّل» pressed on the notification 10 minutes ago
      await BlockAlarm.pressed(
        'room',
        wall: DateTime.now().millisecondsSinceEpoch - 10 * min,
      );
      await t2.debugTakeMore();
      expect(t2.ended, isFalse);
      expect(t2.elapsed ~/ min, 60);
      expect(t2.run!.goal, 100);
      expect(BlockAlarm.debugCalls!.last, 'set:room:40');
      // taken once
      await t2.debugTakeMore();
      expect(t2.run!.goal, 100);
      for (var i = 0; i < 5; i++) {
        now += 300 * min;
        await t2.more();
      }
      // at most 4 hours a sitting
      expect(t2.full, isTrue);
      expect(t2.ended, isFalse);
      await t2.finish();
      expect(t2.last!.mins, 240);
      expect(t2.mins, 25 + 240);
      expect(
        t2.last!.items.map((i) => i.id),
        containsAll(['tea', 'plant', 'cat', 'shelf']),
      );
      expect(t2.run, isNull);
      t.dispose();
      t2.dispose();
    },
  );

  for (final size in const [Size(320, 568), Size(390, 844), Size(1024, 768)]) {
    testWidgets('the page: study, pause, finish (${size.width.toInt()})', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({roomKey: 130});
      MyRoomScene.debugHour = 22;
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 12, 21, 10).millisecondsSinceEpoch;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MyRoomPage(clock: () => now, offline: true),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('غرفتي'), findsOneWidget);
      expect(find.textContaining('رف الكتب'), findsWidgets);
      await tester.tap(find.byKey(const Key('room-start')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('البزونة نايمة… لا تصحّيها 🤫'), findsOneWidget);
      var scene = tester.widget<MyRoomScene>(find.byType(MyRoomScene));
      expect(scene.studying, isTrue);
      expect(scene.has.contains('cat'), isTrue);
      now += 21 * min;
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('هالجلسة: 2 نقطة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('room-pause')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('البزونة صحت تباوعلك 👀'), findsOneWidget);
      scene = tester.widget<MyRoomScene>(find.byType(MyRoomScene));
      expect(scene.studying, isFalse);
      // the weather, the time, the lights, the sound
      Future<void> sheet(String chip) async {
        await tester.ensureVisible(find.byKey(Key(chip)));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byKey(Key(chip)));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> close() async {
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> tapK(String k) async {
        await tester.ensureVisible(find.byKey(Key(k)));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byKey(Key(k)));
        await tester.pump(const Duration(milliseconds: 200));
      }

      MyRoomScene room() =>
          tester.widget<MyRoomScene>(find.byType(MyRoomScene));
      await sheet('room-weather');
      await tapK('room-w-storm');
      expect(room().weather, 'storm');
      await tapK('room-t-dusk');
      expect(room().hour, 18.3);
      await tapK('room-w-clear');
      expect(room().rain, isFalse);
      await close();
      await sheet('room-lights');
      await tapK('room-ceiling');
      await tapK('room-lamp-off');
      await tapK('room-tone-false');
      expect(room().lights.ceiling, isTrue);
      expect(room().lights.lamp, 'off');
      expect(room().lights.warm, isFalse);
      await close();
      await sheet('room-look');
      await tapK('room-sex-true');
      await tester.ensureVisible(find.byKey(const Key('room-top-3')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('room-top-3')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(RoomFace), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('room-look-done')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('room-look-done')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await sheet('room-friends');
      expect(find.byKey(const Key('room-hall-create')), findsOneWidget);
      await close();
      await tester.tap(find.byKey(const Key('room-sound')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('room-finish')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('درست 21 دقيقة'), findsOneWidget);
      await tester.tap(find.text('تمام'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('room-start')), findsOneWidget);
      // the items
      await tester.ensureVisible(find.byKey(const Key('room-items')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('room-items')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('أغراض غرفتي'), findsOneWidget);
      expect(find.text('✓ عندك'), findsNWidgets(4));
      await tester.ensureVisible(find.byKey(const Key('room-help')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('room-help')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('شلون يشتغل؟'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the big room: friends at the table, the chat', (tester) async {
    SharedPreferences.setMockInitialValues({
      roomKey: 400,
      roomPrefKey: '{"look":"g0-1-2-1","w":"storm"}',
    });
    MyRoomScene.debugHour = 21;
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    var now = DateTime(2026, 12, 21, 21).millisecondsSinceEpoch;
    final hall = RoomHall(
      '246810',
      meUid: 'me',
      clock: () => now,
      seed: {
        'meta': {'host': 'me', 'at': now},
        'members': {
          'me': {'n': 'أنا', 'k': 'g0-1-2-1', 'on': false, 'at': now},
          'z': {'n': 'زهراء', 'k': 'g1-2-3-0', 'on': true, 'at': now},
          'a': {'n': 'علي', 'k': 'b1-1-2-2', 'on': false, 'at': now},
        },
      },
    );
    var bolts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MyRoomPage(clock: () => now, offline: true, hall: hall),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('الغرفة الكبيرة'), findsOneWidget);
    var scene = tester.widget<MyRoomScene>(find.byType(MyRoomScene));
    expect(scene.big, isTrue);
    expect(scene.weather, 'storm');
    expect(scene.seats.map((s) => s.name), ['أنت', 'علي', 'زهراء']);
    expect(scene.seats.first.me, isTrue);
    expect(scene.seats[2].studying, isTrue);
    // a storm: lightning comes every few seconds
    await tester.pumpWidget(
      MaterialApp(
        home: MyRoomScene(
          has: const {'desk'},
          studying: true,
          weather: 'storm',
          onBolt: (_) => bolts++,
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(bolts, greaterThan(0));
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MyRoomPage(clock: () => now, offline: true, hall: hall),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    // study: my seat studies too
    await tester.tap(find.byKey(const Key('room-start')));
    await tester.pump(const Duration(milliseconds: 300));
    scene = tester.widget<MyRoomScene>(find.byType(MyRoomScene));
    expect(scene.seats.first.studying, isTrue);
    expect(hall.sent.last['on'], isTrue);
    // the chat
    await tester.ensureVisible(find.byKey(const Key('room-chat')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('room-chat')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('ماكو رسائل بعد. سلّم على أصدقائك 👋'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('room-chat-input')),
      'يلا ندرس',
    );
    await tester.tap(find.byKey(const Key('room-chat-send')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('يلا ندرس'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('room-chat-input')), 'انت كلب');
    await tester.tap(find.byKey(const Key('room-chat-send')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('room-chat-error')), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    scene = tester.widget<MyRoomScene>(find.byType(MyRoomScene));
    expect(scene.seats.first.say, 'يلا ندرس');
    // the friends sheet: the room's number and who is in
    await tester.ensureVisible(find.byKey(const Key('room-friends')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('room-friends')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('room-hall-id')), findsOneWidget);
    expect(find.text('زهراء'), findsOneWidget);
    expect(find.text('يدرس هسه 📖'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // back to my own room
    await tester.ensureVisible(find.byKey(const Key('room-switch')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('room-switch')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<MyRoomScene>(find.byType(MyRoomScene)).big, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
