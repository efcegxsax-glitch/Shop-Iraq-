import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/yt_study_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => Auth.instance.uid = null);

  for (final w in [320.0, 390.0]) {
    testWidgets('youtube study setup fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: YtStudyPage(),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('ذاكر من فيديو يوتيوب'), findsOneWidget);
      expect(find.text('×2'), findsOneWidget);
      expect(find.text('أسئلة حضور'), findsOneWidget);
      expect(find.textContaining('1000'), findsNothing);
      await t.drag(find.byType(ListView).first, const Offset(0, -600));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.tap(find.text('ابدأ المشاهدة'));
      await t.pump();
      expect(find.text('الرجاء إدخال رابط يوتيوب صحيح'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('signed-out view fits at 320', (t) async {
    t.view.physicalSize = const Size(960, 1704);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: YtStudyPage(),
        ),
      ),
    );
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
