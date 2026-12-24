import 'package:academy_app/data/baghdad_clock.dart';
import 'package:academy_app/data/baghdad_weather.dart';
import 'package:academy_app/screens/baghdad_rain_page.dart';
import 'package:academy_app/widgets/baghdad_scene.dart';
import 'package:academy_app/widgets/float_clock.dart';
import 'package:academy_app/widgets/free_turn.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('thunder settings survive, the storm stops when hidden', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final w = BaghdadWeather(silent: true);
    await w.restore();
    expect(w.sound, isFalse);
    w
      ..storm = true
      ..sunset = true
      ..power = .8
      ..thunderVolume = .2
      ..rainVolume = .5
      ..flash = 0
      ..preview();
    expect(w.strike, 1);
    w.visible(false);
    await t.pump(const Duration(minutes: 1));
    expect(w.strike, 1);
    w.dispose();
    final next = BaghdadWeather(silent: true);
    addTearDown(next.dispose);
    await next.restore();
    expect(next.storm && next.sunset && next.sound, isTrue);
    expect(next.power, .8);
    expect(next.thunderVolume, .2);
    expect(next.rainVolume, .5);
    expect(next.flash, 0);
    await t.pump(const Duration(seconds: 2));
    expect(next.strike, 1);
    next
      ..storm = false
      ..update();
    await t.pump(const Duration(minutes: 1));
    expect(next.strike, 1);
  });

  for (final size in const [
    Size(390, 844),
    Size(844, 390),
    Size(360, 300),
    Size(1024, 768),
  ]) {
    testWidgets('Baghdad Rain on $size', (t) async {
      SharedPreferences.setMockInitialValues({});
      final c = BaghdadClock(
        owner: 'student',
        now: () => 1797850800000,
        award: (points, minutes, end) async => true,
      );
      await c.load();
      addTearDown(c.dispose);
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      FloatClock.debugCan = true;
      addTearDown(() {
        FloatClock.floating.value = false;
        FloatClock.debugCalls.clear();
        FloatClock.debugCan = null;
      });
      await t.pumpWidget(
        MaterialApp(
          home: FreeTurn(child: BaghdadRainPage(clock: c, silent: true)),
        ),
      );
      Future<void> settle() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        await t.pump();
      }

      Future<void> press(Finder f) async {
        await t.ensureVisible(f);
        await t.pump();
        await t.tap(f);
        await settle();
      }

      await settle();
      expect(find.text('25:00'), findsOneWidget);
      expect(t.takeException(), isNull);
      final play = find.byKey(const Key('rain-play'));
      await press(find.text('45 د'));
      expect(find.text('45:00'), findsOneWidget);
      await press(play);
      expect(c.running, isTrue);
      if (size.height > 800) {
        FloatClock.floating.value = true;
        await settle();
        expect(find.byKey(const Key('float-clock')), findsOneWidget);
        FloatClock.floating.value = false;
        await settle();
      }
      await press(play);
      expect(c.paused, isTrue);
      await press(find.byTooltip('إخفاء الواجهة'));
      expect(play, findsNothing);
      await press(find.byKey(const Key('rain-reveal')));
      await press(find.byTooltip('أجواء الغرفة'));
      await press(find.text('عاصفة رعدية'));
      for (final title in ['قوّة الرعد', 'صوت الرعد', 'لمعة البرق']) {
        final slider = find.byKey(ValueKey(title));
        expect(slider, findsOneWidget);
        t.widget<Slider>(slider).onChanged!(.33);
        await t.pump();
        expect(t.widget<Slider>(slider).value, .33);
      }
      await press(find.text('جرّب الرعد'));
      await press(find.text('تم'));
      expect(t.widget<BaghdadScene>(find.byType(BaghdadScene)).storm, isTrue);
      expect(c.paused, isTrue);
      await press(find.byTooltip('إعادة ضبط المؤقّت'));
      await press(find.byKey(const Key('rain-confirm')));
      expect(c.active, isFalse);
      await press(find.byTooltip('تخصيص الوقت'));
      await press(find.text('استراحة'));
      await press(find.text('حفظ الوقت'));
      expect(c.rest, isTrue);
      expect(find.text('05:00'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }
}
