import 'package:academy_app/screens/resources_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('booklets fit at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ResourcesPage(
              grade: 'scientific',
              sample: [
                for (var i = 0; i < 3; i++)
                  {
                    'id': i + 1,
                    'title': 'ملزمة الكيمياء الشاملة للفصل رقم $i',
                    'description': 'ملزمة رسمية فيها كل الأسئلة الوزارية',
                    'stage': 'sixth-science',
                    'subject': 'chemistry',
                    'fileSize': '12.4 MB',
                    'downloads': 1500 * i,
                    'isOfficial': i == 0,
                  },
              ],
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('ملازم رسمية لكل المراحل'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -700));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}
