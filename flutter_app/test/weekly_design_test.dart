import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/weekly_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

WkData _data() {
  final now = DateTime(2026, 12, 14, 12);
  return weeklyData(
    act: {
      for (var i = 0; i < 7; i++)
        dayKey(DateTime(now.year, now.month, now.day - 6 + i)): {
          'minutes': i * 20,
          'studySessions': i,
          'tasksDone': 1,
        },
    },
    user: {'loginStreak': 4},
    grades: {
      'subjects': ['الفيزياء'],
      'marks': {
        'الفيزياء': {'p0': 80, 'p1': 88},
      },
    },
    exams: [(subject: 'الأحياء', date: DateTime(2026, 12, 19))],
    quizLog: const [],
    now: now,
  );
}

void main() {
  for (final w in [320.0, 390.0]) {
    testWidgets('weekly fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: WeeklyPage(seed: _data())));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('ملخص الأسبوع للأهل'), findsOneWidget);
      expect(find.text('يوم دراسة'), findsOneWidget);
      expect(find.byTooltip('رجوع'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -500));
        await t.pump();
        expect(t.takeException(), isNull);
      }
      expect(find.text('أرسلها بالواتساب'), findsOneWidget);
    });
  }
}
