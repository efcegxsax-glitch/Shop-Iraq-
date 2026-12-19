import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/extra_pages.dart';

String _d(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

void main() {
  final now = DateTime.now();
  final data = {
    'created': now.millisecondsSinceEpoch - 5 * 864e5.toInt(),
    'members': {
      'me': {'alias': 'نجمة الصباح', 'gov': 'بغداد'},
      'o': {'alias': 'صقر الجنوب', 'gov': 'البصرة'},
    },
    'days': {
      _d(now): {
        'me': {'points': 40, 'sessions': 2},
        'o': {'points': 70, 'sessions': 3},
      },
      _d(now.subtract(const Duration(days: 2))): {
        'me': {'points': 10, 'sessions': 1},
        'o': {'points': 10, 'sessions': 1},
      },
    },
    'cheers': {
      'x': {'from': 'o', 'i': 0, 'at': now.millisecondsSinceEpoch - 60000},
    },
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Auth.instance.uid = 'me';
  });
  tearDown(() => Auth.instance.uid = null);

  Future<void> pump(WidgetTester t, double w, Map? d) async {
    t.view.physicalSize = Size(w * 3, 700 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TwinPage(seed: (data: d, alias: 'قمر بغداد')),
        ),
      ),
    );
    await t.pump();
  }

  for (final w in [320.0, 390.0]) {
    testWidgets('twin paired fits at $w', (t) async {
      await pump(t, w, data);
      expect(find.text('توأم المذاكرة'), findsOneWidget);
      expect(find.text('صقر الجنوب'), findsOneWidget);
      expect(
        find.text('توأمك متقدم عليك بـ 30 نقطة، دورك هسه'),
        findsOneWidget,
      );
      expect(
        find.text('توأمك غاب البارحة\nابعثله تشجيع من تحت حتى يرجع يذاكر وياك'),
        findsOneWidget,
      );
      await t.drag(find.byType(ListView).first, const Offset(0, -2000));
      await t.pump();
      expect(find.text('إنهاء التوأمة'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('twin alone fits at $w', (t) async {
      await pump(t, w, null);
      expect(find.text('قمر بغداد'), findsOneWidget);
      expect(find.text('مرحلتك'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -1500));
      await t.pump();
      expect(find.text('دوّر لي على توأم'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
