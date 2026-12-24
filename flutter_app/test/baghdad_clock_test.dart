import 'package:academy_app/data/baghdad_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const min = 60000;
  late int t;
  late BaghdadClock c;
  late List<(int, int, bool)> credits;
  var accepted = true;

  BaghdadClock make([String? uid = 'first']) => BaghdadClock(
    owner: uid,
    now: () => t,
    award: (points, minutes, end) async {
      credits.add((points, minutes, end));
      return accepted;
    },
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    t = DateTime.utc(2026, 12, 21, 7).millisecondsSinceEpoch;
    credits = [];
    accepted = true;
    c = make();
    await c.load();
  });
  tearDown(() => c.dispose());

  test('focus excludes pauses, restores once, settles the remainder', () async {
    expect(c.text, '25:00');
    c.start();
    t += 9 * min;
    c.pause();
    t += 60 * min;
    c.tick();
    expect(c.text, '16:00');
    expect(credits, isEmpty);
    c.start();
    t += min;
    c.tick();
    c.tick();
    await c.settled;
    expect(credits, [(1, 10, false)]);
    c.dispose();
    t += 19 * min;
    c = make();
    await c.load();
    await c.settled;
    expect(c.finished, isTrue);
    expect(c.earned, 2);
    expect(c.text, '00:00');
    expect(credits, [(1, 10, false), (1, 15, true)]);
    c.dispose();
    c = make();
    await c.load();
    c.tick();
    c.reset();
    await c.settled;
    expect(credits.length, 2);
  });

  test('no study or points for breaks and guest accounts', () async {
    c.choose(30, isRest: true);
    c.start();
    t += 31 * min;
    c.tick();
    await c.settled;
    expect(c.finished, isTrue);
    c.dispose();
    c = make(null);
    await c.load();
    c.start();
    t += 30 * min;
    c.tick();
    await c.settled;
    expect(credits, isEmpty);
    expect(c.earned, 0);
  });

  test('early reset counts the time once, not the unstudied part', () async {
    c.start();
    t += 13 * min;
    c.pause();
    t += 13 * min;
    c.reset();
    c.reset();
    await c.settled;
    expect(credits, [(1, 10, false), (0, 3, true)]);
    expect(c.today, 1);
  });

  test('a corrected clock cannot post negative study minutes', () async {
    c.start();
    t += 10 * min;
    c.tick();
    t -= min;
    c.reset();
    await c.settled;
    expect(credits, [(1, 10, false), (0, 0, true)]);
  });

  test('daily cap and Baghdad midnight even when returning late', () async {
    for (final m in [90, 90, 90, 90, 60]) {
      c.choose(m, isRest: false);
      c.start();
      t += min * m;
      c.tick();
      await c.settled;
    }
    expect(c.today, 40);
    t = DateTime.utc(2026, 12, 21, 20, 45).millisecondsSinceEpoch;
    c.choose(25, isRest: false);
    c.start();
    t += min * 75;
    c.tick();
    await c.settled;
    expect(c.today, 1);
    expect(c.earned, 1);
    expect(credits.last, (1, 25, true));
  });

  test(
    'retry does not duplicate minutes or leak to a different account',
    () async {
      accepted = false;
      c.start();
      t += 11 * min;
      c.tick();
      await c.settled;
      expect(c.pending, 1);
      c.dispose();
      c = make('second');
      await c.load();
      expect(c.pending, 0);
      expect(c.text, '25:00');
      c.dispose();
      accepted = true;
      c = make();
      await c.load();
      c.retry();
      await c.settled;
      expect(c.pending, 0);
      expect(credits, [(1, 10, false), (1, 0, false)]);
    },
  );
}
