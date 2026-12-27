import 'package:academy_app/screens/compass_page.dart';
import 'package:academy_app/screens/daily_pages.dart';
import 'package:academy_app/screens/glow_page.dart';
import 'package:academy_app/screens/my_room_page.dart';
import 'package:academy_app/screens/shan_page.dart';
import 'package:academy_app/screens/timer_page.dart';
import 'package:academy_app/screens/timers_page.dart';
import 'package:academy_app/screens/train_page.dart';
import 'package:academy_app/widgets/common.dart' show appOnScreen;
import 'package:academy_app/widgets/ak_icon.dart';
import 'package:academy_app/widgets/float_clock.dart';
import 'package:academy_app/widgets/free_turn.dart';
import 'package:academy_app/widgets/my_room_scene.dart';
import 'package:academy_app/widgets/shan_scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The timers turn sideways and fit a split screen.
void main() {
  final now = DateTime(2026, 12, 21, 22).millisecondsSinceEpoch;
  final pages = <String, Widget Function()>{
    'train': () => const TrainPage(),
    'glow': () => GlowPage(clock: () => now, offline: true),
    'shan': () => ShanPage(clock: () => now, offline: true),
    'room': () => MyRoomPage(clock: () => now, offline: true),
    'harvest': () => const HarvestPage(),
    'compass': () => const CompassPage(),
    'timer': () => const TimerPage(),
    'focus': () => const FocusPage(),
  };
  test('beside another app in a split screen is still on screen', () {
    expect(appOnScreen(AppLifecycleState.resumed), isTrue);
    expect(appOnScreen(AppLifecycleState.inactive), isTrue);
    expect(appOnScreen(AppLifecycleState.paused), isFalse);
    expect(appOnScreen(AppLifecycleState.hidden), isFalse);
  });

  // sideways phones, a half split screen, a third of one
  const sizes = [
    Size(844, 390),
    Size(640, 360),
    Size(390, 420),
    Size(360, 300),
  ];

  for (final e in pages.entries) {
    for (final size in sizes) {
      testWidgets('${e.key} at ${size.width.toInt()}x${size.height.toInt()}', (
        t,
      ) async {
        SharedPreferences.setMockInitialValues({});
        MyRoomScene.debugHour = 22;
        ShanScene.debugHour = 22;
        t.view.physicalSize = size * 2;
        t.view.devicePixelRatio = 2;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: FreeTurn(child: e.value()),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        await t.pump(const Duration(milliseconds: 300));
        final ex = t.takeException();
        if (ex != null) debugPrint("$ex");
        expect(ex, isNull);
        expect(FreeTurn.open, 1);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
        expect(FreeTurn.open, 0);
      });
    }
  }

  testWidgets('the room: hide everything, tap to bring it back', (t) async {
    SharedPreferences.setMockInitialValues({});
    MyRoomScene.debugHour = 22;
    t.view.physicalSize = const Size(844, 390) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MyRoomPage(clock: () => now, offline: true),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    var scene = t.widget<MyRoomScene>(find.byType(MyRoomScene));
    expect(scene.bottom, 0); // sideways: the panel is at the side
    expect(t.getSize(find.byType(MyRoomScene)).width, lessThan(844));
    await t.tap(find.byKey(const Key('room-view')));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('اضغط بأي مكان حتى ترجع الأزرار'), findsOneWidget);
    expect(t.getSize(find.byType(MyRoomScene)).width, 844);
    final start = find.byKey(const Key('room-start'));
    expect(
      t
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: start, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity,
      0,
    );
    await t.pump(const Duration(seconds: 3));
    await t.tap(find.byKey(const Key('room-unview')));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('room-unview')), findsNothing);
    scene = t.widget<MyRoomScene>(find.byType(MyRoomScene));
    expect(scene.top, greaterThan(100));
    await t.tap(start);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('room-pause')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('the floating window: armed while the room runs', (t) async {
    SharedPreferences.setMockInitialValues({});
    MyRoomScene.debugHour = 22;
    FloatClock.debugCan = true;
    FloatClock.debugCalls.clear();
    addTearDown(() {
      FloatClock.debugCan = null;
      FloatClock.floating.value = false;
    });
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    var clock = now;
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MyRoomPage(clock: () => clock, offline: true),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(FloatClock.debugCalls, isEmpty);
    expect(find.byKey(const Key('room-float')), findsNothing);
    await t.tap(find.byKey(const Key('room-start')));
    await t.pump(const Duration(milliseconds: 300));
    expect(FloatClock.debugCalls, ['arm:true']);
    await t.ensureVisible(find.byKey(const Key('room-float')));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.byKey(const Key('room-float')));
    expect(FloatClock.debugCalls.last, 'enter');
    // the phone made it the small window: just the clock
    clock += 65 * 1000;
    FloatClock.floating.value = true;
    t.view.physicalSize = const Size(240, 135) * 2;
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('float-clock')), findsOneWidget);
    expect(find.textContaining('00:01:05'), findsOneWidget);
    expect(find.byKey(const Key('room-start')), findsNothing);
    FloatClock.floating.value = false;
    t.view.physicalSize = const Size(390, 844) * 2;
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('float-clock')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    expect(FloatClock.debugCalls.last, 'arm:false');
  });

  for (final size in const [Size(240, 135), Size(180, 320), Size(400, 225)]) {
    testWidgets('the small window fits ${size.width.toInt()}', (t) async {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: FloatView(
            face: FloatFace(
              icon: AkArt.harvest,
              title: 'الحصاد',
              clock: '1:59:59',
              sub: 'باقي من 120 دقيقة',
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.text('1:59:59'), findsOneWidget);
    });
  }
}
