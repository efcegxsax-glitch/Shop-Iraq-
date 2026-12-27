import 'dart:io';
import 'dart:ui' as ui;

import 'package:academy_app/data/vault.dart';
import 'package:academy_app/screens/vault_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// SHOTS=dir writes pictures of each step (for looking at, not compared).
final shots = Platform.environment['SHOTS'];

Future<void> _fonts() async {
  final f = FontLoader('Tajawal');
  for (final w in ['Regular', 'Medium', 'Bold', 'ExtraBold', 'Black']) {
    final file = File('assets/fonts/Tajawal-$w.ttf');
    if (file.existsSync()) {
      f.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await f.load();
}

Future<void> _shot(WidgetTester t, GlobalKey k, String name) async {
  if (shots == null) return;
  await t.runAsync(() async {
    // the photos decode off the test clock
    for (final e in find.byType(Image).evaluate()) {
      final img = (e.widget as Image).image;
      await precacheImage(img, e);
    }
  });
  await t.pump();
  await t.runAsync(() async {
    final b = k.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

const _cfg = {
  'p': {
    'phone': {
      'n': 'موبايل',
      'k': 'ship',
      'a': 'phone',
      'r': 0,
      'left': 1,
      'w': 1,
      'v': 'Galaxy A16',
    },
    'head': {
      'n': 'سماعة',
      'k': 'ship',
      'a': 'headphones',
      'r': 1,
      'left': 3,
      'w': 4,
    },
    'card': {
      'n': 'كارت 10,000',
      'k': 'card',
      'a': 'card',
      'r': 2,
      'left': 0,
      'w': 10,
    },
    'p500': {
      'n': '500 نقطة',
      'k': 'pts',
      'a': 'coins',
      'r': 2,
      'pts': 500,
      'w': 15,
    },
    'p100': {
      'n': '100 نقطة',
      'k': 'pts',
      'a': 'coins',
      'r': 3,
      'pts': 100,
      'w': 50,
    },
    'bad': {'n': '', 'k': 'pts', 'w': 3},
    'bad2': {'n': 'x', 'k': 'car', 'w': 3},
  },
};

Widget _app(Widget w, GlobalKey k) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: ThemeData(fontFamily: 'Tajawal'),
  locale: const Locale('ar'),
  builder: (context, child) =>
      Directionality(textDirection: TextDirection.rtl, child: child!),
  home: RepaintBoundary(key: k, child: w),
);

void main() {
  tearDown(() => Vault.instance.resetForTest());

  test('the panel\'s prizes are read and the bad ones left out', () {
    final v = Vault.instance..setForTest(cfg: _cfg);
    expect(v.prizes.map((p) => p.id), [
      'phone',
      'head',
      'p500',
      'card',
      'p100',
    ]);
    expect(v.prizes.firstWhere((p) => p.id == 'card').inStock, false);
    expect(v.prizes.firstWhere((p) => p.id == 'p100').inStock, true);
    // nothing usable: the points prizes the Worker also falls back to
    v.setForTest(
      cfg: {
        'p': {
          'x': {'n': '', 'k': 'pts', 'w': 1},
        },
      },
    );
    expect(v.prizes.every((p) => p.isPts), true);
    expect(v.prizes.length, 4);
  });

  test('may open: tickets, the week, premium and the switch', () {
    final v = Vault.instance;
    v.setForTest(tickets: 1);
    expect(v.canOpen, false);
    v.setForTest(tickets: 2);
    expect(v.canOpen, true);
    v.setForTest(tickets: 4, used: 3);
    expect(v.canOpen, false);
    v.setForTest(tickets: 4, premium: false);
    expect(v.canOpen, false);
    v.setForTest(tickets: 4, on: false);
    expect(v.canOpen, false);
  });

  test(
    'the strip puts the prize under the line and leaves out what ran out',
    () {
      final v = Vault.instance..setForTest(cfg: _cfg);
      final win = v.prizes.firstWhere((p) => p.id == 'p100');
      for (var seed = 1; seed < 40; seed++) {
        final s = v.strip(44, 34, win, seed);
        expect(s.length, 44);
        expect(s[34].id, 'p100');
        // the grand prize just past it
        expect(s[35].id, 'phone');
        expect(s.any((p) => p.id == 'card'), false);
      }
      // the same seed gives the same strip
      expect(
        v.strip(44, 34, win, 9).map((p) => p.id),
        v.strip(44, 34, win, 9).map((p) => p.id),
      );
    },
  );

  test('counted words and the strip before any open', () {
    expect(vaultTickets(1), 'بطاقة');
    expect(vaultTickets(2), 'بطاقتين');
    expect(vaultTickets(3), '3 بطاقات');
    expect(vaultTickets(12), '12 بطاقة');
    final v = Vault.instance..setForTest(cfg: _cfg);
    final s = v.strip(44, 34, null, 5);
    expect(s[4].id, 'phone');
    expect(
      s.sublist(1, 8).map((p) => p.id).toSet().length,
      greaterThanOrEqualTo(4),
    );
  });

  test('a record from the Worker', () {
    final w = VaultWin.from('mk1abcd', {
      'p': 'phone',
      'n': 'موبايل',
      'k': 'ship',
      'r': 0,
      'a': 'phone',
      'pts': 0,
      'at': 5,
    })!;
    expect(w.isPts, false);
    expect(w.withState(st: 'new').st, 'new');
    expect(VaultWin.from('x', 'no'), null);
    expect(VaultWin.from('x', {'a': 'gun'})!.a, 'coins');
    expect(vaultStateText(null), 'ما انطلبت بعد');
    expect(vaultStateText('way'), 'بالطريق إلك');
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('open the vault, the strip stops, points are claimed at $w', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      if (shots != null) await t.runAsync(_fonts);
      t.view.physicalSize = Size(w * 2, 1900 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final v = Vault.instance;
      v.setForTest(
        cfg: _cfg,
        tickets: 3,
        dm: 450,
        used: 1,
        winners: [
          (nm: 'زهراء علي', p: 'سماعة', a: 'headphones', r: 1, at: 2),
          (nm: 'مصطفى', p: 'موبايل', a: 'phone', r: 0, at: 1),
        ],
      );
      VaultWin? claimed;
      v.testOpen = () async {
        v.tickets = 1;
        v.used++;
        return (
          const VaultWin(
            id: 'mk1abcd',
            p: 'p500',
            n: '500 نقطة',
            k: 'pts',
            a: 'coins',
            r: 2,
            pts: 500,
          ),
          null,
        );
      };
      v.testClaim = (x) async {
        claimed = x;
        return true;
      };
      final k = GlobalKey();
      await t.pumpWidget(_app(const VaultPage(loadOnOpen: false), k));
      await t.pump();
      expect(find.text('خزنة الحظ'), findsOneWidget);
      expect(find.text('افتح الخزنة'), findsOneWidget);
      expect(find.text('تحتاج بطاقتين · عندك 3'), findsOneWidget);
      expect(find.text('7.5'), findsOneWidget);
      expect(
        find.text('باقي ساعتين و30 دقيقة وتاخذ بطاقة اليوم'),
        findsOneWidget,
      );
      expect(find.text('آخر الرابحين'), findsOneWidget);
      expect(find.text('خلصت'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _shot(t, k, 'vault_$w');
      await t.tap(find.text('افتح الخزنة'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 1200));
      await _shot(t, k, 'vault_spin_$w');
      await t.pump(const Duration(seconds: 4));
      await t.pump(const Duration(milliseconds: 600));
      expect(claimed?.id, 'mk1abcd');
      expect(find.text('ربحت نقاط'), findsOneWidget);
      expect(find.text('انضافت لنقاطك'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await _shot(t, k, 'vault_win_$w');
      await t.tap(find.text('تمام'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('ربحت نقاط'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a phone prize: the request form checks and sends', (t) async {
    SharedPreferences.setMockInitialValues({});
    if (shots != null) await t.runAsync(_fonts);
    t.view.physicalSize = const Size(390 * 2, 1100 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final v = Vault.instance;
    const w = VaultWin(
      id: 'mk1abcd',
      p: 'phone',
      n: 'موبايل',
      k: 'ship',
      a: 'phone',
      r: 0,
    );
    v.setForTest(cfg: _cfg, tickets: 0, opens: [w]);
    Map<String, String>? sent;
    v.testRequest = (x, f) async {
      sent = f;
      return null;
    };
    final k = GlobalKey();
    await t.pumpWidget(_app(const VaultPage(loadOnOpen: false), k));
    await t.pump();
    expect(find.text('جوائزي'), findsOneWidget);
    await t.ensureVisible(find.text('اطلبها'));
    await t.tap(find.text('اطلبها'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('اطلب جائزتك'), findsOneWidget);
    await _shot(t, k, 'vault_req');
    await t.tap(find.text('أرسل الطلب'));
    await t.pump();
    expect(find.text('اكتب اسمك الكامل'), findsOneWidget);
    final fields = find.byType(TextField);
    await t.enterText(fields.at(0), 'علي حسن محمد');
    await t.enterText(fields.at(1), '0780 123 4567');
    await t.enterText(fields.at(2), 'بغداد');
    await t.enterText(fields.at(3), 'الكرادة قرب الجامع');
    await t.tap(find.text('أرسل الطلب'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(sent, {
      'nm': 'علي حسن محمد',
      'ph': '07801234567',
      'gov': 'بغداد',
      'addr': 'الكرادة قرب الجامع',
    });
  });

  testWidgets('not subscribed: the vault is locked', (t) async {
    SharedPreferences.setMockInitialValues({});
    if (shots != null) await t.runAsync(_fonts);
    t.view.physicalSize = const Size(390 * 2, 1200 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    Vault.instance.setForTest(premium: false, cfg: _cfg);
    final k = GlobalKey();
    await t.pumpWidget(_app(const VaultPage(loadOnOpen: false), k));
    await t.pump();
    expect(find.text('الخزنة للمشتركين بس'), findsOneWidget);
    expect(find.text('اشترك بـ Premium'), findsOneWidget);
    expect(find.text('افتح الخزنة'), findsNothing);
    await _shot(t, k, 'vault_locked');
  });

  testWidgets('the card in المزيد', (t) async {
    SharedPreferences.setMockInitialValues({});
    if (shots != null) await t.runAsync(_fonts);
    t.view.physicalSize = const Size(390 * 2, 200 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    Vault.instance.setForTest(tickets: 3);
    final k = GlobalKey();
    await t.pumpWidget(
      _app(
        const Scaffold(
          body: Padding(padding: EdgeInsets.all(16), child: VaultMoreCard()),
        ),
        k,
      ),
    );
    await t.pump();
    expect(find.text('خزنة Premium'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await _shot(t, k, 'vault_more');
    Vault.instance.setForTest(on: false);
    await t.pump();
    expect(find.text('خزنة Premium'), findsNothing);
  });
}
