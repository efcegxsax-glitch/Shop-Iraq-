// Every study timer's minutes reach the ranking (leaderboard/{uid}/wm|sm),
// through a small copy of the database with the live rule on them: a write
// adds at most the minutes that passed since the last one (LB_CLOCK).
import 'dart:convert';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/baghdad_clock.dart';
import 'package:academy_app/data/city_study.dart';
import 'package:academy_app/data/gather.dart';
import 'package:academy_app/data/glow.dart';
import 'package:academy_app/data/my_room.dart';
import 'package:academy_app/data/one_timer.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/data/room_earn.dart';
import 'package:academy_app/data/shan.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/data/timer_count.dart';
import 'package:academy_app/data/window_clock.dart';
import 'package:academy_app/screens/compass_page.dart';
import 'package:academy_app/screens/timer_page.dart';
import 'package:academy_app/screens/timers_page.dart';
import 'package:academy_app/screens/yt_study_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const min = 60000;
final _start = DateTime(2026, 12, 30, 10).millisecondsSinceEpoch;
int clock = _start;
final db = <String, dynamic>{};
int refused = 0;

dynamic _value(dynamic v, dynamic cur) {
  if (v is Map && v['.sv'] == 'timestamp') return clock;
  if (v is Map && v['.sv'] is Map) {
    return (cur is num ? cur : 0) + ((v['.sv'] as Map)['increment'] as num);
  }
  return v;
}

dynamic _read(String p) {
  if (db.containsKey(p)) return db[p];
  final out = <String, dynamic>{
    for (final e in db.entries)
      if (e.key.startsWith('$p/') &&
          !e.key.substring(p.length + 1).contains('/'))
        e.key.substring(p.length + 1): e.value,
  };
  return out.isEmpty ? null : out;
}

Future<http.Response> _server(http.Request q) async {
  if (q.method == 'POST') {
    return http.Response(
      '{"id_token":"x","refresh_token":"x","expires_in":"360000"}',
      200,
    );
  }
  final p = Uri.decodeFull(q.url.path)
      .replaceFirst('/', '')
      .replaceFirst(RegExp(r'\.json$'), '');
  const h = {'etag': 'e', 'content-type': 'application/json; charset=utf-8'};
  if (q.method == 'GET') {
    return http.Response(jsonEncode(_read(p)), 200, headers: h);
  }
  final b = jsonDecode(q.body);
  if (q.method == 'PUT') {
    b == null ? db.remove(p) : db[p] = _value(b, null);
    return http.Response(q.body, 200, headers: h);
  }
  final up = {
    for (final e in (b as Map).entries)
      (p.isEmpty ? '${e.key}' : '$p/${e.key}'): e.value,
  };
  final wt = db['leaderboard/student/wt'];
  for (final e in up.entries) {
    if (!RegExp(r'^leaderboard/student/(wm|sm)/').hasMatch(e.key)) continue;
    final more = (e.value as num) - ((db[e.key] ?? 0) as num);
    if (more > (wt is num ? (clock - wt) / min : 180)) {
      refused++;
      return http.Response('{"error":"Permission denied"}', 401);
    }
  }
  up.forEach((k, v) => db[k] = _value(v, db[k]));
  return http.Response('{}', 200);
}

num _sum(String re) => db.entries
    .where((e) => RegExp(re).hasMatch(e.key) && e.value is num)
    .fold<num>(0, (a, e) => a + (e.value as num));
num get week => _sum(r'^leaderboard/student/wm/');
num get month => _sum(r'^leaderboard/student/sm/');
num get points => _sum(r'^leaderboard/student/points$');
List<Map> get lines => [
  for (final e in db.entries)
    if (e.key.startsWith('studyLog/student/') && e.value is Map) e.value as Map,
];

/// Minutes, points, sessions and end times المؤقت sent.
final sent = <(int, int, bool, int)>[];

Future<void> _settle() async {
  for (var i = 0; i < 60; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = MockClient(_server);

  /// [f] with a signed-in student, an empty database and a clock of its own.
  Future<void> on(Future<void> Function() f) => http.runWithClient(() async {
    clock = _start;
    SharedPreferences.setMockInitialValues({
      'auth_uid': 'student',
      'auth_refresh': 'x',
    });
    Auth.instance.clientForTest = client;
    StudyLog.instance.debugResetQueue();
    Points.instance.wall = () => clock;
    Points.instance.steady = () => clock;
    Points.instance.debugServer = () async => clock;
    await Auth.instance.restore();
    db
      ..clear()
      ..['users/student/points'] = 0;
    refused = 0;
    await f();
  }, () => client);

  Future<void> pass(int mins, void Function() tick) async {
    for (var i = 0; i < mins; i++) {
      clock += min;
      tick();
      await _settle();
    }
  }

  /// What the clock held back comes when the app is opened again.
  Future<void> all(int minutes) async {
    await _settle();
    expect(week, greaterThanOrEqualTo(minutes - 12));
    clock += 20 * min;
    await Points.instance.flushRanking();
    await _settle();
    expect(week, minutes);
    expect(month, minutes);
    expect(refused, 0);
  }

  group('an hour in each timer is an hour in the ranking:', () {
    test(
      'غرفتي',
      () => on(() async {
        final t = RoomTimer(sync: false);
        await t.load();
        await t.start(minutes: 90);
        await pass(60, t.debugTick);
        await t.finish();
        await all(60);
      }),
    );
    test(
      'ضوّي العراق',
      () => on(() async {
        final t = GlowTimer();
        await t.load();
        await t.start('بغداد', minutes: 90);
        await pass(60, t.debugTick);
        await t.finish();
        await all(60);
      }),
    );
    test(
      'شناشيل',
      () => on(() async {
        final t = ShanTimer(sync: false);
        await t.load();
        await t.start(minutes: 90);
        await pass(60, t.debugTick);
        await t.finish();
        await all(60);
      }),
    );
    test(
      'شباك العاصفة',
      () => on(() async {
        final t = WindowClock(owner: 'student', now: () => clock);
        addTearDown(t.dispose);
        await t.load();
        t.start(minutes: 90);
        await pass(60, t.tick);
        t.finish();
        await t.settled;
        await all(60);
      }),
    );
    test(
      'مطر بغداد',
      () => on(() async {
        final t = BaghdadClock(owner: 'student', now: () => clock);
        addTearDown(t.dispose);
        await t.load();
        t.start();
        await pass(t.duration ~/ min, t.tick);
        await all(t.duration ~/ min);
      }),
    );
    test(
      'ساعة الحصاد',
      () => on(() async {
        final t = HarvestClock.instance..start(60);
        await pass(60, t.check);
        await all(60);
        await t.stop();
      }),
    );
    test(
      'بوصلة الدراسة',
      () => on(() async {
        final t = CompassClock.instance..start(60);
        await pass(60, t.check);
        await all(60);
        await t.stop();
      }),
    );
    test(
      'غرفتنا',
      () => on(() async {
        final e = RoomEarn();
        for (var i = 0; i < 60; i++) {
          clock += min;
          await e.minute();
          await _settle();
        }
        await e.leave();
        await all(60);
      }),
    );
    test(
      'تجمع دراسي',
      () => on(() async {
        clock += 60 * min;
        expect(await GtApi.pay('g', 60, 0), 60);
        expect(points, 60);
        await all(60);
      }),
    );
    test(
      'بغداد تنوّر, with its points',
      () => on(() async {
        final b = await CityBook.load(at: clock);
        b.run = CityRun('الفيزياء', const [
          CityStep('أ', 30),
          CityStep('ب', 30),
        ])..start(clock);
        clock += 30 * min;
        await b.finish(clock);
        await _settle();
        expect(points, 1);
        b.run!.start(clock);
        clock += 30 * min;
        await b.finish(clock);
        await _settle();
        expect(points, 3); // 60 minutes, not 20 + 20
        await b.sync();
        expect(lines.map((l) => l['m']), [30, 30]);
        expect(lines.map((l) => l['p']), [1, 2]);
        await all(60);
      }),
    );
  });

  group('a session of a timer beside a video or a call', () {
    test(
      'keeps its time; the points already paid are not paid twice',
      () => on(() async {
        final p = Points.instance;
        clock += 60 * min;
        await p.credit(5, clock - 20 * min); // the video paid for these
        final s = await p.session(60);
        expect(s, (paid: 55, time: 60));
        expect(Points.sessionNote(60, s), contains('وقتك انحسب كله'));
        // the video asks after the session: nothing left to pay
        expect(await p.credit(5), 0);
      }),
    );
    test(
      'two timers over the same time count it once',
      () => on(() async {
        final p = Points.instance;
        clock += 60 * min;
        expect(await p.session(60), (paid: 60, time: 60));
        clock += 10 * min;
        final s = await p.session(30);
        expect(s, (paid: 10, time: 10));
        expect(Points.sessionNote(30, s), contains('10 دقيقة بس'));
        expect(await p.session(30), (paid: 0, time: 0));
        expect(Points.sessionNote(25, (paid: 25, time: 25)), isNull);
      }),
    );
  });

  test('يوتيوب دراسة: five minutes at a time, none beside a timer', () {
    final m = YtMinutes();
    var got = 0;
    for (var s = 0; s < 12 * 60; s++) {
      m.add(1000, free: true);
      final n = m.take();
      expect(n, anyOf(0, 5));
      got += n;
    }
    expect(got, 10);
    for (var s = 0; s < 30 * 60; s++) {
      m.add(1000, free: false);
    }
    expect(m.take(), 0);
    expect(m.take(end: true), 2);
    expect(m.take(end: true), 0);
    expect(m.sent, 12);
  });

  group('المؤقت', () {
    setUp(() {
      sent.clear();
      TimerCount.sink = (m, p, end, at) async => sent.add((m, p, end, at));
    });
    tearDown(() => TimerCount.sink = TimerCount.toAccount);
    Map<String, dynamic> run(String ph, int total, {int left = -1}) => {
      'ph': ph,
      'round': 1,
      'running': false,
      'total': total * min,
      'left': (left < 0 ? total : left) * min,
      'end': 0,
      'log': 0,
      'fin': false,
    };

    test('a break counts nothing; a round counts 90 minutes at most', () {
      final r = run('s', 15)
        ..['running'] = true
        ..['end'] = clock;
      expect(TimerCount.take(r, clock, all: true), isNull);
      final long = run('f', 180)
        ..['running'] = true
        ..['end'] = clock + 180 * min;
      expect(TimerCount.take(long, clock + 150 * min)!.minutes, 90);
      expect(TimerCount.take(long, clock + 180 * min, all: true), isNull);
      final sw = {'ph': 'sw', 'running': true, 'acc': 0, 't0': clock, 'log': 0};
      final g = TimerCount.take(sw, clock + 600 * min, all: true)!;
      expect((g.minutes, g.points, g.at), (90, 4, clock + 90 * min));
    });

    test('a run saved by an older version never pays for old time', () {
      final sw = {'ph': 'sw', 'running': false, 'acc': 3000 * min, 't0': 0};
      expect(TimerCount.take(sw, clock, all: true), isNull);
      final f = {
        'ph': 'f',
        'running': true,
        'total': 25 * min,
        'left': 0,
        'end': clock,
      };
      expect(TimerCount.take(f, clock, all: true)!.minutes, 25);
    });

    test(
      'with its page closed, once',
      () => on(() async {
        final p = await SharedPreferences.getInstance();
        final end = clock + 25 * min;
        await p.setString(
          TimerCount.key,
          jsonEncode({
            'mode': 'focus',
            'runs': {
              'focus': run('f', 25)
                ..['running'] = true
                ..['end'] = end,
            },
          }),
        );
        clock += 10 * min;
        await TimerCount.settleSaved();
        expect(sent, isEmpty);
        clock += 11 * min;
        await TimerCount.settleSaved();
        expect(sent, [(21, 1, false, clock)]);
        clock += 120 * min;
        await TimerCount.settleSaved();
        await TimerCount.settleSaved();
        expect(sent.skip(1), [(4, 0, false, end)]);
        // nothing while a page is open: it counts for itself
        TimerCount.open++;
        addTearDown(() => TimerCount.open--);
        await p.setString(
          TimerCount.key,
          '{"runs":{"cd":{"ph":"cd","log":0,'
          '"running":false,"total":${30 * min},"left":0}}}',
        );
        await TimerCount.settleSaved();
        expect(sent, hasLength(2));
      }),
    );

    Future<void> open(WidgetTester t, String mode, Map runs) async {
      Points.instance.wall = () => clock;
      Points.instance.steady = () => clock;
      SharedPreferences.setMockInitialValues({
        TimerCount.key: jsonEncode({
          'mode': mode,
          'cd': 1800,
          'cfg': {'auto': false, 'sound': false, 'vib': false},
          'runs': runs,
        }),
      });
      await t.pumpWidget(const MaterialApp(home: TimerPage()));
      await t.pump(const Duration(milliseconds: 300));
    }

    Future<void> go(WidgetTester t, int minutes) async {
      clock += minutes * min;
      await t.pump(const Duration(milliseconds: 300));
    }

    int total() => sent.fold(0, (a, e) => a + e.$1);

    testWidgets('a focus round, then its break, then the next', (t) async {
      await open(t, 'focus', {});
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 19);
      expect(sent, isEmpty);
      await go(t, 1);
      expect(sent.map((e) => (e.$1, e.$2, e.$3)), [(20, 1, false)]);
      await go(t, 5);
      expect(sent.last, (5, 0, true, clock));
      expect(find.text('راحة قصيرة'), findsOneWidget);
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 5);
      expect(total(), 25);
      // the next round: 5 left from the last one make a point at 15
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 25);
      expect(total(), 50);
      expect(sent.fold(0, (a, e) => a + e.$2), 2);
      expect(sent.where((e) => e.$3), hasLength(2));
      await t.pumpWidget(const SizedBox());
      expect(TimerCount.open, 0);
    });

    testWidgets('a pause, a reset and a skip keep what was studied', (t) async {
      await open(t, 'focus', {});
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 7);
      await t.tap(find.byIcon(Icons.pause_rounded));
      await t.pump();
      expect(total(), 7);
      await go(t, 40); // paused: nothing
      expect(total(), 7);
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 4);
      await t.tap(find.byTooltip('تخطي'));
      await t.pump();
      expect(total(), 11);
      expect(sent.last.$3, isTrue);
      await t.tap(find.byTooltip('تخطي')); // the break
      await t.pump();
      expect(total(), 11);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the countdown and the stopwatch', (t) async {
      await open(t, 'cd', {});
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 30);
      expect(total(), 30);
      expect(sent.where((e) => e.$3), hasLength(1));
      await go(t, 30);
      await t.tap(find.text('ساعة توقيت'));
      await t.pump();
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      await go(t, 200);
      expect(total(), 30 + 90); // left on: its first 90 minutes
      await t.tap(find.byIcon(Icons.pause_rounded));
      await t.pump();
      expect(total(), 120);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a round that ended with the app closed', (t) async {
      final end = clock - 60 * min;
      await open(t, 'focus', {
        'focus': run('f', 25)
          ..['running'] = true
          ..['end'] = end,
      });
      expect(sent, [(25, 1, true, end)]);
      await go(t, 1);
      expect(sent, hasLength(1));
      await t.pumpWidget(const SizedBox());
    });

    test(
      'to the ranking, the points and one line in جلساتي',
      () => on(() async {
        TimerCount.sink = TimerCount.toAccount;
        final start = clock;
        clock += 20 * min;
        await TimerCount.send(20, 1, false, clock);
        clock += 5 * min;
        await TimerCount.send(5, 0, true, clock);
        await _settle();
        expect(points, 1);
        expect(lines.single, containsPair('k', 'timer'));
        expect(lines.single, containsPair('m', 25));
        expect(lines.single, containsPair('s', start));
        expect(lines.single, containsPair('e', clock));
        await all(25);
      }),
    );
  });

  group('بغداد تنوّر is one of the timers', () {
    setUp(OneTimer.debugReset);
    tearDown(OneTimer.debugReset);
    test(
      'it holds the others back with its page closed, not in a break',
      () => on(() async {
        OneTimer.debugGet = (_) async => null;
        OneTimer.debugFree = () async => true;
        await OneTimer.start();
        final b = await CityBook.load(at: clock);
        b.run = CityRun('', const [CityStep('أ', 50)])..start(clock);
        await b.save();
        expect(OneTimer.kinds(), ['lights']);
        expect(OneTimer.other('compass'), 'lights');
        expect(OneTimer.other('lights'), isNull);
        clock += 10 * min;
        await OneTimer.stopKind('lights');
        await _settle();
        expect(OneTimer.kinds(), isEmpty);
        expect(week, 10);
        expect(lines.single['m'], 10);
        b.run = CityRun('', const [CityStep('راحة', 5, rest: true)])
          ..start(clock);
        await b.save();
        expect(OneTimer.kinds(), isEmpty);
      }),
    );
  });
}
