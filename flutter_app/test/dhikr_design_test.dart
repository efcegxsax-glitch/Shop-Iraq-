import 'package:academy_app/screens/dhikr_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('dhikr: every tab fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(home: DhikrPage(today: DateTime(2026, 3, 5))),
      );
      await t.pump();
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('روحانيات'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      for (final tab in ['أدعية', 'تريح النفس', 'رمضان', 'المسبحة']) {
        await t.tap(find.text(tab).first);
        await t.pump();
        expect(t.takeException(), isNull, reason: tab);
        await t.drag(find.byType(ListView).first, const Offset(0, -700));
        await t.pump();
        expect(t.takeException(), isNull, reason: tab);
        await t.drag(find.byType(ListView).first, const Offset(0, 3000));
        await t.pump();
      }
    });
  }
}
