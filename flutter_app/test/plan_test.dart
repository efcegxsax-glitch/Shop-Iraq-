import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/screens/plan_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('days, reply and missed tasks', () {
    final d = planDays(DateTime(2026, 12, 14)); // Monday
    expect(d.first, {'date': '2026-12-14', 'name': 'الاثنين'});
    expect(d[5]['name'], 'السبت');
    expect(planFromReply({'x': 1}, 2, 0), isNull);
    final p = planFromReply(
      {
        'summary': 'ركز على الفيزياء',
        'days': [
          {
            'date': '2026-12-13',
            'd': 'الأحد',
            'tasks': [
              {'s': 'فيزياء', 't': 'الفصل 1', 'm': 45},
              {'s': 'عربي', 't': 'قواعد', 'm': 30},
            ],
          },
          {'date': '2026-12-14', 'd': 'الاثنين', 'tasks': null},
        ],
      },
      3,
      5,
    )!;
    expect(p['hours'], 3);
    expect((p['days'] as List)[1]['tasks'], []);
    (p['done'] as Map)['0_1'] = 1;
    expect(planMissed(p, '2026-12-14'), 1);
  });

  String k(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> sample() {
    final today = DateTime.now();
    const names = [
      'الأحد',
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
    ];
    return {
      'summary': 'خطة هادئة',
      'hours': 2,
      'days': [
        {
          'date': k(today),
          'd': names[today.weekday % 7],
          'tasks': [
            {'s': 'فيزياء', 't': 'الفصل 1', 'm': 45},
          ],
        },
        for (var i = 1; i < 7; i++)
          {
            'date': k(today.add(Duration(days: i))),
            'd': names[(today.weekday + i) % 7],
            'tasks': i == 1
                ? []
                : [
                    {
                      's': 'الرياضيات التطبيقية والتحليلية',
                      't': 'حل تمارين الفصل الثاني كاملة مع مراجعة القوانين',
                      'm': 90,
                    },
                    {'s': 'عربي', 't': 'قواعد', 'm': 30},
                  ],
          },
      ],
      'done': {},
    };
  }

  testWidgets('shows the plan and ticks a task', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PlanPage(sample: sample()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('خطة هادئة'), findsOneWidget);
    expect(find.text('0 من 11 مهمة'), findsOneWidget);
    expect(find.text('اليوم'), findsOneWidget);
    await t.tap(find.byTooltip('خلصتها'));
    await t.pumpAndSettle();
    expect(find.text('1 من 11 مهمة'), findsOneWidget);
    expect(find.byTooltip('شيل العلامة'), findsOneWidget);
    // Tomorrow is a rest day.
    await t.tap(find.byKey(const ValueKey('plan_day_1')));
    await t.pumpAndSettle();
    expect(find.text('يوم راحة'), findsOneWidget);
    // The "new plan" box opens.
    expect(find.text('سوّي خطة جديدة'), findsNothing);
    await t.tap(find.text('خطة جديدة'));
    await t.pumpAndSettle();
    expect(find.text('سوّي خطة جديدة'), findsOneWidget);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('plan fits a ${w.toInt()} phone', (t) async {
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PlanPage(sample: sample()),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('plan_day_2')));
      await t.pumpAndSettle();
      expect(find.text('عربي'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
    testWidgets('no plan fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PlanPage(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('ما عندك خطة لسه'), findsOneWidget);
      expect(find.text('سوّي خطتي'), findsOneWidget);
      await t.tap(find.text('4'));
      await t.pump();
      expect(find.text('4 ساعات'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
