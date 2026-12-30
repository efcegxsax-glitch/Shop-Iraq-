import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/compass_page.dart' show CompassClock;
import '../screens/timers_page.dart' show HarvestClock;
import '../widgets/common.dart' show appMessengerKey, appNavigatorKey;
import '../widgets/appeal_sheet.dart';
import 'auth.dart';
import 'baghdad_clock.dart';
import 'city_study.dart' show CityBook, cityKey;
import 'flight_hold.dart';
import 'flight_store.dart';
import 'glow.dart';
import 'my_room.dart';
import 'points.dart';
import 'shan.dart';
import 'study_block.dart';
import 'study_log.dart' show studyKinds;
import 'window_clock.dart';

// One study timer at a time. Many timers count by the clock on the wall with
// their page closed, so two or three could run together and each one paid the
// same minutes. Every timer asks [OneTimer.ok] before it starts or goes on;
// it is refused while another one runs on this phone (its page open, or only
// its saved run), and ended at once when one runs on another phone.
//
// The panel can end the running timer: timerStop/{uid} = {at, m}. The phone
// looks every 15 seconds while a timer runs (LiveStudy.beat) and when the app
// opens, ends the timer (what was studied until then stays), shows the
// message, and writes timerStop/{uid}/done.

typedef _Live = ({String kind, bool Function() running, Function()? stop});

class OneTimer {
  OneTimer._();

  /// Off until [start], so a timer tested alone asks nobody.
  static bool on = false;
  static SharedPreferences? _p;
  static final _live = <Object, _Live>{};

  static const _seen = 'isp_tstop';

  /// For tests: the account's reads and writes, and the other-phone check.
  @visibleForTesting
  static Future<Object?> Function(String path)? debugGet;
  @visibleForTesting
  static Future<bool> Function(String path, Object? value)? debugPut;
  @visibleForTesting
  static Future<bool> Function()? debugFree;

  static Future<void> start() async {
    _p = await SharedPreferences.getInstance();
    on = true;
    Points.onClockJump = clockJump;
    await checkStop();
  }

  /// For tests.
  static void debugReset() {
    on = false;
    _p = null;
    _live.clear();
    debugGet = null;
    debugPut = null;
    debugFree = null;
  }

  /// Timers that live with their page say here whether they run, and how to
  /// end them.
  static void watch(
    Object who,
    String kind,
    bool Function() running, [
    Function()? stop,
  ]) => _live[who] = (kind: kind, running: running, stop: stop);
  static void forget(Object who) => _live.remove(who);
  static bool get anyLive => _live.values.any((l) => l.running());

  static String nameOf(String kind) => studyKinds[kind]?.$1 ?? 'مؤقت دراسة';

  static Object? _json(String key) {
    try {
      return jsonDecode(_p?.getString(key) ?? 'null');
    } catch (_) {
      return null;
    }
  }

  /// المؤقت's runs ([runs]: focus, cd, sw): one that still counts.
  static bool timerRuns(Object? runs, int now) {
    if (runs is! Map) return false;
    for (final r in runs.values) {
      if (r is! Map || r['running'] != true) continue;
      if (r['ph'] == 'sw') {
        final acc = r['acc'], t0 = r['t0'];
        final e = (acc is num ? acc : 0) + now - (t0 is num ? t0 : now);
        // a stopwatch counts its first session only (study_clock.dart)
        if (e < blockMax * 60000) return true;
      } else if (r['end'] is num && (r['end'] as num) > now) {
        return true;
      }
    }
    return false;
  }

  /// The timers whose saved run goes on with their page closed.
  static List<String> _saved() {
    final now = Points.instance.now();
    bool block(BlockRun? r, int? runAt, int Function(int) elapsed) =>
        r != null && runAt != null && elapsed(now) < r.capMs;
    final s = ShanRun.fromJson(_json(shanRunKey));
    final m = RoomRun.fromJson(_json(roomRunKey));
    final g = GlowRun.fromJson(_json(glowRunKey));
    final c = _json(CompassClock.prefsKey);
    final t = _json('isp:tm:flutter:v1');
    final f = _json('isp_fl_active');
    int n(Object? v) => v is num ? v.toInt() : 0;
    var fly = false;
    if (f is Map && f['uid'] == Auth.instance.uid) {
      final el = now - n(f['s']), du = n(f['du']);
      final h = FlightHold.fromJson(_json(FlightHold.key));
      fly = el < du && !(h != null && h.fid == f['fid'] && h.waiting(el, du));
    }
    return [
      if (s != null && block(s, s.runAt, s.elapsed)) 'shan',
      if (m != null && block(m, m.runAt, m.elapsed)) 'room',
      if (g != null && block(g, g.runAt, g.elapsed)) 'glow',
      if (c is Map &&
          c['from'] is num &&
          c['fin'] != true &&
          n(c['acc']) + now - n(c['from']) <
              (n(c['goal']) < n(c['hold']) ? n(c['goal']) : n(c['hold'])) *
                  60000)
        'compass',
      if (t is Map && timerRuns(t['runs'], now)) 'timer',
      if (fly) 'flight',
      if (CityBook.runs(
        _json('isp_city_v1_${Auth.instance.uid ?? "guest"}'),
        now,
      ))
        cityKey,
    ];
  }

  /// The timers running on this phone now (normally none or one). An open
  /// page knows better than what it saved last.
  static List<String> kinds() {
    final out = <String>{
      for (final l in _live.values)
        if (l.running()) l.kind,
      if (WindowClock.studying) 'window',
      if (BaghdadClock.studying) 'baghdad',
      if (HarvestClock.instance.running) 'harvest',
      if (CompassClock.instance.running) 'compass',
    };
    final open = {for (final l in _live.values) l.kind};
    for (final k in _saved()) {
      if (!open.contains(k)) out.add(k);
    }
    return out.toList();
  }

  /// Another timer than [kind] running on this phone.
  static String? other(String kind) {
    if (!on) return null;
    for (final k in kinds()) {
      if (k != kind) return k;
    }
    return null;
  }

  /// May [kind] start (or go on) now? If not, says which one is running and
  /// offers to end it.
  static bool ok(String kind) {
    if (!on) return true;
    final k = other(kind);
    if (k == null) {
      unawaited(_elsewhere(kind));
      return true;
    }
    _say(
      'عندك مؤقت شغّال: ${nameOf(k)}. ما يصير مؤقتين بنفس الوقت',
      SnackBarAction(
        label: 'أنهيه',
        onPressed: () async {
          await stopKind(k);
          _say('انتهى ${nameOf(k)}، هسه تكدر تبدأ');
        },
      ),
    );
    return false;
  }

  /// For the places that count by themselves while the student is in them
  /// (غرفتنا, the train, a gathering): no minutes while another timer runs.
  /// [was]: it was counting a second ago.
  static bool counts(String kind, bool wants, bool was) =>
      wants && (was || other(kind) == null);

  static void _say(String text, [SnackBarAction? action]) =>
      appMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            action: action,
            persist: false,
            duration: Duration(seconds: action == null ? 4 : 7),
          ),
        );

  /// The account studies on another phone: this one ends.
  static Future<void> _elsewhere(String kind) async {
    if (debugGet == null && !Auth.instance.signedIn) return;
    // a message sent before this start doesn't end it
    await checkStop(starting: true);
    final free = await (debugFree ?? Points.instance.sessionFree)();
    if (free) return;
    await stopKind(kind);
    _say('عندك مؤقت شغّال بجهاز ثاني. أنهيه أول');
  }

  /// Ends [kind] wherever it runs; the minutes studied so far stay counted.
  static Future<void> stopKind(String kind) async {
    final mine = [
      for (final l in _live.values.toList())
        if (l.kind == kind) l,
    ];
    if (mine.isNotEmpty) {
      for (final l in mine) {
        try {
          if (l.running()) await l.stop?.call();
        } catch (_) {}
      }
      return;
    }
    try {
      switch (kind) {
        case 'window':
          WindowClock.current.finish();
        case 'baghdad':
          BaghdadClock.current.reset();
        case 'harvest':
          await HarvestClock.instance.stop();
        case 'compass':
          await CompassClock.instance.restore();
          await CompassClock.instance.stop();
        case 'shan':
          final t = ShanTimer();
          await t.load();
          await t.finish();
          t.dispose();
        case 'room':
          final t = RoomTimer();
          await t.load();
          await t.finish();
          t.dispose();
        case 'glow':
          final t = GlowTimer();
          await t.load();
          await t.finish();
          t.dispose();
        case 'flight':
          final s = FlightStore.instance;
          final f = await s.loadSaved();
          if (f != null) await s.end(f, 'cancel');
          unawaited(BlockAlarm.clear('flight'));
        case cityKey:
          await CityBook.endSaved(Points.instance.now());
        case 'timer':
          final o = _json('isp:tm:flutter:v1');
          if (o is Map && o['runs'] is Map) {
            pauseRuns(o['runs'] as Map, Points.instance.now());
            await _p?.setString('isp:tm:flutter:v1', jsonEncode(o));
          }
      }
    } catch (_) {}
  }

  /// Stops المؤقت's runs where they are.
  static void pauseRuns(Map runs, int now) {
    int n(Object? v) => v is num ? v.toInt() : 0;
    for (final r in runs.values) {
      if (r is! Map || r['running'] != true) continue;
      if (r['ph'] == 'sw') {
        r['acc'] = n(r['acc']) + now - n(r['t0']);
      } else {
        final left = n(r['end']) - now;
        r['left'] = left > 0 ? left : 0;
      }
      r['running'] = false;
    }
  }

  static Future<bool> _put(String path, Object? v) =>
      debugPut != null ? debugPut!(path, v) : Auth.instance.putAs(path, v);

  /// The panel's order to end the timer, taken once. [starting]: a timer
  /// just started, the order was for an earlier one.
  static Future<void> checkStop({bool starting = false}) async {
    final uid = Auth.instance.uid, p = _p;
    if (uid == null || p == null) return;
    Object? v;
    try {
      v = await (debugGet ?? Auth.instance.getAs)('timerStop/$uid');
    } catch (_) {
      return;
    }
    if (v is! Map || v['at'] is! num) return;
    final msg = '${v['m'] ?? ''}';
    final at = (v['at'] as num).toInt();
    if (p.getInt(_seen) == at) return;
    // kept first, so a second look can't end the next timer
    await p.setInt(_seen, at);
    if (v['done'] != null || Points.instance.now() - at > 86400000) return;
    if (!starting) {
      for (final k in kinds()) {
        await stopKind(k);
      }
    }
    try {
      await _put('timerStop/$uid/done', {'.sv': 'timestamp'});
    } catch (_) {}
    final c = appNavigatorKey.currentContext;
    if (c == null || !c.mounted) return;
    final no = await showDialog<bool>(
      context: c,
      builder: (_) => TimerStopped(message: msg),
    );
    if (no == true && c.mounted) await openAppeal(c, 'stop');
  }

  static String _told = '';

  /// Two at once anyway (left running from before the update): the first
  /// stays, the others end, and the panel hears of it.
  static Future<void> onlyOne() async {
    if (!on) return;
    final all = kinds();
    if (all.length < 2) return;
    for (final k in all.skip(1)) {
      await stopKind(k);
    }
    final names = all.map(nameOf).join(' + ');
    _say('كان عندك أكثر من مؤقت شغّال ($names). بقى واحد بس');
    if (_told == names) return;
    _told = names;
    await tell('two_timers', names);
  }

  /// The phone's clock was moved forward while a timer ran: nothing is
  /// counted for it (Points.now), and the panel hears of it.
  static void clockJump(int ms) {
    final all = kinds();
    if (all.isEmpty) return;
    unawaited(
      tell(
        'clock_change',
        'قدّم ساعة الموبايل ${ms ~/ 60000} دقيقة و${all.map(nameOf).join(' + ')} شغّال',
      ),
    );
  }

  /// A line in the panel's تنبيهات التلاعب.
  static Future<void> tell(String kind, String detail) async {
    final uid = Auth.instance.uid;
    if (uid == null) return;
    const ts = {'.sv': 'timestamp'};
    final id = 'tt${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    try {
      final up = {
        'tamper/$id': {'u': uid, 'k': kind, 'at': ts, 'd': detail},
        'tamperLast/$uid': ts,
      };
      debugPut != null
          ? await debugPut!('', up)
          : await Auth.instance.patchAs('', up);
    } catch (_) {}
  }
}

/// What the student sees when the panel ended the timer.
class TimerStopped extends StatelessWidget {
  final String message;
  const TimerStopped({super.key, required this.message});

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(
      Icons.timer_off_rounded,
      color: Color(0xFFD62839),
      size: 44,
    ),
    title: const Text('الإدارة أنهت مؤقتك', textAlign: TextAlign.center),
    content: Text(
      message.trim().isEmpty ? 'انتهت جلستك من لوحة الإدارة.' : message.trim(),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 16, height: 1.6),
    ),
    actionsAlignment: MainAxisAlignment.center,
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text('عندي اعتراض'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('فهمت'),
      ),
    ],
  );
}
