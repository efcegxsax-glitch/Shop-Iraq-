import 'package:academy_app/data/notes_store.dart';
import 'package:academy_app/screens/notes_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('notebooks list fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      await t.runAsync(() async {
        for (var i = 0; i < 3; i++) {
          await NoteStore.instance.put({
            'id': 'n$i',
            'title': 'دفتر الفيزياء الطويل جداً رقم $i',
            'folder': i == 0 ? 'مراجعة نصف السنة' : '',
            'ts': DateTime(2026, 12, 10 + i).millisecondsSinceEpoch,
            'pages': [ntNewPage(), if (i == 1) ntNewPage('grid')],
          });
        }
      });
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: NotesPage(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('دفتر جديد'), findsOneWidget);
      expect(find.text('النسخة السحابية'), findsOneWidget);
      expect(find.text('2 صفحات'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -600));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
