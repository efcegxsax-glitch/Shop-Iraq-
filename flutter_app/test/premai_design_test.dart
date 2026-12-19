import 'package:academy_app/screens/premai_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final grade = {
    't': 'امتحان الخلية',
    'secs': [
      {
        'n': 'س1',
        'parts': [
          {'l': 'أ', 'q': 'عرّف الخلية', 'm': 10},
        ],
      },
    ],
    'grade': {
      'total': 7,
      'max': 10,
      'tip': 'راجع تعريف الخلية',
      'answers': {'س1|أ': 'وحدة بناء'},
      'items': [
        {'n': 'س1', 'l': 'أ', 'got': 7, 'm': 10, 'fb': 'ناقص شوية'},
      ],
    },
  };
  for (final w in [320.0, 390.0]) {
    testWidgets('premium teacher pages fit at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      for (final (p, title) in [
        (const PmExamPage(), 'امتحان من ملزمتي'),
        (const PmSummaryPage(), 'ملخص ذكي'),
        (const PmNotesCardsPage(), 'بطاقات من ملاحظاتي'),
        (PmGradePage(exam: grade), 'نتيجتي'),
      ]) {
        await t.pumpWidget(
          MaterialApp(
            key: ValueKey(title),
            home: Directionality(textDirection: TextDirection.rtl, child: p),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(t.takeException(), isNull, reason: title);
        expect(find.text(title), findsWidgets);
        expect(find.byTooltip('رجوع'), findsOneWidget);
        expect(find.text('Premium'), findsOneWidget);
        final l = find.byType(ListView);
        if (l.evaluate().isNotEmpty) {
          await t.drag(l.first, const Offset(0, -500));
          await t.pump();
        }
        expect(t.takeException(), isNull, reason: title);
      }
    });
  }
}
