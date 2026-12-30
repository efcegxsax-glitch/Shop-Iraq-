import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'baghdad_clock.dart';
import 'flight_hold.dart';
import 'window_clock.dart';
import 'points.dart';
import 'study_block.dart';
import 'timer_count.dart';
import 'vault.dart';

/// Counts every study minute, as the website does (_studyClock / _rwEarn):
/// - userActivity/{uid}/{day}/cm: the day's minutes (at most 1440)
/// - rw/{uid}: {m, s, t, d, dm}, the minutes the lucky wheel reads. The
///   database lets m grow only by the minutes that really passed since t (the
///   server's time), at most 600 a day, so minutes it refuses wait here.
/// A minute counts while the timer or the garden runs.
class StudyClock {
  StudyClock._();
  static final instance = StudyClock._();

  Timer? _t;
  int _last = 0, _acc = 0, _pend = 0;
  bool _busy = false;

  void start() {
    if (_t != null) return;
    _last = Points.instance.now();
    _t = Timer.periodic(const Duration(seconds: 10), (_) => _tick());
  }

  Future<void> _tick() async {
    final now = Points.instance.now();
    // a phone asleep for long is not counted
    final d = max(0, min(now - _last, 70000));
    _last = now;
    if (!Auth.instance.signedIn) return;
    unawaited(TimerCount.settleSaved());
    if (!await studyingNow()) return;
    _acc += d;
    if (_acc < 60000) return;
    final m = _acc ~/ 60000;
    _acc -= m * 60000;
    final a = Auth.instance;
    final saved = await a.transact(
      'userActivity/${a.uid}/${dayKey(Points.instance.today())}/cm',
      (v) => min(1440, (v is num ? v : 0) + m),
    );
    if (saved == null) _acc += m * 60000;
    await earn(m);
  }

  /// Set by غرفتنا while the student studies in a room (website:
  /// _rmStudying, part of _studyNow).
  static bool roomStudying = false;

  /// Set by يوتيوب دراسة while a watch session runs (website:
  /// youtubeStudySessionActive, part of _studyNow).
  static bool ytStudying = false;

  /// Something is being studied on this phone now: the timer (its state is
  /// kept on the phone, so it counts with its page closed) or the garden.
  static Future<bool> studyingNow() async {
    if (roomStudying ||
        ytStudying ||
        BaghdadClock.studying ||
        WindowClock.studying) {
      return true;
    }
    try {
      final p = await SharedPreferences.getInstance();
      final now = Points.instance.now();
      final o = jsonDecode(p.getString('isp:tm:flutter:v1') ?? 'null');
      if (o is Map && o['runs'] is Map) {
        // a session counts its first [blockMax] minutes (study_block.dart):
        // a stopwatch left on all night doesn't count the night
        const most = blockMax * 60000;
        for (final r in (o['runs'] as Map).values) {
          if (r is! Map || r['running'] != true) continue;
          if (r['ph'] == 'sw') {
            final acc = r['acc'] is num ? (r['acc'] as num).toInt() : 0;
            final t0 = r['t0'] is num ? (r['t0'] as num).toInt() : now;
            if (acc + now - t0 < most) return true;
            continue;
          }
          if ((r['ph'] == 'f' || r['ph'] == 'cd') &&
              r['end'] is num &&
              (r['end'] as num) > now) {
            final total = r['total'] is num ? (r['total'] as num).toInt() : 0;
            final done = total - ((r['end'] as num).toInt() - now);
            if (done < most) return true;
          }
        }
      }
      // a flight (رحلة الطالب الجوية) that has not landed yet
      final f = jsonDecode(p.getString('isp_fl_active') ?? 'null');
      if (f is Map && f['s'] is num && f['du'] is num) {
        final s0 = (f['s'] as num).toInt(), du = (f['du'] as num).toInt();
        final t = Points.instance.now();
        // at a stop of a long flight, its minutes wait for «كمّل»
        final h = FlightHold.fromJson(
          jsonDecode(p.getString(FlightHold.key) ?? 'null'),
        );
        final held = h != null && h.fid == f['fid'] && h.waiting(t - s0, du);
        if (s0 + du > t && !held) return true;
      }
      final g = jsonDecode(p.getString('isp_garden_session') ?? 'null');
      if (g is Map && g['start'] is num && g['dur'] is num) {
        final end = (g['start'] as num) + (g['dur'] as num);
        if (end > Points.instance.now()) return true;
      }
    } catch (_) {}
    return false;
  }

  /// The study day the database counts in: Baghdad's (UTC+3).
  static int rwDay(int serverNow) => (serverNow + 10800000) ~/ 86400000;

  /// The next rw/{uid} value for [pend] waiting minutes, or null when none
  /// can be added yet (website: _rwEarn). [now] is the server's time.
  static ({Map<String, dynamic> v, int k})? rwNext(Map v, int pend, int now) {
    final day = rwDay(now);
    final dm = v['d'] == day
        ? (v['dm'] is num ? (v['dm'] as num).toInt() : 0)
        : 0;
    if (dm >= 600) return null;
    final t = v['t'] is num ? (v['t'] as num).toInt() : now;
    final k = min(pend, min((now - t + 10000) ~/ 60000, 600 - dm));
    if (k < 1) return null;
    return (
      v: {
        'm': (v['m'] is num ? v['m'] as num : 0) + k,
        's': v['s'] is num ? v['s'] : 0,
        't': {'.sv': 'timestamp'},
        'd': day,
        'dm': dm + k,
        if (v['o'] != null) 'o': v['o'],
      },
      k: k,
    );
  }

  Future<void> earn(int m) async {
    _pend = min(30, _pend + m);
    if (_busy || !Auth.instance.signedIn) return;
    _busy = true;
    final a = Auth.instance;
    try {
      await Points.instance.syncClock();
      final now = Points.instance.now();
      final v = await a.getAs('rw/${a.uid}');
      if (v is! Map) {
        // the minutes count from now on
        await a.putAs('rw/${a.uid}', {
          'm': 0,
          's': 0,
          't': {'.sv': 'timestamp'},
          'd': rwDay(now),
          'dm': 0,
        });
        return;
      }
      final day = rwDay(now);
      final dm = v['d'] == day ? (v['dm'] is num ? v['dm'] as num : 0) : 0;
      if (dm >= 600) {
        _pend = 0;
        return;
      }
      final next = rwNext(v, _pend, now);
      if (next == null) return;
      if (await a.putAs('rw/${a.uid}', next.v)) {
        _pend -= next.k;
        // a day's study done: خزنة Premium gives its ticket
        Vault.instance.studied(next.v['dm'] as int);
      }
    } catch (_) {
      // refused or offline: the minutes stay waiting
    } finally {
      _busy = false;
    }
  }
}
