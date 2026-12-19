import 'package:academy_app/screens/gems_page.dart';
import 'package:academy_app/screens/money_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'money_test.dart' show sample;

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('money: every tab fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: MoneyPage(sample: sample())));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('رصيدك الكلي'), findsOneWidget);
      for (final tab in ['الحركات', 'الميزانية', 'الأهداف', 'تقارير']) {
        await t.tap(find.text(tab).last);
        await t.pump();
        expect(t.takeException(), isNull, reason: tab);
        await t.drag(find.byType(ListView).first, const Offset(0, -600));
        await t.pump();
        expect(t.takeException(), isNull, reason: tab);
      }
      await t.drag(find.byType(ListView).first, const Offset(0, 3000));
      await t.pump();
      await t.tap(find.byTooltip('إخفاء الأرقام'));
      await t.pump();
      expect(t.takeException(), isNull);
    });

    testWidgets('premium fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: PremiumPage(
            sample: (
              {'gems': 1500},
              {'at': 1, 'until': DateTime.now().millisecondsSinceEpoch + 9e8},
              {'price': 500, 'days': 30, 'mult': 3},
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('الاشتراك المميز'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -500));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}
