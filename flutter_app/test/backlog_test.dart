import 'dart:convert';

import 'package:academy_app/data/backlog.dart';
import 'package:academy_app/screens/backlog_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

BlItem _item(String id, String s, int lv, int n, {int at = 0}) => BlItem(
  id: id,
  s: s,
  t: 'تراكم $id',
  lv: lv,
  at: at,
  ls: [for (var i = 0; i < n; i++) BlLesson('')],
);

void main() {
  // Sunday 27 December 2026
  final sun = DateTime(2026, 12, 27, 18);

  test('hard first, subjects mixed, Friday kept for rest', () {
    final items = [
      _item('a', 'الأحياء', 0, 2, at: 1),
      _item('b', 'الفيزياء', 2, 3, at: 2),
      _item('c', 'الكيمياء', 2, 2, at: 3),
    ];
    final p = blPlan(items, now: sun, mins: 90);
    final lessons = [
      for (final d in p.days)
        for (final t in d.tasks)
          if (!t.review) t.item.id,
    ];
    expect(lessons, ['b', 'c', 'b', 'c', 'b', 'a', 'a']);
    for (final d in p.days.where((d) => d.rest)) {
      expect(d.tasks, isEmpty);
    }
    for (final d in p.days) {
      final ls = [
        for (final t in d.tasks)
          if (!t.review) t.item.s,
      ];
      for (var i = 1; i < ls.length; i++) {
        if (ls.toSet().length > 1) expect(ls[i], isNot(ls[i - 1]));
      }
    }
    expect(p.finish, isNotNull);
  });

  test('a lesson comes back as a short review two days later', () {
    final p = blPlan([_item('a', 'الفيزياء', 1, 1)], now: sun, mins: 60);
    expect(p.days.first.tasks.single.review, isFalse);
    final r = p.days.indexWhere((d) => d.tasks.any((t) => t.review));
    expect(r, 2);
    expect(p.days[r].tasks.single.mins, blReview);
  });

  test('a review due on Friday moves to Saturday', () {
    // Wednesday: the lesson's review would land on Friday
    final wed = DateTime(2026, 12, 30, 9);
    final p = blPlan([_item('a', 'الفيزياء', 1, 1)], now: wed, mins: 60);
    expect(p.days[2].rest, isTrue);
    expect(p.days[2].tasks, isEmpty);
    expect(p.days[3].tasks.single.review, isTrue);
  });

  test('says when the time is not enough, and the spare days', () {
    final items = [_item('a', 'الفيزياء', 2, 10)];
    final tight = blPlan(
      items,
      now: sun,
      mins: 45,
      end: blDay(DateTime(2026, 12, 31)),
    );
    expect(tight.over, greaterThan(0));
    final easy = blPlan(
      [_item('a', 'الفيزياء', 0, 2)],
      now: sun,
      mins: 120,
      end: blDay(DateTime(2027, 1, 10)),
    );
    expect(easy.over, 0);
    expect(easy.finish, DateTime(2026, 12, 27));
    expect(easy.spare, greaterThan(5));
  });

  test('today keeps what was done today, ticked', () {
    final it = _item('a', 'الفيزياء', 1, 3);
    it.ls[0].d = DateTime(2026, 12, 27, 10).millisecondsSinceEpoch;
    final p = blPlan([it], now: sun, mins: 80);
    final today = p.days.first.tasks;
    expect(today.first.done, isTrue);
    expect(today.where((t) => !t.done && !t.review), hasLength(1));
  });

  test(
    'kept on the phone; a missed day is noticed and the plan re-spread',
    () async {
      SharedPreferences.setMockInitialValues({});
      final b = Backlog.instance;
      await b.load(now: sun);
      expect(b.items, isEmpty);
      final it = await b.add(
        s: 'الفيزياء',
        t: 'الحث الكهرومغناطيسي',
        lv: 2,
        lessons: ['قانون فاراداي', '', ''],
        now: sun,
      );
      await b.setPlan(mins: 90, end: blDay(DateTime(2027, 1, 15)));
      await b.markSeen(sun);
      final raw = jsonDecode(
        (await SharedPreferences.getInstance()).getString('isp_backlog_guest')!,
      ) as Map;
      expect((raw['items'] as List).single['t'], 'الحث الكهرومغناطيسي');
      expect(it.lessonName(0), 'قانون فاراداي');
      expect(it.lessonName(1), 'الدرس 2');
      // the next day, nothing was ticked
      await b.load(now: DateTime(2026, 12, 28, 9));
      expect(b.missed, isTrue);
      expect(b.plan(DateTime(2026, 12, 28, 9)).days.first.tasks, isNotEmpty);
      await b.toggle(b.items.single, 0, now: DateTime(2026, 12, 28, 10));
      expect(b.doneN, 1);
      await b.dismissMissed(DateTime(2026, 12, 28, 10));
      expect(b.missed, isFalse);
    },
  );

  testWidgets('the pages: list, plan and how to finish it', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    SharedPreferences.setMockInitialValues({});
    final b = Backlog.instance;
    await b.load();
    await b.add(
      s: 'الفيزياء',
      t: 'الحث الكهرومغناطيسي',
      lv: 2,
      lessons: ['', '', '', '', ''],
    );
    await b.add(
      s: 'الكيمياء',
      t: 'الحوامض والإسترات',
      lv: 1,
      lessons: ['', '', '', ''],
    );
    await b.setPlan(mins: 120);
    Widget app(Widget home) => MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: home),
    );
    await t.pumpWidget(app(const BacklogPage()));
    await t.pump();
    expect(find.text('عندك 9 دروس متراكم'), findsOneWidget);
    expect(find.text('الحث الكهرومغناطيسي'), findsOneWidget);
    expect(find.text('0/5'), findsOneWidget);

    await t.pumpWidget(app(const BlPlanPage()));
    await t.pump();
    expect(find.text('اليوم'), findsWidgets);
    expect(find.textContaining('الجمعة يوم راحة'), findsOneWidget);

    await t.pumpWidget(app(BlHowPage(id: b.items.first.id)));
    await t.pump();
    expect(find.text('لكل درس، امشي هيج'), findsOneWidget);
    expect(find.text('اسأل المعلم شلون أبدي'), findsOneWidget);
    expect(find.text('ابدأ الدرس الجاي · 45 د'), findsOneWidget);
    await t.tap(find.byKey(const Key('bl-lesson-0')));
    await t.pump();
    expect(b.items.first.doneN, 1);
    expect(find.text('1/5'), findsOneWidget);

    await t.pumpWidget(app(const Scaffold(body: BacklogHomeCard())));
    await t.pump();
    expect(find.byKey(const Key('bl-home-card')), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('add a backlog from the sheet', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1400));
    SharedPreferences.setMockInitialValues({});
    await Backlog.instance.load();
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: BacklogPage(),
        ),
      ),
    );
    await t.pump();
    expect(find.text('ماكو تراكمات'), findsOneWidget);
    await t.tap(find.byKey(const Key('bl-add')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('bl-title')), 'التكامل');
    await t.tap(find.byKey(const Key('bl-more')));
    await t.pump();
    await t.tap(find.text('صعب'));
    await t.pump();
    await t.tap(find.text('ضيف').last);
    await t.pumpAndSettle();
    final it = Backlog.instance.items.single;
    expect([it.t, it.ls.length, it.lv], ['التكامل', 4, 2]);
    await t.binding.setSurfaceSize(null);
  });
}
