import 'package:academy_app/data/ban.dart';
import 'package:academy_app/widgets/ban_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a timed ban ends by itself; one without `until` stays', () {
    const now = 1000000;
    expect(BanWatch.isOn(null, now), isFalse);
    expect(BanWatch.isOn({'reason': 'x'}, now), isTrue);
    expect(BanWatch.isOn({'reason': 'x', 'until': now + 1}, now), isTrue);
    expect(BanWatch.isOn({'reason': 'x', 'until': now}, now), isFalse);
    expect(BanWatch.isOn({'reason': 'x', 'until': now - 5}, now), isFalse);
    final b = BanWatch.infoOf({'reason': 'سب', 'until': 5000});
    expect(b.reason, 'سب');
    expect(b.timed, isTrue);
    expect(
      b.left(DateTime.fromMillisecondsSinceEpoch(2000)),
      const Duration(seconds: 3),
    );
    expect(b.left(DateTime.fromMillisecondsSinceEpoch(9000)), Duration.zero);
    expect(BanWatch.infoOf({'reason': 'x'}).timed, isFalse);
  });

  Future<void> show(WidgetTester t, double w, double h) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = Size(w * 3, h * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: BanLayer(child: Scaffold(body: Text('الصفحة الرئيسية'))),
        ),
      ),
    );
  }

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('timed ban screen on a ${w.toInt()} phone', (t) async {
      await show(t, w, h);
      expect(find.text('تم حظرك'), findsNothing);
      final until = DateTime.now()
          .add(const Duration(days: 2, hours: 3, minutes: 5))
          .millisecondsSinceEpoch;
      BanWatch.instance.debugSet(BanInfo('سب وشتم بالمنتدى', until));
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      expect(find.text('تم حظرك'), findsOneWidget);
      expect(find.text('حظر مؤقت'), findsOneWidget);
      expect(find.text('سب وشتم بالمنتدى'), findsOneWidget);
      expect(find.text('ينتهي الحظر بعد'), findsOneWidget);
      expect(find.byKey(const ValueKey('ban-يوم')), findsOneWidget);
      expect(t.takeException(), isNull);
      BanWatch.instance.debugSet(null);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('تم حظرك'), findsNothing);
    });
  }

  testWidgets('a ban for good, no reason written', (t) async {
    await show(t, 320, 568);
    BanWatch.instance.debugSet(const BanInfo(''));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(find.text('حظر دائم'), findsOneWidget);
    expect(find.text('ما انكتب سبب'), findsOneWidget);
    expect(find.text('ينتهي الحظر بعد'), findsNothing);
    expect(t.takeException(), isNull);
    BanWatch.instance.debugSet(null);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('the screen lets the student back in when the time is up', (
    t,
  ) async {
    await show(t, 390, 844);
    final until = DateTime.now()
        .add(const Duration(seconds: 2))
        .millisecondsSinceEpoch;
    var ended = false;
    await t.pumpWidget(
      MaterialApp(
        home: BanScreen(ban: BanInfo('x', until), onEnd: () => ended = true),
      ),
    );
    await t.runAsync(() => Future.delayed(const Duration(seconds: 3)));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(ended, isTrue);
    await t.pumpWidget(const SizedBox());
  });
}
