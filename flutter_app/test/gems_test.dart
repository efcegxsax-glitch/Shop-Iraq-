import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/screens/gems_page.dart';

void main() {
  const cfg = {
    'verify': 500,
    'vdays': 30,
    'wallet': 200,
    'idp': {'3': 5000, '4': 2000, '6': 800},
  };

  test('numbers: digits, lengths, zero, price', () {
    expect(westernDigits('٤٥٦ 7x8'), '45678');
    expect(idProblem('', 0, cfg), '');
    expect(idProblem('12', 3, cfg), 'اكتب 3 خانات بالضبط');
    expect(idProblem('12345', 0, cfg), contains('5 خانات'));
    expect(idProblem('012', 3, cfg), 'الرقم ما يبدأ بصفر');
    expect(idProblem('1234567', 7, cfg), 'هذا الطول مو متاح هسه');
    expect(idProblem('123', 3, cfg), isNull);
    expect(idPriceOf(cfg, 4), 2000);
    expect(idPriceOf({'idp': null}, 4), isNull);
  });

  test('codes', () {
    expect(cleanGemCode(' gm-ab12-cd34 '), 'GM-AB12-CD34');
    expect(cleanGemCode('XX-1234'), isNull);
    expect(newLogId().length, 10);
  });

  testWidgets('store with prices', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 2000));
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: GemsPage(
            sampleUser: {
              'gems': 1200,
              'fullName': 'علي',
              'studentNumber': '52817',
            },
            sampleCfg: cfg,
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('1,200'), findsOneWidget);
    expect(find.text('وثّق حسابي 500'), findsOneWidget);
    expect(find.text('فعّل المحفظة'), findsOneWidget);
    expect(find.text('حسابك مو موثّق'), findsOneWidget);
    await t.tap(find.text('4'));
    await t.pump();
    await t.enterText(find.byType(TextField), '0123');
    await t.pump();
    expect(find.text('الرقم ما يبدأ بصفر'), findsOneWidget);
    await t.enterText(find.byType(TextField), '٧٧٧٧');
    await t.pump();
    expect(find.text('7777'), findsOneWidget);
    expect(find.text('دا نتأكد...'), findsOneWidget);
  });

  testWidgets('store closed (no prices yet)', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 2000));
    await t.pumpWidget(
      const MaterialApp(
        home: GemsPage(sampleUser: {'gems': 0}, sampleCfg: {}),
      ),
    );
    await t.pump();
    expect(find.text('غير متاح هسه'), findsOneWidget);
    expect(find.text('تفعيل المحفظة'), findsNothing);
    expect(find.text('غير متاح'), findsNWidgets(5));
  });
}
