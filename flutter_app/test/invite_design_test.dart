import 'package:academy_app/screens/invite_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('invite page fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: InvitePage(),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('رابطك الخاص'), findsOneWidget);
      expect(find.text('أول صديق'), findsOneWidget);
      // switch the message style
      await t.ensureVisible(find.text('مختصر'));
      await t.pump();
      await t.tap(find.text('مختصر'));
      await t.pump(const Duration(milliseconds: 300));
      final tf = t.widget<TextField>(find.byType(TextField));
      expect(tf.controller!.text, contains('جرّب تطبيق'));
      await t.drag(find.byType(ListView).first, const Offset(0, -1200));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('شارك الصورة'), findsOneWidget);
      expect(find.text('حفظ'), findsOneWidget);
    });
  }
}
