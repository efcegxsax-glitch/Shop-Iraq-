import 'dart:async';

import 'package:academy_app/data/calls.dart';
import 'package:academy_app/data/live.dart';
import 'package:academy_app/widgets/call_layer.dart';
import 'package:academy_app/widgets/common.dart' show NetImage;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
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
    expect(find.text('+10'), findsOneWidget);
    expect(find.text('نقاط'), findsOneWidget);
    expect(find.text('بعد 23:55'), findsOneWidget);
    await t.tap(find.text('مشفّرة بين الطرفين'));
    await t.pump();
    expect(find.text('رمز الأمان'), findsOneWidget);
    k.minimize();
    await t.pump();
    await t.pump(const Duration(milliseconds: 740));
    expect(find.text('تحت'), findsOneWidget);
    expect(find.text('رمز الأمان'), findsNothing);
    expect(find.text('ع'), findsOneWidget);
    expect(find.text('علي حسن'), findsOneWidget); // the pill
    k.debugShow(null);
    await t.pump();
    expect(find.text('إنهاء'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  final k = Calls.instance;
  tearDown(() => k.debugShow(null));

  test('peer lookup never blocks a call or assigns a late image to the next caller', () async {
    final first = Call('caller', 'me', 'friend', 'علي', 'cached');
    k.debugShow(first);
    await k.refreshPeerAvatar(
      first,
      (path) async => throw Exception('offline'),
    );
    expect(first.otherAvatar, 'cached');
    final pending = Completer<Object?>();
    final lateReply = k.refreshPeerAvatar(first, (path) {
      expect(path, 'leaderboard/friend/avatar');
      return pending.future;
    });
    final next = Call('callee', 'me', 'new', 'زينب', '');
    k.debugShow(next);
    pending.complete('https://example.org/old.png');
    await lateReply;
    expect(first.otherAvatar, 'cached');
    expect(next.otherAvatar, isEmpty);
    final large = 'data:image/png;base64,${'x' * 9500}';
    await k.refreshPeerAvatar(next, (path) async {
      expect(path, 'leaderboard/new/avatar');
      return large;
    });
    expect(next.otherAvatar, large);
  });

  Future<void> show(
    WidgetTester t,
    Call c, {
    Size size = const Size(440, 956),
    bool calm = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: calm,
              padding: const EdgeInsets.only(top: 40, bottom: 20),
              viewPadding: const EdgeInsets.only(top: 40, bottom: 20),
            ),
            child: const CallLayer(
              child: Scaffold(body: SafeArea(child: Text('المحادثة'))),
            ),
          ),
        ),
      ),
    );
    k.debugShow(c);
    await t.pump();
  }

  testWidgets('same profile and running clock survive folding and reopening', (
    t,
  ) async {
    const photo =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    final c = Call('caller', 'me', 'peer', ' مصطفى عصام', photo)
      ..st = 'on'
      ..secs = 118
      ..level = .8;
    await show(t, c);
    expect(t.widget<NetImage>(find.byType(NetImage)).src, photo);
    await t.tap(find.byTooltip('تصغير'));
    await t.pump();
    // Check intermediate frames, including the point where the portrait
    // and text used to cross while the surrounding surface shrank.
    for (int i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 60));
      final photoBox = t.getRect(find.byType(NetImage));
      expect(photoBox.overlaps(t.getRect(find.text(' مصطفى عصام'))), isFalse);
      expect(photoBox.overlaps(t.getRect(find.text('1:58'))), isFalse);
    }
    expect(find.byType(NetImage), findsOneWidget);
    c.secs = 119;
    k.debugShow(c);
    await t.pump(const Duration(milliseconds: 450));
    expect(find.text('1:59'), findsOneWidget);
    expect(t.getTopLeft(find.text('المحادثة')).dy, greaterThan(118));
    expect(t.widget<NetImage>(find.byType(NetImage)).src, photo);
    // The pill handles taps above the label at the same screen position.
    await t.tapAt(t.getCenter(find.text(' مصطفى عصام')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 710));
    expect(c.min, isFalse);
    expect(find.text('إنهاء'), findsOneWidget);
    expect(find.text('1:59'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'small phone, fallback initial, mute, reconnect, and quality details',
    (t) async {
      final c =
          Call(
              'callee',
              'me',
              'peer',
              '  زينب محمد علي حسن كاظم عبد الكريم حسين ',
              'https://ui-avatars.com/api/?name=fallback',
            )
            ..st = 'on'
            ..muted = true
            ..otherMuted = true;
      await show(t, c, size: const Size(320, 568));
      expect(find.byType(NetImage), findsNothing);
      expect(find.text('ز'), findsOneWidget);
      expect(find.text('المايك مكتوم'), findsOneWidget);
      expect(find.text('إلغاء الكتم'), findsOneWidget);
      await t.tap(find.byTooltip('جودة الاتصال'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 380));
      expect(find.text('ممتازة'), findsOneWidget);
      await t.tap(find.text('تم'));
      await t.pump();
      c
        ..st = 'reconnect'
        ..net = (lvl: 'lost', text: 'انقطع الاتصال، يمكن نت زينب مقطوع');
      k.debugShow(c);
      await t.pump();
      expect(find.text('جاي يرجع الاتصال...'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'timer alone never announces a reward, and a credit only plays once',
    (t) async {
      final c = Call('caller', 'me', 'peer', 'عدنان', '')
        ..st = 'on'
        ..secs = 1499;
      await show(t, c);
      expect(find.text('بعد 00:01'), findsOneWidget);
      c.secs = 1500;
      k.debugShow(c);
      await t.pump();
      expect(find.text('ربحت 10 نقاط!'), findsNothing);
      c.pts = 10;
      k.debugShow(c);
      await t.pump();
      await t.pump(const Duration(milliseconds: 490));
      expect(find.text('ربحت 10 نقاط!'), findsOneWidget);
      k.debugShow(c);
      await t.pump(const Duration(seconds: 3));
      expect(find.text('جمعت 10 نقاط'), findsOneWidget);
      k.minimize();
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
      k.maximize();
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
      expect(find.text('ربحت 10 نقاط!'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced motion folds immediately and does not leave an idle ticker',
    (t) async {
      final c = Call('callee', 'me', 'peer', 'سالم', '')..st = 'on';
      await show(t, c, calm: true);
      k.minimize();
      await t.pump();
      expect(find.byTooltip('إنهاء المكالمة'), findsOneWidget);
      k.maximize();
      await t.pumpAndSettle();
      expect(find.text('إنهاء'), findsOneWidget);
      k.debugShow(null);
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'mic changes the active track in the dock and the compact strip',
    (t) async {
      final input = _Input();
      final c = Call('caller', 'me', 'peer', 'لينا', '')
        ..st = 'on'
        ..stream = input;
      await show(t, c);
      await t.tap(find.text('كتم الصوت'));
      await t.pump();
      expect(input.track.enabled, isFalse);
      expect(find.text('المايك مكتوم'), findsOneWidget);
      expect(find.text('إلغاء الكتم'), findsOneWidget);
      await t.tap(find.text('مكبّر الصوت'));
      await t.pump();
      expect(c.spk, isTrue);
      k.minimize();
      await t.pump();
      await t.pump(const Duration(milliseconds: 730));
      await t.tap(find.byTooltip('إلغاء الكتم'));
      await t.pump();
      expect(input.track.enabled, isTrue);
      expect(c.muted, isFalse);
      expect(c.spk, isTrue);
      k.maximize();
      await t.pump();
      await t.pump(const Duration(milliseconds: 730));
      expect(find.text('كتم الصوت'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}

class _Input extends Fake implements rtc.MediaStream {
  final track = _Track();
  @override
  List<rtc.MediaStreamTrack> getAudioTracks() => [track];
}

class _Track extends Fake implements rtc.MediaStreamTrack {
  @override
  bool enabled = true;
}
