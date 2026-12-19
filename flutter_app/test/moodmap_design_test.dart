import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/moodmap_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('mood map fits at $w (signed out)', (t) async {
      SharedPreferences.setMockInitialValues({});
      rootBundle.evict('assets/geo/iraq_geo.json');
      Auth.instance.uid = null;
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MoodMapPage(),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
        if (find
            .text('سجّل دخولك حتى تشوف الطلاب وتتفاعل')
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      expect(find.text('خارطة الطلاب'), findsOneWidget);
      expect(find.text('سجّل دخولك حتى تشوف الطلاب وتتفاعل'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
