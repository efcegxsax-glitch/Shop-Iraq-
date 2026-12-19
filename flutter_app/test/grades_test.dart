import 'dart:convert';

import 'package:academy_app/data/grades.dart';
import 'package:academy_app/screens/grades_page.dart';
import 'package:academy_app/widgets/share_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('marks are kept as the website keeps them', () {
    final g = GradeBook.fresh();
    expect(g.subjects.length, 7);
    expect(g.set('الفيزياء', 0, ' 87.46 '), 87.5);
    expect(g.set('الفيزياء', 1, '120'), 100);
    expect(g.set('الفيزياء', 2, '-5'), 0);
    expect(g.set('الفيزياء', 3, 'abc'), isNull);
    expect(g.set('الفيزياء', 2, ''), isNull);
    expect(g.series('الفيزياء'), [87.5, 100, null, null, null, null, null]);
    expect(g.last('الفيزياء'), (v: 100, i: 1));
    expect(g.last('العربي'), isNull);
    expect(
      jsonEncode(g.toJson()['marks']),
      '{"الفيزياء":{"p0":87.5,"p1":100}}',
    );
  });

  test('the website shape is read, odd values left out', () {
    final g = GradeBook.fromJson({
      'subjects': ['أ', 'ب'],
      'marks': {
        'أ': {'p0': '71.5', 'p6': 140, 'p2': 'x'},
      },
    })!;
    expect(g.series('أ'), [71.5, null, null, null, null, null, 100]);
    expect(GradeBook.fromJson({'subjects': 'x'}), isNull);
    expect(GradeBook.fromJson(null), isNull);
    expect(
      GradeBook.fromJson({
        'subjects': ['أ'],
      })!.marks,
      isEmpty,
    );
  });

  test('subjects: clean names, no repeats, at most 15', () {
    expect(cleanSubject('  ال.حا#سوب  [1]/ '), 'الحاسوب 1');
    expect(cleanSubject('a' * 30).length, 24);
    final g = GradeBook.fresh();
    expect(g.add('  '), 'اكتب اسم المادة');
    expect(g.add('العربي'), 'المادة موجودة');
    for (var i = 0; i < 8; i++) {
      expect(g.add('مادة $i'), isNull);
    }
    expect(g.add('زيادة'), 'الحد الأعلى 15 مادة');
    g.set('العربي', 0, '60');
    g.remove('العربي');
    expect(g.marks.containsKey('العربي'), isFalse);
  });

  testWidgets('the page saves a mark and draws the chart', (t) async {
    SharedPreferences.setMockInitialValues({
      'flutter.isp_grades': jsonEncode({
        'subjects': ['الكيمياء', 'الفيزياء'],
        'marks': {
          'الفيزياء': {'p0': 62, 'p1': 45},
        },
      }),
    });
    t.view.physicalSize = const Size(430, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: GradesPage(),
        ),
      ),
    );
    await t.pumpAndSettle();
    // opens on the first subject with marks
    expect(find.text('الفيزياء خلال السنة'), findsOneWidget);
    expect(find.textContaining('نزلت -17'), findsOneWidget);
    expect(find.textContaining('تحت درجة النجاح'), findsOneWidget);
    await t.enterText(find.byType(TextField).at(2), '77');
    await t.pumpAndSettle();
    expect(find.textContaining('ارتفعت +32'), findsOneWidget);
    final p = await SharedPreferences.getInstance();
    expect(
      jsonDecode(p.getString('isp_grades')!)['marks']['الفيزياء']['p2'],
      77,
    );
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('grades fit a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({
        'flutter.isp_grades': jsonEncode({
          'subjects': [
            'الإسلامية',
            'العربي',
            'الرياضيات التطبيقية والتحليلية',
            'الفيزياء',
          ],
          'marks': {
            'الفيزياء': {'p0': 62, 'p1': 45, 'p2': 88.5},
            'العربي': {'p0': 91},
            'الإسلامية': {'p0': 38},
            'الرياضيات التطبيقية والتحليلية': {'p0': 100},
          },
        }),
      });
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: GradesPage(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('تطور درجاتي'), findsOneWidget);
      expect(find.text('المعدل'), findsOneWidget);
      expect(find.text('الأقوى'), findsOneWidget);
      await t.drag(find.byType(ListView).at(1), const Offset(600, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('مادة'));
      await t.pumpAndSettle();
      expect(find.text('إضافة'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -3000));
      await t.pumpAndSettle();
      expect(find.text('آخر درجة بكل مادة'), findsOneWidget);
      expect(find.textContaining('تحت درجة النجاح'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  test('the story picture paints', () async {
    final png = await paintPng(
      1080,
      1920,
      (c, s) => paintStory(
        c,
        const StoryOpts(
          badge: 'تطور درجاتي',
          title: 'درجاتي في الفيزياء',
          series: [62, 45, 77, null, null, null, null],
          labels: ['1', '2', '3', '4', '5', '6', '7'],
          stats: [('77', 'آخر درجة'), ('61.3', 'المعدل'), ('+32', 'التغيير')],
        ),
      ),
    );
    expect(png, isNotNull);
  });
}
