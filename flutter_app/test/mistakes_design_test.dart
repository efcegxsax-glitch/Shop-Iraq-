import 'package:academy_app/data/mistakes.dart';
import 'package:academy_app/screens/mistakes_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app(List<Map<String, dynamic>> s) => MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: MistakesPage(sample: s),
    ),
  );
  for (final w in [320.0, 390.0]) {
    testWidgets('notebook fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 640 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final due = DateTime.now().millisecondsSinceEpoch - 1000;
      await t.pumpWidget(
        app([
          for (var i = 0; i < 4; i++)
            {
              'id': 'q$i',
              'at': due,
              'due': i.isEven ? due : mkDay(3),
              'ok': i % 3,
              'miss': i + 1,
              'src': ['quiz', 'duel', 'photo'][i % 3],
              's': ['الفيزياء', 'الكيمياء الطويلة جداً', ''][i % 3],
              'q': 'سؤال طويل رقم $i عن قانون من قوانين الحركة والطاقة والزخم',
              'ch': ['نيوتن', 'جول', 'واط'],
              'a': 0,
            },
        ]),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('دفتر الغلطات'), findsOneWidget);
      await t.drag(find.byType(ListView).last, const Offset(0, -900));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.drag(find.byType(ListView).last, const Offset(0, 900));
      await t.pumpAndSettle();
      await t.tap(find.text('ابدأ المراجعة'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.text('جول'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('غلط'), findsOneWidget);
    });

    testWidgets('empty notebook fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(app([]));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('دفترك فارغ'), findsOneWidget);
      expect(find.text('بعد أسبوع'), findsOneWidget);
    });
  }
}
