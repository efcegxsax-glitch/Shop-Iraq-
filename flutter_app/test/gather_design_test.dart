import 'package:academy_app/screens/gather_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('gather lobby fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: GatherPage(
              sample: [
                ('123456', 'شلة الفيزياء والكيمياء والرياضيات للسادس'),
                ('654321', 'مراجعة'),
              ],
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('سوّي تجمع'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -700));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('مراجعة'), findsOneWidget);
    });
  }
}
