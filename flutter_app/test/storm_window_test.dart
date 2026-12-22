import 'package:academy_app/data/window_clock.dart';
import 'package:academy_app/screens/storm_window_page.dart';
import 'package:academy_app/widgets/my_room_sound/room_wav.dart';
import 'package:academy_app/widgets/storm_window.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('sand is a dedicated, non-silent looping WAV', () {
    final wind = roomLoopWav('sand');
    expect(String.fromCharCodes(wind.take(4)), 'RIFF');
    expect(wind.length, 44 + roomLoopMs * 22050 * 2 ~/ 1000);
    expect(wind.skip(44).any((v) => v != 0), isTrue);
    expect(wind, isNot(equals(roomLoopWav('rain'))));
  });

  testWidgets(
    'storm mix and reduced motion are restored after leaving the timer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final clock = WindowClock(owner: null);
      addTearDown(clock.dispose);
      Widget screen() =>
          MaterialApp(home: StormWindowPage(clock: clock, silent: true));
      await tester.pumpWidget(screen());
      await tester.pump();
      expect(find.text('سجّل دخولك حتى تكسب نقطة كل 20 دقيقة'), findsOneWidget);
      await tester.tap(find.text('رملية'));
      await tester.pump();
      await tester.tap(find.byTooltip('تشغيل الصوت'));
      await tester.pump();
      await tester.tap(find.byTooltip('أجواء الشباك'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(Slider), findsNWidgets(2));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(screen());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final scene = tester.widget<StormWindow>(find.byType(StormWindow));
      expect(scene.kind, Squall.sand);
      expect(scene.moving, isFalse);
      expect(find.byTooltip('كتم الصوت'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final size in [const Size(320, 640), const Size(844, 390)]) {
    testWidgets('weather, stopwatch and history at $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var now = 0;
      final clock = WindowClock(
        owner: 'fixture',
        now: () => now,
        sink: (device, entry) async => true,
      );
      addTearDown(clock.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: StormWindowPage(clock: clock, silent: true)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('00:00:00'), findsOneWidget);
      await tester.tap(find.text('ابدأ الدراسة'));
      await tester.pump();
      now = 20 * 60000;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('00:20:00'), findsOneWidget);
      expect(find.text('1 نقطة'), findsOneWidget);
      for (final kind in Squall.values) {
        await tester.tap(find.text(kind.label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 230));
        expect(tester.widget<StormWindow>(find.byType(StormWindow)).kind, kind);
        expect(clock.running, isTrue);
      }
      await tester.tap(find.byTooltip('تشغيل الصوت'));
      await tester.pump();
      expect(find.byTooltip('كتم الصوت'), findsOneWidget);
      await tester.tap(find.text('إيقاف مؤقت'));
      await tester.pump();
      now += 60000;
      expect(clock.elapsed, 20 * 60000);
      await tester.tap(find.text('كمّل الدراسة'));
      await tester.pump();
      now += 7000;
      await tester.tap(find.byTooltip('إنهاء الجلسة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('إنهاء وحفظ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(clock.history.single.ms, 20 * 60000 + 7000);
      await tester.tap(find.byTooltip('سجلّ الدراسة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('00:20:07'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
}
