import 'package:academy_app/screens/section_pages.dart';
import 'package:academy_app/widgets/screen_on.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The screen stays on while a timer is open, and goes back to normal after.
void main() {
  test('counted: on with the first, off after the last', () {
    final a = Object(), b = Object();
    ScreenOn.hold(a);
    ScreenOn.hold(b);
    ScreenOn.hold(a);
    expect(ScreenOn.count, 2);
    ScreenOn.release(a);
    expect(ScreenOn.count, 1);
    ScreenOn.release(b);
    ScreenOn.release(b);
    expect(ScreenOn.count, 0);
  });

  const timers = {
    'شجرتي',
    'غابة العراق',
    'حرب المحافظات',
    'الرحلة الجوية',
    'قطار الدراسة',
    'ضوّي العراق',
    'شناشيل',
    'غرفتي',
    'مطر بغداد',
    'شباك العاصفة',
    'ساعة الحصاد',
    'بوصلة الدراسة',
    'المؤقت',
    'وضع التركيز',
    'يوتيوب دراسة',
    'غرفتنا',
    'قاعة الهمّة',
  };
  for (final it in [
    for (final s in moreSections)
      for (final i in s.$3)
        if (timers.contains(i.title)) i,
  ]) {
    testWidgets('${it.title} keeps the screen on while open', (t) async {
      SharedPreferences.setMockInitialValues({
        'isp_did': 'abcdefgh12345678xyz',
      });
      await t.pumpWidget(MaterialApp(home: it.page!));
      await t.pump(const Duration(milliseconds: 300));
      expect(ScreenOn.count, greaterThan(0));
      await t.pumpWidget(const SizedBox());
      for (var k = 0; k < 6; k++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(ScreenOn.count, 0);
    });
  }

  testWidgets('the switch in إعدادات المؤقتات is kept', (t) async {
    SharedPreferences.setMockInitialValues({});
    await ScreenOn.init();
    expect(ScreenOn.enabled, isTrue);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => showTimerSettings(c),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('screen-on-switch')));
    await t.pumpAndSettle();
    expect(ScreenOn.enabled, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool('isp_screen_on'),
      isFalse,
    );
    await ScreenOn.setEnabled(true);
  });
}
