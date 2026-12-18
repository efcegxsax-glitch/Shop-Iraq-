import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/account_pages.dart';
import 'package:academy_app/screens/auth_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Iraqi numbers are read like the website', () {
    expect(Auth.regPhone('0770 123 4567'), '07701234567');
    expect(Auth.regPhone('+964 770 123 4567'), '07701234567');
    expect(Auth.regPhone('٠٧٧٠١٢٣٤٥٦٧'), '07701234567');
    expect(Auth.regPhone('7801234567'), '07801234567');
    expect(Auth.regPhone('0720 123 4567'), '');
    expect(Auth.regPhone('123'), '');
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('welcome, sign in and new account fit a ${w.toInt()} phone', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WelcomePage(onGuest: _noop),
          ),
        ),
      );
      await t.pump();
      expect(find.text('المتابعة مع Apple'), findsOneWidget);
      expect(find.text('المتابعة مع Google'), findsOneWidget);
      expect(find.text('المتابعة مع Facebook'), findsOneWidget);
      // everything is on the screen at once, nothing to scroll to
      expect(t.getRect(find.text('تصفّح بدون حساب')).bottom, lessThan(h));
      await t.tap(find.text('حساب جديد'));
      await t.pumpAndSettle();
      expect(find.text('الاسم الثلاثي'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: LoginPage(),
          ),
        ),
      );
      await t.pump();
      expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}

void _noop() {}
