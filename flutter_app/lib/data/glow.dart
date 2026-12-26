import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'models.dart';
import 'one_timer.dart';
import 'points.dart';
import 'study_block.dart';
import 'rtdb.dart';

/// ضوّي العراق: a count-up study timer over a 3D night map of Iraq.
/// While you study, your light shows on everyone's map (focusLive/{uid} =
/// {gov, until, dev, t: glow, ll?}); the map shows only the students
/// studying with this timer right now: no one else, no companions.
///
/// No checks: the timer just counts. Pause any time; leaving the app or
/// closing it keeps it counting (the start is saved on the phone). One
/// session counts at most [glowMaxMins] minutes.
///
/// Points: one per [glowBlock] minutes, one more for every full hour, two
/// for the day's first [glowFirstMins] minutes, at most [glowDayCap] a day.

const glowBlock = 15, glowFirstMins = 25, glowFirstBonus = 2;
const glowDayCap = 40, glowMaxMins = 240;

/// Marks my focusLive entry as this timer's (the map shows only these).
const glowTag = 'glow';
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
class GlowRun with BlockRun {
  @override
  int get maxMins => glowMaxMins;

  final int start;
  final String gov;
  int acc;
  int? runAt;
  int paid, logged, got;
  bool first;

  /// Where I study, rounded to about 5 km ([glowRound]); null without GPS.
  final (double, double)? ll;
  GlowRun({
    this.ll,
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
  int elapsed(int now) =>
      math.min(capMs, acc + (runAt == null ? 0 : math.max(0, now - runAt!)));

  Map<String, Object?> toJson() => {
    ...blockJson,
    'start': start,
    'gov': gov,
    'acc': acc,
    'runAt': runAt,
    'paid': paid,
    'logged': logged,
    'got': got,
    'first': first,
    if (ll != null) 'll': [ll!.$1, ll!.$2],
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
      ll: glowLL(j['ll']),
    )..readBlock(j);
  }
}

/// The timer and my day: kept on the phone, so it survives closing the app.
class GlowTimer extends ChangeNotifier {
  final int Function()? clock;
  GlowTimer({this.clock}) {
    // a test's own clock: no other timers to ask about
    if (clock == null) {
      OneTimer.watch(this, _kind, () => run?.running == true && !full, finish);
    }
  }

  int get now => clock?.call() ?? Points.instance.now();

  GlowRun? run;

  /// My first name, shown to others who tap my light.
  String name = '';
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
    await BlockLen.load();
    if (run != null) {
      _settle();
      _seal();
      _alarm();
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

  /// Starts a session of [minutes] (25, 50 or 90; the last chosen if none).
  Future<void> start(String gov, {(double, double)? ll, int? minutes}) async {
    if (run != null || !OneTimer.ok(_kind)) return;
    final m = minutes ?? BlockLen.last;
    unawaited(BlockLen.pick(m));
    unawaited(BlockAlarm.drop(_kind));
    if (day != _today) _newDay();
    final t = now;
    run = GlowRun(
      start: t,
      gov: gov,
      runAt: t,
      ll: ll == null ? null : (glowRound(ll.$1), glowRound(ll.$2)),
    )..blockStart(m);
    last = null;
    _alarm();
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
    _alarm();
    await _save();
    unawaited(_unlock());
    notifyListeners();
  }

  /// Goes on; after a session's end, starts the next ([ago]: «كمّل» was
  /// pressed on the notification that long ago).
  Future<void> resume({int ago = 0}) async {
    final r = run;
    if (r == null || r.running || !OneTimer.ok(_kind)) return;
    if (ended) r.nextBlock();
    r.runAt = now - ago;
    _alarm();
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
    unawaited(BlockAlarm.clear(_kind));
    unawaited(BlockAlarm.drop(_kind));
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
          kind: 'glow',
          points: pay,
          minutes: m,
          studySessions: end && e >= 60000 ? 1 : 0,
        ),
      );
    } else if (end && e >= 60000) {
      unawaited(
        Points.instance.logActivity(
          kind: 'glow',
          points: pay,
          studySessions: 1,
        ),
      );
    } else if (pay > 0) {
      unawaited(Points.instance.logActivity(kind: 'glow', points: pay));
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

  static const _kind = 'glow';

  /// This session is over (its minutes counted): «كمّل» starts the next.
  bool get ended {
    final r = run;
    return r != null && !r.running && r.blockDone(r.acc);
  }

  /// The session's end came: it stops counting there.
  bool _seal() {
    final r = run;
    if (r == null || !r.running || r.goal >= glowMaxMins) return false;
    if (r.elapsed(now) < r.capMs) return false;
    r.acc = r.capMs;
    r.runAt = null;
    _settle();
    unawaited(_save());
    unawaited(BlockAlarm.clear(_kind));
    unawaited(_unlock());
    return true;
  }

  /// The notification at this session's end (none while paused or over).
  void _alarm() {
    final r = run;
    if (r == null || !r.running || r.goal >= glowMaxMins) {
      unawaited(BlockAlarm.clear(_kind));
      return;
    }
    unawaited(
      BlockAlarm.set(
        _kind,
        r.capMs - r.elapsed(now),
        title: 'ضوّي العراق',
        mins: r.goal,
      ),
    );
  }

  int _looked = 0;

  /// «كمّل» pressed on the notification.
  Future<void> _takeMore() async {
    final ago = await BlockAlarm.take(_kind);
    if (ago != null && ended) await resume(ago: ago);
  }

  /// For tests: looks for a «كمّل» pressed on the notification.
  Future<void> debugTakeMore() => _takeMore();

  void _onTick() {
    final r = run;
    if (r == null) return;
    if (_seal()) return notifyListeners();
    if (ended && ++_looked % 5 == 1) unawaited(_takeMore());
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
    if (ended) unawaited(_takeMore());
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
      await a.putAs('focusLive/${a.uid}', {
        'gov': r.gov,
        'until': now + 3 * 60000,
        'dev': await a.deviceId(),
        't': glowTag,
        'k': _kind,
        if (name.isNotEmpty) 'n': name,
        // when I started, minus my breaks: others see how long I study
        's': now - r.elapsed(now),
        if (r.ll != null) 'll': [r.ll!.$1, r.ll!.$2],
      });
    } catch (_) {}
  }

  Future<void> _unlock() async {
    try {
      await Points.instance.sessionUnlock();
    } catch (_) {}
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    _stopTimers();
    super.dispose();
  }
}

/// Locations are shared rounded to 0.05° (about 5 km), never exact.
double glowRound(double v) => (v * 20).round() / 20;

/// A [lat, lon] inside Iraq (with a margin), or null.
(double, double)? glowLL(Object? v) {
  if (v is! List || v.length != 2 || v[0] is! num || v[1] is! num) return null;
  final lat = (v[0] as num).toDouble(), lon = (v[1] as num).toDouble();
  if (lat < 28.5 || lat > 38 || lon < 38 || lon > 49) return null;
  return (lat, lon);
}

/// The governorates' main cities (real GPS).
const glowCities = <String, (double, double)>{
  'بغداد': (33.315, 44.366),
  'البصرة': (30.508, 47.783),
  'نينوى': (36.340, 43.130),
  'أربيل': (36.191, 44.009),
  'السليمانية': (35.557, 45.435),
  'دهوك': (36.867, 42.988),
  'حلبجة': (35.178, 45.986),
  'كركوك': (35.468, 44.392),
  'الأنبار': (33.420, 43.300),
  'صلاح الدين': (34.600, 43.680),
  'ديالى': (33.750, 44.640),
  'بابل': (32.480, 44.420),
  'كربلاء': (32.616, 44.025),
  'النجف': (32.000, 44.330),
  'واسط': (32.510, 45.820),
  'القادسية': (31.990, 44.920),
  'ذي قار': (31.050, 46.260),
  'ميسان': (31.840, 47.140),
  'المثنى': (31.310, 45.280),
};

double _h01(String s, int i) {
  var x = 0x811c9dc5;
  for (final c in '$s#$i'.codeUnits) {
    x = ((x ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return x / 4294967296;
}

/// Near a city: a steady spot for [key] (the same on every phone).
(double, double) glowNear(String gov, String key, [double spread = .09]) {
  final c = glowCities[gov] ?? glowCities['بغداد']!;
  final a = _h01(key, 1) * 2 * math.pi, r = math.sqrt(_h01(key, 2)) * spread;
  return (c.$1 + r * math.sin(a), c.$2 + r * math.cos(a) * 1.2);
}

/// One light on the map.
typedef GlowDot = ({
  double lat,
  double lon,
  String gov,
  bool me,
  String name,
  int? since,
});

/// Who is studying right now in each governorate: the students on
/// focusLive plus the companions the admin turned on (forestConfig/bots).
class GlowLive {
  /// Others studying with this timer, by governorate (me not counted).
  Map<String, int> real = {};
  List<GlowDot> dots = [];

  Future<void> load() async {
    try {
      final raw = await Rtdb.instance.get('focusLive');
      dots = glowDots(raw, Points.instance.now(), Auth.instance.uid);
      real = {};
      for (final d in dots) {
        real[d.gov] = (real[d.gov] ?? 0) + 1;
      }
    } catch (_) {}
  }

  Map<String, int> get all => Map.of(real);

  int get total => dots.length;
}

GlowDot _dot(
  (double, double) p,
  String gov, {
  bool me = false,
  String name = '',
  int? since,
}) => (lat: p.$1, lon: p.$2, gov: gov, me: me, name: name, since: since);

/// A first name only (what the map shows of a student).
String glowName(Object? v) {
  final n = '${v ?? ''}'.trim().split(RegExp(r'\s+')).first;
  return n.length > 20 ? n.substring(0, 20) : n;
}

/// "صارله 1 ساعة و 5 دقايق يدرس" and the like.
String glowFor(int ms) {
  final m = ms ~/ 60000;
  if (m < 1) return 'هسه بدا يدرس';
  if (m < 60) return 'صارله $m دقيقة يدرس';
  final h = m ~/ 60, r = m % 60;
  return 'صارله $h ساعة${r > 0 ? ' و $r دقيقة' : ''} يدرس';
}

/// The lights: only the students studying with this timer right now
/// (focusLive entries marked t: glow, not the forest's or the war's), at the
/// rounded spot they shared, or near their governorate's city. [me] is left
/// out (my own light is drawn apart).
List<GlowDot> glowDots(Object? raw, int now, String? me) {
  final out = <GlowDot>[];
  if (raw is! Map) return out;
  for (final e in raw.entries) {
    final v = e.value;
    if (v is! Map || '${e.key}' == me || v['t'] != glowTag) continue;
    final g = '${v['gov'] ?? ''}';
    if (!iraqGovernorates.contains(g) || _n(v['until']) <= now) continue;
    final s = v['s'];
    out.add(
      _dot(
        glowLL(v['ll']) ?? glowNear(g, '${e.key}'),
        g,
        name: glowName(v['n']),
        since: s is num && s > 0 && s <= now ? s.toInt() : null,
      ),
    );
  }
  return out;
}
