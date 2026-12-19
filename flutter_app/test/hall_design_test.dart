import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/hall_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => Auth.instance.uid = null);

  for (final w in [320.0, 390.0]) {
    testWidgets('hall fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      final now = Points.instance.now();
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HallPage(
              seed: {
                'me': {'n': 'علي', 'g': 'بغداد', 'a': '', 'at': now - 60000},
                for (var i = 0; i < 7; i++)
                  'u$i': {
                    'n': 'طالب رقم $i باسم طويل جداً',
                    'g': i.isEven ? 'البصرة' : '',
                    'a': '',
                    'at': now - i * 900000,
                  },
              },
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      expect(find.text('8 طالب بالقاعة'), findsOneWidget);
      expect(find.text('وقتك بالقاعة'), findsOneWidget);
      expect(find.text('اطلع من القاعة'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      await t.drag(find.byType(ListView).first, const Offset(0, 900));
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('اطلع من القاعة'));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('ادخل القاعة'), findsOneWidget);
      expect(find.text('7 طالب بالقاعة'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }
}
