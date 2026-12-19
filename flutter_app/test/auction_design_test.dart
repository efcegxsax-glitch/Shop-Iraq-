import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/extra_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  final cur = {
    'id': 'a1',
    'title': 'سماعات لاسلكية أصلية',
    'desc': 'توصلك لباب البيت',
    'endsAt': now + 2 * 3600000,
    'step': 10,
    'minBid': 50,
  };
  final bids = {
    'top': {'uid': 'o', 'name': 'علي حسن', 'amount': 320},
    'log': {
      'x': {'uid': 'o', 'name': 'علي حسن', 'amount': 320, 'at': now - 60000},
      'y': {'uid': 'me', 'name': 'سارة', 'amount': 300, 'at': now - 120000},
    },
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Auth.instance.uid = 'me';
  });
  tearDown(() => Auth.instance.uid = null);

  for (final w in [320.0, 390.0]) {
    testWidgets('auction fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AuctionPage(seed: (cur: cur, bids: bids, pts: 1500)),
          ),
        ),
      );
      await t.pump();
      expect(find.text('مزاد النقاط'), findsOneWidget);
      expect(find.text('سماعات لاسلكية أصلية'), findsOneWidget);
      expect(find.text('320 نقطة'), findsOneWidget);
      expect(find.text('زايد بـ 330 نقطة'), findsOneWidget);
      await t.tap(find.byIcon(Icons.add));
      await t.pump();
      expect(find.text('زايد بـ 340 نقطة'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -1500));
      await t.pump();
      expect(find.text('آخر المزايدات'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('no auction', (t) async {
    t.view.physicalSize = const Size(320 * 3, 700 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: AuctionPage(seed: (cur: null, bids: null, pts: 90)),
      ),
    );
    await t.pump();
    expect(find.textContaining('ماكو مزاد هسه'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
