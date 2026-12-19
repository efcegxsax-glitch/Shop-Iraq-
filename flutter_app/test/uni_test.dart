import 'dart:convert';
import 'dart:io';

import 'package:academy_app/data/uni.dart';
import 'package:academy_app/screens/uni_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the same results as the website (js/uni.js _uniCalc)', () {
    final cases =
        jsonDecode(File('test/uni_ref.json').readAsStringSync()) as List;
    for (final c in cases) {
      final rows = uniCalc(
        avg: (c['avg'] as num).toDouble(),
        gov: c['gov'],
        priv: c['kind'] == 'priv',
        cfg: c['cfg'] as Map,
      );
      final got = [
        for (final x in rows)
          {
            'id': x.c.id,
            'st': x.st,
            'gap': x.gap,
            'pick': x.pick?.uid,
            'eas': x.easiest?.uid,
            'unis': [
              for (final u in x.unis) [u.uid, u.cut, u.m, u.st],
            ],
            'priv': x.priv == null
                ? null
                : [x.priv!.min, x.priv!.fee, x.priv!.m],
            'alt': x.alt?.st,
          },
      ];
      // numbers compared as numbers (JSON from JS writes 90 for 90.0)
      expect(
        jsonDecode(jsonEncode(got)),
        equals(jsonDecode(jsonEncode(c['rows']))),
        reason: '${c['avg']} ${c['gov']} ${c['kind']}',
      );
    }
  });

  test('rounding like JS', () {
    expect(uniR1(-0.25), -0.2);
    expect(uniR1(0.25), 0.3);
    expect(uniFmt(97), '97.0');
    expect(uniFee(12), '12 مليون دينار');
    expect(uniFee(3.5), '3.5 مليون دينار');
    expect(uniFee(.75), '750 ألف دينار');
  });

  testWidgets('page: average, dream, private', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: UniPage(cfg: {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('حاسبة القبول'), findsOneWidget);
    expect(find.text('الطب'), findsOneWidget);
    await t.tap(find.byTooltip('كلية حلمي').first);
    await t.pumpAndSettle();
    expect(find.text('كلية حلمك'), findsOneWidget);
    await t.tap(find.text('أهلي'));
    await t.pumpAndSettle();
    expect(find.text('الكليات الأهلية اللي تكدر تقدّم عليها'), findsOneWidget);
    expect(find.text('كلية حلمك (أهلي)'), findsOneWidget);
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('the new look fits a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: UniPage(cfg: {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('زيد'));
      await t.pumpAndSettle();
      expect(find.text('90.1'), findsOneWidget);
      await t.tap(find.text('−1'));
      await t.pumpAndSettle();
      expect(find.text('89.1'), findsOneWidget);
      // a tap on the gauge's right end sets a high average
      final g = find.byKey(const ValueKey('uni-gauge'));
      final r = t.getRect(g);
      await t.tapAt(Offset(r.right - 16, r.top + r.height * .8));
      await t.pumpAndSettle();
      expect(
        double.parse(
          (t.widget(find.byType(TextField)) as TextField).controller!.text,
        ),
        greaterThan(97),
      );
      await t.tap(find.text('بغداد'));
      await t.pumpAndSettle();
      await t.tap(find.text('البصرة').last);
      await t.pumpAndSettle();
      expect(find.text('البصرة'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('الطب'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('الطب').first);
      await t.pumpAndSettle();
      expect(find.textContaining('الرقم الأول معدل القبول'), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -400));
        await t.pumpAndSettle();
      }
      expect(find.text('شارك نتيجتك ويا ربعك'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
