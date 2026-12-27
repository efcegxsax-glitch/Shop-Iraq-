import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:academy_app/data/city_study.dart';
import 'package:academy_app/data/city_presence.dart';
import 'package:academy_app/screens/city_pages.dart';
import 'package:academy_app/widgets/my_room_sound/room_wav.dart';
import 'package:academy_app/widgets/screen_on.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ScreenOn.enabled = false;
  });
  const minute = 60000;
  final t = DateTime(2026, 12, 25, 10).millisecondsSinceEpoch;
  CityRun plan() => CityRun('الفيزياء', rescuePlan('الفيزياء', 55, []));

  test('rescue plan respects the whole budget, focus cap and chapters', () {
    expect(plan().steps.map((s) => s.minutes), [25, 5, 25]);
    for (int i = 10; i <= 720; i++) {
      final steps = rescuePlan('الكيمياء', i, ['أ', 'ب', 'ج']);
      expect(steps.fold<int>(0, (a, b) => a + b.minutes), i);
      expect(steps.every((s) => s.minutes > 0 && s.minutes <= 90), isTrue);
      expect(steps.first.name, startsWith('أ'));
      expect(steps.last.name, 'أسئلة وزارية');
    }
  });
  test('pause, restore and late resume stop at one step; no break credit', () {
    final original = plan()
      ..start(t)
      ..pause(t + minute * 4);
    final r = CityRun.decode(original.encode());
    expect(r.left(t + minute * 22), minute * 21);
    r.start(t + minute * 23);
    final l = r.close(t + minute * 100)!;
    expect(l.end, t + minute * 44);
    expect(l.minutes, 25);
    expect(l.sub, 'الفيزياء');
    expect(r.playing, isFalse);
    expect(r.close(t + minute * 110), isNull);
    r.start(t + minute * 110);
    expect(r.close(t + minute * 115), isNull);
    expect(r.completed, 25);
    r.start(t + minute * 116);
    expect(r.close(t + minute * 141)?.minutes, 25);
    expect(r.done, isTrue);
    expect(r.completed, 50);
    expect(r.close(t + minute * 155, end: true), isNull);
  });
  test('early finish saves only full focus minutes', () {
    final r = plan()..start(t);
    expect(r.close(t + minute * 2 - 1, end: true)?.minutes, 1);
    expect(r.done, isTrue);
  });
  test('progress combines other timers and local lines exactly once', () async {
    final book = await CityBook.load(at: t);
    book.run = plan()..start(t);
    await book.finish(t + 25 * minute);
    final line = book.recent.single;
    book.merge([
      line,
      StudyLine(
        id: 'other',
        kind: 'window',
        start: t - 25 * minute,
        end: t,
        minutes: 25,
        points: 1,
      ),
    ]);
    expect(book.today, 50);
    expect(book.ready, isTrue);
    expect(await book.claim(t), isTrue);
    final again = await CityBook.load(at: t);
    expect(again.count, 1);
    expect(await again.claim(t), isFalse);
    again.roll(t + const Duration(days: 1).inMilliseconds);
    expect(again.today, 0);
    expect(again.claimed, isFalse);
    expect(again.ready, isFalse);
    expect(again.count, 1);
  });
  test('relaunch restores the paused step, sound choice and account isolation', () async {
    final original = Auth.instance.uid;
    addTearDown(() => Auth.instance.uid = original);
    Auth.instance.uid = 'studentA';
    final a = await CityBook.load(at: t);
    a.run = plan()..start(t)..pause(t+minute*3);
    a.soundOn = true;
    await a.save();
    Auth.instance.uid = 'studentB';
    final b = await CityBook.load(at: t);
    expect(b.soundOn, isFalse);
    expect(b.run, isNull);
    Auth.instance.uid = 'studentA';
    final again = await CityBook.load(at: t);
    expect(again.soundOn, isTrue);
    expect(again.run!.left(t+minute*100),22*minute);
    again.run!.start(t+minute*100);
    await again.finish(t+minute*122);
    expect(again.pending,hasLength(1));
    final line=again.recent.single;
    again.merge([line]);
    expect(again.pending,isEmpty);
    expect(again.today,25);
  });

  test('new day and insufficient progress cannot claim', () async {
    final b = await CityBook.load(at: t);
    expect(await b.claim(t), isFalse);
    b.run = plan()..start(t);
    await b.finish(t + 25 * minute);
    expect(await b.claim(t), isFalse);
  });
  test(
    'leases expire and never stomp another timer or expose student details',
    () {
      final a = cityLease(null, 'token', t, true, minute * 20) as Map;
      expect(a.keys.toSet(), {'t', 'lease', 'until'});
      expect(cityLease(a, 'token2', t, true, minute), isNull);
      expect(cityLease(a, 'token2', t, false, 0), isNull);
      expect(cityLease(a, 'token', t, false, 0), Auth.txDelete);
      final active = {
        'a': a,
        'b': {'t': 'glow', 'until': t + minute},
        'c': {'until': t + minute},
        'd': null,
      };
      expect(cityCount(active, t), 1);
      expect(cityCount(active, t + cityLeaseMs), 0);
    },
  );
  test('collectible sound loops are real and distinct', () {
    expect(roomLoopWav('river').length, greaterThan(100000));
    expect(
      roomLoopWav('riverRain').take(1024),
      isNot(equals(roomLoopWav('river').take(1024))),
    );
  });
  for (final size in const [
    Size(320, 600),
    Size(390, 844),
    Size(430, 890),
    Size(812, 375),
  ]) {
    testWidgets('RTL study flow fits $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> show(Widget page) async {
        await t.pumpWidget(
          MaterialApp(
            home: Directionality(textDirection: TextDirection.rtl, child: page),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
      }

      await show(const RescuePage());
      expect(find.text('ابدأ الدراسة'), findsOneWidget);
      await show(const CityTimerPage(offline: true));
      expect(find.text('25:00'), findsOneWidget);
      await t.ensureVisible(find.text('ابدأ الدراسة'));
      await t.tap(find.text('ابدأ الدراسة'));
      await t.pump();
      expect(find.text('إيقاف مؤقت'), findsOneWidget);
      await t.tap(find.text('إيقاف مؤقت'));
      await t.pump();
      expect(find.text('كمّل الدراسة'), findsOneWidget);
      await show(const ChestPage());
      expect(find.text('صندوق اليوم'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }
}
