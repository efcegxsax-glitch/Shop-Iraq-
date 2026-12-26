import 'package:academy_app/data/reels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> m([Map<String, dynamic> x = const {}]) => {
  'on': true,
  'v': 'https://x.test/a.mp4',
  'at': ['home'],
  ...x,
};

void main() {
  test('a reel is read from the panel, and an off or broken one is not', () {
    final r = Reel.parse(
      'a',
      m({'n': 3, 'per': 'day', 'skip': -1, 'snd': false, 'w': 16, 'h': 9}),
    )!;
    expect(r.times, 3);
    expect(r.daily, isTrue);
    expect(r.skip, -1);
    expect(r.sound, isFalse);
    expect(r.tall, isFalse);
    expect(Reel.parse('b', m({'on': false})), isNull);
    expect(Reel.parse('c', m({'v': 'http://x.test/a.mp4'})), isNull);
    expect(Reel.parse('d', 'x'), isNull);
    // the panel may save the places as a map
    expect(
      Reel.parse(
        'e',
        m({
          'at': {'0': 'news', '1': 'sec:جدولي'},
        }),
      )!.at,
      ['news', 'sec:جدولي'],
    );
  });

  test('newest first', () {
    final l = Reel.list({
      'a': m({'t': 1}),
      'b': m({'t': 5}),
      'c': m({'on': false}),
    });
    expect(l.map((r) => r.id), ['b', 'a']);
  });

  group('which reel shows', () {
    final now = DateTime(2026, 12, 27, 10);
    Reel? pick(
      List<Reel> l, {
      String place = 'home',
      String? group,
      bool signedIn = true,
      ReelSeen? seen,
      bool ready = true,
    }) => reelPick(
      l,
      place: place,
      group: group,
      now: now,
      signedIn: signedIn,
      seen: seen ?? ReelSeen(),
      ready: (_) => ready,
    );

    test('only on its pages: a tab, a group or one section', () {
      final r = Reel.parse(
        'a',
        m({
          'at': ['news', 'grp:المؤقتات', 'sec:جدولي'],
        }),
      )!;
      expect(pick([r]), isNull);
      expect(pick([r], place: 'news'), r);
      expect(pick([r], place: 'sec:غرفتي', group: 'المؤقتات'), r);
      expect(pick([r], place: 'sec:جدولي', group: 'دراستي'), r);
      expect(pick([r], place: 'sec:الملازم', group: 'دراستي'), isNull);
    });

    test('not before or after its dates', () {
      final ms = now.millisecondsSinceEpoch;
      expect(
        pick([
          Reel.parse('a', m({'from': ms + 1}))!,
        ]),
        isNull,
      );
      expect(
        pick([
          Reel.parse('a', m({'to': ms - 1}))!,
        ]),
        isNull,
      );
      expect(
        pick([
          Reel.parse('a', m({'from': ms - 1, 'to': ms + 1}))!,
        ]),
        isNotNull,
      );
    });

    test('a sign-in-only reel waits for a signed-in student', () {
      final r = Reel.parse('a', m({'login': true}))!;
      expect(pick([r], signedIn: false), isNull);
      expect(pick([r]), r);
    });

    test(
      'not until its files are on the phone (so it never stops to load)',
      () {
        expect(pick([Reel.parse('a', m())!], ready: false), isNull);
      },
    );

    test('as many times as the panel says, in all or a day', () {
      final once = Reel.parse('a', m({'n': 2}))!;
      final s = ReelSeen();
      s.add('a', now);
      expect(pick([once], seen: s), once);
      s.add('a', now);
      expect(pick([once], seen: s), isNull);
      final day = Reel.parse('a', m({'n': 2, 'per': 'day'}))!;
      expect(pick([day], seen: s), isNull);
      final next = ReelSeen.parse(s.save());
      expect(next.all('a'), 2);
      expect(
        reelPick(
          [day],
          place: 'home',
          now: now.add(const Duration(days: 1)),
          signedIn: true,
          seen: next,
          ready: (_) => true,
        ),
        day,
      );
    });
  });

  test('the phone forgets reels the panel deleted', () {
    final now = DateTime(2026);
    final s = ReelSeen()
      ..add('a', now)
      ..add('b', now);
    s.keepOnly({'b'});
    expect(s.all('a'), 0);
    expect(s.all('b'), 1);
    expect(ReelSeen.parse('not json').all('a'), 0);
  });

  testWidgets('it shows when the student opens its page, and only there', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final hub = ReelHub.instance;
    hub.debugSet(
      reels: [
        Reel.parse(
          'a',
          m({
            'at': ['sec:جدولي'],
          }),
        )!,
      ],
      video: {'a': '/x.mp4'},
    );
    hub.tab('home');
    await t.pump(const Duration(seconds: 2));
    expect(hub.showing, isNull);
    hub.enter('جدولي', 'دراستي');
    await t.pump(const Duration(milliseconds: 300));
    hub.leave('جدولي'); // closed before its wait: it does not show
    await t.pump(const Duration(seconds: 2));
    expect(hub.showing, isNull);
    hub.enter('جدولي', 'دراستي');
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(hub.showing?.$1.id, 'a');
    hub.closed(done: true);
    hub.leave('جدولي');
    hub.enter('جدولي', 'دراستي');
    await t.pump(const Duration(seconds: 2));
    expect(hub.showing, isNull, reason: 'once in all');
    hub.leave('جدولي');
  });
}
