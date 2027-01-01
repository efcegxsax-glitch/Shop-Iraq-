import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'honor_store.dart';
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

  /// The phone's own clock and a steady counter that no setting can move
  /// (it only stands still while the phone sleeps). Tests replace them.
  @visibleForTesting
  int Function() wall = () => DateTime.now().millisecondsSinceEpoch;
  @visibleForTesting
  int Function() steady = _steadyMs;
  static final _watch = Stopwatch()..start();
  static int _steadyMs() => _watch.elapsedMilliseconds;
  @visibleForTesting
  Future<int?> Function()? debugServer;

  int? _base; // the time when it was last sure, and the counter then
  int _baseAt = 0;
  bool _doubt = false; // the clock jumped and the server wasn't reached yet
  Future<void>? _asking;

  /// The points the last saved addition really added (after premium and
  /// the day's cap).
  int lastGain = 0;

  /// Told when the student moved the phone's clock forward ([ms]).
  static void Function(int ms)? onClockJump;

  /// The time every timer counts by: the server's. When the phone's clock
  /// jumps (asleep, or changed by hand) the server is asked again; until it
  /// answers only the steady counter is believed.
  int now() {
    final t = wall() + _offset, s = steady(), b = _base;
    if (b == null) return t;
    final sure = b + s - _baseAt;
    if ((t - sure).abs() > 20000) {
      _asking ??= _ask().whenComplete(() => _asking = null);
      return sure;
    }
    _base = t;
    _baseAt = s;
    return t;
  }

  DateTime today() => DateTime.fromMillisecondsSinceEpoch(now());

  Future<int?> _serverMs() async {
    final r = await _client
        .get(Uri.parse('${Rtdb.baseUrl}/siteConfig/x.json'))
        .timeout(const Duration(seconds: 8));
    final d = r.headers['date'];
    return d == null ? null : httpDateMs(d);
  }

  Future<void> _ask() async {
    int? s;
    var reached = false;
    try {
      s = await (debugServer ?? _serverMs)();
      reached = true;
    } catch (_) {}
    if (s != null) {
      final off = s - wall(), moved = _offset - off;
      final knew = _offsetRead;
      _offset = off.abs() > 5000 ? off : 0;
      _offsetRead = true;
      _doubt = false;
      if (knew && moved > 120000) onClockJump?.call(moved);
    } else {
      // offline: the phone is believed for now, and asked about again later
      if (reached) _offsetRead = true;
      _doubt = _offsetRead && !reached;
    }
    if (s != null || _base != null) {
      _base = wall() + _offset;
      _baseAt = steady();
    }
  }

  /// The server's clock, from the Date header of a small read (where the
  /// platform lets us see it), so pAt is never "in the future" for the rules.
  Future<void> syncClock() async {
    if (_offsetRead && !_doubt) return;
    await (_asking ??= _ask().whenComplete(() => _asking = null));
  }

  @visibleForTesting
  void debugClock() {
    _offset = 0;
    _offsetRead = _doubt = false;
    _base = null;
    debugServer = null;
    wall = () => DateTime.now().millisecondsSinceEpoch;
    steady = _steadyMs;
  }

  /// Ordinary points a 24-hour window may hold (×3 with premium): the rules'
  /// P_DAY_MAX in tools/rules.py.
  static const dayPointsMost = 1500;

  /// How much of [add] fits the window: null when the window is about to
  /// turn (wait and try again), else the points to add, the window's new
  /// total and whether a new window starts (pw = server time).
  @visibleForTesting
  static ({int add, int pn, bool fresh})? dayWindow({
    required int add,
    required int now,
    required num? pw,
    required num pn,
    required int cap,
  }) {
    const day = 86400000;
    final age = pw == null ? day * 2 : now - pw;
    if ((age - day).abs() < 8000) return null;
    final fresh = age >= day, had = fresh ? 0 : pn.toInt();
    final n = min(add, cap - had);
    return (add: n, pn: had + max(0, n), fresh: fresh);
  }

  /// premium/{uid} is read with the student's own sign-in: the rules open
  /// it to signed-in readers only, so a plain read was refused and premium
  /// was never seen here (no ×2 on the timers).
  @visibleForTesting
  Future<Object?> Function(String path)? debugRead;
  Future<Object?> _read(String path) =>
      (debugRead ?? Auth.instance.getAs)(path);

  /// Premium as the rules see it (premium/{uid}: until in the future, or
  /// given for good).
  Future<bool> _premiumOn() async {
    try {
      final p = await _read('premium/${Auth.instance.uid}');
      if (p is! Map) return false;
      final until = p['until'];
      return until is num ? until > now() : p['at'] is num;
    } catch (_) {
      return false;
    }
  }

  @visibleForTesting
  Future<int> debugPremiumMult() => _premiumMult();

  Future<int> _premiumMult() async {
    final a = Auth.instance;
    try {
      final p = await _read('premium/${a.uid}');
      if (p is! Map) return 1;
      final until = p['until'];
      if (until is num && until <= now()) {
        return 1;
      }
      final cfg = debugRead != null
          ? await debugRead!('premCfg')
          : await Rtdb.instance.get('premCfg');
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
    String? expectedUid,
    bool claim = false,
    bool fixed = false,
    Map<String, dynamic> extra = const {},
    String? spend,
    bool reject = false,
  }) {
    final run = _queue.then(
      (_) => _add(
        delta,
        claim,
        extra,
        expectedUid: expectedUid,
        spend: spend,
        reject: reject,
        fixed: fixed,
      ),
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
              // Premium doubles these too (all the timers)
              expectedUid: uid,
              canPost: canPost,
            ) !=
            null;
      }
      if (!saved) return confirmed;
      if (a.uid == uid) {
        if (end) HonorStore.instance.studyUpdated(uid);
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
        await _leaderboardMinutes(
          minutes,
          date: DateTime.parse(day),
          counted: true,
        );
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
      final m = await _premiumMult();
      delta *= m;
    }
    if (expectedUid != null && a.uid != expectedUid) return null;
    final actor = a.uid;
    final base = 'users/${a.uid}';
    var tries = 0, waits = 0;
    while (tries < 4) {
      num p, pAt, pn;
      num? pw;
      try {
        final r = await Future.wait([
          a.getAs('$base/points'),
          a.getAs('$base/pAt'),
          a.getAs('$base/pw'),
          a.getAs('$base/pn'),
        ]);
        p = r[0] is num ? r[0] as num : 0;
        pAt = r[1] is num ? r[1] as num : 0;
        pw = r[2] is num ? r[2] as num : null;
        pn = r[3] is num ? r[3] as num : 0;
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
        // the 24-hour window of ordinary points (the rules' P_DAY)
        var w = dayWindow(
          add: next - p.toInt(),
          now: t,
          pw: pw,
          pn: pn,
          cap: dayPointsMost,
        );
        // premium's bigger day is asked for only when the normal one is full
        if (w != null && w.add < next - p.toInt() && await _premiumOn()) {
          w = dayWindow(
            add: next - p.toInt(),
            now: t,
            pw: pw,
            pn: pn,
            cap: 3 * dayPointsMost,
          );
        }
        if (w == null) {
          if (++waits > 3) return null;
          await Future.delayed(const Duration(seconds: 9));
          continue;
        }
        if (w.add <= 0) return null;
        next = p.toInt() + w.add;
        up['$base/points'] = next;
        up['leaderboard/${a.uid}/points'] = next;
        up['$base/pn'] = w.pn;
        up['$base/pw'] = w.fresh ? {'.sv': 'timestamp'} : pw;
      }
      if (expectedUid != null && a.uid != expectedUid) return null;
      if (canPost != null && !await canPost()) return null;
      if (await a.patchAs('', up)) {
        lastGain = next - p.toInt();
        if (actor != null) {
          HonorStore.instance.updatedBalance(actor, p.toInt(), next);
        }
        return next;
      }
      tries++;
      await Future.delayed(Duration(milliseconds: 400 * tries));
    }
    return null;
  }

  /// Today's line in the study calendar (website: logDailyActivity).
  /// Told of every study minute logged (أبو الهمّة counts the day's minutes).
  static void Function(int minutes)? onMinutes;

  /// [kind]: the timer (study_log.dart), for the student's جلساتي; [at]: when
  /// the minutes ended, if not now.
  Future<void> logActivity({
    int points = 0,
    int studySessions = 0,
    int tasksDone = 0,
    int minutes = 0,
    String? kind,
    int? at,
  }) async {
    if (minutes > 0) onMinutes?.call(minutes);
    if (kind != null) {
      unawaited(
        StudyLog.instance.track(
          kind,
          minutes: minutes,
          points: points,
          end: studySessions > 0,
          at: at,
        ),
      );
    }
    final a = Auth.instance;
    if (!a.signedIn) return;
    if (minutes > 0) await _leaderboardMinutes(minutes);
    final d = dayKey(today());
    unawaited(_twinReport(d, points, studySessions));
    final actor = a.uid;
    final saved = await a.transact('userActivity/${a.uid}/$d', (cur) {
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
    if (saved != null && actor != null && studySessions > 0) {
      HonorStore.instance.studyUpdated(actor);
    }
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
  /// At most [dayMost] minutes of a day count there. [counted]: these are in
  /// the day's calendar already.
  static const dayMost = 14 * 60;

  static int dayRoom(int minutes, num had) =>
      max(0, min(min(300, minutes), dayMost - had.round()));

  Future<void> _leaderboardMinutes(
    int minutes, {
    DateTime? date,
    bool counted = false,
  }) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (minutes <= 0) return;
    final t = date ?? today();
    num had = 0;
    try {
      final v = await a.getAs('userActivity/$uid/${dayKey(t)}/minutes');
      if (v is num) had = max<num>(0, v - (counted ? minutes : 0));
    } catch (_) {}
    final want = dayRoom(minutes, had);
    if (want <= 0 || a.uid != uid) return;
    // tied to the clock (the rules' LB_CLOCK): a write may add only the
    // minutes that passed since the last one. The minutes join what is still
    // owed this week and go out as the clock lets them (see flushRanking), so
    // several pieces arriving together (the phone sends the study it held
    // while the screen was off) all reach the ranking, not only the first.
    final wk = weekKey(today()), prefs = await SharedPreferences.getInstance();
    final owed = oweOf(prefs.getString(_kOwe), '$uid', wk);
    await prefs.setString(_kOwe, '$uid|$wk|${min(300, owed + want)}');
    await flushRanking();
  }

  bool _flushing = false, _flushAgain = false;
  Timer? _flushTimer;

  /// Sends the ranking minutes still owed this week, as many as the clock
  /// allows now, and comes back by itself for the rest when the clock will
  /// allow them. Also called when the app opens.
  Future<void> flushRanking() async {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushAgain = false;
        await _flushOnce();
      } while (_flushAgain);
    } catch (_) {
    } finally {
      _flushing = false;
    }
  }

  Future<void> _flushOnce() async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    final t = today(), wk = weekKey(t);
    final total = oweOf(prefs.getString(_kOwe), uid, wk);
    if (total <= 0) return;
    final base = 'leaderboard/$uid';
    var left = total;
    try {
      await syncClock();
      final r = await Future.wait([
        a.getAs('$base/wm'),
        a.getAs('$base/sm'),
        a.getAs('$base/wt'),
      ]);
      final wt = r[2] is num ? r[2] as num : null;
      final m = clockRoom(total, now(), wt);
      if (m > 0 && a.uid == uid) {
        final up = <String, dynamic>{
          '$base/wt': {'.sv': 'timestamp'},
          ...bumpMinutes('$base/wm', r[0], wk, m, 6),
          ...bumpMinutes('$base/sm', r[1], seasonKey(t), m, 36),
        };
        if (await a.patchAs('', up)) left = total - m;
      }
      if (a.uid != uid) return;
      // keep what was not sent: only what the server has now is taken off
      final cur = oweOf(prefs.getString(_kOwe), uid, wk);
      left = max(0, cur - (total - left));
      await prefs.setString(_kOwe, '$uid|$wk|$left');
      _flushTimer?.cancel();
      if (left > 0) {
        // the clock lets them in once that many minutes have passed
        final wait = flushWait(left, now(), m > 0 ? now() : wt);
        _flushTimer = Timer(wait, () => unawaited(flushRanking()));
      }
    } catch (_) {
      _flushTimer?.cancel();
      _flushTimer = Timer(
        const Duration(minutes: 2),
        () => unawaited(flushRanking()),
      );
    }
  }

  /// When the [left] minutes will all fit under the clock (the last stamp at
  /// [wt]; 5 s kept for the clocks' difference, and a few seconds more).
  @visibleForTesting
  static Duration flushWait(int left, int now, num? wt) {
    if (wt == null) return const Duration(seconds: 15);
    final at = wt.toInt() + left.clamp(1, 300) * 60000 + 15000;
    return Duration(milliseconds: max(15000, at - now));
  }

  static const _kOwe = 'isp_lb_owe';

  /// The minutes still owed to [uid]'s ranking for week [wk], from the
  /// saved `uid|week|minutes` (0 for another account or week).
  @visibleForTesting
  static int oweOf(String? saved, String uid, String wk) {
    final p = (saved ?? '').split('|');
    if (p.length != 3 || p[0] != uid || p[1] != wk) return 0;
    return (int.tryParse(p[2]) ?? 0).clamp(0, 300);
  }

  /// Minutes the clock allows now: what passed since [wt] (the last
  /// write's server time; 5 s kept for the clocks' difference), or
  /// LB_FIRST when there is none.
  @visibleForTesting
  static int clockRoom(int want, int now, num? wt) =>
      max(0, min(want, wt == null ? 180 : ((now - wt - 5000) / 60000).floor()));

  /// The paths that add [m] minutes to [key] of [node] and drop the oldest
  /// keys beyond [keep].
  @visibleForTesting
  static Map<String, dynamic> bumpMinutes(
    String node,
    Object? cur,
    String key,
    int m,
    int keep,
  ) {
    final o = cur is Map ? cur : const {};
    final up = <String, dynamic>{
      '$node/$key': (o[key] is num ? o[key] as num : 0) + m,
    };
    final old = [
      for (final k in o.keys)
        if ('$k' != key) '$k',
    ]..sort((x, y) => y.compareTo(x));
    for (final k in old.skip(keep - 1)) {
      up['$node/$k'] = null;
    }
    return up;
  }

  /// Minutes no points were paid for before on this phone, by a timer, a
  /// lesson video or a call (website: _studyCredit).
  Future<int> credit(int minutes, [int? end]) =>
      _claim('isp:cred:v1', minutes, end);

  /// A finished session of a timer. [paid]: its minutes that points are due
  /// for. [time]: its minutes for the ranking and the day, all but those an
  /// earlier timer counted. A video or a call beside the timer pays points
  /// for its minutes but counts no time, so it takes nothing off [time].
  Future<({int paid, int time})> session(int minutes, [int? end]) async {
    final e = end ?? now();
    return (
      paid: await _claim('isp:cred:v1', minutes, e),
      time: await _claim('isp:time:v1', minutes, e),
    );
  }

  /// What the student is told about a [session] that didn't count whole.
  static String? sessionNote(int minutes, ({int paid, int time}) s) =>
      s.time <= 0
      ? 'هذا الوقت انحسب قبل بمؤقت ثاني، ما ينحسب مرتين'
      : s.time < minutes
      ? 'انحسبت ${s.time} دقيقة بس: الباقي انحسب قبل بمؤقت ثاني'
      : s.paid < minutes
      ? 'وقتك انحسب كله. نقاط ${minutes - s.paid} دقيقة منه أخذتها قبل من الفيديو أو المكالمة'
      : null;

  Future<int> _claim(String key, int minutes, int? end) async {
    final p = await SharedPreferences.getInstance();
    List<List<num>> list = [];
    try {
      list = [
        for (final x in jsonDecode(p.getString(key) ?? '[]') as List)
          if (x is List) [for (final v in x) v as num],
      ];
    } catch (_) {}
    final (got, keep) = studyCredit(minutes, end ?? now(), list);
    await p.setString(key, jsonEncode(keep));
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
  final row = walletTxRow(
    title: title,
    amount: amount,
    negative: negative,
    icon: icon,
    color: color,
  );
  await a.putAs('walletTransactions/${a.uid}/${row['id']}', row);
}

/// A line of سجل المعاملات, to be written with what it tells about
/// (walletTransactions/{uid}/{its id}).
Map<String, dynamic> walletTxRow({
  required String title,
  required String amount,
  bool negative = false,
  String icon = 'gift',
  String color = '#A855F7',
}) {
  final now = DateTime.now(), id = now.millisecondsSinceEpoch;
  String p(int n) => n.toString().padLeft(2, '0');
  return {
    'id': id,
    'title': title,
    'date':
        '${now.year}/${p(now.month)}/${p(now.day)} - ${p(now.hour)}:${p(now.minute)}',
    'amount': amount,
    'isNegative': negative,
    'icon': icon,
    'iconColor': color,
    'iconBg': 'bg-primary/10',
  };
}
