import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/screens/plan_page.dart';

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

  testWidgets('shows the plan and ticks a task', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1400));
    final today = DateTime.now();
    String k(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PlanPage(
            sample: {
              'summary': 'خطة هادئة',
              'hours': 2,
              'days': [
                {
                  'date': k(today),
                  'd': 'اليوم',
                  'tasks': [
                    {'s': 'فيزياء', 't': 'الفصل 1', 'm': 45},
                  ],
                },
                {
                  'date': k(today.add(const Duration(days: 1))),
                  'd': 'باجر',
                  'tasks': [],
                },
              ],
              'done': {},
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('خطة هادئة'), findsOneWidget);
    expect(find.text('يوم راحة'), findsOneWidget);
    expect(find.text('0 من 1 مهمة '), findsOneWidget);
    await t.tap(find.byType(Checkbox));
    await t.pumpAndSettle();
    expect(find.text('1 من 1 مهمة - ممتاز، خلصت الخطة'), findsOneWidget);
  });
}
