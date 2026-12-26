import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/my_room.dart';
import 'package:academy_app/data/one_timer.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/data/shan.dart';
import 'package:academy_app/screens/timers_page.dart';
import 'package:academy_app/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One timer at a time, and the panel's order to end it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final puts = <String, Object?>{};
  Object? order;
  var free = true;

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    puts.clear();
    order = null;
    free = true;
    OneTimer.debugReset();
    OneTimer.debugGet = (_) async => order;
    OneTimer.debugPut = (p, v) async {
      puts[p] = v;
      return true;
    };
    OneTimer.debugFree = () async => free;
    HarvestClock.instance.sink = ({
      points = 0,
      minutes = 0,
      done = false,
    }) async {};
    await OneTimer.start();
  });
  tearDown(() async {
    await HarvestClock.instance.stop();
    OneTimer.debugReset();
    Auth.instance.uid = null;
  });

  test('a second timer is refused while one runs', () async {
    final s = ShanTimer(), r = RoomTimer();
    await s.start();
    expect(OneTimer.kinds(), ['shan']);
    await r.start();
    expect(r.run, isNull);
    HarvestClock.instance.start(60);
    expect(HarvestClock.instance.running, isFalse);
    // paused: the other may run, and then the first can't go on
    await s.pause();
    await r.start();
    expect(r.running, isTrue);
    await s.resume();
    expect(s.run!.running, isFalse);
    expect(OneTimer.kinds(), ['room']);
    await r.finish();
    await s.finish();
    s.dispose();
    r.dispose();
  });

  test('a run left going with its page closed counts too', () async {
    final s = ShanTimer();
    await s.start();
    s.dispose(); // the page closed, the clock on the wall goes on
    expect(OneTimer.kinds(), ['shan']);
    HarvestClock.instance.start(60);
    expect(HarvestClock.instance.running, isFalse);
    await OneTimer.stopKind('shan');
    expect(OneTimer.kinds(), isEmpty);
    HarvestClock.instance.start(60);
    expect(HarvestClock.instance.running, isTrue);
  });

  test('a timer started while another phone studies ends at once', () async {
    free = false;
    HarvestClock.instance.start(60);
    await settle();
    expect(HarvestClock.instance.running, isFalse);
  });

  test('counting places wait for the other timer, not for themselves', () {
    expect(OneTimer.counts('rooms', true, false), isTrue);
    HarvestClock.instance.start(60);
    expect(OneTimer.counts('rooms', true, false), isFalse);
    expect(OneTimer.counts('rooms', true, true), isTrue);
    expect(OneTimer.counts('rooms', false, true), isFalse);
  });

  test('two left running from before: one stays, the panel hears', () async {
    Auth.instance.uid = 'u1';
    OneTimer.on = false; // the old version: nothing refused
    final s = ShanTimer(), r = RoomTimer();
    await s.start();
    await r.start();
    OneTimer.on = true;
    expect(OneTimer.kinds(), ['shan', 'room']);
    await OneTimer.onlyOne();
    expect(OneTimer.kinds(), ['shan']);
    final up = puts[''] as Map;
    final row = up.entries.firstWhere((e) => '${e.key}'.startsWith('tamper/'));
    expect((row.value as Map)['k'], 'two_timers');
    expect((row.value as Map)['d'], 'شناشيل + غرفتي');
    await s.finish();
    s.dispose();
    r.dispose();
  });

  testWidgets('the panel ends the timer once, with its message', (t) async {
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        scaffoldMessengerKey: appMessengerKey,
        home: const Scaffold(body: SizedBox()),
      ),
    );
    Auth.instance.uid = 'u1';
    HarvestClock.instance.start(60);
    await t.pump();
    order = {'at': Points.instance.now(), 'm': 'شغّلت مؤقتين بنفس الوقت'};
    OneTimer.checkStop();
    await t.pumpAndSettle();
    expect(HarvestClock.instance.running, isFalse);
    expect(find.text('الإدارة أنهت مؤقتك'), findsOneWidget);
    expect(find.text('شغّلت مؤقتين بنفس الوقت'), findsOneWidget);
    expect(puts.containsKey('timerStop/u1/done'), isTrue);
    await t.tap(find.text('فهمت'));
    await t.pumpAndSettle();
    // the same order doesn't touch the next one
    HarvestClock.instance.start(60);
    await OneTimer.checkStop();
    expect(HarvestClock.instance.running, isTrue);
    await HarvestClock.instance.stop();
    // refused, with the name of the one that runs and a way to end it
    HarvestClock.instance.start(60);
    expect(OneTimer.ok('compass'), isFalse);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('ساعة الحصاد'), findsOneWidget);
    await t.tap(find.text('أنهيه'));
    await t.pumpAndSettle(const Duration(seconds: 1));
    expect(HarvestClock.instance.running, isFalse);
    await t.pump(const Duration(seconds: 10));
  });
}
