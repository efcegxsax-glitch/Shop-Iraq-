import 'package:academy_app/widgets/embed/g3d_cover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(bool show) => MaterialApp(
  home: G3dCover(show: show, icon: Icons.forest, text: 'جاري التجهيز'),
);

void main() {
  testWidgets('the cover shows while the 3D page gets ready, then goes', (
    t,
  ) async {
    await t.pumpWidget(_app(true));
    expect(find.text('جاري التجهيز'), findsOneWidget);
    await t.pumpWidget(_app(false));
    // it fades, then nothing is drawn or animated any more
    await t.pump(const Duration(milliseconds: 800));
    await t.pumpAndSettle();
    expect(find.text('جاري التجهيز'), findsNothing);
  });

  testWidgets('a cover that starts hidden draws nothing', (t) async {
    await t.pumpWidget(_app(false));
    await t.pumpAndSettle();
    expect(find.text('جاري التجهيز'), findsNothing);
  });
}
