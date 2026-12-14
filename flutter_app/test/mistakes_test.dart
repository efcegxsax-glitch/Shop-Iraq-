import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/data/mistakes.dart';
import 'package:academy_app/screens/mistakes_page.dart';

void main() {
  final now = DateTime(2026, 12, 14, 15);

  test('comes back after 1, 3, 7 days and leaves after 3 right', () {
    final x = <String, dynamic>{'ok': 0, 'miss': 1, 'due': 0};
    var g = mkGrade(x, true, now: now);
    expect([g.days, g.done, x['ok']], [3, false, 1]);
    expect(x['due'], DateTime(2026, 12, 17).millisecondsSinceEpoch);
    g = mkGrade(x, true, now: now);
    expect([g.days, x['ok']], [7, 2]);
    g = mkGrade(x, false, pick: 2, now: now);
    expect([g.days, x['ok'], x['miss'], x['pick']], [1, 0, 2, 2]);
    mkGrade(x, true, now: now);
    mkGrade(x, true, now: now);
    g = mkGrade(x, true, now: now);
    expect(g.done, isTrue);
    expect(x['done'], isNotNull);
    expect(x['n'], 6);
  });

  test('when it is due', () {
    expect(mkWhen({'due': mkDay(0, now)}, now).$2, isTrue);
    expect(mkWhen({'due': mkDay(1, now)}, now).$1, 'باجر');
    expect(mkWhen({'due': mkDay(3, now)}, now).$1, 'بعد 3 أيام');
  });

  testWidgets('notebook: due items, review a choice question', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1400));
    final due = DateTime.now().millisecondsSinceEpoch - 1000;
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MistakesPage(
            sample: [
              {
                'id': 'a',
                'at': due,
                'due': due,
                'ok': 0,
                'miss': 1,
                'src': 'quiz',
                's': 'الفيزياء',
                'q': 'وحدة القوة؟',
                'ch': ['نيوتن', 'جول'],
                'a': 0,
                'why': 'لأن F=ma',
              },
              {
                'id': 'b',
                'at': due,
                'due': mkDay(3),
                'ok': 1,
                'miss': 1,
                'src': 'photo',
                's': 'الكيمياء',
                'q': 'رمز الصوديوم',
                'ans': 'Na',
              },
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('مستحقة اليوم'), findsOneWidget);
    expect(find.text('بعد 3 أيام'), findsOneWidget);
    await t.tap(find.text('ابدأ المراجعة'));
    await t.pumpAndSettle();
    expect(find.text('وحدة القوة؟'), findsOneWidget);
    await t.tap(find.text('نيوتن'));
    await t.pumpAndSettle();
    expect(find.text('صح'), findsOneWidget);
    expect(find.text('لأن F=ma'), findsOneWidget);
    await t.tap(find.text('خلصت'));
    await t.pumpAndSettle();
    expect(find.text('خلصت مراجعة اليوم'), findsOneWidget);
  });
}
