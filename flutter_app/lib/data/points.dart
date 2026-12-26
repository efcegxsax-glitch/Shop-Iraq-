import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'rtdb.dart';
import 'study_log.dart';

// Points and study time, written exactly as the website writes them
// (js/app.js: addPointsAtomic, _pointsPlan, _walletWrite, logDailyActivity,
// _lbStudy, _studyCredit, _goldenWin, _goldenCredit, _sessionFree,
// saveFocusStats), so the database rules accept them:
// - users/{uid}/points goes up by at most 200 a write (600 with premium),
//   with users/{uid}/pAt at least 20 s after the last one, and
//   leaderboard/{uid}/points equal to it in the same write;
// - userActivity/{uid}/{day} and leaderboard/{uid}/wm|sm are transactions.

String _pad(int n) => n.toString().padLeft(2, '0');
String dayKey(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// The week starts on Saturday (website: _weekStart / _weekKey).
String weekKey(DateTime d) {
  final x = DateTime(d.year, d.month, d.day);
  final back = (d.weekday % 7 + 1) % 7; // Sat=0 ... Fri=6
  return dayKey(x.subtract(Duration(days: back)));
}

String seasonKey(DateTime d) => '${d.year}-${_pad(d.month)}';

int _imul(int a, int b) {
  a &= 0xFFFFFFFF;
  b &= 0xFFFFFFFF;
  final lo = (a & 0xFFFF) * b;
  final hi = ((a >> 16) * b) & 0xFFFF;
  return (lo + (hi << 16)) & 0xFFFFFFFF;
}

/// Today's golden hour (Iraq time): one hour that starts between 16:00 and
/// 21:55, picked by a hash of the date. Same numbers as the website.
({int start, int end, String key}) goldenWindow(int t) {
  final ir = DateTime.fromMillisecondsSinceEpoch(t + 3 * 3600000, isUtc: true);
  final y = ir.year, mo = ir.month - 1, d = ir.day;
  var h = (y * 372 + mo * 31 + d + 7919) & 0xFFFFFFFF;
  h = _imul(h ^ (h >> 15), 2246822519);
  h = _imul(h ^ (h >> 13), 3266489917);
  final r = ((h ^ (h >> 16)) & 0xFFFFFFFF) / 4294967296;
  final start =
      DateTime.utc(y, mo + 1, d).millisecondsSinceEpoch -
      3 * 3600000 +
      (16 * 60 + (r * 72).floor() * 5) * 60000;
  return (
    start: start,
    end: start + 3600000,
    key: '$y-${_pad(mo + 1)}-${_pad(d)}',
  );
}

/// Golden minutes in a session from a to b (only sessions of 25+ minutes).
int goldenMinutes(int a, int b, int minutes) {
  if (minutes < 25) return 0;
  final w = goldenWindow(a);
  return max(0, ((min(b, w.end) - max(a, w.start)) / 60000).floor());
}

/// The part of [start, end] not already counted by an earlier timer
/// (list of [start, end] stretches). Returns the minutes and the new list.
(int, List<List<num>>) studyCredit(int minutes, int end, List<List<num>> list) {
  if (minutes <= 0) return (0, list);
  final start = end - minutes * 60000;
  final keep = list
      .where((x) => x.length == 2 && x[1] > end - 2 * 86400000)
      .toList();
  final iv =
      keep
          .map((x) => [max<num>(start, x[0]), min<num>(end, x[1])])
          .where((x) => x[1] > x[0])
          .toList()
        ..sort((a, b) => a[0].compareTo(b[0]));
  num covered = 0, cs = -1, ce = -1;
  for (final x in iv) {
    if (x[0] > ce) {
      if (ce > cs) covered += ce - cs;
      cs = x[0];
      ce = x[1];
    } else {
      ce = max(ce, x[1]);
    }
  }
  if (ce > cs) covered += ce - cs;
  final got = max(0, min(minutes, ((end - start - covered) / 60000).round()));
  keep.add([start, end]);
  return (got, keep.length > 200 ? keep.sublist(keep.length - 200) : keep);
}

/// "Mon, 14 Dec 2026 10:20:30 GMT" to milliseconds (null if not that shape).
int? httpDateMs(String d) {
  final m = RegExp(r'(\d{1,2}) (\w{3}) (\d{4}) (\d\d):(\d\d):(\d\d)')
      .firstMatch(d);
  if (m == null) return null;
  const mons = 'JanFebMarAprMayJunJulAugSepOctNovDec';
  final i = mons.indexOf(m[2]!);
  if (i < 0 || i % 3 != 0) return null;
  final mo = i ~/ 3 + 1;
  return DateTime.utc(
    int.parse(m[3]!),
    mo,
    int.parse(m[1]!),
    int.parse(m[4]!),
    int.parse(m[5]!),
    int.parse(m[6]!),
  ).millisecondsSinceEpoch;
}

class Points {
  Points._();
  static final instance = Points._();
  final _client = http.Client();
  int _offset = 0; // server clock minus this phone's clock
  bool _offsetRead = false;
  Future<void> _queue = Future.value();

  int now() => DateTime.now().millisecondsSinceEpoch + _offset;

  /// The server's clock, from the Date header of a small read (where the
  /// platform lets us see it), so pAt is never "in the future" for the rules.
  Future<void> syncClock() async {
    if (_offsetRead) return;
    _offsetRead = true;
    try {
      final r = await _client.get(
        Uri.parse('${Rtdb.baseUrl}/siteConfig/x.json'),
      );
      final d = r.headers['date'];
      if (d != null) {
        final s = httpDateMs(d);
        if (s == null) return;
        final off = s - DateTime.now().millisecondsSinceEpoch;
        if (off.abs() > 5000) _offset = off;
      }
    } catch (_) {}
  }

  Future<int> _premiumMult() async {
    final a = Auth.instance;
    try {
      final p = await Rtdb.instance.get('premium/${a.uid}');
      if (p is! Map) return 1;
      final until = p['until'];
      if (until is num && until <= DateTime.now().millisecondsSinceEpoch) {
        return 1;
      }
      final cfg = await Rtdb.instance.get('premCfg');
      final f = cfg is Map ? cfg['f'] : null;
      if (f is Map && f['mult'] == false) return 1;
      final n = (cfg is Map && cfg['mult'] is num)
          ? (cfg['mult'] as num).round()
          : 2;
      return n >= 1 && n <= 3 ? n : 2;
    } catch (_) {
      return 1;
    }
  }

  /// Adds earned points, one write at a time (website: addPointsAtomic).
  /// Returns the new total, or null when it didn't go through.
  /// [claim]: a prize the database checks through [extra] (written in the
  /// same update): not doubled by premium and no pAt step, as on the website.
  /// [spend]: what the points pay for (users/{uid}/ps, e.g. `w:<order>`),
  /// so one payment can't pay for two things; [reject]: fail instead of
  /// stopping at 0. [fixed]: not doubled by premium (a set prize).
  Future<int?> add(
    int delta, {
    bool claim = false,
    bool fixed = false,
    Map<String, dynamic> extra = const {},
    String? spend,
    bool reject = false,
  }) {
    final run = _queue.then(
      (_) =>
          _add(delta, claim, extra, spend: spend, reject: reject, fixed: fixed),
    );
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Commit the fixed reward, its activity and one high-water mark per
  /// installation together. Replaying a saved event after a lost response
  /// must not pay it twice. The clock sends events in sequence order.
  Future<bool> recordWindow({
    required String uid,
    required String device,
    required int sequence,
    required String day,
    required int points,
    required int minutes,
    required bool end,
  }) {
    final run = _queue.then((_) async {
      final a = Auth.instance;
      if (a.uid != uid ||
          sequence <= 0 ||
          minutes < 0 ||
          minutes > 200 ||
          points != minutes ~/ 20 ||
          (!end && minutes % 20 != 0) ||
          !RegExp(r'^[a-f0-9]{24}$').hasMatch(device) ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
        return false;
      }
      final cursor = 'users/$uid/windowSync/$device';
      final path = 'userActivity/$uid/$day';
      Map<String, dynamic> increment(int n) => {
        '.sv': {'increment': n},
      };
      final update = <String, dynamic>{
        cursor: sequence,
        '$path/date': day,
        if (points > 0) '$path/points': increment(points),
        if (minutes > 0) '$path/minutes': increment(minutes),
        if (end) '$path/studySessions': increment(1),
      };
      var confirmed = false;
      Future<bool> canPost() async {
        if (a.uid != uid) return false;
        final last = await a.getAs(cursor);
        confirmed = last is num && last >= sequence;
        return !confirmed && a.uid == uid;
      }

      final bool saved;
      if (points == 0) {
        saved = await canPost() && await a.patchAs('', update);
      } else {
        saved =
            await _add(
              points,
              false,
              update,
              fixed: true,
              expectedUid: uid,
              canPost: canPost,
            ) !=
            null;
      }
      if (!saved) return confirmed;
      if (a.uid == uid) {
        unawaited(_mirrorWindow(uid, day, points, minutes, end));
        unawaited(
          StudyLog.instance.track(
            'window',
            minutes: minutes,
            points: points,
            end: end,
          ),
        );
      }
      return true;
    });
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _mirrorWindow(
    String uid,
    String day,
    int pts,
    int minutes,
    bool end,
  ) async {
    try {
      if (minutes > 0) {
        onMinutes?.call(minutes);
        await _leaderboardMinutes(minutes, date: DateTime.parse(day));
      }
      if (Auth.instance.uid == uid) await _twinReport(day, pts, end ? 1 : 0);
    } catch (_) {
      // A secondary leaderboard write cannot invalidate a confirmed reward.
    }
  }

  Future<int?> _add(
    int delta,
    bool claim,
    Map<String, dynamic> extra, {
    String? spend,
    bool reject = false,
    bool fixed = false,
    String? expectedUid,
    Future<bool> Function()? canPost,
  }) async {
    final a = Auth.instance;
    if (expectedUid != null && a.uid != expectedUid) return null;
    if (!a.signedIn || delta == 0) return null;
    await syncClock();
    if (delta > 0 && !claim && !fixed && spend == null) {
      delta *= await _premiumMult();
    }
    if (expectedUid != null && a.uid != expectedUid) return null;
    final base = 'users/${a.uid}';
    var tries = 0, waits = 0;
    while (tries < 4) {
      num p, pAt;
      try {
        final r = await Future.wait([
          a.getAs('$base/points'),
          a.getAs('$base/pAt'),
        ]);
        p = r[0] is num ? r[0] as num : 0;
        pAt = r[1] is num ? r[1] as num : 0;
      } catch (_) {
        return null;
      }
      var next = p.toInt() + delta;
      if (next < 0) {
        if (reject) return null;
        next = max(0, min(p.toInt(), next));
      }
      final up = <String, dynamic>{
        ...extra,
        '$base/points': next,
        'leaderboard/${a.uid}/points': next,
        '$base/ps': ?spend,
      };
      if (next > p && !claim) {
        final t = now(), at = max(t, pAt.toInt() + 20000);
        if (at > t + 8000) {
          if (++waits > 3) return null;
          await Future.delayed(
            Duration(milliseconds: min(25000, at - t - 7000)),
          );
          continue;
        }
        up['$base/pAt'] = at;
      }
      if (canPost != null && !await canPost()) return null;
      if (await a.patchAs('', up)) return next;
      tries++;
      await Future.delayed(Duration(milliseconds: 400 * tries));
    }
    return null;
  }

  /// Today's line in the study calendar (website: logDailyActivity).
  /// Told of every study minute logged (أبو الهمّة counts the day's minutes).
  static void Function(int minutes)? onMinutes;

  /// [kind]: the timer (study_log.dart), for the student's جلساتي.
  Future<void> logActivity({
    int points = 0,
    int studySessions = 0,
    int tasksDone = 0,
    int minutes = 0,
    String? kind,
  }) async {
    if (minutes > 0) onMinutes?.call(minutes);
    if (kind != null) {
      unawaited(
        StudyLog.instance.track(
          kind,
          minutes: minutes,
          points: points,
          end: studySessions > 0,
        ),
      );
    }
    final a = Auth.instance;
    if (!a.signedIn) return;
    if (minutes > 0) await _leaderboardMinutes(minutes);
    final d = dayKey(DateTime.now());
    unawaited(_twinReport(d, points, studySessions));
    await a.transact('userActivity/${a.uid}/$d', (cur) {
      final c = cur is Map
          ? Map<String, dynamic>.from(cur)
          : <String, dynamic>{'points': 0, 'studySessions': 0, 'tasksDone': 0};
      num n(String k) => c[k] is num ? c[k] as num : 0;
      c['date'] = d;
      c['points'] = n('points') + points;
      c['studySessions'] = n('studySessions') + studySessions;
      c['tasksDone'] = n('tasksDone') + tasksDone;
      if (minutes != 0) c['minutes'] = max<num>(0, n('minutes') + minutes);
      return c;
    });
  }

  /// Today's points and sessions, mirrored to my study twin (website
  /// _twinReport): twins/{pair}/days/{day}/{uid}.
  Future<void> _twinReport(String d, int points, int sessions) async {
    if (points <= 0 && sessions <= 0) return;
    final a = Auth.instance;
    try {
      final pid = await a.getAs('twinOf/${a.uid}');
      if (pid is! String || pid.isEmpty) return;
      await a.transact('twins/$pid/days/$d/${a.uid}', (cur) {
        final c = cur is Map ? cur : const {};
        num n(String k) => c[k] is num ? c[k] as num : 0;
        return {
          'points': n('points') + max(0, points),
          'sessions': n('sessions') + max(0, sessions),
        };
      });
    } catch (_) {}
  }

  /// Study minutes on the leaderboard: this week and this month (website: _lbStudy).
  Future<void> _leaderboardMinutes(int minutes, {DateTime? date}) async {
    final a = Auth.instance;
    final uid = a.uid;
    final m = min(300, minutes);
    if (m <= 0) return;
    Future<void> bump(String node, String key, int keep) =>
        a.transact('leaderboard/$uid/$node', (cur) {
          final o = cur is Map
              ? Map<String, dynamic>.from(cur)
              : <String, dynamic>{};
          o[key] = (o[key] is num ? o[key] as num : 0) + m;
          final keys = o.keys.toList()..sort((x, y) => y.compareTo(x));
          for (final k in keys.skip(keep)) {
            o.remove(k);
          }
          return o;
        });
    final t = date ?? DateTime.now();
    await bump('wm', weekKey(t), 6);
    if (a.uid == uid) await bump('sm', seasonKey(t), 36);
  }

  /// Minutes not counted before by another timer on this phone (website: _studyCredit).
  Future<int> credit(int minutes, [int? end]) async {
    final p = await SharedPreferences.getInstance();
    List<List<num>> list = [];
    try {
      list = [
        for (final x in jsonDecode(p.getString('isp:cred:v1') ?? '[]') as List)
          if (x is List) [for (final v in x) v as num],
      ];
    } catch (_) {}
    final (got, keep) = studyCredit(
      minutes,
      end ?? DateTime.now().millisecondsSinceEpoch,
      list,
    );
    await p.setString('isp:cred:v1', jsonEncode(keep));
    return got;
  }

  /// The golden minutes of a session, counted once a day in golden/{day}/n.
  Future<int> goldenCredit(int start, int dur, int minutes) async {
    final g = goldenMinutes(start, start + dur, minutes);
    if (g > 0) {
      final key = goldenWindow(start).key;
      final p = await SharedPreferences.getInstance();
      final seen = p.getBool('isp_golden_$key') ?? false;
      await p.setBool('isp_golden_$key', true);
      if (!seen) {
        await Auth.instance.transact(
          'golden/$key/n',
          (c) => (c is num ? c : 0) + 1,
        );
      }
    }
    return g;
  }

  /// One study session at a time on an account (website: _sessionFree).
  Future<bool> sessionFree() async {
    final a = Auth.instance;
    try {
      final v = await Rtdb.instance.get('focusLive/${a.uid}');
      if (v is Map &&
          v['until'] is num &&
          (v['until'] as num) > now() &&
          v['dev'] != null &&
          v['dev'] != await a.deviceId()) {
        return false;
      }
    } catch (_) {}
    return true;
  }

  Future<void> sessionLock(int until, String gov, [String kind = '']) async {
    final a = Auth.instance;
    await a.putAs('focusLive/${a.uid}', {
      'gov': gov,
      'until': until,
      'dev': await a.deviceId(),
      if (kind.isNotEmpty) 'k': kind,
      's': now(),
    });
  }

  Future<void> sessionUnlock() async {
    final a = Auth.instance;
    if (a.signedIn) await a.putAs('focusLive/${a.uid}', null);
  }

  /// Counters on the account (website: saveFocusStats).
  Future<void> saveStats(Map<String, dynamic> patch) async {
    final a = Auth.instance;
    if (a.signedIn) await a.patchAs('users/${a.uid}', patch);
  }
}

/// A line in the wallet's history (website: addWalletTransaction).
Future<void> addWalletTx({
  required String title,
  required String amount,
  bool negative = false,
  String icon = 'gift',
  String color = '#A855F7',
}) async {
  final a = Auth.instance;
  if (!a.signedIn) return;
  final now = DateTime.now(), id = now.millisecondsSinceEpoch;
  String p(int n) => n.toString().padLeft(2, '0');
  await a.putAs('walletTransactions/${a.uid}/$id', {
    'id': id,
    'title': title,
    'date':
        '${now.year}/${p(now.month)}/${p(now.day)} - ${p(now.hour)}:${p(now.minute)}',
    'amount': amount,
    'isNegative': negative,
    'icon': icon,
    'iconColor': color,
    'iconBg': 'bg-primary/10',
  });
}
