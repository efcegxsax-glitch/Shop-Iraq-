import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/screens/garden_page.dart';

void main() {
  test('stage names follow the website', () {
    expect(gardenStage(0), 'بذرة');
    expect(gardenStage(0.2), 'بادرة');
    expect(gardenStage(0.75), 'تزهر');
    expect(gardenStage(0.9), 'تثمر');
    expect(gardenStage(1), 'أثمرت');
  });

  testWidgets('setup: species, minutes and the counters', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: GardenPage(
            sampleUser: {
              'gardenTrees': 4,
              'gardenDead': 1,
              'gardenMinutes': 135,
              'garden_apple': 2,
            },
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('ازرع بذرة وادرس'), findsOneWidget);
    expect(find.text('ازرع البذرة  +25 نقطة'), findsOneWidget);
    expect(find.text('تفاح 2'), findsOneWidget);
    expect(find.text('2.3'), findsOneWidget); // 135 minutes
    await t.tap(find.text('45'));
    await t.pump();
    expect(find.text('ازرع البذرة  +45 نقطة'), findsOneWidget);
  });

  testWidgets('the tree draws at every stage', (t) async {
    for (final g in [0.0, 0.1, 0.4, 0.75, 0.9, 1.0]) {
      for (final dead in [false, true]) {
        await t.pumpWidget(
          CustomPaint(
            size: const Size(400, 500),
            painter: TreePainter(
              grow: g,
              color: const Color(0xFFB91C1C),
              seed: 7,
              dead: dead,
            ),
          ),
        );
        expect(t.takeException(), isNull);
      }
    }
  });
}
