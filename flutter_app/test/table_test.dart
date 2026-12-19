import 'dart:convert';
import 'dart:io';

import 'package:academy_app/data/timetable.dart';
import 'package:academy_app/screens/table_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the spread matches the website (js/table.js distribute)', () {
    final cases =
        jsonDecode(File('test/tb_ref.json').readAsStringSync()) as List;
    for (final c in cases) {
      final d = Timetable.parse(c['in'])!;
      expect(jsonEncode(tbDistribute(d)), jsonEncode(c['out']));
    }
  });

  test('times, now and the tutor summary', () {
    expect(tbMakeTimes(3, '08:00', 45, 5), [
      ['08:00', '08:45'],
      ['08:50', '09:35'],
      ['09:40', '10:25'],
    ]);
    expect(tbHhmm(-30), '23:30');
    final d = Timetable.blank();
    d.cellsMap = tbDistribute(d);
    // Monday 2026-05-04, 08:10: the first lecture is on
    final mon = DateTime(2026, 5, 4, 8, 10);
    final n = tbNow(d, mon)!;
    expect(n.now, isTrue);
    expect(n.left, 35);
    final s = tbSummary(d, mon);
    expect(s, contains('جدول محاضراته الأسبوعي (27 محاضرة)'));
    expect(s, contains('أيام العطلة: الجمعة'));
    expect(s, contains('اليوم (الاثنين)'));
    // Friday is a holiday
    expect(tbNow(d, DateTime(2026, 5, 8, 9)), isNull);
    // a JS-shaped save reads back
    final again = Timetable.parse(jsonDecode(jsonEncode(d.j)))!;
    expect(again.workDays, [0, 1, 2, 3, 4]);
    expect(again.shownDays, [0, 1, 2, 3, 4, 5]);
  });

  testWidgets('setup, build and edit', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(900, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TablePage(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('سوّي جدولك الدراسي'), findsOneWidget);
    expect(find.text('المجموع 27 محاضرة، والمتاح 30'), findsOneWidget);
    await t.tap(find.text('احفظ ووزّع المواد تلقائياً'));
    await t.pumpAndSettle();
    expect(find.text('جدولي الأسبوعي'), findsOneWidget);
    expect(find.text('محاضرات الأسبوع (27)'), findsOneWidget);
    expect(find.text('عطلة'), findsWidgets);
    final saved = await TimetableStore.instance.load();
    expect(saved, isNotNull);
    expect(saved!.cell(0, 0), isNotNull);
    await t.pumpWidget(const SizedBox());
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('the new look fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TablePage(),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -300));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('احفظ ووزّع المواد تلقائياً'));
      await t.pumpAndSettle();
      await t.tap(find.text('احفظ ووزّع المواد تلقائياً'));
      await t.pumpAndSettle();
      expect(find.text('جدولي الأسبوعي'), findsOneWidget);
      // another day from the week strip
      await t.tap(find.text('الخميس').first);
      await t.pumpAndSettle();
      for (var i = 0; i < 12; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -300));
        await t.pumpAndSettle();
      }
      expect(find.text('امسح الجدول'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
