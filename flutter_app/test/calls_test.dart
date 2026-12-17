import 'package:academy_app/data/calls.dart';
import 'package:academy_app/data/live.dart';
import 'package:academy_app/widgets/call_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('live: put and patch build the tree like onValue', () {
    Object? v;
    v = liveApply(v, 'put', '/', {
      'a': {'x': 1},
      'b': 2,
    });
    expect(v, {
      'a': {'x': 1},
      'b': 2,
    });
    v = liveApply(v, 'put', '/a/y', 3);
    expect((v as Map)['a'], {'x': 1, 'y': 3});
    v = liveApply(v, 'patch', '/a', {'x': null, 'z': 4});
    expect((v as Map)['a'], {'y': 3, 'z': 4});
    v = liveApply(v, 'put', '/b', null);
    expect((v as Map).containsKey('b'), isFalse);
    v = liveApply(v, 'put', '/', null);
    expect(v, isNull);
    // a list from the database turns into a map when a child changes
    expect(liveApply(['p', 'q'], 'put', '/1', 'r'), {'0': 'p', '1': 'r'});
  });

  test('calls: clock, opus settings, safety code, network words', () {
    expect(callClock(0), '0:00');
    expect(callClock(75), '1:15');
    expect(callClock(3725), '1:02:05');
    const sdp =
        'v=0\r\na=rtpmap:111 opus/48000/2\r\na=fmtp:111 minptime=10;useinbandfec=0\r\n';
    final t = tuneOpus(sdp);
    expect(t, contains('useinbandfec=1'));
    expect(t, contains('minptime=10'));
    expect(t, contains('maxaveragebitrate=32000'));
    expect(t, contains('a=ptime:20'));
    final t2 = tuneOpus('a=rtpmap:96 opus/48000/2\r\n');
    expect(t2, contains('a=fmtp:96 useinbandfec=1'));
    expect(tuneOpus('no audio'), 'no audio');
    const a = 'a=fingerprint:sha-256 AA:BB:CC\r\n',
        b = 'a=fingerprint:sha-256 11:22:33\r\n';
    final code = callSafetyCode(a, b);
    expect(code, matches(RegExp(r'^\d{4} \d{4} \d{4}$')));
    expect(callSafetyCode(b, a), code); // the same on both phones
    expect(callSafetyCode('', ''), '');
    expect(
      callNetNow(
        st: 'reconnect',
        otherName: 'علي حسن',
        inLoss: 0,
        outLoss: 0,
        jit: 0,
        rtt: 0,
      )!.text,
      'انقطع الاتصال، يمكن نت علي مقطوع',
    );
    expect(
      callNetNow(
        st: 'on',
        otherName: 'علي',
        inLoss: .2,
        outLoss: .2,
        jit: 0,
        rtt: 0,
      )!.text,
      'النت ضعيف عندك وعند علي',
    );
    expect(
      callNetNow(
        st: 'on',
        otherName: 'x',
        inLoss: 0,
        outLoss: 0,
        jit: 0,
        rtt: 0,
      ),
      isNull,
    );
    expect(callByeText('no', true), 'رفض المكالمة');
    expect(callByeText('miss', false), 'فاتتك مكالمة');
  });

  testWidgets('the call screen: ringing, then talking, then minimised', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(420, 860);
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
    expect(find.text('مكالمة صوتية واردة'), findsOneWidget);
    expect(find.text('رد'), findsOneWidget);
    expect(find.text('رفض'), findsOneWidget);
    c
      ..st = 'on'
      ..secs = 65
      ..otherMuted = true;
    k.debugShow(c);
    await t.pump();
    expect(find.text('1:05'), findsOneWidget);
    expect(find.text('كاتم الصوت'), findsOneWidget);
    expect(find.text('إنهاء'), findsOneWidget);
    expect(find.textContaining('+10 نقاط بعد'), findsOneWidget);
    await t.tap(find.text('مشفّرة بين الطرفين'));
    await t.pump();
    expect(find.text('رمز الأمان'), findsOneWidget);
    k.minimize();
    await t.pump();
    expect(find.text('تحت'), findsOneWidget);
    expect(find.text('علي حسن'), findsOneWidget); // the pill
    k.debugShow(null);
    await t.pump();
    expect(find.text('إنهاء'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
