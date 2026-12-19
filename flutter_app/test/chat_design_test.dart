import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/calls.dart';
import 'package:academy_app/screens/chat_pages.dart';
import 'package:academy_app/widgets/call_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final w in [320.0, 390.0]) {
    testWidgets('inbox new design at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChatListPage(
              seed: [
                {
                  'otherUid': 'a',
                  'otherName': 'علي حسن محمد الطويل جداً',
                  'lastMessage': 'هلا شلونك؟ خلصت الواجب لو بعد؟',
                  'lastAt': now - 60000,
                  'unread': true,
                },
                {
                  'otherUid': 'b',
                  'otherName': 'زينب',
                  'lastMessage': 'مكالمة صوتية 2:10',
                  'lastAt': now - 3600000,
                  'pinned': true,
                  'muted': true,
                },
                {
                  'otherUid': 'c',
                  'lastMessage': 'صورة',
                  'lastAt': now - 86400000,
                },
              ],
            ),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('الرسائل'), findsOneWidget);
      expect(find.text('عندك 1 رسالة جديدة'), findsOneWidget);
      expect(find.text('المثبتة'), findsWidgets);
      expect(find.text('كل المحادثات'), findsOneWidget);
      expect(find.byTooltip('محادثة جديدة'), findsOneWidget);
      await t.tap(find.text('غير مقروءة'));
      await t.pump();
      expect(find.text('زينب'), findsNothing);
      expect(find.text('جديد'), findsOneWidget);
      await t.tap(find.text('الكل'));
      await t.pump();
      await t.enterText(find.byType(TextField), 'زينب');
      await t.pump();
      expect(find.text('علي حسن محمد الطويل جداً'), findsNothing);
      expect(find.text('زينب'), findsNWidgets(2));
      await t.enterText(find.byType(TextField), 'ماكو');
      await t.pump();
      expect(find.text('ماكو محادثة بهذا الاسم'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('chat new design at $w', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChatThreadPage(
              otherUid: 'a',
              otherName: 'علي حسن محمد الطويل جداً جداً',
              otherAvatar: '',
              otherStudentNumber: '123456',
              seed: [
                {'id': now - 90000000, 'from': 'a', 'text': 'هلا'},
                {
                  'id': now - 5000,
                  'from': 'me',
                  'text': 'هلا بيك، شلونك؟ ' * 6,
                  'rep': {'x': 'هلا'},
                },
                {'id': now - 4000, 'from': 'a', 'type': 'call', 'st': 'done'},
                {'id': now - 3000, 'from': 'a', 'type': 'room', 'rid': 'r1'},
                {'id': now - 2000, 'from': 'me', 'type': 'voice'},
              ],
            ),
          ),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(find.text('رقم الطالب 123456'), findsOneWidget);
      expect(find.byTooltip('مكالمة صوتية'), findsOneWidget);
      expect(find.text('اليوم'), findsOneWidget);
      expect(find.text('ادخل الغرفة'), findsOneWidget);
      expect(find.text('اكتب رسالة...'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('chat hello at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Auth.instance.uid = 'me';
      addTearDown(() => Auth.instance.uid = null);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ChatThreadPage(
              otherUid: 'a',
              otherName: 'زينب',
              otherAvatar: '',
              seed: [],
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('ابدأ المحادثة بسلام 👋'), findsOneWidget);
      expect(find.text('محادثة خاصة'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('call screen fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final k = Calls.instance;
      await t.pumpWidget(
        const MaterialApp(
          home: CallLayer(child: Scaffold(body: Text('تحت'))),
        ),
      );
      final c = Call('callee', 'me', 'him', 'علي حسن', '')..st = 'in';
      k.debugShow(c);
      await t.pump();
      expect(t.takeException(), isNull);
      c
        ..st = 'on'
        ..secs = 65
        ..otherMuted = true
        ..showCode = true;
      k.debugShow(c);
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('رمز الأمان'), findsOneWidget);
      k.minimize();
      await t.pump();
      expect(t.takeException(), isNull);
      k.debugShow(null);
      await t.pump();
      await t.pumpWidget(const SizedBox());
    });
  }
}
