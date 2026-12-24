import 'package:academy_app/data/window_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const minute = 60000;
  int now = 0;
  final events = <WindowEntry>[];
  final devices = <String>[];
  bool online = true;
  Future<bool> post(String device, WindowEntry e) async {
    devices.add(device);
    events.add(e);
    return online;
  }

  Future<WindowClock> open([String? owner = 'student']) async {
    final c = WindowClock(owner: owner, now: () => now, sink: post);
    await c.load();
    return c;
  }

  setUp(() {
    now = 0;
    events.clear();
    devices.clear();
    online = true;
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'one point per completed 20 minutes, even with pauses and late ticks',
    () async {
      final c = await open();
      addTearDown(c.dispose);
      expect(c.next, '20:00');
      c.start(minutes: 90);
      now = 20 * minute - 1;
      c.tick();
      expect(c.next, '00:01');
      expect(c.earned, 0);
      c.pause();
      now += 90 * minute;
      c.tick();
      expect(c.elapsed, 20 * minute - 1);
      expect(events, isEmpty);
      c.start();
      now++;
      c.tick();
      c.tick();
      await c.settled;
      expect(c.earned, 1);
      expect(c.next, '20:00');
      expect(events.single.points, 1);
      now += 20 * minute;
      c.tick();
      await c.settled;
      expect(c.earned, 2);
      expect(events.length, 2);
      now += 23 * minute + 59999;
      expect(WindowClock.format(c.elapsed), '01:03:59');
      c.finish();
      c.finish();
      await c.settled;
      expect(c.active, false);
      expect(c.elapsed, 0);
      expect(c.history.single.ms, 64 * minute - 1);
      expect(c.history.single.points, 3);
      expect(events.map((e) => e.points), [1, 1, 1]);
      expect(events.map((e) => e.minutes), [20, 20, 23]);
      expect(events.map((e) => e.end), [false, false, true]);
    },
  );

  test('asleep: it stops at the session\'s end, «كمّل» goes on', () async {
    final c = await open();
    addTearDown(c.dispose);
    c.start(minutes: 50);
    now += 3 * 60 * minute;
    c.tick();
    await c.settled;
    expect(c.running, isFalse);
    expect(c.ended, isTrue);
    expect(c.elapsed, 50 * minute);
    expect(WindowClock.studying, isFalse);
    // more ticks: nothing more counts
    now += 60 * minute;
    c.tick();
    expect(c.elapsed, 50 * minute);
    c.start();
    expect(c.goal, 100);
    now += 20 * minute;
    c.tick();
    expect(c.elapsed, 70 * minute);
    c.finish();
    await c.settled;
    expect(c.history.single.ms, 70 * minute);
    expect(c.goal, 50);
  });

  test('an exact boundary can be saved after its point has synced', () async {
    final c = await open();
    addTearDown(c.dispose);
    c.start();
    now += 20 * minute;
    c.tick();
    await c.settled;
    c.finish();
    await c.settled;
    expect(events.map((e) => e.points), [1, 0]);
    expect(events.map((e) => e.minutes), [20, 0]);
    expect(events.last.end, isTrue);
    c.start();
    now += 19 * minute;
    c.finish();
    await c.settled;
    expect(events.last.points, 0);
    expect(events.last.minutes, 19);
    expect(c.history.first.points, 0);
  });

  test(
    'offline outbox survives restart with stable receipt, scoped to owner',
    () async {
      online = false;
      final c = await open();
      c.start(minutes: 90);
      now += 41 * minute;
      c.tick();
      await c.settled;
      expect(c.pending, 2);
      final event = events.single;
      c.dispose();
      await c.settled;
      online = true;
      now += 500 * minute;
      final other = await open('other');
      expect(other.needsSync, false);
      expect(other.active, false);
      other.dispose();
      final restored = await open();
      await restored.settled;
      expect(events, [event, event]);
      expect(devices.toSet(), hasLength(1));
      expect(restored.running, false);
      expect(restored.elapsed, 41 * minute);
      expect(restored.pending, 0);
      restored.start();
      now += 19 * minute;
      restored.finish();
      await restored.settled;
      expect(events.last.points, 1);
      expect(events.last.id, event.id + 1);
      restored.dispose();
      final finalClock = await open();
      addTearDown(finalClock.dispose);
      expect(finalClock.history.single.points, 3);
      expect(finalClock.history.single.ms, 60 * minute);
      expect(finalClock.active, false);
      expect(finalClock.needsSync, false);
    },
  );

  test(
    'guest history stays local and only keeps the most recent sessions',
    () async {
      final c = await open(null);
      addTearDown(c.dispose);
      for (int i = 0; i < 61; i++) {
        c.start();
        now += 20 * minute + i;
        c.finish();
      }
      await c.settled;
      expect(events, isEmpty);
      expect(c.history, hasLength(60));
      expect(c.history.first.ms, 20 * minute + 60);
      expect(c.history.first.points, 0);
    },
  );
}
