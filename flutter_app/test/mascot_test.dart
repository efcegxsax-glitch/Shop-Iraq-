import 'dart:math' as math;

import 'package:academy_app/data/mascot.dart';
import 'package:academy_app/widgets/common.dart';
import 'package:academy_app/widgets/mascot.dart';
import 'package:academy_app/widgets/mascot_layer.dart';
import 'package:academy_app/widgets/owl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('settings: the website shape, a new day starts from zero', () {
    final s = McSettings.parse({
      'v': 1,
      'on': true,
      'shake': false,
      'voice': true,
      'freq': 'often',
      'day': {'d': mcToday(), 'm': 33, 'n': 4},
      'used': ['nag1'],
    });
    expect(s.shake, false);
    expect(s.voice, true);
    expect(s.chat, true);
    expect(s.freq, 'often');
    expect(s.dayM, 33);
    expect(s.dayN, 4);
    expect(McSettings.parse(s.toJson()).toJson(), s.toJson());

    final old = McSettings.parse({
      'v': 1,
      'freq': 'crazy',
      'day': {'d': '2020-01-01', 'm': 90, 'n': 6},
    });
    expect(old.freq, 'normal');
    expect(old.dayM, 0);
    expect(old.dayN, 0);
    expect(McSettings.parse('junk').on, true);
  });

  test('what he says: exam, late, praise, scold, no repeats', () {
    final r = math.Random(3);
    final s = McSettings();
    final noon = DateTime(2026, 5, 10, 13);
    final exam = (
      s: 'الرياضيات',
      t: noon.millisecondsSinceEpoch + 3 * 864e5 ~/ 1,
    );
    final e = mcCompose(
      s,
      'exam',
      minutes: 0,
      now: noon,
      name: 'علي',
      exam: exam,
      r: r,
    );
    expect(e.cat, 'exam');
    expect(e.t, isNot(contains('{')));
    expect(
      mcCompose(s, 'exam', minutes: 0, now: noon, name: 'علي', r: r).cat,
      'nag',
    );

    final late = DateTime(2026, 5, 10, 23, 30);
    for (var i = 0; i < 10; i++) {
      expect(
        mcCompose(s, null, minutes: 5, now: late, name: 'علي', r: r).cat,
        'late',
      );
    }
    var praise = 0;
    for (var i = 0; i < 30; i++) {
      final m = mcCompose(s, null, minutes: 90, now: noon, name: 'علي', r: r);
      expect(m.t, isNot(contains('{')));
      expect(mcMoods[m.cat], contains(m.mood));
      if (m.cat == 'praise') praise++;
    }
    expect(praise, greaterThan(10));
    expect(s.used.length, lessThanOrEqualTo(12));

    // lines said lately are avoided
    final s2 = McSettings();
    final a = mcCompose(s2, 'nag', minutes: 0, now: noon, name: '', r: r).t;
    final b = mcCompose(s2, 'nag', minutes: 0, now: noon, name: '', r: r).t;
    expect(a == b, false);

    expect(mcDaysText(864e5 ~/ 2), 'يوم واحد');
    expect(mcDaysText(2 * 864e5 ~/ 1), 'يومين');
    expect(mcDaysText(5 * 864e5 ~/ 1), '5 أيام');
    expect(mcQuiet(DateTime(2026, 1, 1, 2)), true);
    expect(mcQuiet(DateTime(2026, 1, 1, 15)), false);
    final first = mcNextAt('normal', 0, true, 0, r);
    expect(first, inInclusiveRange(4 * 60000, 8 * 60000));
    expect(
      mcNextAt('rare', 3, false, 0, r),
      greaterThan(mcNextAt('often', 0, false, 0, r)),
    );
  });

  test('chat time: warnings at 8 and 14 minutes, a pause at 20', () {
    final c = McChat();
    final d0 = DateTime.now();
    var now = DateTime(d0.year, d0.month, d0.day, 10).millisecondsSinceEpoch;
    final evs = <String>[];
    for (var i = 0; i < 260; i++) {
      final r = c.tick(now, on: true, inChat: true);
      if (r.ev.isNotEmpty) evs.add(r.ev);
      now += 5000;
    }
    expect(evs, ['warn1', 'warn2', 'lock']);
    expect(c.locked(now), true);
    expect(c.until - now, lessThanOrEqualTo(10 * 60000));
    // outside the chats nothing counts, and the lock ends by itself
    now = c.until + 1000;
    expect(c.tick(now, on: true, inChat: true).ev, 'free');
    expect(c.sec, 0);
    expect(c.locked(now), false);
    // switched off: nothing at all
    final off = McChat();
    for (var i = 0; i < 300; i++) {
      expect(off.tick(now + i * 5000, on: false, inChat: true).ev, '');
    }
    expect(McChat.parse(c.toJson()).locks, 1);
  });

  testWidgets('the owl draws in every mood', (t) async {
    for (final m in {
      ...mcMoods.values.expand((x) => x),
      for (final r in mcReact) r.$2,
    }) {
      await t.pumpWidget(Center(child: Owl(mood: m, width: 120, jaw: 1)));
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('he talks in a bubble, the buttons work, he leaves', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        scaffoldMessengerKey: appMessengerKey,
        builder: (c, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MascotLayer(child: child!),
        ),
        home: const Scaffold(body: Text('الصفحة')),
      ),
    );
    final m = Mascot.instance;
    expect(m.view, isNotNull);
    const msg = (cat: 'nag', t: 'يلا يا بطل، الكتاب ينتظرك!', mood: 'stern');
    m.cur = msg;
    m.view!.show(msg, 'test', 'bl');
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('أبو الهمّة'), findsOneWidget);
    expect(find.text('يلا أدرس'), findsOneWidget);
    // a tap on the words finishes the typing
    await t.tap(find.text('أبو الهمّة'));
    await t.pump();
    expect(find.text(msg.t), findsOneWidget);
    expect(find.byType(Owl), findsOneWidget);
    // poke him: he answers with a reaction line
    // he moves on the real clock, so on a busy machine a tap can miss him
    for (
      var tries = 0;
      tries < 3 && find.text(msg.t).evaluate().isNotEmpty;
      tries++
    ) {
      await t.tap(find.byType(Owl), warnIfMissed: false);
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }
    expect(find.text(msg.t), findsNothing);
    // "بعدين": he goes away
    await t.tap(find.text('بعدين'));
    // the way out runs on the real clock
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 1300)));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('أبو الهمّة'), findsNothing);
    expect(m.cur, isNull);
    expect(m.ignored, greaterThan(0));
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('settings sheet: switches and how often', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 900);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        builder: (c, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const Scaffold(body: SizedBox()),
      ),
    );
    final m = Mascot.instance;
    m.s = McSettings();
    showMascotSettings();
    await t.pumpAndSettle();
    expect(find.text('جرّبه هسه'), findsOneWidget);
    expect(m.has('settings'), true);
    expect(m.busy(), true);
    await t.tap(find.text('كثير'));
    await t.pumpAndSettle();
    expect(m.s.freq, 'often');
    final p = await SharedPreferences.getInstance();
    expect(p.getString(McSettings.key), contains('"often"'));
    Navigator.of(t.element(find.text('جرّبه هسه'))).pop();
    await t.pumpAndSettle();
    expect(m.has('settings'), false);
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new settings sheet fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 3;
      t.view.physicalSize = Size(w * 3, 700 * 3);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: appNavigatorKey,
          builder: (c, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: const Scaffold(body: SizedBox()),
        ),
      );
      Mascot.instance.s = McSettings();
      showMascotSettings();
      await t.pumpAndSettle();
      expect(find.text('أبو الهمّة'), findsOneWidget);
      expect(find.text('فاجئني بحركة'), findsOneWidget);
      expect(t.takeException(), isNull);
      Navigator.of(t.element(find.text('جرّبه هسه'))).pop();
      await t.pumpAndSettle();
    });
  }
}
