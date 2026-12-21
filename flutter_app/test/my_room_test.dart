import 'package:academy_app/data/my_room.dart';
import 'package:academy_app/screens/my_room_page.dart';
import 'package:academy_app/widgets/my_room_scene.dart';
import 'package:academy_app/widgets/my_room_sound/room_wav.dart';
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
    for (final w in [roomRainWav(rate: 8000), roomNightWav(rate: 8000)]) {
      expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
      expect(w.length, 44 + 8000 * roomLoopMs ~/ 1000 * 2);
      expect(w.sublist(44).any((b) => b != 0), isTrue);
    }
  });

  test(
    'points every 10 minutes, a new item brings its bonus, counted while away',
    () async {
      SharedPreferences.setMockInitialValues({roomKey: 25});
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
      now += 300 * min; // at most 4 hours a session
      expect(t2.full, isTrue);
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
      // the weather and the sound switches
      await tester.tap(find.byKey(const Key('room-rain')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester.widget<MyRoomScene>(find.byType(MyRoomScene)).rain,
        isFalse,
      );
      await tester.tap(find.byKey(const Key('room-sound')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const Key('room-finish')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('درست 21 دقيقة'), findsOneWidget);
      await tester.tap(find.text('تمام'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('room-start')), findsOneWidget);
      // the items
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
}
