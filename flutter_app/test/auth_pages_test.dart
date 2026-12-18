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

  testWidgets('one account per device: a clear box says so', (t) async {
    const msg =
        'هذا الجهاز بيه حساب مسجّل من قبل. كل جهاز يفتح حساب واحد بس، سجّل دخول بحسابك، وإذا تحتاج حساب ثاني تواصل ويا إدارة المنصة.';
    expect(Auth.isDeviceLimit(msg), isTrue);
    expect(Auth.isDeviceLimit('البريد أو كلمة المرور غير صحيحة'), isFalse);
    SharedPreferences.setMockInitialValues({'isp_did': 'abcdefgh12345678xyz'});
    await _showProblem(t, msg);
    expect(find.text('ما يصير تسوي حساب ثاني'), findsOneWidget);
    expect(find.text('أدخل بحسابي'), findsOneWidget);
    expect(find.text('abcdefgh12345678xyz'), findsOneWidget);
    expect(find.text('نسخ رقم الجهاز'), findsOneWidget);
    await t.tap(find.text('تمام'));
    await t.pumpAndSettle();
    expect(find.text('ما يصير تسوي حساب ثاني'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('other problems do not show the phone id', (t) async {
    await _showProblem(t, 'البريد أو كلمة المرور غير صحيحة');
    expect(find.text('ما كملت العملية'), findsOneWidget);
    expect(find.byKey(const ValueKey('device-id-box')), findsNothing);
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

Future<void> _showProblem(WidgetTester t, String msg) async {
  await t.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showAuthProblem(c, msg),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}
