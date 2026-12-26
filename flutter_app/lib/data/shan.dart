import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'one_timer.dart';
import 'points.dart';
import 'study_block.dart';

/// شناشيل: a count-up study timer that builds an old Iraqi house, one brick
/// for every [shanBrickMins] minutes studied. A house takes [shanHouse]
/// bricks; a finished house joins your street and a new one starts.
///
/// No checks: the timer just counts. Pause any time; leaving or closing the
/// app keeps it counting (the start is saved on the phone). One session
/// counts at most [shanMaxMins] minutes.
///
/// The bricks are kept on the phone and on the account
/// (users/{uid}/shan = {all, at}); the larger count wins.
///
/// Points: one per brick (at most [shanDayCap] a day), and [shanHouseBonus]
/// for every finished house.

const shanBrickMins = 10, shanHouse = 60, shanMaxMins = 240;
const shanDayCap = 40, shanHouseBonus = 15;
const shanRunKey = 'shan_run', shanKey = 'shan_all', shanDayKey = 'shan_day';
const shanWeekKey = 'shan_week';

/// The week of [ms] (Baghdad time, from Saturday): the number of its
/// Saturday's day since 1970.
int shanWeek(int ms) {
  final d = (ms + 3 * 3600000) ~/ 86400000;
  return d - (d + 5) % 7;
}

/// The houses, in turn.
typedef ShanStyle = ({
  String name,
  String city,
  Color brick,
  Color brickDark,
  Color mortar,
  Color wood,
  Color woodLight,
  Color glass,
  bool stone,
});

const shanStyles = <ShanStyle>[
  (
    name: 'البيت البغدادي',
    city: 'بغداد',
    brick: Color(0xFFD9A25E),
    brickDark: Color(0xFFB07A3E),
    mortar: Color(0xFFEAD3A8),
    wood: Color(0xFF5A3216),
    woodLight: Color(0xFF8A5428),
    glass: Color(0xFFF2C46B),
    stone: false,
  ),
  (
    name: 'البيت البصراوي',
    city: 'البصرة',
    brick: Color(0xFFE2B57A),
    brickDark: Color(0xFFBF8E52),
    mortar: Color(0xFFF1DFBC),
    wood: Color(0xFF1F5E5B),
    woodLight: Color(0xFF3F8C84),
    glass: Color(0xFF9BD3E8),
    stone: false,
  ),
  (
    name: 'البيت الموصلي',
    city: 'الموصل',
    brick: Color(0xFFB9B3A6),
    brickDark: Color(0xFF8F897C),
    mortar: Color(0xFFDAD5CA),
    wood: Color(0xFF6B4A2E),
    woodLight: Color(0xFFA07850),
    glass: Color(0xFFE9D9A6),
    stone: true,
  ),
];

ShanStyle shanStyleOf(int house) => shanStyles[house % shanStyles.length];

/// A friend's house in a shared street: a short name, their bricks, and
/// whether they are building right now.
typedef ShanNeighbor = ({String name, int all, bool working});

/// The parts of a house, as a share of its bricks.
const shanStages = [
  (0.0, 'الأساس والطابق الأرضي'),
  (.40, 'الطابق الثاني'),
  (.62, 'الشناشيل'),
  (.92, 'السطح والفانوس'),
];

String shanStage(double p) {
  var s = shanStages.first.$2;
  for (final x in shanStages) {
    if (p >= x.$1) s = x.$2;
  }
  return s;
}

String shanClock(int ms) {
  final s = ms ~/ 1000;
  String p(int n) => n.toString().padLeft(2, '0');
  return '\u2066${p(s ~/ 3600)}:${p(s % 3600 ~/ 60)}:${p(s % 60)}\u2069';
}

num _n(Object? v) => v is num ? v : 0;

/// A session: [acc] counted ms before [runAt] (null when paused);
/// [base] the bricks before it.
class ShanRun with BlockRun {
  @override
  int get maxMins => shanMaxMins;

  final int start, base;
  int acc;
  int? runAt;
  int laid, got;
  ShanRun({
    required this.start,
    required this.base,
    this.acc = 0,
    this.runAt,
    this.laid = 0,
    this.got = 0,
  });

  bool get running => runAt != null;
  int elapsed(int now) =>
      math.min(capMs, acc + (runAt == null ? 0 : math.max(0, now - runAt!)));

  Map<String, Object?> toJson() => {
    ...blockJson,
    'start': start,
    'base': base,
    'acc': acc,
    'runAt': runAt,
    'laid': laid,
    'got': got,
  };

  static ShanRun? fromJson(Object? j) {
    if (j is! Map || j['start'] is! num) return null;
    return ShanRun(
      start: _n(j['start']).toInt(),
      base: _n(j['base']).toInt(),
      acc: _n(j['acc']).toInt(),
      runAt: j['runAt'] is num ? (j['runAt'] as num).toInt() : null,
      laid: _n(j['laid']).toInt(),
      got: _n(j['got']).toInt(),
    )..readBlock(j);
  }
}

class ShanTimer extends ChangeNotifier {
  final int Function()? clock;

  /// Off in tests: no account reads or writes.
  final bool sync;
  ShanTimer({this.clock, this.sync = true}) {
    if (sync) {
      OneTimer.watch(this, 'shan', () => run?.running == true && !full, finish);
    }
  }

  int get now => clock?.call() ?? Points.instance.now();

  /// Every brick ever laid (this session's included as they are laid).
  int all = 0;
  ShanRun? run;
  String day = '';
  int dayPts = 0;

  /// The bricks laid this week ([week] is shanWeek of its days).
  int week = 0, weekBricks = 0;

  /// This week's bricks as of now (0 once a new week starts).
  int get thisWeek => week == shanWeek(now) ? weekBricks : 0;

  /// A house just finished (to celebrate once): its number.
  int? finished;

  /// The last session's result, to show once.
  ({int mins, int bricks, int pts})? last;

  Timer? _tick;

  int get house => all ~/ shanHouse;
  int get inHouse => all % shanHouse;
  double get progress => inHouse / shanHouse;
  ShanStyle get style => shanStyleOf(house);
  int get elapsed => run?.elapsed(now) ?? 0;
  bool get full => elapsed >= shanMaxMins * 60000;

  /// 0..1 toward the next brick.
  double get toBrick {
    final b = shanBrickMins * 60000;
    return (elapsed % b) / b;
  }

  int get msToBrick =>
      shanBrickMins * 60000 - elapsed % (shanBrickMins * 60000);

  String get _today => dayKey(DateTime.fromMillisecondsSinceEpoch(now));

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    all = p.getInt(shanKey) ?? 0;
    try {
      run = ShanRun.fromJson(jsonDecode(p.getString(shanRunKey) ?? 'null'));
    } catch (_) {
      run = null;
    }
    try {
      final d = jsonDecode(p.getString(shanDayKey) ?? 'null');
      if (d is Map && d['d'] == _today) {
        day = _today;
        dayPts = _n(d['pts']).toInt();
      }
    } catch (_) {}
    if (day != _today) {
      day = _today;
      dayPts = 0;
    }
    try {
      final w = jsonDecode(p.getString(shanWeekKey) ?? 'null');
      if (w is Map) {
        week = _n(w['w']).toInt();
        weekBricks = _n(w['b']).toInt();
      }
    } catch (_) {}
    await BlockLen.load();
    if (run != null) {
      _settle();
      _seal();
      _alarm();
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    }
    notifyListeners();
    unawaited(_pull());
  }

  /// The account's count, if it is ahead (another phone, a reinstall).
  Future<void> _pull() async {
    final a = Auth.instance;
    if (!sync || !a.signedIn) return;
    try {
      final v = await a.getAs('users/${a.uid}/shan');
      final n = v is Map ? _n(v['all']).toInt() : 0;
      final mine = run == null ? all : run!.base;
      if (n > mine && n < 1000000) {
        if (run != null) {
          // keep this session's bricks on top of the account's
          final r = run!;
          run = ShanRun(
            start: r.start,
            base: n,
            acc: r.acc,
            runAt: r.runAt,
            laid: r.laid,
            got: r.got,
          );
          all = n + r.laid;
        } else {
          all = n;
        }
        await _save();
        notifyListeners();
      } else if (n < all) {
        unawaited(_push());
      }
    } catch (_) {}
  }

  Future<void> _push() async {
    final a = Auth.instance;
    if (!sync || !a.signedIn) return;
    try {
      await a.putAs('users/${a.uid}/shan', {'all': all, 'at': now});
    } catch (_) {}
  }

  /// Starts a session of [minutes] (25, 50 or 90; the last chosen if none).
  Future<void> start({int? minutes}) async {
    if (run != null || !OneTimer.ok(_kind)) return;
    final t = now;
    final m = minutes ?? BlockLen.last;
    unawaited(BlockLen.pick(m));
    unawaited(BlockAlarm.drop(_kind));
    run = ShanRun(start: t, base: all, runAt: t)..blockStart(m);
    _alarm();
    last = null;
    finished = null;
    await _save();
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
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
    notifyListeners();
  }

  Future<void> finish() async {
    final r = run;
    if (r == null) return;
    r.acc = r.elapsed(now);
    r.runAt = null;
    _settle(end: true);
    last = (mins: r.acc ~/ 60000, bricks: r.laid, pts: r.got);
    run = null;
    _tick?.cancel();
    _tick = null;
    unawaited(BlockAlarm.clear(_kind));
    unawaited(BlockAlarm.drop(_kind));
    await _save();
    unawaited(_push());
    notifyListeners();
  }

  /// Lays the bricks that came due, pays for them and for a finished house,
  /// and logs the minutes.
  void _settle({bool end = false}) {
    final r = run;
    if (r == null) return;
    if (day != _today) {
      day = _today;
      dayPts = 0;
    }
    final e = r.elapsed(now);
    final due = e ~/ (shanBrickMins * 60000) - r.laid;
    var pay = 0, houses = 0;
    if (due > 0) {
      final before = all ~/ shanHouse;
      r.laid += due;
      all = r.base + r.laid;
      final w = shanWeek(now);
      if (week != w) {
        week = w;
        weekBricks = 0;
      }
      weekBricks += due;
      houses = all ~/ shanHouse - before;
      if (houses > 0) finished = all ~/ shanHouse;
      pay = math.min(due, math.max(0, shanDayCap - dayPts));
      dayPts += pay;
      pay += houses * shanHouseBonus;
      unawaited(_push());
    }
    if (pay > 0) {
      r.got += pay;
      unawaited(Points.instance.add(pay));
    }
    if (due > 0 || end) {
      final mins = due > 0 ? due * shanBrickMins : 0;
      final int rest = end ? e ~/ 60000 - r.laid * shanBrickMins : 0;
      final m = mins + math.max(0, rest).toInt();
      if (m > 0 || pay > 0 || end) {
        unawaited(
          Points.instance.logActivity(
            kind: 'shan',
            points: pay,
            minutes: m,
            studySessions: end && e >= 60000 ? 1 : 0,
          ),
        );
      }
    }
  }

  static const _kind = 'shan';

  /// This session is over (its minutes counted): «كمّل» starts the next.
  bool get ended {
    final r = run;
    return r != null && !r.running && r.blockDone(r.acc);
  }

  /// The session's end came: it stops counting there.
  bool _seal() {
    final r = run;
    if (r == null || !r.running || r.goal >= shanMaxMins) return false;
    if (r.elapsed(now) < r.capMs) return false;
    r.acc = r.capMs;
    r.runAt = null;
    _settle();
    unawaited(_save());
    unawaited(BlockAlarm.clear(_kind));
    return true;
  }

  /// The notification at this session's end (none while paused or over).
  void _alarm() {
    final r = run;
    if (r == null || !r.running || r.goal >= shanMaxMins) {
      unawaited(BlockAlarm.clear(_kind));
      return;
    }
    unawaited(
      BlockAlarm.set(
        _kind,
        r.capMs - r.elapsed(now),
        title: 'الشناشيل',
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
    if (r.elapsed(now) ~/ (shanBrickMins * 60000) != r.laid) {
      _settle();
      unawaited(_save());
    }
    notifyListeners();
  }

  /// For tests: one tick of the timer.
  void debugTick() => _onTick();

  void resumed() {
    if (run == null) return;
    _onTick();
    if (ended) unawaited(_takeMore());
  }

  /// Seen the celebration.
  void seen() => finished = null;

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(shanKey, all);
    final r = run;
    r == null
        ? await p.remove(shanRunKey)
        : await p.setString(shanRunKey, jsonEncode(r.toJson()));
    await p.setString(shanDayKey, jsonEncode({'d': day, 'pts': dayPts}));
    await p.setString(shanWeekKey, jsonEncode({'w': week, 'b': weekBricks}));
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    _tick?.cancel();
    super.dispose();
  }
}
