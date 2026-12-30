import 'package:academy_app/data/iraq_live.dart';
import 'package:academy_app/data/points.dart';
import 'package:academy_app/screens/forest_page.dart';
import 'package:academy_app/screens/govwar_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('companions: same numbers as the website (js/maps.js forestBotSim)', () {
    final a = botSim({
      'on': true,
      'n': 60,
      'level': 'busy',
      'since': 1765000000000,
      'seed': 12345,
    }, 1765600000000);
    expect(a.live, {'بغداد': 2, 'البصرة': 2, 'كربلاء': 1, 'السليمانية': 1});
    expect(a.trees['بغداد'], 600);
    expect(a.trees['ميسان'], 205);
    expect(a.trees['حلبجة'], 43);
    expect(a.mins['بغداد'], 26275);
    expect(a.mins['كركوك'], 8040);
    expect(a.liveTotal, 6);
    expect(a.treeTotal, 2181);
    final b = botSim({
      'on': true,
      'n': 25,
      'level': 'calm',
      'since': 1765300000000,
      'seed': 9,
    }, 1765400000000);
    expect(b.live, {'بابل': 1, 'البصرة': 2, 'بغداد': 2});
    expect(b.mins['بغداد'], 760);
    expect(b.treeTotal, 66);
    final c = botSim({
      'on': true,
      'n': 100,
      'level': 'normal',
      'since': 1765000000000,
      'seed': 777,
    }, 1765513800000);
    expect(
      [for (final e in c.recent) (e.g, e.n, e.m, e.at)],
      [
        ('واسط', 'سارة', 25, 1765513638673),
        ('بغداد', 'سارة', 45, 1765513677123),
      ],
    );
    expect(c.liveTotal, 8);
    expect(c.treeTotal, 2223);
    expect(botSim({'on': false, 'n': 50}, 1).treeTotal, 0);
    expect(botSim(null, 1).liveTotal, 0);
  });

  test('the week runs Saturday to Friday', () {
    // 2026-12-15 is a Tuesday
    expect(weekStart(DateTime(2026, 12, 15, 18)), DateTime(2026, 12, 12));
    expect(weekStart(DateTime(2026, 12, 12, 1)), DateTime(2026, 12, 12));
    expect(weekStart(DateTime(2026, 12, 18, 23)), DateTime(2026, 12, 12));
    expect(weekStart(DateTime(2026, 12, 19)), DateTime(2026, 12, 19));
    expect(weekKey(DateTime(2026, 12, 15)), '2026-12-12');
  });

  test('words, hours and stages', () {
    expect(toGov('البصرة'), 'للبصرة');
    expect(toGov('بغداد'), 'لبغداد');
    expect(hrs(45), '45 دقيقة');
    expect(hrs(90), '1.5 ساعة');
    expect(mmss(65000), '01:05');
    expect(forestStage(0), 'بذرة');
    expect(forestStage(.5), 'شتلة');
    expect(forestStage(1), 'شجرة');
    expect(warStage(.2), 'قصف');
    expect(warStage(.9), 'اقتحام');
    expect(fmtLeft(90061000).contains('1 يوم'), isTrue);
  });

  test('live counts and the standings', () {
    final now = 1000000;
    final live = liveCounts({
      'a': {'gov': 'بغداد', 'until': now + 5},
      'b': {'gov': 'بغداد', 'until': now - 5},
      'c': {'gov': 'نينوى', 'until': now + 5},
      'd': {'gov': 'مكان', 'until': now + 5},
    }, now);
    expect(live, {'بغداد': 1, 'نينوى': 1});
    final rows = gwRows(
      {
        'البصرة': {'minutes': 120, 'sessions': 3},
        'بغداد': {'minutes': 120, 'sessions': 2},
        'أربيل': {'minutes': 30, 'sessions': 1},
      },
      emptySim,
      live,
    );
    expect(rows.length, 19);
    // a tie goes to the one with more students studying now
    expect([for (final r in rows.take(3)) r.g], ['بغداد', 'البصرة', 'أربيل']);
    expect(rows.first.l, 1);
    // the companions never move the standings, only who shows as studying now
    final withSim = gwRows(
      {
        'البصرة': {'minutes': 120, 'sessions': 3},
        'بغداد': {'minutes': 120, 'sessions': 2},
      },
      (
        live: const {'البصرة': 9, 'ديالى': 4},
        trees: const {'ديالى': 40},
        mins: const {'ديالى': 5000, 'البصرة': 500},
        recent: const [],
        liveTotal: 13,
        treeTotal: 40,
      ),
      live,
    );
    expect([for (final r in withSim.take(2)) r.g], ['بغداد', 'البصرة']);
    expect(withSim[1], (g: 'البصرة', m: 120, s: 3, l: 9));
    expect(withSim.firstWhere((r) => r.g == 'ديالى').m, 0);
    final f = frGovData(
      {
        'بغداد': {'t': 3, 'm': 120},
      },
      (
        live: const {},
        trees: {'بغداد': 2, 'ديالى': 1},
        mins: {'بغداد': 50, 'ديالى': 25},
        recent: const [],
        liveTotal: 0,
        treeTotal: 3,
      ),
    );
    expect(f['بغداد'], (t: 5, m: 170));
    expect(f['ديالى'], (t: 1, m: 25));
    expect(f.containsKey('البصرة'), isFalse);
  });

  test('weather labels', () {
    GovWx w({int code = 0, double dust = 0, bool day = true}) => (
      code: code,
      cc: 0,
      pr: 0,
      t: 20,
      rh: 30,
      ws: 10,
      wd: 315,
      dust: dust,
      pm: 0,
      day: day,
    );
    expect(wxInfo(w()).$2, 'صحو');
    expect(wxInfo(w(code: 1)).$2, 'صحو غالباً');
    expect(wxInfo(w(code: 3)).$2, 'غائم');
    expect(wxInfo(w(code: 63)).$2, 'مطر');
    expect(wxInfo(w(code: 95)).$2, 'عاصفة رعدية');
    expect(wxInfo(w(dust: 400)).$2, 'عاصفة ترابية');
    expect(wxInfo(w(dust: 200)).$2, 'غبار');
  });
}
