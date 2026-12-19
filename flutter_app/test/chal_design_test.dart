import 'package:academy_app/screens/chal_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChalStore sampleChal() {
  final now = DateTime.now().millisecondsSinceEpoch;
  return ChalStore()
    ..list = [
      {
        'id': 'c1',
        't': 'تحدي الأسبوع',
        'k': 'hours',
        'n': 10,
        'p': 'سماعات لاسلكية',
        'q': 5,
        'e': now + 3 * 86400000,
      },
      {
        'id': 'c2',
        't': 'سلسلة الشهر',
        'k': 'streak',
        'n': 7,
        'm': 30,
        'p': 'ساعة ذكية',
        'q': 2,
        'e': now + 9 * 86400000,
      },
      {
        'id': 'c3',
        't': 'قديم',
        'k': 'days',
        'n': 5,
        'p': 'كتاب',
        'e': now - 86400000,
      },
    ]
    ..wins = [
      {'n': 'علي حسن', 'g': 'بغداد', 't': 'تحدي الأسبوع', 'p': 'سماعات'},
    ]
    ..loaded = true;
}

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('challenges fit at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChalPage(store: sampleChal()),
          ),
        ),
      );
      await t.pump();
      expect(find.text('اربح جوائز بالدراسة'), findsOneWidget);
      expect(find.text('سماعات لاسلكية'), findsOneWidget);
      expect(find.text('2 شغالة'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -1500));
      await t.pump();
      expect(find.text('تحديات خلصت'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
