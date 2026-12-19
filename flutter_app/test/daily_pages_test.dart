import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/daily_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget w) => MaterialApp(
  home: Directionality(textDirection: TextDirection.rtl, child: w),
);

void main() {
  test('tasks: the website shape, overdue ones told once', () {
    final now = DateTime(2026, 5, 10, 12).millisecondsSinceEpoch;
    final l = TaskStore.parse({
      '2': {'id': 2, 'text': 'فيزياء', 'dueAt': now + 3600000, 'done': false},
      '1': {'id': 1, 'text': 'كيمياء', 'dueAt': now - 60000, 'done': false},
      '3': {'id': 3, 'text': 'عربي', 'dueAt': now - 60000, 'done': true},
      'x': 'junk',
    });
    expect(l.map((t) => t.id), [1, 3, 2]);
    expect(l.first.late(now), true);
    expect(l[1].late(now), false);
    expect(l.first.toJson(), {
      'id': 1,
      'text': 'كيمياء',
      'dueAt': now - 60000,
      'done': false,
    });
    final s = TaskStore.instance..tasks = l;
    expect(s.dueNow(now).map((t) => t.id), [1]);
    expect(s.dueNow(now), isEmpty);
  });

  test('calendar: a month of activity', () {
    final m = calMonth(
      {
        '2026-02-01': {'points': 30, 'studySessions': 1, 'tasksDone': 0},
        '2026-02-14': {'points': 0, 'studySessions': 0, 'tasksDone': 2},
        '2026-03-01': {'points': 99},
      },
      2026,
      2,
    );
    expect(m.perDay.length, 28);
    expect(m.pts, 30);
    expect(m.ses, 1);
    expect(m.tasks, 2);
    expect(m.days, 2);
  });

  test('wasted time: defaults, hours, horizon, what it is worth', () {
    final w = wasteParse({'reels': 20, 'games': 'x', 'chat': 2});
    expect(w['reels'], 8);
    expect(w['games'], 1);
    expect(w['chat'], 2);
    expect(wasteParse(null).values.fold(0.0, (a, b) => a + b), 5);
    expect(wasteH(0), 'ولا دقيقة');
    expect(wasteH(.5), '30 دقيقة');
    expect(wasteH(2.25), '2.3 ساعة');
    final now = DateTime(2026, 5, 1, 10);
    final h = wasteHorizon(now, [
      ('أحياء', DateTime(2026, 5, 11)),
      ('قديم', DateTime(2026, 4, 1)),
    ]);
    expect(h.label, 'امتحان أحياء');
    expect(h.days, 10);
    expect(wasteHorizon(DateTime(2026, 7, 1), []).label, 'الامتحانات الوزارية');
    final r = wasteCalc(wasteParse(null), 10);
    expect(r.month, 150);
    expect(r.horizon, 50);
    expect(r.chapters, 16);
    expect(r.malazim, 2);
    expect(r.sessions, 120);
  });

  test('study room: newest first', () {
    final l = studyRoomParse({
      'a': {'name': 'علي', 'activity': 'focus', 'startedAt': 5},
      'b': {'startedAt': 9},
      'c': 'junk',
    });
    expect(l.map((s) => s.uid), ['b', 'a']);
    expect(l.first.name, 'طالب');
    expect(l.first.activity, 'timer');
  });

  testWidgets('focus: pick, start, give up breaks it', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(420, 1400);
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const FocusPage()));
    await t.pump();
    expect(find.text('ابدأ 25 دقيقة تركيز'), findsOneWidget);
    await t.tap(find.text('45'));
    await t.pump();
    expect(find.text('ابدأ 45 دقيقة تركيز'), findsOneWidget);
    await t.tap(find.text('ابدأ 45 دقيقة تركيز'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('ركّز… الهاتف على جنب'), findsOneWidget);
    final p = await SharedPreferences.getInstance();
    expect(p.getString(focusKey), isNotNull);
    await t.tap(find.text('إنهاء الجلسة الآن'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('أنهِ الجلسة'));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('انكسرت الجلسة'), findsOneWidget);
    expect(p.getString(focusKey), isNull);
  });

  testWidgets('wasted time page: sliders and the cut', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(420, 2200);
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const WastePage()));
    await t.pumpAndSettle();
    expect(find.text('150'), findsOneWidget);
    expect(find.text('5 ساعة'), findsOneWidget);
    await t.tap(find.text('75%'));
    await t.pumpAndSettle();
    expect(find.textContaining('لو قللت وقت الهاتف 75%'), findsOneWidget);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('tasks: the new look fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const TasksPage()));
      await t.pumpAndSettle();
      expect(find.text('مهامي اليومية'), findsOneWidget);
      expect(find.text('سجّل دخول'), findsOneWidget);
      expect(t.takeException(), isNull);

      final now = DateTime.now().millisecondsSinceEpoch;
      final s = TaskStore.instance
        ..loaded = true
        ..tasks = TaskStore.parse({
          '1': {
            'id': 1,
            'text': 'أخلص الفصل الثالث من الكيمياء وأحل كل أسئلة الوزاري',
            'dueAt': now - 60000,
            'done': false,
          },
          '2': {'id': 2, 'text': 'فيزياء', 'dueAt': now + 3600000},
          '3': {'id': 3, 'text': 'عربي', 'dueAt': now - 9000, 'done': true},
        });
      Auth.instance.uid = 'test-uid';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(_app(const TasksPage(key: ValueKey(2))));
      await t.pumpAndSettle();
      expect(find.text('الباقية'), findsOneWidget);
      expect(find.text('خلصتها'), findsNWidgets(2));
      expect(find.byTooltip('حذف'), findsNWidgets(3));
      expect(find.textContaining('متأخرة • '), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -300));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      s.tasks = [];
    });
  }

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('calendar: the new look fits a ${w.toInt()} phone', (t) async {
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const CalendarPage()));
      await t.pumpAndSettle();
      expect(find.text('سجّل دخول'), findsOneWidget);
      expect(t.takeException(), isNull);

      final n = DateTime.now();
      String k(int d) =>
          '${n.year}-${'${n.month}'.padLeft(2, '0')}-'
          '${'$d'.padLeft(2, '0')}';
      Auth.instance.uid = 'test-uid';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        _app(
          CalendarPage(
            key: const ValueKey(2),
            seed: {
              k(1): {'points': 40, 'studySessions': 2, 'tasksDone': 1},
              k(3): {'points': 90},
              k(5): {'tasksDone': 3},
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('التقويم الشهري'), findsOneWidget);
      expect(find.text('130'), findsOneWidget);
      expect(find.text('أحسن يوم: 3'), findsOneWidget);
      await t.tap(find.byTooltip('الشهر السابق'));
      await t.pumpAndSettle();
      expect(find.text('ارجع لهذا الشهر'), findsOneWidget);
      expect(find.text('0'), findsNWidgets(4));
      await t.tap(find.text('ارجع لهذا الشهر'));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).first, const Offset(0, -600));
      await t.pumpAndSettle();
      await t.tap(find.text('3').last);
      await t.pump();
      expect(find.textContaining('90 نقطة'), findsOneWidget);
      await t.pumpAndSettle(const Duration(seconds: 5));
      expect(t.takeException(), isNull);
    });
  }

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('focus: the new look fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const FocusPage()));
      await t.pumpAndSettle();
      expect(find.text('لا تلمس الهاتف'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('ابدأ 25 دقيقة تركيز'));
      await t.pump();
      await t.tap(find.text('ابدأ 25 دقيقة تركيز'));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('ركّز… الهاتف على جنب'), findsOneWidget);
      expect(find.text('جائزتك +25 نقطة'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('إنهاء الجلسة الآن'));
      await t.pump();
      await t.tap(find.text('إنهاء الجلسة الآن'));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('أنهِ الجلسة'));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('انكسرت الجلسة'), findsOneWidget);
      await t.ensureVisible(find.text('حاول مرة ثانية'));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.tap(find.text('رجوع').last);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('لا تلمس الهاتف'), findsOneWidget);
    });
  }

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('wasted time: the new look fits a ${w.toInt()} phone', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(const WastePage()));
      await t.pumpAndSettle();
      expect(find.text('الوقت الضايع'), findsOneWidget);
      expect(find.text('21%'), findsOneWidget);
      for (var i = 0; i < 8; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -300));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('25%'));
      await t.pumpAndSettle();
      expect(find.textContaining('لو قللت وقت الهاتف 25%'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
