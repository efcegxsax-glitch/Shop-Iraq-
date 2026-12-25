import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/screens/sessions_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// جلساتي: one line per session, in studyLog/{uid}/{id}.
void main() {
  const min = 60000;
  final log = StudyLog.instance;
  var clock = DateTime(2026, 12, 25, 10).millisecondsSinceEpoch;
  String? me = 'u1';
  final put = <String, Map<String, Object>>{};

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    put.clear();
    clock = DateTime(2026, 12, 25, 10).millisecondsSinceEpoch;
    me = 'u1';
    log.now = () => clock;
    log.uid = () => me;
    log.debugPut = (p, v) async {
      put[p] = v;
      return true;
    };
  });
  tearDown(() => log.debugPut = null);

  void ruleOk(Map<String, Object> v, String path) {
    final s = v['s'] as int, e = v['e'] as int, m = v['m'] as int;
    expect(e - s, greaterThanOrEqualTo(m * min), reason: 'minutes fit');
    expect(e - s, lessThanOrEqualTo(86400000));
    expect(m, inInclusiveRange(1, 720));
    expect(RegExp(r'^studyLog/u1/[a-z0-9]{10,24}$').hasMatch(path), isTrue);
    expect((v['k'] as String).length, inInclusiveRange(2, 12));
  }

  test('a session counted bit by bit is one line at its end', () async {
    await log.track('room', minutes: 10, points: 1);
    clock += 10 * min;
    await log.track('room', minutes: 10, points: 1);
    expect(put, isEmpty);
    clock += 5 * min;
    await log.track('room', minutes: 5, end: true);
    expect(put.length, 1);
    final e = put.entries.single;
    ruleOk(e.value, e.key);
    expect(e.value['k'], 'room');
    expect(e.value['m'], 25);
    expect(e.value['p'], 2);
    expect(e.value['e'], clock);
  });

  test('left halfway: written once it has been still', () async {
    await log.track('glow', minutes: 20, points: 2);
    clock += 3 * 3600000;
    await log.settle();
    expect(put.length, 1);
    expect(put.values.single['m'], 20);
    // and a new one starts clean
    await log.track('glow', minutes: 5, end: true);
    expect(put.length, 2);
  });

  test('a new session after a long gap closes the old one first', () async {
    await log.track('harvest', minutes: 20);
    clock += 3 * 3600000;
    await log.track('harvest', minutes: 20, end: true);
    expect([for (final v in put.values) v['m']], [20, 20]);
  });

  test('two timers at once stay apart', () async {
    await log.track('room', minutes: 10);
    await log.track('compass', minutes: 20, end: true);
    await log.track('room', minutes: 5, end: true);
    expect(
      {for (final v in put.values) v['k']: v['m']},
      {'compass': 20, 'room': 15},
    );
  });

  test(
    'nothing for a guest, nothing under 1 minute, nothing unknown',
    () async {
      me = null;
      await log.track('room', minutes: 30, end: true);
      me = 'u1';
      await log.track('room', points: 0, end: true);
      await log.track('nope', minutes: 30, end: true);
      expect(put, isEmpty);
    },
  );

  test('signed out halfway: not written to the next account', () async {
    await log.track('room', minutes: 30);
    me = 'u2';
    await log.track('room', minutes: 5, end: true);
    expect(put.keys.every((k) => k.startsWith('studyLog/u2/')), isTrue);
    expect(put.values.single['m'], 5);
  });

  test('a whole focus round at once, and a cap of 720 minutes', () async {
    await log.line('timer', start: clock - 25 * min, end: clock, minutes: 25);
    await log.line(
      'flight',
      start: clock - 900 * min,
      end: clock,
      minutes: 900,
    );
    for (final e in put.entries) {
      ruleOk(e.value, e.key);
    }
    expect([for (final v in put.values) v['m']], [25, 720]);
  });

  testWidgets('جلساتي: today, the week, the timer used most, by day', (
    t,
  ) async {
    final d = DateTime(2026, 12, 25, 11).millisecondsSinceEpoch;
    StudyLine l(String k, int end, int m, int p) => StudyLine(
      id: '$end$k',
      kind: k,
      start: end - m * min,
      end: end,
      minutes: m,
      points: p,
    );
    final day = const Duration(days: 1).inMilliseconds;
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SessionsPage(
            today: DateTime(2026, 12, 25),
            sample: [
              l('room', d, 50, 5),
              l('baghdad', d - 3 * 3600000, 25, 2),
              l('room', d - day, 90, 9),
              l('flight', d - 30 * day, 300, 0),
            ],
          ),
        ),
      ),
    );
    await t.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('sessions-today')),
        matching: find.text('ساعة و15 د'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('sessions-week')),
        matching: find.text('ساعتين و45 د'),
      ),
      findsOneWidget,
    );
    expect(find.text('أكثر مؤقت هذا الأسبوع: غرفتي'), findsOneWidget);
    expect(find.text('اليوم'), findsWidgets);
    await t.scrollUntilVisible(
      find.text('البارحة'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('البارحة'), findsOneWidget);
    expect(find.text('مطر بغداد'), findsOneWidget);
    expect(find.text('+5 نقطة'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('جلساتي: none yet', (t) async {
    await t.pumpWidget(const MaterialApp(home: SessionsPage(sample: [])));
    await t.pump();
    expect(find.textContaining('بعد ما عندك جلسات'), findsOneWidget);
  });

  test('the subject goes with the session, and a new one closes it', () async {
    await log.setSubject('الفيزياء');
    await log.track('room', minutes: 20);
    clock += 20 * min;
    await log.setSubject('الكيمياء');
    expect(put, hasLength(1));
    expect(put.values.single['sub'], 'الفيزياء');
    expect(put.values.single['m'], 20);
    await log.track('room', minutes: 15, end: true);
    final last = put.values.last;
    expect(last['sub'], 'الكيمياء');
    expect(last['m'], 15);
    await log.setSubject('');
    await log.track('glow', minutes: 10, end: true);
    expect(put.values.last.containsKey('sub'), isFalse);
    expect(
      (await SharedPreferences.getInstance()).getString('isp_subject'),
      '',
    );
  });

  testWidgets('جلساتي: the subject on the line and by subject', (t) async {
    final today = DateTime(2026, 12, 25, 20);
    StudyLine l(int h, int m, String sub) => StudyLine(
      id: 'l$h$sub',
      kind: 'timer',
      start: DateTime(2026, 12, 25, h).millisecondsSinceEpoch - m * min,
      end: DateTime(2026, 12, 25, h).millisecondsSinceEpoch,
      minutes: m,
      points: 0,
      sub: sub,
    );
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SessionsPage(
            sample: [
              l(9, 50, 'الرياضيات'),
              l(12, 30, 'العربي'),
              l(15, 40, 'الرياضيات'),
            ],
            today: today,
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.byKey(const Key('sessions-by-subject')), findsOneWidget);
    expect(find.text('1:30'), findsOneWidget, reason: 'math: 90 minutes');
    await t.scrollUntilVisible(
      find.text('المؤقت · العربي'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('المؤقت · العربي'), findsOneWidget);
  });
}
