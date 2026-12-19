import 'package:academy_app/screens/extra_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final w in [320.0, 390.0]) {
    testWidgets('polls page fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      PollStore.instance
        ..polls = pollsParse({
          'a': {
            'id': 'p1',
            'q': 'أي مادة أصعب هالسنة بالنسبة إلك؟',
            'opts': ['الفيزياء', 'الكيمياء', 'الرياضيات'],
            'counts': {'0': 3, '1': 1},
            'createdAt': now - 1000,
          },
          'b': {
            'id': 'p2',
            'q': 'تحب الامتحانات الصبح لو العصر؟',
            'opts': ['الصبح', 'العصر'],
            'counts': {'0': 9, '1': 4},
            'closed': true,
            'createdAt': now - 5000,
          },
        })
        ..loaded = true;
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PollsPage(offline: true),
          ),
        ),
      );
      await t.pump();
      expect(find.text('الاستطلاعات'), findsOneWidget);
      expect(find.text('صوتك يفرق'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -1200));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('no polls', (t) async {
    PollStore.instance
      ..polls = []
      ..loaded = true;
    await t.pumpWidget(const MaterialApp(home: PollsPage(offline: true)));
    await t.pump();
    expect(find.textContaining('ماكو استطلاعات بعد'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
