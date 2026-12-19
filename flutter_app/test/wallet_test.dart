import 'package:academy_app/screens/wallet_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('wallet shows balance, points and history', (t) async {
    t.view.physicalSize = const Size(430, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: WalletPage(
          sampleUser: {
            'balance': 2.5,
            'points': 12000,
            'gems': 40,
            'fullName': 'علي',
            'studentNumber': 12345,
            'loginStreak': 3,
          },
          sampleTxs: [
            {
              'id': 1,
              'title': 'استبدال نقاط',
              'date': '2026/12/01 - 10:00',
              'amount': '+1,000 د.ع',
            },
          ],
        ),
      ),
    );
    expect(find.text('\$ 2.50'), findsOneWidget);
    expect(find.text('علي'), findsOneWidget);
    expect(find.text('استبدال نقاط'), findsOneWidget);
    // next offer after 12,000 points is 20,000
    expect(find.textContaining('باقي'), findsOneWidget);
    await t.tap(find.byTooltip('إخفاء الرصيد'));
    await t.pump();
    expect(find.text('\$ 2.50'), findsNothing);
  });

  testWidgets('locked wallet asks for diamonds', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: WalletPage(sampleUser: {'gems': 10}, samplePrice: 50),
      ),
    );
    expect(find.text('افتح محفظتك'), findsOneWidget);
    expect(find.textContaining('ناقصك'), findsOneWidget);
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('wallet fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WalletPage(
              sampleUser: {
                'balance': 1234.5,
                'points': 60000,
                'gems': 40,
                'fullName': 'علي حسين عبد الرضا الكاظمي',
                'studentNumber': 12345,
                'loginStreak': 12,
              },
              sampleTxs: [
                {
                  'id': 2,
                  'title': 'تحويل إلى صديق بالمحفظة الطويلة جداً',
                  'date': '2026/12/02 - 11:00',
                  'amount': '-25,000 د.ع',
                  'isNegative': true,
                },
                {
                  'id': 1,
                  'title': 'استبدال نقاط',
                  'date': '2026/12/01 - 10:00',
                  'amount': '+1,000 د.ع',
                },
              ],
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(find.text('محفظة الطالب'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.textContaining('تكفي لأكبر عرض'), findsOneWidget);
    });

    testWidgets('locked wallet fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WalletPage(sampleUser: {'gems': 60}, samplePrice: 50),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('فعّل المحفظة'), findsOneWidget);
    });
  }
}
