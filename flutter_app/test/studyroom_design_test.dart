import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:academy_app/screens/daily_pages.dart';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  final mates = <StudyMate>[
    for (var i = 0; i < 9; i++)
      (
        uid: 'u$i',
        name: 'طالب رقم ${i + 1} اسم طويل شوية',
        avatar: '',
        activity: ['focus', 'youtube', 'timer'][i % 3],
        startedAt: now - (i + 1) * 600000,
      ),
  ];

  for (final w in [320.0, 390.0]) {
    testWidgets('study room fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: StudyRoomPage(seed: mates),
          ),
        ),
      );
      await t.pump();
      expect(find.text('غرفة المذاكرة'), findsOneWidget);
      expect(find.text('9 طالب يذاكرون الآن'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
      expect(find.text('وضع التركيز'), findsWidgets);
      expect(find.text('منذ 10 دقيقة'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -1500));
      await t.pump();
      expect(find.text('ادخل وضع التركيز وانضم لهم'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('empty room', (t) async {
    t.view.physicalSize = const Size(320 * 3, 700 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: StudyRoomPage(seed: [])));
    await t.pump();
    expect(find.text('0 طالب يذاكرون الآن'), findsOneWidget);
    expect(
      find.text('محد يذاكر هسه. ابدأ وضع التركيز وكون أول واحد!'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });
}
