import 'package:academy_app/screens/account_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const user = {
    'fullName': 'سجاد مؤيد عبد الحسين الموسوي',
    'studentNumber': '46451',
    'phone': '07701234567',
    'governorate': 'البصرة',
    'grade': 'scientific',
    'points': 45,
    'loginStreak': 2,
    'studySessions': 0,
    'gems': 0,
    'balance': 0,
  };

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('my account fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ProfilePage(sampleUser: user, sampleFriends: 3),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('حسابي'), findsWidgets);
      expect(find.text('46451'), findsOneWidget);
      expect(find.text('رقم الطالب'), findsNothing);
      expect(find.text('نقاطك'), findsOneWidget);
      expect(find.text('باقي 5 يوم وتكمل أسبوع كامل'), findsOneWidget);
      await t.ensureVisible(find.text('تسجيل خروج'));
      await t.pumpAndSettle();
      expect(find.text('الأخبار المحفوظة'), findsOneWidget);
      await t.tap(find.text('تسجيل خروج'));
      await t.pumpAndSettle();
      expect(find.text('تطلع من حسابك؟'), findsOneWidget);
      await t.tap(find.text('بقى'));
      await t.pumpAndSettle();
      expect(find.text('تطلع من حسابك؟'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
