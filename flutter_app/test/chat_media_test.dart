import 'dart:convert';
import 'dart:typed_data';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/screens/chat_media.dart';
import 'package:academy_app/screens/chat_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('safe urls follow the website rules', () {
    expect(
      chatSafeUrl('data:audio/webm;codecs=opus;base64,AAA', audio: true),
      isNotNull,
    );
    expect(chatSafeUrl('data:audio/mp4;base64,AAA', audio: true), isNotNull);
    expect(chatSafeUrl('data:text/html;base64,AAA', audio: true), isNull);
    expect(chatSafeUrl('javascript:alert(1)', audio: true), isNull);
    expect(
      chatSafeUrl('data:application/pdf;base64,AAA', audio: false),
      isNotNull,
    );
    expect(chatSafeUrl('data:audio/mp4;base64,AAA', audio: false), isNull);
    expect(chatSafeUrl('http://x.com/a.pdf', audio: false), isNull);
    expect(chatSafeUrl('https://x.com/a.pdf', audio: false), isNotNull);
    expect(chatSafeUrl(null, audio: false), isNull);
  });

  test('data url bytes and clock', () {
    final d = chatDataBytes(
      'data:application/pdf;base64,${base64Encode([1, 2, 3])}',
    );
    expect(d!.mime, 'application/pdf');
    expect(d.bytes, [1, 2, 3]);
    expect(chatDataBytes('https://x'), isNull);
    expect(chatDataBytes('data:a;base64,@@@'), isNull);
    expect(chatClock(0), '0:00');
    expect(chatClock(75), '1:15');
  });

  test('pictures become a small jpeg like the website', () async {
    final big = im.Image(width: 3000, height: 1500);
    im.fill(big, color: im.ColorRgb8(30, 120, 200));
    final r = await chatPrepImage(Uint8List.fromList(im.encodePng(big)));
    expect(r, isNotNull);
    expect(r!.url.startsWith('data:image/jpeg;base64,'), isTrue);
    expect(r.w, 1280);
    expect(r.h, 640);
    expect(r.url.length, lessThan(330000));
    expect(await chatPrepImage(Uint8List.fromList([1, 2, 3])), isNull);
  });

  Future<void> open(WidgetTester t, List<Map<String, Object?>> seed) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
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
            otherName: 'زينب',
            otherAvatar: '',
            seed: seed,
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('voice and pdf messages open in the app', (t) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await open(t, [
      {
        'id': now - 3000,
        'from': 'a',
        'type': 'voice',
        'audioUrl': 'data:audio/webm;base64,AAAA',
        'duration': 42,
      },
      {
        'id': now - 2000,
        'from': 'me',
        'type': 'file',
        'fileUrl': 'data:application/pdf;base64,AAAA',
        'fileName': 'ملزمة الفيزياء.pdf',
        'fileSize': 1572864,
      },
    ]);
    expect(t.takeException(), isNull);
    expect(find.byType(ChatVoice), findsOneWidget);
    expect(find.text('0:42'), findsOneWidget);
    expect(find.textContaining('ملزمة الفيزياء'), findsOneWidget);
    expect(find.textContaining('اضغط للفتح'), findsOneWidget);
    expect(find.textContaining('افتحها من الموقع'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('mic when empty, send after typing', (t) async {
    await open(t, []);
    expect(find.byTooltip('سجّل رسالة صوتية'), findsOneWidget);
    expect(find.byTooltip('أرسل'), findsNothing);
    await t.enterText(find.byType(TextField), 'هلا');
    await t.pump();
    expect(find.byTooltip('أرسل'), findsOneWidget);
    expect(find.byTooltip('سجّل رسالة صوتية'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
