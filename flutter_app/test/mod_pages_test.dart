import 'package:academy_app/data/mods.dart';
import 'package:academy_app/screens/chan_request.dart';
import 'package:academy_app/screens/mod_room_page.dart';
import 'package:academy_app/screens/x3d_page.dart';
import 'package:academy_app/screens/yt_study_page.dart';
import 'package:academy_app/widgets/phoenix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('youtube study: the video id from a link, and the cooldown', () {
    expect(ytStudyId('dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(
      ytStudyId(' https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3 '),
      'dQw4w9WgXcQ',
    );
    expect(ytStudyId('https://youtu.be/dQw4w9WgXcQ?si=x'), 'dQw4w9WgXcQ');
    expect(ytStudyId('https://youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(ytStudyId('https://youtube.com/embed/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(ytStudyId('https://example.com/x'), isNull);
    expect(ytStudyId(''), isNull);
    expect(ytCooldownLeft(null, 1000), 0);
    expect(ytCooldownLeft(500, 1000), 0);
    expect(ytCooldownLeft(1000 + 61000, 1000), 2);
  });

  test('channel requests: telegram names and youtube links', () {
    expect(tgName('@Teacher_1'), 'Teacher_1');
    expect(tgName('https://t.me/s/Teacher_1/55'), 'Teacher_1');
    expect(tgName('t.me/+abcdef'), '');
    expect(tgName('ab'), '');
    expect(ytLinkOk('https://youtube.com/@teacher'), isTrue);
    expect(ytLinkOk('@teacher'), isTrue);
    expect(ytLinkOk('hello'), isFalse);
    final b = chanReqBody('tg', '@Teacher_1', 'u1', {
      'fullName': 'علي حسن',
      'studentNumber': '12345678901234',
    })!;
    expect(b['l'], 'https://t.me/Teacher_1');
    expect(b['n'], 'علي');
    expect((b['s'] as String).length, 12);
    expect(b['st'], 'new');
    expect(chanReqBody('yt', 'bad', 'u1', {}), isNull);
  });

  test('moderators: who is one, the frame and the room', () {
    final s = ModStore.instance;
    s.apply({
      'a': {
        'on': true,
        'p': {'room': true},
      },
      'b': {'on': true, 'fx': false},
      'c': {'on': false},
    }, true);
    expect(s.isMod('a'), isTrue);
    expect(s.isMod('c'), isFalse);
    expect(s.isMod(null), isFalse);
    expect(s.hasPhx('a'), isTrue);
    expect(s.hasPhx('b'), isFalse);
    expect(s.roomOk, isFalse); // signed out
    s.apply(null, false);
    expect(s.isMod('a'), isFalse);
  });

  test('mod room: who is inside, entering, the chat', () {
    const now = 1000000;
    final mem = {
      'me': {'n': 'أنا', 'at': now},
      'x': {'n': 'س', 'at': now - 1000},
      'old': {'n': 'قديم', 'at': now - 200000},
    };
    expect(mdrFresh(mem, now), ['me', 'x']);
    expect(mdrFresh(mem, now, except: 'me'), ['x']);
    String? block({Map st = const {}, Object? k, bool adm = false, Map? m}) =>
        mdrEnterBlock(
          members: m ?? mem,
          state: st,
          kickedAt: k,
          uid: 'new',
          roomAdmin: adm,
          now: now,
        );
    expect(block(), isNull);
    expect(block(k: now - 1000), contains('انطردت'));
    expect(block(k: now - 400000), isNull);
    expect(block(st: {'locked': true}), contains('مقفولة'));
    expect(block(st: {'locked': true}, adm: true), isNull);
    expect(
      block(
        m: {
          for (var i = 0; i < 11; i++) 'u$i': {'at': now},
        },
      ),
      'الغرفة ممتلئة',
    );
    final c = mdrChat({
      'b': {'u': 'x', 'tx': '2'},
      'a': {'u': 'y', 'tx': '1'},
      'z': 'bad',
    });
    expect(c.map((m) => m['tx']), ['1', '2']);
    expect(c.first['id'], 'a');
    expect(mdrChat(null), isEmpty);
    final k1 = mdrKey(now), k2 = mdrKey(now + 5000);
    expect(k1.compareTo(k2), lessThan(0));
    expect(mdrColor('abc'), mdrColor('abc'));
  });

  testWidgets('the phoenix frame draws round a moderator only', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ModStore.instance.apply({
      'm': {'on': true},
    }, false);
    addTearDown(() => ModStore.instance.apply(null, false));
    const dot = SizedBox(width: 40, height: 40);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PhxAvatar(uid: 'm', diameter: 40, size: 'lg', child: dot),
              PhxAvatar(uid: 'student', diameter: 40, child: dot),
            ],
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(PhoenixFrame), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PhoenixFrame),
        matching: find.byType(CustomPaint),
      ),
      findsNWidgets(2), // the rays behind and the frame over the photo
    );
    expect(phxBeat(0), closeTo(0, .01));
    expect(phxBeat(3600 * .58), closeTo(1, .01));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('youtube study asks a signed-out visitor to sign in', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: YtStudyPage()));
    await t.pump();
    expect(find.text('يوتيوب دراسة'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });

  testWidgets('the mod room stays shut for a student', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ModRoomPage()));
    await t.pump();
    expect(find.text('الغرفة مو متاحة لك هسه'), findsOneWidget);
  });

  testWidgets('the 3D pages: a title bar, and a way out where 3D cannot run', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    expect(x3dPages.keys, ['bio', 'phys']);
    await t.pumpWidget(const MaterialApp(home: X3dPage(kind: 'phys')));
    await t.pump();
    expect(find.text('الفيزياء التفاعلية 3D'), findsOneWidget);
    expect(find.text('افتحها'), findsOneWidget);
  });
}
