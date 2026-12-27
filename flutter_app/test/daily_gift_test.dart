import 'dart:io';
import 'dart:ui' as ui;

import 'package:academy_app/data/daily_gift.dart';
import 'package:academy_app/widgets/gift_sheet.dart';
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
    final b = k.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$shots/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

void main() {
  test('the streak row and the countdown', () {
    expect(giftDayIndex(0), 0);
    expect(giftDayIndex(1), 0);
    expect(giftDayIndex(4), 3);
    expect(giftDayIndex(7), 6);
    expect(giftDayIndex(8), 0);
    expect(giftLeft(24 * 3600000 - 1000), '23:59:59');
    expect(giftLeft(-5), '00:00:00');
    expect(giftLeft(3661000), '01:01:01');
    // the Baghdad day, as the Worker names giftDraw/{uid}/{day}
    expect(
      DailyGift.bagDayForTest(
        DateTime.utc(2026, 12, 27, 20, 59).millisecondsSinceEpoch,
      ),
      '2026-12-27',
    );
    expect(
      DailyGift.bagDayForTest(
        DateTime.utc(2026, 12, 27, 21, 0).millisecondsSinceEpoch,
      ),
      '2026-12-28',
    );
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('scratch, reveal, claim and the result at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      if (shots != null) await t.runAsync(_fonts);
      t.view.physicalSize = Size(w * 2, 844 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final g = DailyGift.instance;
      GiftDraw? claimed;
      g.setForTest(streak: 3);
      g.testOpen = () async => (
        GiftDraw(
          pts: 25,
          streak: 4,
          next: DateTime.now().millisecondsSinceEpoch + giftGap,
          day: '2026-12-27',
        ),
        null,
      );
      g.testClaim = (d) async {
        claimed = d;
        return true;
      };
      final k = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: k,
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'Tajawal'),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                backgroundColor: const Color(0xFFF7F5F1),
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: const [
                        Spacer(),
                        GiftButton(),
                        SizedBox(width: 44, height: 44),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(GiftButton), findsOneWidget);
      expect(find.byIcon(Icons.card_giftcard_rounded), findsOneWidget);
      await _shot(t, k, 'g1_button_$w');
      await t.tap(find.byIcon(Icons.card_giftcard_rounded));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('هديتك اليومية بانتظارك!'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _shot(t, k, 'g2_card_$w');
      // scratch a little: not open yet
      final card = find.text('👆 امسح هنا');
      expect(card, findsOneWidget);
      final r = t.getRect(
        find.ancestor(of: card, matching: find.byType(ClipRRect)).first,
      );
      final gest = await t.startGesture(r.topRight + const Offset(-15, 15));
      for (var i = 0; i < 6; i++) {
        await gest.moveBy(const Offset(-20, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      await _shot(t, k, 'g3_scratching_$w');
      expect(claimed, isNull);
      // scratch the rest like a finger: a zigzag, row by row
      await gest.moveBy(const Offset(120, 18));
      final steps = (r.width - 30) ~/ 20;
      var dir = -1.0;
      for (var y = 33.0; y < r.height - 10; y += 18) {
        for (var i = 0; i < steps; i++) {
          await gest.moveBy(Offset(dir * 20, 0));
          await t.pump(const Duration(milliseconds: 8));
        }
        await gest.moveBy(const Offset(0, 18));
        dir = -dir;
      }
      await gest.up();
      await t.pump(const Duration(milliseconds: 250));
      await _shot(t, k, 'g4_reveal_$w');
      expect(claimed?.pts, 25);
      await t.pump(const Duration(milliseconds: 1600));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('حصلت على هدية اليوم!'), findsOneWidget);
      expect(find.text('+25 نقطة انضافت لحسابك'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _shot(t, k, 'g5_done_$w');
      await t.tap(find.text('تمام'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('حصلت على هدية اليوم!'), findsNothing);
      // taken: the button goes grey, tapping shows the countdown only
      g.setForTest(lastAt: DateTime.now().millisecondsSinceEpoch, streak: 4);
      await t.pump();
      expect(find.text('باجر'), findsOneWidget);
      await _shot(t, k, 'g6_tomorrow_$w');
      await t.tap(find.byIcon(Icons.card_giftcard_rounded));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('أخذت هدية اليوم'), findsOneWidget);
      expect(find.text('هديتك اليومية بانتظارك!'), findsNothing);
      await _shot(t, k, 'g7_wait_$w');
      await t.tap(find.text('تمام'));
      await t.pump(const Duration(milliseconds: 400));
      // signed out: no button
      g.setForTest(signedIn: false);
      await t.pump();
      expect(find.byIcon(Icons.card_giftcard_rounded), findsNothing);
      // switched off from the panel: no button
      g.setForTest(on: false);
      await t.pump();
      expect(find.byIcon(Icons.card_giftcard_rounded), findsNothing);
      g.testOpen = null;
      g.testClaim = null;
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('offline: a retry, no points', (t) async {
    SharedPreferences.setMockInitialValues({});
    final g = DailyGift.instance;
    g.setForTest();
    var calls = 0;
    g.testOpen = () async {
      calls++;
      return (null, 'net');
    };
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showGiftSheet(c),
              child: const Text('x'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('x'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('ما كدرنا نجيب هديتك'), findsOneWidget);
    await t.tap(find.text('جرّب مرة ثانية'));
    await t.pump(const Duration(milliseconds: 400));
    expect(calls, 2);
    g.testOpen = null;
    await t.pumpWidget(const SizedBox());
  });
}
