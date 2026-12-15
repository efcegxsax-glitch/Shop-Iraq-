import 'dart:math' as math;

import 'package:academy_app/screens/hall_page.dart';
import 'package:academy_app/screens/ytroom_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hall clock, fire tiers and colours match hall.js', () {
    expect(hallClock(0), '00:00');
    expect(hallClock(-5000), '00:00');
    expect(hallClock(65000), '01:05');
    expect(hallClock(3600000 + 61000), '1:01:01');
    expect(hallTier(4 * 60000), 0);
    expect(hallTier(5 * 60000), 1);
    expect(hallTier(20 * 60000), 2);
    expect(hallTier(45 * 60000), 3);
    // JS: h = (h*31 + code) >>> 0 over 'أحمد' → index 4 → #DB2777
    var h = 0;
    for (final c in 'أحمد'.runes) {
      h = (h * 31 + c) & 0xFFFFFFFF;
    }
    expect(hallHue('أحمد'), hallColors[h % 8]);
    expect(hallHue(''), hallColors[0]);
  });

  test('youtube ids, room codes and clock', () {
    expect(ytVideoId('dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(ytVideoId('https://youtu.be/dQw4w9WgXcQ?t=3'), 'dQw4w9WgXcQ');
    expect(
      ytVideoId('https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=x'),
      'dQw4w9WgXcQ',
    );
    expect(ytVideoId('https://youtube.com/shorts/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(ytVideoId('شرح فيزياء'), isNull);
    expect(yrCodeOf('https://x.app/?yr=AbC12345'), 'abc12345');
    expect(yrCodeOf('abc12345'), 'abc12345');
    expect(yrCodeOf('ab'), isNull);
    expect(yrClock(0), '0:00');
    expect(yrClock(125.7), '2:05');
    expect(isoDuration('PT1H2M3S'), 3723);
    expect(isoDuration('PT45S'), 45);
    final id = yrNewId(math.Random(1));
    expect(id.length, 10);
    expect(RegExp(r'^[a-z0-9]+$').hasMatch(id), isTrue);
  });

  test('password hash is sha256 of "rid:pw" in hex', () {
    // printf 'abc:secret1' | sha256sum
    expect(
      yrPwHash('abc', 'secret1'),
      'ffd151e2f23f00b6d6ccbf18af6d4ab863371c0eff17637af2c41760800b014f',
    );
    expect(RegExp(r'^[a-f0-9]{64}$').hasMatch(yrPwHash('r', 'p')), isTrue);
    expect(yrPwHash('r', 'p'), isNot(yrPwHash('r', 'q')));
  });

  test('member status like _yrStatus', () {
    const now = 1000000;
    expect(yrStatus(null, true, 'k', now), ('done', 'خلص', 100));
    expect(yrStatus(null, false, 'k', now).$2, 'مو متصل');
    expect(
      yrStatus({'k': 'o', 'at': now - 1000}, false, 'k', now).$2,
      'بفيديو ثاني',
    );
    expect(
      yrStatus(
        {'k': 'k', 't': 50, 'd': 100, 'p': 1, 'at': now},
        false,
        'k',
        now,
      ),
      ('play', 'يشاهد', 50),
    );
    expect(
      yrStatus(
        {'k': 'k', 't': 100, 'd': 100, 'p': 0, 'at': now},
        false,
        'k',
        now,
      ),
      ('pause', 'واكف', 99),
    );
    expect(
      yrStatus(
        {'k': 'k', 't': 10, 'd': 100, 'p': 1, 'at': 0},
        false,
        'k',
        now,
      ).$1,
      'off',
    );
  });

  test('earning rules and the ledger', () {
    final day = yrToday(DateTime(2026, 3, 4));
    expect(day, '2026-3-4');
    final l = YrLedger(day);
    String why({bool playing = true, bool mute = false, bool jumped = false}) =>
        yrEarnWhy(
          signedIn: true,
          l: l,
          now: 1000,
          playing: playing,
          mute: mute,
          jumped: jumped,
        );
    expect(why(), '');
    expect(why(playing: false), 'شغّل الفيديو حتى تنحسب نقاط');
    expect(why(mute: true), 'افتح الصوت حتى تنحسب نقاط');
    expect(why(jumped: true), contains('قدّمت'));
    l.fails = 2;
    expect(why(), contains('مرتين'));
    l.fails = 0;
    l.earned = yrDayCap;
    expect(why(), contains('حد نقاط اليوم'));
    l.earned = 0;
    expect(
      yrEarnWhy(
        signedIn: true,
        l: l,
        now: 0,
        playing: true,
        seen: 300,
        dur: 300,
      ),
      'هذا الفيديو خلصت نقاطه اليوم',
    );
    l
      ..earned = 40
      ..vids['abc'] = 12.5
      ..done['r/k'] = 1
      ..frozen = 5000;
    final raw =
        '{"day":"$day","earned":40,"vids":{"abc":12.5},"fails":0,'
        '"frozen":5000,"done":{"r/k":1},"grp":{},"pend":0}';
    final back = YrLedger.parse(raw, day, 1000);
    expect(back.earned, 40);
    expect(back.vids['abc'], 12.5);
    expect(back.done['r/k'], 1);
    // a new day starts clean but keeps a freeze that hasn't ended
    final next = YrLedger.parse(raw, 'other', 1000);
    expect(next.earned, 0);
    expect(next.frozen, 5000);
    expect(YrLedger.parse(raw, 'other', 9000).frozen, 0);
    expect(YrLedger.parse('junk', day, 0).earned, 0);
  });
}
