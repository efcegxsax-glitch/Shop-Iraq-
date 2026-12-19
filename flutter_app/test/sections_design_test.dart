import 'package:academy_app/screens/section_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [320.0, 390.0]) {
    for (final pushed in [true, false]) {
      testWidgets('holidays, exams, results fit at $w (pushed $pushed)', (
        t,
      ) async {
        SharedPreferences.setMockInitialValues({});
        t.view.physicalSize = Size(w * 3, 700 * 3);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        for (final (p, title) in [
          (HolidaysPage(pushed: pushed), 'العطل والدوام'),
          (ExamsPage(pushed: pushed), 'الامتحانات'),
          (ResultsPage(pushed: pushed), 'النتائج'),
        ]) {
          await t.pumpWidget(
            MaterialApp(
              key: ValueKey(title),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: pushed ? p : Scaffold(body: p),
              ),
            ),
          );
          await t.pump();
          expect(t.takeException(), isNull, reason: title);
          expect(find.text(title), findsOneWidget);
          expect(
            find.byTooltip('رجوع'),
            pushed ? findsOneWidget : findsNothing,
          );
          await t.drag(find.byType(ListView).first, const Offset(0, -500));
          await t.pump();
          expect(t.takeException(), isNull, reason: title);
        }
      });
    }
  }
}
