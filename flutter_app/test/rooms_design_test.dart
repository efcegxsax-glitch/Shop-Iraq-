import 'package:academy_app/screens/room_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('rooms lobby fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: RoomsPage(),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      expect(find.text('سجّل دخولك حتى تدخل الغرفة'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -600));
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }
}
