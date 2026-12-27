import 'dart:io';
import 'dart:ui' as ui;

import 'package:academy_app/data/mods.dart';
import 'package:academy_app/main.dart' show appTheme;
import 'package:academy_app/screens/gems_page.dart';
import 'package:academy_app/widgets/common.dart';
import 'package:academy_app/widgets/gold_seal.dart';
import 'package:academy_app/widgets/marks.dart';
import 'package:academy_app/widgets/premium_promo.dart';
import 'package:academy_app/widgets/vip.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final shots = Platform.environment['SHOTS'];

Future<void> _shot(WidgetTester t, GlobalKey k, String name) async {
  if (shots == null) return;
  await t.runAsync(() async {
    final b = k.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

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

int get _now => DateTime.now().millisecondsSinceEpoch;

Widget _app(Widget child, {GlobalKey? k}) => MaterialApp(
  theme: appTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: RepaintBoundary(key: k, child: child),
  ),
);

void main() {
  setUpAll(_fonts);
  tearDown(() => ModStore.instance.apply(null, false));

  test('who has Premium now', () {
    final s = ModStore.instance;
    s.apply(
      null,
      false,
      prem: {
        'a': {'at': 1, 'until': _now + 86400000},
        'b': {'at': 1, 'until': _now - 1000},
        'c': {'at': 1},
        'd': 'junk',
      },
    );
    expect(s.isPremium('a'), isTrue);
    expect(s.isPremium('b'), isFalse, reason: 'ended');
    expect(s.isPremium('c'), isTrue, reason: 'given for good');
    expect(s.isPremium('d'), isFalse);
    expect(s.isPremium('x'), isFalse);
    expect(s.isPremium(null), isFalse);
    // the panel can hide the seal for everyone
    s.apply(
      null,
      false,
      prem: {
        'a': {'at': 1, 'until': _now + 86400000},
      },
      badge: false,
    );
    expect(s.isPremium('a'), isFalse);
  });

  test('the card is for the not subscribed, when a price is set', () {
    const cfg = {'price': 300, 'days': 30};
    expect(promoWanted(cfg, null, _now), isTrue);
    expect(promoWanted(cfg, {'at': 1, 'until': _now - 1}, _now), isTrue);
    expect(promoWanted(cfg, {'at': 1, 'until': _now + 9999}, _now), isFalse);
    expect(promoWanted(cfg, {'at': 1}, _now), isFalse);
    expect(promoWanted({'days': 30}, null, _now), isFalse, reason: 'no price');
    expect(promoWanted(null, null, _now), isFalse);
    expect(
      promoWanted(
        {
          'price': 300,
          'f': {'promo': false},
        },
        null,
        _now,
      ),
      isFalse,
    );
  });

  testWidgets('the gold seal by subscribers names only', (t) async {
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'p': {'at': 1, 'until': _now + 86400000},
      },
    );
    final k = GlobalKey();
    await t.pumpWidget(
      _app(
        k: k,
        const Material(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ModName(uid: 'p', name: 'زهراء علي', tag: true),
                ModName(uid: 'n', name: 'طالب عادي', tag: true),
                MarkedName(uid: 'p', name: 'زهراء بالرسائل'),
                MarkedName(uid: 'n', name: 'طالب بالرسائل'),
                SizedBox(height: 12),
                Row(
                  children: [
                    GoldSeal(size: 18),
                    SizedBox(width: 10),
                    GoldSeal(size: 32),
                    SizedBox(width: 10),
                    GoldSeal(size: 64),
                  ],
                ),
                PremiumMark(uid: 'n'),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    // two names + the three alone
    expect(find.byType(GoldSeal), findsNWidgets(5));
    expect(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is ModName && w.uid == 'n'),
        matching: find.byType(GoldSeal),
      ),
      findsNothing,
    );
    await _shot(t, k, 'p1_seal');
    // it ends: the seal goes
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'p': {'at': 1, 'until': _now - 1},
      },
    );
    await t.pump();
    expect(find.byType(GoldSeal), findsNWidgets(3));
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('the card comes, waits 6 s and goes at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      PremiumPromo.shown = false;
      PremiumPromo.testShould = () async => true;
      addTearDown(() => PremiumPromo.testShould = null);
      final k = GlobalKey();
      await t.pumpWidget(
        _app(
          k: k,
          const Scaffold(
            backgroundColor: AppColors.bg,
            body: Stack(
              children: [
                Positioned(left: 0, right: 0, bottom: 0, child: PremiumPromo()),
              ],
            ),
          ),
        ),
      );
      expect(find.text('اشترك بـ Premium'), findsNothing);
      await t.pump(const Duration(milliseconds: 2600));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('اشترك بـ Premium'), findsOneWidget);
      expect(find.text('توثيق ذهبي'), findsOneWidget);
      expect(find.text('نقاط المؤقتات ×2'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 2));
      await _shot(t, k, 'p2_promo_$w');
      await t.pump(const Duration(seconds: 4));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('اشترك بـ Premium'), findsNothing, reason: 'gone');
      // once each time the app opens
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(_app(const Stack(children: [PremiumPromo()])));
      await t.pump(const Duration(seconds: 4));
      expect(find.text('اشترك بـ Premium'), findsNothing);
    });
  }

  testWidgets('the close button, and none for subscribers', (t) async {
    PremiumPromo.shown = false;
    PremiumPromo.testShould = () async => true;
    addTearDown(() => PremiumPromo.testShould = null);
    await t.pumpWidget(_app(const Stack(children: [PremiumPromo()])));
    await t.pump(const Duration(milliseconds: 3100));
    expect(find.text('اشترك بـ Premium'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('اشترك بـ Premium'), findsNothing);

    PremiumPromo.shown = false;
    PremiumPromo.testShould = () async => false;
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(_app(const Stack(children: [PremiumPromo()])));
    await t.pump(const Duration(seconds: 4));
    expect(find.text('اشترك بـ Premium'), findsNothing);
  });

  testWidgets('waits while a dialog (the daily gift) is open', (t) async {
    PremiumPromo.shown = false;
    PremiumPromo.testShould = () async => true;
    addTearDown(() => PremiumPromo.testShould = null);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Stack(children: [PremiumPromo()])),
      ),
    );
    showDialog<void>(
      context: nav.currentContext!,
      builder: (_) => const AlertDialog(content: Text('هدية')),
    );
    await t.pump(const Duration(seconds: 5));
    expect(find.text('اشترك بـ Premium'), findsNothing);
    nav.currentState!.pop();
    await t.pump(const Duration(milliseconds: 1100));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('اشترك بـ Premium'), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('the subscription page at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 900 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final k = GlobalKey();
      await t.pumpWidget(
        _app(
          k: k,
          const PremiumPage(
            sample: (
              {'gems': 420, 'fullName': 'زهراء علي'},
              null,
              {'price': 300, 'days': 30, 'mult': 2},
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      expect(find.text('علامة توثيق ذهبية'), findsOneWidget);
      expect(find.text('نقاط مضاعفة ×2'), findsOneWidget);
      expect(find.text('+50 نقطة'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
      expect(find.text('اشترك هسه'), findsOneWidget);
      expect(find.text('اشحن ماس'), findsOneWidget);
      await _shot(t, k, 'p3_page_$w');
    });
  }

  testWidgets('a visitor sees what it gives, and a sign-in button', (t) async {
    await t.pumpWidget(_app(const PremiumPage()));
    // the price read fails here (no network in tests): the page still shows
    for (
      var i = 0;
      i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pump();
    }
    expect(t.takeException(), isNull);
    expect(find.text('علامة توثيق ذهبية'), findsOneWidget);
    expect(find.text('سجّل دخولك حتى تشترك'), findsOneWidget);
    expect(find.text('اشحن ماس'), findsNothing);
  });
}
