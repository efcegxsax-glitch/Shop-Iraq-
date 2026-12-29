import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/mods.dart';
import 'package:academy_app/widgets/gold_seal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget w) => MaterialApp(home: Scaffold(body: w));
final _gold = find.byKey(const Key('gold-points'));

void main() {
  tearDown(() {
    Auth.instance.uid = null;
    ModStore.instance.apply(null, false);
  });

  testWidgets('a premium student sees his points in gold', (t) async {
    Auth.instance.uid = 'me';
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'me': {'at': 1},
      },
    );
    await t.pumpWidget(_app(const GoldPoints(child: Text('120'))));
    expect(_gold, findsOneWidget);
    expect(find.text('120'), findsOneWidget);
  });

  testWidgets('without premium, or when it ended, they stay as they are', (
    t,
  ) async {
    Auth.instance.uid = 'me';
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'me': {'until': 1},
      },
    );
    await t.pumpWidget(_app(const GoldPoints(child: Text('120'))));
    expect(_gold, findsNothing);
  });

  testWidgets('own points are gold even when the panel hides the seal', (
    t,
  ) async {
    Auth.instance.uid = 'me';
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'me': {'at': 1},
        'x': {'at': 1},
      },
      badge: false,
    );
    await t.pumpWidget(
      _app(
        const Column(
          children: [
            GoldPoints(child: Text('mine')),
            GoldPoints(uid: 'x', child: Text('his')),
          ],
        ),
      ),
    );
    expect(_gold, findsOneWidget);
  });

  testWidgets('on the board another premium student is gold, the rest not', (
    t,
  ) async {
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'x': {'at': 1},
      },
    );
    await t.pumpWidget(
      _app(
        const Column(
          children: [
            GoldPoints(uid: 'x', child: Text('x')),
            GoldPoints(uid: 'y', child: Text('y')),
          ],
        ),
      ),
    );
    expect(_gold, findsOneWidget);
  });

  testWidgets('the gold appears as soon as premium is read', (t) async {
    Auth.instance.uid = 'me';
    await t.pumpWidget(_app(const GoldPoints(child: Text('5'))));
    expect(_gold, findsNothing);
    ModStore.instance.apply(
      null,
      false,
      prem: {
        'me': {'at': 1},
      },
    );
    await t.pump();
    expect(_gold, findsOneWidget);
  });
}
