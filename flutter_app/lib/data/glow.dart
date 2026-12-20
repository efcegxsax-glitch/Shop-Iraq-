import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'iraq_live.dart';
import 'models.dart';
import 'points.dart';
import 'rtdb.dart';

/// ضوّي العراق: a count-up study timer over a 3D night map of Iraq.
/// While you study, your governorate lights up for everyone
/// (focusLive/{uid} = {gov, until, dev}, the same node the forest and the
/// war use), and the map shows who is studying right now.
///
/// No checks: the timer just counts. Pause any time; leaving the app or
/// closing it keeps it counting (the start is saved on the phone). One
/// session counts at most [glowMaxMins] minutes.
///
/// Points: one per [glowBlock] minutes, one more for every full hour, two
/// for the day's first [glowFirstMins] minutes, at most [glowDayCap] a day.

const glowBlock = 15, glowFirstMins = 25, glowFirstBonus = 2;
const glowDayCap = 40, glowMaxMins = 240;
const glowRunKey = 'glow_run', glowDayKey = 'glow_day', glowGovKey = 'glow_gov';

/// How bright my light is, by the minutes studied today.
const glowLevels = [
  (0, 'شمعة', Color(0xFFFFD48A)),
  (15, 'فانوس', Color(0xFFFFC060)),
  (45, 'عمود نور', Color(0xFFFFA83D)),
  (90, 'منارة', Color(0xFF7FD4FF)),
  (180, 'نجمة العراق', Color(0xFFB79CFF)),
];

int glowLevel(int minutes) {
  var i = 0;
  for (var k = 0; k < glowLevels.length; k++) {
    if (minutes >= glowLevels[k].$1) i = k;
  }
  return i;
}

/// Points earned by a session of [ms] (before the daily cap).
int glowDue(int ms) {
  final m = math.min(ms, glowMaxMins * 60000) ~/ 60000;
  return m ~/ glowBlock + m ~/ 60;
}

/// ms until the next point (the next block of [glowBlock] minutes).
int glowToNext(int ms) {
  final b = glowBlock * 60000;
  return b - ms % b;
}

String glowClock(int ms) {
  final s = ms ~/ 1000;
  String p(int n) => n.toString().padLeft(2, '0');
  return '\u2066${p(s ~/ 3600)}:${p(s % 3600 ~/ 60)}:${p(s % 60)}\u2069';
}

num _n(Object? v) => v is num ? v : 0;

/// A session: [acc] counted ms before [runAt] (null when paused).
class GlowRun {
  final int start;
  final String gov;
  int acc;
  int? runAt;
  int paid, logged, got;
  bool first;
  GlowRun({
    required this.start,
    required this.gov,
    this.acc = 0,
    this.runAt,
    this.paid = 0,
    this.logged = 0,
    this.got = 0,
    this.first = false,
  });

  bool get running => runAt != null;
  int elapsed(int now) => math.min(
    glowMaxMins * 60000,
    acc + (runAt == null ? 0 : math.max(0, now - runAt!)),
  );

  Map<String, Object?> toJson() => {
    'start': start,
    'gov': gov,
    'acc': acc,
    'runAt': runAt,
    'paid': paid,
    'logged': logged,
    'got': got,
    'first': first,
  };

  static GlowRun? fromJson(Object? j) {
    if (j is! Map || j['start'] is! num) return null;
    return GlowRun(
      start: _n(j['start']).toInt(),
      gov: '${j['gov'] ?? ''}',
      acc: _n(j['acc']).toInt(),
      runAt: j['runAt'] is num ? (j['runAt'] as num).toInt() : null,
      paid: _n(j['paid']).toInt(),
      logged: _n(j['logged']).toInt(),
      got: _n(j['got']).toInt(),
      first: j['first'] == true,
    );
  }
}

/// The timer and my day: kept on the phone, so it survives closing the app.
class GlowTimer extends ChangeNotifier {
  final int Function()? clock;
  GlowTimer({this.clock});

  int get now => clock?.call() ?? Points.instance.now();

  GlowRun? run;
  String day = '';
  int dayPts = 0, dayMins = 0;
  bool firstGiven = false;

  /// The last session's result, to show once.
  ({int mins, int pts})? last;

  Timer? _tick, _beat;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      run = GlowRun.fromJson(jsonDecode(p.getString(glowRunKey) ?? 'null'));
    } catch (_) {
      run = null;
    }
    try {
      final d = jsonDecode(p.getString(glowDayKey) ?? 'null');
      if (d is Map && d['d'] == _today) {
        day = _today;
        dayPts = _n(d['pts']).toInt();
        dayMins = _n(d['mins']).toInt();
        firstGiven = d['first'] == true;
      }
    } catch (_) {}
    if (day != _today) _newDay();
    if (run != null) {
      _settle();
      _startTimers();
    }
    notifyListeners();
  }

  String get _today => dayKey(DateTime.fromMillisecondsSinceEpoch(now));

  void _newDay() {
    day = _today;
    dayPts = 0;
    dayMins = 0;
    firstGiven = false;
  }

  int get elapsed => run?.elapsed(now) ?? 0;
  bool get full => elapsed >= glowMaxMins * 60000;

  /// Minutes today, this session included (for my light).
  int get todayMins =>
      dayMins + (run == null ? 0 : elapsed ~/ 60000) - (run?.logged ?? 0);

  Future<void> start(String gov) async {
    if (run != null) return;
    if (day != _today) _newDay();
    final t = now;
    run = GlowRun(start: t, gov: gov, runAt: t);
    last = null;
    await _save();
    _startTimers();
    unawaited(_beatNow());
    notifyListeners();
  }

  Future<void> pause() async {
    final r = run;
    if (r == null || !r.running) return;
    r.acc = r.elapsed(now);
    r.runAt = null;
    _settle();
    await _save();
    unawaited(_unlock());
    notifyListeners();
  }

  Future<void> resume() async {
    final r = run;
    if (r == null || r.running) return;
    r.runAt = now;
    await _save();
    unawaited(_beatNow());
    notifyListeners();
  }

  /// Ends the session: pays what is due and logs the minutes.
  Future<void> finish() async {
    final r = run;
    if (r == null) return;
    r.acc = r.elapsed(now);
    r.runAt = null;
    _settle(end: true);
    last = (mins: r.acc ~/ 60000, pts: r.got);
    run = null;
    _stopTimers();
    await _save();
    unawaited(_unlock());
    notifyListeners();
  }

  /// Pays the points that came due (blocks, hours, the first-of-day bonus),
  /// within the daily cap, and logs the new minutes.
  void _settle({bool end = false}) {
    final r = run;
    if (r == null) return;
    if (day != _today) _newDay();
    final e = r.elapsed(now);
    final due = glowDue(e) - r.paid;
    var bonus = 0;
    if (!firstGiven && e >= glowFirstMins * 60000) {
      firstGiven = true;
      r.first = true;
      bonus = glowFirstBonus;
    }
    final room = math.max(0, glowDayCap - dayPts);
    final pay = math.min(room, math.max(0, due) + bonus);
    r.paid += math.max(0, due);
    if (pay > 0) {
      dayPts += pay;
      r.got += pay;
      unawaited(Points.instance.add(pay));
    }
    final m = e ~/ 60000 - r.logged;
    if (m > 0 && (end || m >= 5)) {
      r.logged += m;
      dayMins += m;
      unawaited(
        Points.instance.logActivity(
          points: pay,
          minutes: m,
          studySessions: end && e >= 60000 ? 1 : 0,
        ),
      );
    } else if (end && e >= 60000) {
      unawaited(Points.instance.logActivity(points: pay, studySessions: 1));
    } else if (pay > 0) {
      unawaited(Points.instance.logActivity(points: pay));
    }
  }

  void _startTimers() {
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _beat ??= Timer.periodic(const Duration(seconds: 60), (_) => _beatNow());
  }

  void _stopTimers() {
    _tick?.cancel();
    _beat?.cancel();
    _tick = _beat = null;
  }

  void _onTick() {
    final r = run;
    if (r == null) return;
    final due = glowDue(r.elapsed(now));
    final firstDue = !firstGiven && r.elapsed(now) >= glowFirstMins * 60000;
    if (due != r.paid ||
        firstDue ||
        (r.elapsed(now) ~/ 60000 - r.logged) >= 5) {
      _settle();
      unawaited(_save());
    }
    notifyListeners();
  }

  /// For tests: what one tick of the timer does.
  void debugTick() => _onTick();

  /// The app came back: catch up and light up again.
  void resumed() {
    if (run == null) return;
    _onTick();
    if (run?.running == true) unawaited(_beatNow());
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    final r = run;
    r == null
        ? await p.remove(glowRunKey)
        : await p.setString(glowRunKey, jsonEncode(r.toJson()));
    await p.setString(
      glowDayKey,
      jsonEncode({
        'd': day,
        'pts': dayPts,
        'mins': dayMins,
        'first': firstGiven,
      }),
    );
  }

  /// My light for everyone: 3 minutes ahead, refreshed every minute.
  Future<void> _beatNow() async {
    final r = run;
    final a = Auth.instance;
    if (r == null || !r.running || full || !a.signedIn || r.gov.isEmpty) {
      return;
    }
    try {
      await Points.instance.sessionLock(now + 3 * 60000, r.gov);
    } catch (_) {}
  }

  Future<void> _unlock() async {
    try {
      await Points.instance.sessionUnlock();
    } catch (_) {}
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }
}

/// Who is studying right now in each governorate: the students on
/// focusLive plus the companions the admin turned on (forestConfig/bots).
class GlowLive {
  Map<String, int> real = {}, bots = {};
  Object? _botCfg;

  Future<void> load() async {
    try {
      final r = await Future.wait([
        Rtdb.instance.get('focusLive'),
        Rtdb.instance.get('forestConfig/bots'),
      ]);
      real = liveCounts(r[0], DateTime.now().millisecondsSinceEpoch);
      _botCfg = r[1];
    } catch (_) {}
    bots = botSim(_botCfg, DateTime.now().millisecondsSinceEpoch).live;
  }

  Map<String, int> get all => {
    for (final g in iraqGovernorates)
      if ((real[g] ?? 0) + (bots[g] ?? 0) > 0)
        g: (real[g] ?? 0) + (bots[g] ?? 0),
  };

  int get total => all.values.fold(0, (s, v) => s + v);
}
