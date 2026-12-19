import 'package:academy_app/screens/timers_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final h = HarvestClock.instance;
  late int clock;
  late List<(int, int, bool)> sent;

  setUp(() {
    h.reset();
    clock = 1000000;
    sent = [];
    h.now = () => clock;
    h.sink = ({int points = 0, int minutes = 0, bool done = false}) async =>
        sent.add((points, minutes, done));
  });
  tearDown(h.reset);

  const min = 60000;

  test('one point every 20 minutes, pauses do not count', () {
    h.start(60);
    expect(h.total, 3);
    clock += 19 * min;
    h.check();
    expect(h.harvested, 0);
    clock += 1 * min;
    h.check();
    expect(h.harvested, 1);
    expect(sent.last, (1, 20, false));
    h.pause();
    clock += 30 * min; // a long rest
    h.check();
    expect(h.harvested, 1);
    expect(h.leftMs, 40 * min);
    h.resume();
    clock += 25 * min; // left the page, came back: two blocks at once
    h.check();
    expect(h.harvested, 2);
    clock += 15 * min;
    h.check();
    expect(h.finished, isTrue);
    expect(h.harvested, 3);
    expect(sent.fold<int>(0, (a, x) => a + x.$1), 3);
    expect(sent.fold<int>(0, (a, x) => a + x.$2), 60);
    expect(sent.last.$3, isTrue);
    clock += 60 * min;
    h.check();
    expect(h.harvested, 3); // no more after the goal
  });

  test('ending early keeps the points and counts the minutes', () async {
    h.start(90);
    clock += 47 * min;
    await h.stop();
    expect(sent.fold<int>(0, (a, x) => a + x.$1), 2);
    expect(sent.fold<int>(0, (a, x) => a + x.$2), 47);
    expect(h.goal, 0);
  });

  test('a short session gives minutes but no points', () async {
    h.start(10);
    expect(h.total, 0);
    clock += 10 * min;
    h.check();
    expect(h.finished, isTrue);
    expect(sent, [(0, 10, true)]);
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('harvest page fits at $w and keeps the session', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (c) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(c).push(
                      MaterialPageRoute(builder: (_) => const HarvestPage()),
                    ),
                    child: const Text('افتح'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('افتح'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('ابدأ الحصاد'), findsOneWidget);
      await t.tap(find.text('40 د'));
      await t.pump();
      expect(find.textContaining('تحصدلك 2 نقاط'), findsOneWidget);
      await t.tap(find.byTooltip('أكثر'));
      await t.pump();
      expect(find.text('45'), findsOneWidget);
      await t.ensureVisible(find.text('ابدأ الحصاد'));
      await t.tap(find.text('ابدأ الحصاد'));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('حصدت 0 من 2'), findsOneWidget);
      clock += 21 * min;
      h.check();
      await t.pump();
      expect(find.text('حصدت 1 من 2'), findsOneWidget);
      await t.ensureVisible(find.text('وقّف شوية'));
      await t.tap(find.text('وقّف شوية'));
      await t.pump();
      expect(find.text('كمّل'), findsOneWidget);
      expect(t.takeException(), isNull);
      // leave the page and come back: the session is still there
      await t.drag(find.byType(ListView).first, const Offset(0, 2000));
      await t.pump();
      await t.tap(find.byTooltip('رجوع'));
      await t.pumpAndSettle();
      await t.tap(find.text('افتح'));
      await t.pumpAndSettle();
      expect(find.text('حصدت 1 من 2'), findsOneWidget);
      await t.ensureVisible(find.text('كمّل'));
      await t.tap(find.text('كمّل'));
      clock += 30 * min;
      h.check();
      await t.pump();
      expect(h.finished, isTrue);
      expect(find.text('جلسة جديدة'), findsOneWidget);
      expect(t.takeException(), isNull);
      h.clear();
      await t.pump(const Duration(seconds: 2));
    });
  }
}
