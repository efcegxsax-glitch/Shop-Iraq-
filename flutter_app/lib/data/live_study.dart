import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/chat_pages.dart' show MyProfile;
import '../screens/daily_pages.dart' show focusKey;
import 'auth.dart';
import 'iraq_live.dart';
import 'models.dart';
import 'one_timer.dart';
import 'points.dart';
import 'study_clock.dart';

// عقول شغّالة (the home card): how many students are studying right now, from
// every timer. focusLive/{uid} = {gov, until, dev} already holds the forest,
// the war, وضع التركيز and ضوّي العراق; the other timers are marked here the
// same way, with t: [liveTag]. One entry per account, so nobody counts twice,
// and only real students: the maps' companions (forestConfig/bots) are not in.

/// Marks a focusLive entry as written here.
const liveTag = 'st';

/// How far ahead an entry reaches: a closed app drops out after this.
const liveAhead = 3 * 60000;

typedef LiveNow = ({int total, Set<String> govs});

/// Everyone in focusLive whose time isn't over. A student without a
/// governorate counts, but lights nothing.
LiveNow liveNow(Object? raw, int now) {
  var total = 0;
  if (raw is Map) {
    for (final v in raw.values) {
      if (v is Map && v['until'] is num && (v['until'] as num) > now) total++;
    }
  }
  return (total: total, govs: liveCounts(raw, now).keys.toSet());
}

/// Another timer (or phone) holds the entry: it counts already, and its
/// session lock must stay as it is.
bool liveTaken(Object? entry, int now) =>
    entry is Map &&
    entry['t'] != liveTag &&
    entry['until'] is num &&
    (entry['until'] as num) > now;

class LiveStudy {
  LiveStudy._();
  static final instance = LiveStudy._();

  /// Timers that live with their page say here whether they run.
  /// (one_timer.dart keeps them, with their kinds).
  static void watch(Object who, bool Function() running) =>
      OneTimer.watch(who, '', running);

  /// A timer that isn't on focusLive by itself is running on this phone.
  static Future<bool> studying() async {
    // (بغداد تنوّر marks its own entry, city_presence.dart)
    if (OneTimer.kinds().any((k) => k != 'timer' && k != 'lights')) {
      return true;
    }
    try {
      final f = jsonDecode(
        (await SharedPreferences.getInstance()).getString(focusKey) ?? 'null',
      );
      if (f is Map &&
          f['start'] is num &&
          f['dur'] is num &&
          (f['start'] as num) + (f['dur'] as num) > Points.instance.now()) {
        return true;
      }
    } catch (_) {}
    return StudyClock.studyingNow();
  }

  Timer? _t;
  bool _busy = false, _mine = false;
  int _sent = 0, _since = 0;
  String _kind = '';

  void start() =>
      _t ??= Timer.periodic(const Duration(seconds: 15), (_) => beat());

  /// For tests: the account's reads and writes.
  @visibleForTesting
  Future<Object?> Function(String path)? debugGet;
  @visibleForTesting
  Future<bool> Function(String path, Object? value)? debugPut;

  Future<String> _myGov() async {
    try {
      return normalizeGov('${(await MyProfile.get())['governorate'] ?? ''}');
    } catch (_) {
      return '';
    }
  }

  /// Marks me while a timer runs (once a minute), and clears my mark soon
  /// after it stops.
  Future<void> beat() async {
    final a = Auth.instance;
    if (_busy || !a.signedIn) return;
    _busy = true;
    final get = debugGet ?? a.getAs, put = debugPut ?? a.putAs;
    final path = 'focusLive/${a.uid}';
    try {
      final now = Points.instance.now();
      final on = await studying();
      if (on) {
        await OneTimer.checkStop();
        await OneTimer.onlyOne();
      }
      // the panel sees which timer it is, and since when
      final kind = OneTimer.kinds().firstOrNull ?? '';
      if (on && (kind != _kind || !_mine)) {
        _kind = kind;
        _since = now;
        _sent = 0;
      }
      if (on ? now - _sent < 60000 && _mine : !_mine) return;
      final cur = await get(path);
      if (liveTaken(cur, now)) {
        _mine = false;
        return;
      }
      if (!on) {
        // still marked if it doesn't go through; it ends by itself anyway
        if (cur == null || await put(path, null)) _mine = false;
        return;
      }
      final g = await _myGov();
      if (await put(path, {
        'gov': iraqGovernorates.contains(g) ? g : '',
        'until': now + liveAhead,
        'dev': await a.deviceId(),
        't': liveTag,
        if (kind.isNotEmpty) 'k': kind,
        's': _since,
      })) {
        _mine = true;
        _sent = now;
      }
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  @visibleForTesting
  void debugReset() {
    OneTimer.debugReset();
    _mine = _busy = false;
    _sent = 0;
    debugGet = null;
    debugPut = null;
  }
}
