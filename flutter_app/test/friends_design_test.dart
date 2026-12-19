import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/friends_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map _seed(int now, {int tab = 0, bool empty = false}) => {
  'tab': tab,
  'friends': empty
      ? []
      : [
          for (var i = 0; i < 7; i++)
            {
              'uid': 'f$i',
              'name': i == 0
                  ? 'مصطفى عبد الرحمن الكبيسي الطويل جداً'
                  : 'صديق $i',
              'studentNumber': '1234$i',
              'since': now - i * 86400000,
            },
        ],
  'incoming': empty
      ? []
      : [
          {
            'fromUid': 'r1',
            'fromName': 'نور الهدى عبد الكريم الحسيني',
            'fromStudentNumber': '55555',
            'createdAt': now - 120000,
          },
        ],
  'sent': empty
      ? []
      : [
          {'uid': 's1', 'toName': 'حسين علي', 'toStudentNumber': '77777'},
        ],
  'blocked': empty
      ? []
      : [
          {'uid': 'b1', 'name': 'محظور واحد'},
        ],
  if (tab == 2)
    'results': [
      {
        'uid': 'x',
        'name': 'طالب جديد',
        'studentNumber': '99999',
        'governorate': 'بغداد',
      },
      {'uid': 'f1', 'name': 'صديق 1', 'studentNumber': '12341'},
      {'uid': 's1', 'name': 'حسين علي', 'studentNumber': '77777'},
      {'uid': 'r1', 'name': 'نور الهدى', 'studentNumber': '55555'},
    ],
};

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final w in [320.0, 390.0]) {
    for (final tab in [0, 1, 2]) {
      testWidgets('friends tab $tab at $w', (t) async {
        SharedPreferences.setMockInitialValues({});
        t.view.physicalSize = Size(w * 3, (tab == 2 ? 1100 : 700) * 3);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        Auth.instance.uid = 'me';
        addTearDown(() => Auth.instance.uid = null);
        await t.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: FriendsPage(seed: _seed(now, tab: tab)),
            ),
          ),
        );
        await t.pump();
        expect(t.takeException(), isNull);
        expect(find.text('الأصدقاء'), findsOneWidget);
        if (tab == 0) {
          expect(find.text('عندك 7 أصدقاء'), findsOneWidget);
          expect(find.byTooltip('دردشة'), findsWidgets);
          expect(find.text('دوّر بأصدقائك'), findsOneWidget);
          await t.enterText(find.byType(TextField), 'مصطفى');
          await t.pump();
          expect(find.text('صديق 3'), findsNothing);
          await t.drag(find.byType(ListView), const Offset(0, -2000));
          await t.pump();
          await t.tap(find.text('اعرض'));
          await t.pump();
          expect(find.text('رفع الحظر'), findsOneWidget);
        } else if (tab == 1) {
          expect(find.text('قبول'), findsOneWidget);
          expect(find.text('رفض'), findsOneWidget);
          expect(find.text('إلغاء'), findsOneWidget);
        } else {
          expect(find.text('نتائج البحث'), findsOneWidget);
          expect(find.text('إضافة'), findsWidgets);
          expect(find.text('إلغاء الطلب'), findsOneWidget);
          expect(find.text('قبول'), findsOneWidget);
        }
        expect(t.takeException(), isNull);
      });
    }
    testWidgets('friends empty at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: FriendsPage(seed: _seed(now, empty: true)),
          ),
        ),
      );
      await t.pump();
      expect(find.text('دائرتك بعدها فارغة'), findsOneWidget);
      await t.tap(find.text('ضيف أول صديق'));
      await t.pumpAndSettle();
      expect(find.text('لاگي صديقك'), findsOneWidget);
      await t.tap(find.text('الطلبات'));
      await t.pumpAndSettle();
      expect(find.text('ماكو طلبات جديدة'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
