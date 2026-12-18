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
      await t.pumpAndSettle();
      for (final n in ['Apple', 'Google', 'Facebook']) {
        expect(find.text('المتابعة مع $n'), findsOneWidget);
      }
      if (h > 700) expect(find.text('معلم ذكي'), findsOneWidget);
      // everything is on the screen at once, nothing to scroll to
      expect(t.getRect(find.text('شروط الاستخدام')).bottom, lessThan(h));
      expect(find.text('الدخول بواسطة البريد الإلكتروني'), findsOneWidget);
      // the switch turns the email button into "sign up"
      await t.tap(find.text('تسجيل حساب جديد'));
      await t.pumpAndSettle();
      expect(find.text('التسجيل بواسطة البريد الإلكتروني'), findsOneWidget);
      await t.tap(find.text('إنشاء حساب جديد'));
      await t.pumpAndSettle();
      expect(find.text('الاسم الثلاثي'), findsOneWidget);
      expect(find.text('الخطوة 1 من 2'), findsOneWidget);
      // step one is checked before step two opens
      await t.tap(find.text('التالي'));
      await t.pumpAndSettle();
      expect(find.text('اكتب اسمك الثلاثي'), findsOneWidget);
      // the switch goes to sign in on the same page
      await t.tap(find.text('تسجيل الدخول'));
      await t.pumpAndSettle();
      expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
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
      await t.pumpAndSettle();
      expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
      // sign in fits without scrolling
      expect(t.getRect(find.text('Facebook')).bottom, lessThan(h));
      expect(t.takeException(), isNull);
    });
  }
}

void _noop() {}
