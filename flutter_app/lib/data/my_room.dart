import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'one_timer.dart';
import 'points.dart';
import 'study_block.dart';

/// غرفتي: a quiet study room that follows the real hour: rain on the window,
/// the city outside, the desk lamp, a glass of tea and a cat asleep while you
/// study (it wakes and looks at you when you stop). The more you study, the
/// more the room fills: a plant, the cat, shelves of books, little lights…
///
/// The timer just counts (no checks): pause any time; leaving or closing
/// the app keeps it counting, until the session's end (25, 50 or 90
/// minutes, see study_block.dart): then only «كمّل» starts the next one.
/// One sitting counts at most [roomMaxMins].
///
/// Points: one for every [roomBlock] minutes (at most [roomDayCap] a day),
/// and [roomItemBonus] for every new thing in the room.
///
/// The minutes are kept on the phone and on the account
/// (users/{uid}/room = {mins, at}); the larger wins.

const roomBlock = 10, roomMaxMins = 240, roomDayCap = 40, roomItemBonus = 5;
const roomRunKey = 'room_run', roomKey = 'room_mins', roomDayKey = 'room_day';
const roomPrefKey = 'room_pref';
const roomWeathers = ['clear', 'rain', 'storm'];
const roomTimes = ['auto', 'day', 'dusk', 'night'];

/// One thing of the room: its key, name, a picture, and the study minutes
/// (all sessions together) that bring it.
typedef RoomItem = ({String id, String name, IconData icon, int at});

const roomItems = <RoomItem>[
  (id: 'desk', name: 'المكتب والضوّاية', icon: Icons.desk_rounded, at: 0),
  (
    id: 'tea',
    name: 'استكان چاي',
    icon: Icons.emoji_food_beverage_rounded,
    at: 30,
  ),
  (id: 'plant', name: 'نبتة صغيرة', icon: Icons.local_florist_rounded, at: 60),
  (id: 'cat', name: 'البزونة', icon: Icons.pets_rounded, at: 120),
  (id: 'shelf', name: 'رف الكتب', icon: Icons.menu_book_rounded, at: 180),
  (
    id: 'lights',
    name: 'أضواء صغيرة',
    icon: Icons.auto_awesome_rounded,
    at: 300,
  ),
  (id: 'rug', name: 'الزولية', icon: Icons.texture_rounded, at: 420),
  (id: 'frame', name: 'صورة بغداد', icon: Icons.image_rounded, at: 600),
  (id: 'radio', name: 'راديو قديم', icon: Icons.radio_rounded, at: 780),
  (id: 'tree', name: 'نبتة كبيرة', icon: Icons.park_rounded, at: 1020),
  (id: 'globe', name: 'كرة أرضية', icon: Icons.public_rounded, at: 1320),
  (id: 'scope', name: 'تلسكوب', icon: Icons.nights_stay_rounded, at: 1680),
];

/// The items a student with [mins] minutes has.
Set<String> roomHas(int mins) => {
  for (final i in roomItems)
    if (mins >= i.at) i.id,
};

/// The next item to come, or null when the room is full.
RoomItem? roomNext(int mins) {
  for (final i in roomItems) {
    if (mins < i.at) return i;
  }
  return null;
}

String roomClock(int ms) {
  final s = ms ~/ 1000;
  String p(int n) => n.toString().padLeft(2, '0');
  return '\u2066${p(s ~/ 3600)}:${p(s % 3600 ~/ 60)}:${p(s % 60)}\u2069';
}

/// "3 ساعات و20 دقيقة", "45 دقيقة".
String roomSpan(int mins) {
  final h = mins ~/ 60, m = mins % 60;
  final hs = h == 1
      ? 'ساعة'
      : h == 2
      ? 'ساعتين'
      : '$h ساعات';
  if (h == 0) return '$m دقيقة';
  return m == 0 ? hs : '$hs و$m دقيقة';
}

num _n(Object? v) => v is num ? v : 0;

/// A session: [acc] counted ms before [runAt] (null when paused);
/// [base] the minutes before it; [paid] blocks already paid.
class RoomRun with BlockRun {
  @override
  int get maxMins => roomMaxMins;
  final int start, base;
  int acc;
  int? runAt;
  int paid, got;
  RoomRun({
    required this.start,
    required this.base,
    this.acc = 0,
    this.runAt,
    this.paid = 0,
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
    'paid': paid,
    'got': got,
  };

  static RoomRun? fromJson(Object? j) {
    if (j is! Map || j['start'] is! num) return null;
    return RoomRun(
      start: _n(j['start']).toInt(),
      base: _n(j['base']).toInt(),
      acc: _n(j['acc']).toInt(),
      runAt: j['runAt'] is num ? (j['runAt'] as num).toInt() : null,
      paid: _n(j['paid']).toInt(),
      got: _n(j['got']).toInt(),
    )..readBlock(j);
  }
}

class RoomTimer extends ChangeNotifier {
  final int Function()? clock;

  /// Off in tests: no account reads or writes.
  final bool sync;
  RoomTimer({this.clock, this.sync = true}) {
    if (sync) OneTimer.watch(this, 'room', () => running, finish);
  }

  int get now => clock?.call() ?? Points.instance.now();

  /// Every minute studied here, before this session.
  int saved = 0;
  RoomRun? run;
  String day = '';
  int dayPts = 0;

  /// The weather the student chose ('clear', 'rain', 'storm'), the time of
  /// the sky ('auto': the real hour; 'day', 'dusk', 'night') and the sound.
  String weather = 'rain', time = 'auto';
  bool sound = true;

  /// The room's lights: the desk lamp ('auto', 'on', 'off'), the ceiling
  /// light, the little lights, how strong (.4 .. 1.4) and warm or white.
  String lamp = 'auto';
  bool ceiling = false, fairy = true, warm = true;
  double glow = 1;

  /// My look in the big room ([RoomLook]'s code; empty: not chosen yet).
  String look = '';

  bool get rain => weather != 'clear';

  /// The hour of the sky for [time] (null: the real hour).
  double? get skyHour => switch (time) {
    'day' => 12.5,
    'dusk' => 18.3,
    'night' => 22.5,
    _ => null,
  };

  /// A new item just came (to show once).
  RoomItem? arrived;

  /// The last session's result, to show once.
  ({int mins, int pts, List<RoomItem> items})? last;

  Timer? _tick;

  int get elapsed => run?.elapsed(now) ?? 0;

  /// All the minutes, this session's included.
  int get mins => saved + elapsed ~/ 60000;
  bool get full => elapsed >= roomMaxMins * 60000;

  /// This session is over: counted, and «كمّل» starts the next.
  bool get ended => run?.blockDone(elapsed) == true;
  bool get running => run?.running == true && !full && !ended;
  Set<String> get has => roomHas(mins);
  RoomItem? get next => roomNext(mins);

  /// 0..1 toward the next item.
  double get toNext {
    final n = next;
    if (n == null) return 1;
    final i = roomItems.indexOf(n);
    final from = roomItems[i - 1].at;
    return ((mins - from) / (n.at - from)).clamp(0.0, 1.0);
  }

  String get _today => dayKey(DateTime.fromMillisecondsSinceEpoch(now));

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    saved = p.getInt(roomKey) ?? 0;
    try {
      run = RoomRun.fromJson(jsonDecode(p.getString(roomRunKey) ?? 'null'));
    } catch (_) {
      run = null;
    }
    try {
      final d = jsonDecode(p.getString(roomDayKey) ?? 'null');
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
      final f = jsonDecode(p.getString(roomPrefKey) ?? 'null');
      if (f is Map) {
        final w = f['w'];
        weather = w is String && roomWeathers.contains(w)
            ? w
            : (f['rain'] == false ? 'clear' : 'rain');
        final tm = f['time'];
        if (tm is String && roomTimes.contains(tm)) time = tm;
        sound = f['sound'] != false;
        final l = f['lamp'];
        if (l is String && const ['auto', 'on', 'off'].contains(l)) lamp = l;
        ceiling = f['ceil'] == true;
        fairy = f['fairy'] != false;
        warm = f['warm'] != false;
        final g = f['glow'];
        if (g is num) glow = g.toDouble().clamp(.4, 1.4);
        final k = f['look'];
        if (k is String && k.length <= 12) look = k;
      }
    } catch (_) {}
    await BlockLen.load();
    if (run != null) {
      _settle();
      _alarm();
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    }
    notifyListeners();
    unawaited(_pull());
  }

  /// The account's minutes, if they are ahead (another phone, a reinstall).
  Future<void> _pull() async {
    final a = Auth.instance;
    if (!sync || !a.signedIn) return;
    try {
      final v = await a.getAs('users/${a.uid}/room');
      final n = v is Map ? _n(v['mins']).toInt() : 0;
      if (n > saved && n < 10000000) {
        saved = n;
        await _save();
        notifyListeners();
      } else if (n < saved) {
        unawaited(_push());
      }
    } catch (_) {}
  }

  Future<void> _push() async {
    final a = Auth.instance;
    if (!sync || !a.signedIn) return;
    try {
      await a.putAs('users/${a.uid}/room', {'mins': mins, 'at': now});
    } catch (_) {}
  }

  /// Starts a session of [minutes] (25, 50 or 90; the last chosen if
  /// none is given).
  Future<void> start({int? minutes}) async {
    if (run != null || !OneTimer.ok(_kind)) return;
    final t = now;
    final m = minutes ?? BlockLen.last;
    run = RoomRun(start: t, base: saved, runAt: t)..blockStart(m);
    unawaited(BlockLen.pick(m));
    unawaited(BlockAlarm.drop(_kind));
    last = null;
    arrived = null;
    _alarm();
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

  Future<void> resume() async {
    final r = run;
    if (r == null || r.running || ended || !OneTimer.ok(_kind)) return;
    r.runAt = now;
    _alarm();
    await _save();
    notifyListeners();
  }

  static const _kind = 'room';

  /// The next session, after this one ended ([ago]: «كمّل» was pressed on
  /// the notification that long ago).
  Future<void> more({int ago = 0}) async {
    final r = run;
    if (r == null || !ended || !OneTimer.ok(_kind)) return;
    final t = now;
    final e = r.elapsed(t);
    // the minute it ended: nothing between counts
    final endAt = r.runAt == null ? t : r.runAt! + (e - r.acc);
    r.acc = e;
    r.runAt = math.max(endAt, t - ago);
    r.nextBlock();
    _alarm();
    await _save();
    notifyListeners();
  }

  /// The notification at this session's end (none while paused or over).
  void _alarm() {
    final r = run;
    if (r == null || !r.running || ended || r.goal >= roomMaxMins) {
      unawaited(BlockAlarm.clear(_kind));
      return;
    }
    unawaited(
      BlockAlarm.set(
        _kind,
        r.capMs - r.elapsed(now),
        title: 'غرفتي',
        mins: r.goal,
      ),
    );
  }

  int _looked = 0;

  /// «كمّل» pressed on the notification.
  Future<void> _takeMore() async {
    final ago = await BlockAlarm.take(_kind);
    if (ago != null && ended) await more(ago: ago);
  }

  Future<void> finish() async {
    final r = run;
    if (r == null) return;
    r.acc = r.elapsed(now);
    r.runAt = null;
    final before = roomHas(saved);
    _settle(end: true);
    final m = r.acc ~/ 60000;
    saved += m;
    last = (
      mins: m,
      pts: r.got,
      items: [
        for (final i in roomItems)
          if (!before.contains(i.id) && saved >= i.at) i,
      ],
    );
    run = null;
    _tick?.cancel();
    _tick = null;
    unawaited(BlockAlarm.clear(_kind));
    unawaited(BlockAlarm.drop(_kind));
    await _save();
    unawaited(_push());
    notifyListeners();
  }

  /// Pays the blocks that came due and the new items, and logs the minutes.
  void _settle({bool end = false}) {
    final r = run;
    if (r == null) return;
    if (day != _today) {
      day = _today;
      dayPts = 0;
    }
    final e = r.elapsed(now);
    final due = e ~/ (roomBlock * 60000) - r.paid;
    var pay = 0;
    if (due > 0) {
      final had = roomHas(saved + r.paid * roomBlock);
      r.paid += due;
      final got = roomHas(saved + r.paid * roomBlock).difference(had);
      pay = math.min(due, math.max(0, roomDayCap - dayPts));
      dayPts += pay;
      pay += got.length * roomItemBonus;
      if (got.isNotEmpty) {
        arrived = roomItems.lastWhere((i) => got.contains(i.id));
      }
    }
    if (pay > 0) {
      r.got += pay;
      unawaited(Points.instance.add(pay));
    }
    final m = due > 0 ? due * roomBlock : 0;
    final int rest = end ? e ~/ 60000 - r.paid * roomBlock : 0;
    final total = m + math.max(0, rest).toInt();
    if (total > 0 || pay > 0 || end) {
      unawaited(
        Points.instance.logActivity(
          kind: 'room',
          points: pay,
          minutes: total,
          studySessions: end && e >= 60000 ? 1 : 0,
        ),
      );
    }
  }

  void _onTick() {
    final r = run;
    if (r == null) return;
    if (r.elapsed(now) ~/ (roomBlock * 60000) != r.paid) {
      _settle();
      unawaited(_save());
    }
    if (ended && ++_looked % 5 == 1) unawaited(_takeMore());
    notifyListeners();
  }

  /// For tests: one tick of the timer.
  void debugTick() => _onTick();

  /// For tests: looks for a «كمّل» pressed on the notification.
  Future<void> debugTakeMore() => _takeMore();

  void resumed() {
    if (run == null) return;
    _onTick();
    if (ended) unawaited(_takeMore());
  }

  /// Seen the new item.
  void seen() => arrived = null;

  Future<void> setRain(bool v) => setWeather(v ? 'rain' : 'clear');

  Future<void> setWeather(String v) async {
    if (!roomWeathers.contains(v)) return;
    weather = v;
    notifyListeners();
    await _save();
  }

  Future<void> setTime(String v) async {
    if (!roomTimes.contains(v)) return;
    time = v;
    notifyListeners();
    await _save();
  }

  /// Changes the lights (only what is given).
  Future<void> setLights({
    String? lamp,
    bool? ceiling,
    bool? fairy,
    bool? warm,
    double? glow,
  }) async {
    if (lamp != null) this.lamp = lamp;
    if (ceiling != null) this.ceiling = ceiling;
    if (fairy != null) this.fairy = fairy;
    if (warm != null) this.warm = warm;
    if (glow != null) this.glow = glow.clamp(.4, 1.4);
    notifyListeners();
    await _save();
  }

  Future<void> setLook(String v) async {
    look = v;
    notifyListeners();
    await _save();
  }

  Future<void> setSound(bool v) async {
    sound = v;
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(roomKey, saved);
    final r = run;
    r == null
        ? await p.remove(roomRunKey)
        : await p.setString(roomRunKey, jsonEncode(r.toJson()));
    await p.setString(roomDayKey, jsonEncode({'d': day, 'pts': dayPts}));
    await p.setString(
      roomPrefKey,
      jsonEncode({
        'w': weather,
        'rain': rain,
        'time': time,
        'sound': sound,
        'lamp': lamp,
        'ceil': ceiling,
        'fairy': fairy,
        'warm': warm,
        'glow': glow,
        'look': look,
      }),
    );
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    _tick?.cancel();
    super.dispose();
  }
}
