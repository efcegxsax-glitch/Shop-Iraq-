import 'package:academy_app/data/money.dart';
import 'package:academy_app/screens/money_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

MoneyData sample() => MoneyData.fromJson({
  'w': [
    {'id': 'w1', 'n': 'كاش', 'c': '#0F766E', 'b': 50000},
    {'id': 'w2', 'n': 'بطاقة', 'c': '#2563EB', 'b': 20000},
  ],
  'x': [
    {
      'i': 'a',
      't': 'e',
      'a': 12000,
      'w': 'w1',
      'c': 'food',
      'd': DateTime.now().millisecondsSinceEpoch,
    },
    {
      'i': 'c',
      't': 'i',
      'a': 100000,
      'w': 'w2',
      'c': 'allow',
      'd': DateTime.now().millisecondsSinceEpoch,
    },
    {
      'i': 'd',
      't': 'm',
      'a': 15000,
      'w': 'w2',
      'w2': 'w1',
      'd': DateTime.now().millisecondsSinceEpoch,
    },
    {
      'i': 'f',
      't': 'g',
      'a': 20000,
      'w': 'w2',
      'g': 'g1',
      'd': DateTime.now().millisecondsSinceEpoch,
    },
  ],
  'g': [
    {'id': 'g1', 'n': 'لابتوب', 'target': 500000},
  ],
})!;

void main() {
  test('balances follow the website rules', () {
    final d = sample();
    expect(d.walletBal(d.wallets[0]), 50000 - 12000 + 15000);
    expect(d.walletBal(d.wallets[1]), 20000 + 100000 - 15000 - 20000);
    expect(d.totalBal, 138000);
    expect(d.goalSaved(d.goals.first), 20000);
    expect(d.budgetTotal, 0); // missing parts filled in
  });

  test('helpers', () {
    expect(parseMoney('١٢٬٥٠٠'), 12500);
    expect(parseMoney('25,000 د.ع'), 25000);
    expect(fmtMoney(1234567), '1,234,567');
    expect(fmtMoney(-5000), '-5,000');
    expect(shiftYm('2026-12', 1), '2027-01');
    expect(shiftYm('2026-01', -1), '2025-12');
    expect(daysIn('2028-02'), 29);
    expect(shortMoney(1500), '1.5ألف');
  });

  test('a monthly payment is added on its day', () {
    final d = MoneyData.blank();
    d.recurring.add({
      'id': 'r',
      't': 'e',
      'a': 25000,
      'c': 'rent',
      'w': 'w1',
      'n': 'إيجار',
      'day': 5,
      'last': '2026-10',
      'on': 1,
    });
    expect(d.applyRecurring(DateTime(2026, 12, 10)), isTrue);
    expect(d.tx.length, 2); // November and December
    expect(d.recurring.first['last'], '2026-12');
    expect(d.applyRecurring(DateTime(2026, 12, 20)), isFalse);
  });

  testWidgets('home and tabs render', (t) async {
    t.view.physicalSize = const Size(430, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: MoneyPage(sample: sample())));
    await t.pump();
    expect(find.text('138,000 د.ع'), findsOneWidget);
    expect(find.text('المعلم يراقب مصاريفك'), findsOneWidget);
    for (final tab in ['الحركات', 'الميزانية', 'الأهداف', 'تقارير']) {
      await t.tap(find.text(tab));
      await t.pump();
    }
    expect(find.text('لابتوب'), findsNothing); // reports tab now
    await t.tap(find.text('الأهداف'));
    await t.pump();
    expect(find.text('لابتوب'), findsOneWidget);
    // add an expense from the + button
    await t.tap(find.byTooltip('إضافة حركة'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '3000');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    await t.tap(find.text('الرئيسية'));
    await t.pump();
    expect(find.text('135,000 د.ع'), findsOneWidget);
  });
}
