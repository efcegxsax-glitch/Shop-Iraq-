import 'package:academy_app/widgets/premium_promo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget w) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Center(child: SizedBox(width: 360, child: w)),
    ),
  ),
);

void main() {
  testWidgets('ordinary points: a green note with how many', (t) async {
    await t.pumpWidget(_app(const PointsNote(base: 1, got: 1)));
    expect(find.byKey(const Key('pts-note')), findsOneWidget);
    expect(find.text('\u2066+1\u2069 نقطة'), findsOneWidget);
    expect(find.textContaining('Premium'), findsNothing);
  });

  testWidgets('premium doubled them: the note is gold, with ×2', (t) async {
    await t.pumpWidget(_app(const PointsNote(base: 1, got: 2)));
    expect(find.byKey(const Key('pts-note-gold')), findsOneWidget);
    expect(find.text('\u2066+2\u2069 نقاط'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);
    expect(
      find.text('دبل ويا Premium، بدونه جان \u2066+1\u2069'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('×3 from the panel shows ×3', (t) async {
    await t.pumpWidget(_app(const PointsNote(base: 10, got: 30)));
    expect(find.text('×3'), findsOneWidget);
    expect(find.text('\u2066+30\u2069 نقاط'), findsOneWidget);
  });
}
