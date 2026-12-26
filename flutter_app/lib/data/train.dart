import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'live.dart';
import 'one_timer.dart';
import 'points.dart';

/// قطار الدراسة: friends ride one train that moves only while they study.
///
/// trains/{tid} (a 6-digit number):
///   meta {host, r (route id), mins (the trip at full speed), at, go?}
///   members/{uid} {n, car (0..7), st (w waiting / s studying / p out), at, m}
///   run {km, at (server time), by}: moved on by the "driver", the rider
///   with the smallest uid whose app is open, at most 20 seconds at a time.
/// The speed is the full speed × (riders studying ÷ riders on board), so one
/// rider who leaves the study slows everyone down, and everyone sees who.

/// One line of the map: stations and their distance from the start (km).
class TrainRoute {
  final String id, name;
  final List<(String, double)> stops;
  const TrainRoute(this.id, this.name, this.stops);
  double get km => stops.last.$2;
  String get from => stops.first.$1;
  String get to => stops.last.$1;
}

const trainRoutes = [
  TrainRoute('bgbs', 'بغداد ← البصرة', [
    ('بغداد', 0),
    ('الحلة', 100),
    ('الديوانية', 180),
    ('السماوة', 270),
    ('الناصرية', 360),
    ('البصرة', 545),
  ]),
  TrainRoute('bgms', 'بغداد ← الموصل', [
    ('بغداد', 0),
    ('سامراء', 125),
    ('تكريت', 175),
    ('بيجي', 215),
    ('الشرقاط', 290),
    ('الموصل', 405),
  ]),
  TrainRoute('bger', 'بغداد ← أربيل', [
    ('بغداد', 0),
    ('بعقوبة', 60),
    ('طوزخورماتو', 175),
    ('كركوك', 250),
    ('أربيل', 340),
  ]),
  TrainRoute('bgkb', 'بغداد ← كربلاء', [
    ('بغداد', 0),
    ('المحمودية', 30),
    ('المسيب', 70),
    ('كربلاء', 105),
  ]),
];

TrainRoute trainRoute(String? id) =>
    trainRoutes.firstWhere((r) => r.id == id, orElse: () => trainRoutes.first);

const trainMins = [25, 45, 60, 90];
const trainMaxRiders = 8;

/// A rider whose app answered in the last 45 s.
const trainFresh = 45000;

/// A rider silent for longer than this got off (closed the app for good).
const trainGone = 600000;

/// Minutes of study for one point (the same as the other timers).
const trainBlock = 20;

int _n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
double _d(Object? v) => v is num ? v.toDouble() : 0;

/// A rider as the page shows them.
class Rider {
  final String uid, name;
  final int car, mins;

  /// 's' studying, 'p' out of the study (or silent), 'w' waiting to set off.
  final String st;
  final bool fresh;
  const Rider(this.uid, this.name, this.car, this.st, this.mins, this.fresh);
}

/// The riders still on board, in car order.
List<Rider> trainRiders(Object? members, int now) {
  final out = <Rider>[];
  if (members is! Map) return out;
  for (final e in members.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final age = now - _n(v['at']);
    if (age > trainGone) continue;
    final fresh = age < trainFresh;
    var st = '${v['st'] ?? 'w'}';
    if (!fresh && st == 's') st = 'p';
    final n = '${v['n'] ?? ''}'.trim();
    out.add(
      Rider(
        '${e.key}',
        n.isEmpty ? 'طالب' : n,
        _n(v['car']).clamp(0, 7),
        st,
        _n(v['m']),
        fresh,
      ),
    );
  }
  out.sort((a, b) => a.car != b.car ? a.car - b.car : a.uid.compareTo(b.uid));
  return out;
}

/// How much of the full speed the train has: the share of riders studying.
double trainRatio(List<Rider> riders) {
  if (riders.isEmpty) return 0;
  return riders.where((r) => r.st == 's').length / riders.length;
}

/// Who moves the train on: the smallest uid among the riders whose app is
/// open (so there is always exactly one, and it changes when they leave).
String? trainDriver(List<Rider> riders) {
  String? d;
  for (final r in riders) {
    if (r.fresh && (d == null || r.uid.compareTo(d) < 0)) d = r.uid;
  }
  return d;
}

/// The full speed in km per second: the whole line in [mins] minutes.
double trainSpeed(TrainRoute r, int mins) => r.km / (max(10, mins) * 60);

/// Where the train is now: the last saved place, plus how far it went since
/// (at most 20 seconds' worth, the same as the driver writes).
double trainKmNow({
  required double km,
  required int at,
  required double speed,
  required double ratio,
  required int now,
  required double total,
}) {
  final dt = (now - at).clamp(0, 20000) / 1000;
  return min(total, km + speed * ratio * dt);
}

/// The index of the last station passed (0 = the start).
int trainStopIndex(TrainRoute r, double km) {
  var i = 0;
  for (var k = 0; k < r.stops.length; k++) {
    if (km + 1e-6 >= r.stops[k].$2) i = k;
  }
  return i;
}

/// A free car (the smallest number nobody has), or null when full.
int? trainFreeCar(Object? members) {
  final used = <int>{
    if (members is Map)
      for (final v in members.values)
        if (v is Map) _n(v['car']),
  };
  for (var c = 0; c < trainMaxRiders; c++) {
    if (!used.contains(c)) return c;
  }
  return null;
}

/// One open train: the live copy, my own row, the driving and the points.
class TrainSession extends ChangeNotifier {
  TrainSession(this.tid, {Map? seed, this.clock}) : _seeded = seed != null {
    if (seed != null) _apply(seed);
  }

  final String tid;
  final bool _seeded;

  /// The time (tests); the server-corrected clock by default.
  final int Function()? clock;

  Map meta = {};
  Map members = {};
  Map? run;
  bool loaded = false, closed = false;

  /// Out of the study on purpose (the break button), or the app is away.
  bool paused = false, away = false;

  /// Seconds I studied on this train, and the points it gave.
  int studySecs = 0, points = 0;

  /// My minutes count now (not beside another timer: one_timer.dart).
  bool _counting = false;
  int _paid = 0, _loggedMins = 0, _lastStop = -1;
  bool _bonus = false;

  /// A station just reached (the page shows it for a moment).
  String? reached;
  int reachedAt = 0;

  LiveNode? _live;
  Timer? _beat, _drive, _tick;
  String _sentSt = '';

  int get now => clock?.call() ?? Points.instance.now();
  String get me => Auth.instance.uid ?? '';
  TrainRoute get route => trainRoute('${meta['r'] ?? ''}');
  int get mins => _n(meta['mins']) == 0 ? 45 : _n(meta['mins']);
  bool get started => meta['go'] != null;
  bool get isHost => meta['host'] == me && me.isNotEmpty;
  List<Rider> get riders => trainRiders(members, now);
  double get ratio => started && !arrived ? trainRatio(riders) : 0;
  double get speed => trainSpeed(route, mins);
  double get km => run == null
      ? 0
      : trainKmNow(
          km: _d(run!['km']),
          at: _n(run!['at']),
          speed: speed,
          ratio: ratio,
          now: now,
          total: route.km,
        );
  bool get arrived => run != null && _d(run!['km']) >= route.km - 1e-6;
  String get myState => !started
      ? 'w'
      : (paused || away)
      ? 'p'
      : 's';
  bool get onBoard => members[me] is Map;

  void start() {
    if (_seeded || _live != null) return;
    OneTimer.watch(this, 'train', () => _counting && !arrived, () {
      setPaused(true);
      _counting = false;
    });
    final n = _live = LiveNode('trains/$tid');
    n.addListener(() {
      if (!n.ready) return;
      final v = n.value;
      if (v is! Map) {
        if (loaded) _close();
        loaded = true;
        notifyListeners();
        return;
      }
      _apply(v);
    });
    _beat = Timer.periodic(const Duration(seconds: 15), (_) => _sendMe());
    _drive = Timer.periodic(const Duration(seconds: 5), (_) => _driveOn());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _second());
  }

  void _apply(Map v) {
    meta = v['meta'] is Map ? v['meta'] as Map : {};
    members = v['members'] is Map ? v['members'] as Map : {};
    run = v['run'] is Map ? v['run'] as Map : null;
    final first = !loaded;
    loaded = true;
    if (first) _lastStop = trainStopIndex(route, km);
    if (!_seeded && onBoard && _sentSt != myState) _sendMe();
    if (!_seeded && !onBoard && first) {
      // got off somewhere else (another phone): nothing to do here
    }
    notifyListeners();
  }

  void _close() {
    if (closed) return;
    closed = true;
    _settle();
    _stopTimers();
  }

  void _stopTimers() {
    _beat?.cancel();
    _drive?.cancel();
    _tick?.cancel();
  }

  /// My row: the state now, a heartbeat and my minutes.
  Future<void> _sendMe() async {
    if (_seeded || closed || !onBoard) return;
    _sentSt = myState;
    await Auth.instance.patchAs('trains/$tid/members/$me', {
      'st': myState,
      'at': {'.sv': 'timestamp'},
      'm': min(1000, studySecs ~/ 60),
    });
  }

  void setPaused(bool v) {
    if (paused == v) return;
    paused = v;
    notifyListeners();
    unawaited(_sendMe());
  }

  void setAway(bool v) {
    if (away == v) return;
    away = v;
    notifyListeners();
    unawaited(_sendMe());
  }

  /// The host sets the train off.
  Future<bool> go() async {
    if (!isHost || started) return false;
    final ok = await Auth.instance.patchAs('trains/$tid/meta', {
      'go': {'.sv': 'timestamp'},
    });
    if (ok) {
      await Auth.instance.putAs('trains/$tid/run', {
        'km': 0,
        'at': {'.sv': 'timestamp'},
        'by': me,
      });
      unawaited(_sendMe());
    }
    return ok;
  }

  Future<void> _driveOn() async {
    if (closed || !started || arrived || !onBoard) return;
    final rs = riders;
    if (trainDriver(rs) != me) return;
    final k = run == null ? 0.0 : km;
    await Auth.instance.putAs('trains/$tid/run', {
      'km': double.parse(k.toStringAsFixed(3)),
      'at': {'.sv': 'timestamp'},
      'by': me,
    });
  }

  /// One second of the clock, by hand (tests).
  @visibleForTesting
  void debugTick() => _second();

  void _second() {
    if (closed || !loaded) return;
    // never more than the trip's own length, however slow the train goes
    _counting = OneTimer.counts(
      'train',
      started && !arrived && onBoard && myState == 's' && studySecs < mins * 60,
      _counting,
    );
    if (_counting) {
      studySecs++;
    }
    _checkStops();
    notifyListeners();
  }

  /// A station passed: a moment on the screen and the points earned so far.
  void _checkStops() {
    if (!started) return;
    final i = trainStopIndex(route, km);
    if (_lastStop < 0) _lastStop = i;
    if (i <= _lastStop) return;
    _lastStop = i;
    reached = route.stops[i].$1;
    reachedAt = now;
    _settle(arrive: i == route.stops.length - 1);
  }

  /// Pays the points due (one per [trainBlock] minutes studied), and a bonus
  /// for arriving together; logs the minutes once.
  void _settle({bool arrive = false}) {
    var due = studySecs ~/ (trainBlock * 60) - _paid;
    if (arrive && !_bonus && myState == 's' && riders.length >= 2) {
      _bonus = true;
      due += 1;
    }
    if (due > 0) {
      _paid += due;
      points += due;
      if (!_seeded) unawaited(Points.instance.add(due));
    }
    final m = studySecs ~/ 60 - _loggedMins;
    if (m > 0 && !_seeded) {
      _loggedMins += m;
      unawaited(
        Points.instance.logActivity(
          kind: 'train',
          points: due > 0 ? due : 0,
          minutes: m,
          studySessions: arrive ? 1 : 0,
        ),
      );
    }
  }

  /// Gets off the train (the host alone on it ends it).
  Future<void> leave() async {
    _settle();
    _stopTimers();
    closed = true;
    if (_seeded) return;
    final others = riders.where((r) => r.uid != me).length;
    if (isHost && others == 0) {
      await Auth.instance.putAs('trains/$tid', null);
    } else {
      await Auth.instance.putAs('trains/$tid/members/$me', null);
    }
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    _stopTimers();
    _live?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------- lobby helpers

  /// Makes a train and puts me on it; its number, or null.
  static Future<String?> create(String route, int mins, String name) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return null;
    final rnd = Random();
    for (var i = 0; i < 4; i++) {
      final tid = '${100000 + rnd.nextInt(900000)}';
      final ok = await a.putAs('trains/$tid', {
        'meta': {
          'host': uid,
          'r': route,
          'mins': mins,
          'at': {'.sv': 'timestamp'},
        },
        'members': {
          uid: {
            'n': _cut(name),
            'car': 0,
            'st': 'w',
            'at': {'.sv': 'timestamp'},
            'm': 0,
          },
        },
      });
      if (ok) return tid;
    }
    return null;
  }

  /// Gets on a friend's train; null when on, or why not.
  static Future<String?> join(String tid, String name) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return 'سجّل دخولك أول';
    if (!RegExp(r'^[0-9]{6}$').hasMatch(tid)) return 'رقم القطار 6 أرقام';
    final Object? v;
    try {
      v = await a.getAs('trains/$tid');
    } catch (_) {
      return 'تأكد من النت وحاول مرة ثانية';
    }
    if (v is! Map || v['meta'] is! Map) return 'ما لكيت هذا القطار';
    final m = v['members'] is Map ? v['members'] as Map : {};
    if (m[uid] is Map) return null;
    final run = v['run'];
    final r = trainRoute('${(v['meta'] as Map)['r']}');
    if (run is Map && _d(run['km']) >= r.km) return 'هذا القطار وصل محطته';
    final car = trainFreeCar({
      for (final e in m.entries)
        if (e.value is Map &&
            Points.instance.now() - _n((e.value as Map)['at']) < trainGone)
          e.key: e.value,
    });
    if (car == null) return 'القطار مليان ($trainMaxRiders ركاب)';
    final ok = await a.putAs('trains/$tid/members/$uid', {
      'n': _cut(name),
      'car': car,
      'st': (v['meta'] as Map)['go'] != null ? 's' : 'w',
      'at': {'.sv': 'timestamp'},
      'm': 0,
    });
    return ok ? null : 'ما كدرت أركب، حاول مرة ثانية';
  }

  static String _cut(String s) {
    final t = s.trim().isEmpty ? 'طالب' : s.trim();
    return t.length > 40 ? t.substring(0, 40) : t;
  }
}
