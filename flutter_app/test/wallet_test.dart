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
}
