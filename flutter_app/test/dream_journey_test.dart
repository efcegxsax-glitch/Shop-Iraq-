import 'dart:convert';

import 'package:academy_app/data/dream_journey.dart';
import 'package:academy_app/data/grades.dart';
import 'package:academy_app/data/uni.dart';
import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/screens/dream_journey_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final goal = DreamGoal(uniColleges.first, uniUnis.first, 95);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Destination uses the existing college and campus catalog', () async {
    expect(DreamGoal.parse(goal.id)?.campus.name, 'جامعة بغداد');
    expect(DreamGoal.parse('med.tec.95'), isNull);
    expect(DreamGoal.parse('med.bgd.110'), isNull);
    expect(DreamGoal.parse('x'), isNull);
    final p = await SharedPreferences.getInstance();
    await p.setString('isp_uni', jsonEncode({'dream': 'pharm'}));
    expect(DreamGoal.suggested(p).course.id, 'pharm');
  });
  test(
    'Average takes the latest recorded mark of each graded subject only',
    () {
      final book = GradeBook.fresh();
      expect(DreamStats.latestAverage(book), isNull);
      book.set('الأحياء', 0, '70');
      book.set('الأحياء', 2, '90');
      book.set('العربي', 1, '91');
      expect(DreamStats.latestAverage(book), 90.5);
      book.set('العربي', 2, '0');
      expect(DreamStats.latestAverage(book), 45);
    },
  );
  test('Both study time and the grade milestone are required', () {
    expect(const DreamStats(30, null).ready(0, 95), isTrue);
    expect(const DreamStats(300, null).ready(1, 95), isFalse);
    expect(const DreamStats(119, 98).ready(1, 95), isFalse);
    expect(const DreamStats(120, 75).ready(1, 95), isTrue);
    expect(const DreamStats(1200, 94.9).ready(4, 95), isFalse);
    expect(const DreamStats(1200, 95).ready(4, 95), isTrue);
    expect(const DreamStats(1201, 99).ready(5, 95), isFalse);
  });
  test('Medals persist per user and goal, in order and only once', () async {
    final p = await SharedPreferences.getInstance();
    final j = DreamJournal(p, 'a');
    await j.select(goal);
    const s = DreamStats(1200, 96);
    expect(await j.collect(goal, s, 1), isFalse);
    expect(await j.collect(goal, const DreamStats(29, 99), 0), isFalse);
    for (var i = 0; i < 5; i++) {
      expect(await j.collect(goal, s, i), isTrue);
      expect(await j.collect(goal, s, i), isFalse);
    }
    final second = DreamJournal(p, 'b'), again = DreamJournal(p, 'a');
    expect(again.earned(goal), 5);
    expect(again.chosen?.id, goal.id);
    expect(again.earned(DreamGoal(goal.course, goal.campus, 99)), 0);
    expect(second.chosen, isNull);
    expect(second.earned(goal), 0);
  });

  for (final size in [
    const Size(320, 640),
    const Size(396, 858),
    const Size(800, 1100),
  ]) {
    testWidgets('Choose, fly and receive the first medal on $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      final auth = Auth.instance;
      StudyLog.instance.debugResetQueue();
      StudyLog.instance.now = () => 1700000000000;
      final p = await SharedPreferences.getInstance();
      await p.setString('auth_uid', 'test');
      await p.setString('auth_refresh', 'test');
      await p.setString('isp_grades', jsonEncode(GradeBook.fresh().toJson()));
      auth.clientForTest = MockClient((r) async {
        if (r.url.path.endsWith('/token')) {
          return http.Response(
            jsonEncode({
              'id_token': 'demo',
              'refresh_token': 'test',
              'expires_in': '3600',
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            's': {'k': 'timer', 'm': 60, 'e': 1700000000000},
          }),
          200,
        );
      });
      await auth.restore();
      final reduce = size.width == 320;
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData.fromView(t.view).copyWith(
              disableAnimations: reduce,
              textScaler: TextScaler.linear(reduce ? 1.3 : 1),
            ),
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: DreamJourneyPage(),
            ),
          ),
        ),
      );
      Future<void> step([int ms = 100]) async {
        await t.pump();
        await t.pump(Duration(milliseconds: ms));
        await t.pump();
      }

      await step();
      expect(find.text('اختار حلمك'), findsOneWidget);
      await t.tap(find.byKey(const Key('target-up')));
      await step();
      await t.tap(find.byKey(const Key('journey-go')));
      await step(1600);
      expect(find.text('كلية الطب'), findsOneWidget);
      expect(find.text('انطلق للمحطة'), findsOneWidget);
      await t.tap(find.byKey(const Key('dream-action')));
      await step(2500);
      await step(1800);
      expect(find.text('وسام جناح البداية'), findsOneWidget);
      await t.tap(find.byKey(const Key('dream-continue')));
      await step(500);
      expect(find.text('المثابرة'), findsOneWidget);
      final j = DreamJournal(p, 'test');
      expect(j.chosen!.target, 96);
      expect(j.earned(j.chosen!), 1);
      await t.tap(find.byTooltip('أوسمتي'));
      await step(500);
      expect(find.text('أوسمة الرحلة'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
