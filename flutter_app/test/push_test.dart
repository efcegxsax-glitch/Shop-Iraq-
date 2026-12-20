import 'dart:convert';

import 'package:academy_app/data/push.dart';
import 'package:academy_app/screens/notifications_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('pushIsOff (the website\'s _pushOff and PushFilter.java)', () {
    test('every kind on: nothing is dropped', () {
      for (final d in [
        {'kind': 'msg'},
        {'cat': 'urgent'},
        {'tube': 'abcdefghijk'},
        {'tg': 'teacher1'},
        {'tb': 1},
        {'nb': 1},
      ]) {
        expect(pushIsOff(d, {}, {}), isFalse, reason: '$d');
      }
    });
    test('a switched-off kind is dropped, the others stay', () {
      expect(pushIsOff({'kind': 'msg'}, {'msg'}, {}), isTrue);
      expect(pushIsOff({'kind': 'call'}, {'msg'}, {}), isFalse);
      expect(pushIsOff({'cat': 'holiday'}, {'holiday'}, {}), isTrue);
      expect(pushIsOff({'cat': 'urgent'}, {'holiday'}, {}), isFalse);
      expect(pushIsOff({'nb': 1}, {'tgnews'}, {}), isTrue);
      expect(pushIsOff({'tube': 'x'}, {'tube'}, {}), isTrue);
      expect(pushIsOff({'tb': 1}, {'lec'}, {}), isTrue);
      expect(pushIsOff({'coach': 'hi'}, {'coach'}, {}), isTrue);
      expect(pushIsOff({'motiv': 1}, {'motiv'}, {}), isTrue);
    });
    test('a hidden Telegram channel is dropped, another one is not', () {
      expect(pushIsOff({'tg': 'Ali_Teacher'}, {}, {'ali_teacher'}), isTrue);
      expect(pushIsOff({'tg': 'other_one'}, {}, {'ali_teacher'}), isFalse);
      expect(pushIsOff({'tg': 'other_one'}, {'tg'}, {}), isTrue);
    });
  });

  test('a tapped push leads to its page (the website\'s _pushOpen)', () {
    expect(pushTarget({'kind': 'msg', 'from': 'u1', 'fromName': 'علي'}), (
      go: 'chat',
      id: 'u1',
      ch: 'علي',
    ));
    expect(pushTarget({'tube': 'abcdefghijk', 'ch': 'UCx'})?.go, 'tube');
    expect(pushTarget({'tube': 'bad'}), isNull);
    expect(pushTarget({'tg': 'teacher1'})?.go, 'tg');
    expect(pushTarget({'tb': 1})?.go, 'table');
    expect(pushTarget({'go': 'news', 'id': '1700000000'}), (
      go: 'news',
      id: '1700000000',
      ch: '',
    ));
    expect(pushTarget({'go': 'holiday'})?.go, 'holiday');
    expect(pushTarget({'kind': 'shan', 'sid': '654321'}), (
      go: 'shan',
      id: '654321',
      ch: '',
    ));
    expect(pushIsOff({'kind': 'shan'}, {'shan'}, {}), isTrue);
    expect(pushIsOff({'kind': 'shan'}, {}, {}), isFalse);
    expect(pushTarget({'go': 'evil'}), isNull);
    expect(pushTarget({}), isNull);
  });

  test('the governorate codes are the website\'s 19', () {
    expect(pushGovCodes.length, 19);
    expect(pushGovCodes['بغداد'], 'baghdad');
    expect(pushGovCodes['ذي قار'], 'dhiqar');
    expect(pushKinds.length, 15);
  });

  testWidgets('the settings page switches kinds off and keeps them', (t) async {
    SharedPreferences.setMockInitialValues({});
    final push = Push.instance..resetForTest();
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PushSettingsPage(),
        ),
      ),
    );
    expect(find.text('رسائل الأصدقاء'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pn_msg')));
    await t.pump(const Duration(seconds: 3));
    expect(push.isOn('msg'), isFalse);
    expect(push.isOn('call'), isTrue);
    final p = await SharedPreferences.getInstance();
    final saved = jsonDecode(p.getString('iraqiStudentNotifPrefs')!);
    expect(saved['msg'], isFalse);
    expect(saved['urgent'], isTrue);
    // the phone's own filter (PushFilter.kt) reads this while the app is closed
    expect(p.getString('isp_pn_off'), ',msg,');
    await t.tap(find.text('كل الإشعارات'));
    await t.pump(const Duration(seconds: 3));
    expect(pushKinds.every((k) => push.isOn(k.key)), isTrue);
    expect(p.getString('isp_pn_off'), ',,');
  });
}
