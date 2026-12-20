import 'dart:convert';

import 'package:academy_app/data/push.dart';
import 'package:academy_app/data/rtdb.dart';
import 'package:academy_app/screens/teachers_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('channels are parsed and checked like the website', () {
    final yt = parseChannels({
      'a': {
        'id': 'UCPNNntWqHsaKkUavnFRkYzQ',
        'n': 'حسين',
        's': 'الفيزياء',
        'o': 2,
      },
      'b': {
        'id': 'UCc79PeNIhSunHobfSgWAEng',
        'n': 'رفل',
        's': 'العربي',
        'o': 1,
      },
      'bad': {'id': 'not-a-channel', 'n': 'x'},
    }, youtube: true);
    expect(yt.map((c) => c.name), ['رفل', 'حسين']);
    final tg = parseChannels({
      'x': {'u': 'teacher_mh', 'n': 'حسين'},
      'y': {'u': '1bad', 'n': 'no'},
    }, youtube: false);
    expect(tg.single.id, 'teacher_mh');
  });

  testWidgets('the page draws both tabs on a phone without overflow', (
    t,
  ) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    const yt = 'UCPNNntWqHsaKkUavnFRkYzQ';
    SharedPreferences.setMockInitialValues({
      'rtdb:${Rtdb.baseUrl}/ytChannels.json': jsonEncode({
        'a': {'id': yt, 'n': 'استاذ حسين محمد', 's': 'الفيزياء', 'o': 1},
        'b': {
          'id': 'UCc79PeNIhSunHobfSgWAEng',
          'n': 'الست رفل الزبيدي',
          's': 'اللغة العربية',
          'o': 2,
        },
      }),
      'rtdb:${Rtdb.baseUrl}/tgChannels.json': jsonEncode({
        'x': {'u': 'teacher_mh', 'n': 'قناة الفيزياء', 's': 'الفيزياء'},
      }),
      'tube_feed': jsonEncode([
        {'v': 'abcdefghijk', 't': 'محاضرة الفصل الأول', 'c': yt, 'w': 1500},
      ]),
      'tg_feed': jsonEncode([
        {
          'c': 'teacher_mh',
          'i': 5,
          'p': 1,
          't': 'ملزمة الفصل الأول',
          'd': [
            {'n': 'ملزمة.pdf', 'z': '2 MB'},
          ],
        },
      ]),
    });
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TeachersPage(),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('قنوات المدرسين'), findsOneWidget);
    final list = find.byType(Scrollable).first;
    await t.dragUntilVisible(
      find.text('محاضرة الفصل الأول'),
      list,
      const Offset(0, -200),
    );
    expect(find.text('أحدث المحاضرات'), findsOneWidget);
    await t.drag(list, const Offset(0, 3000));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('تلكرام').first);
    await t.pump(const Duration(milliseconds: 400));
    await t.dragUntilVisible(
      find.text('ملزمة.pdf'),
      find.byType(Scrollable).last,
      const Offset(0, -200),
    );
    expect(find.text('آخر المنشورات'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  Future<void> openPage(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    const yt = 'UCPNNntWqHsaKkUavnFRkYzQ';
    SharedPreferences.setMockInitialValues({
      'rtdb:${Rtdb.baseUrl}/ytChannels.json': jsonEncode({
        'a': {'id': yt, 'n': 'استاذ حسين محمد', 's': 'الفيزياء', 'o': 1},
      }),
      'rtdb:${Rtdb.baseUrl}/tgChannels.json': jsonEncode({
        'x': {'u': 'teacher_mh', 'n': 'قناة الفيزياء', 's': 'الفيزياء'},
      }),
      'tube_feed': jsonEncode([
        {'v': 'abcdefghijk', 't': 'محاضرة الفصل الأول', 'c': yt, 'w': 1500},
      ]),
    });
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: page),
      ),
    );
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('a new-video notification goes straight to that video', (
    t,
  ) async {
    await openPage(t, const TeachersPage(playV: 'abcdefghijk'));
    // signed out here: it tries to play and asks to sign in first
    expect(find.text('سجّل دخولك حتى تشاهد وتحصل نقاط'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a Telegram notification opens that channel', (t) async {
    await openPage(t, const TeachersPage(tgChannel: 'Teacher_MH'));
    expect(find.text('أساتذتي'), findsOneWidget);
    expect(find.text('قناة الفيزياء'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('the teachers sheet has the new-lecture bell', (t) async {
    Push.instance.resetForTest();
    await openPage(t, const TeachersPage());
    await t.tap(find.text('أساتذتي').first);
    await t.pumpAndSettle();
    expect(find.text('إشعار عند نزول محاضرة جديدة'), findsOneWidget);
    expect(Push.instance.isOn('tube'), isTrue);
    await t.tap(find.byKey(const ValueKey('tube-push')));
    await t.pump();
    expect(Push.instance.isOn('tube'), isFalse);
    await t.pump(const Duration(seconds: 5));
    Push.instance.resetForTest();
  });
}
