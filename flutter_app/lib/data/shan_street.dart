import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'live.dart';
import 'points.dart';
import 'shan.dart';

/// شارع الشناشيل: friends build their houses side by side in one street.
/// Everyone sees the others' houses, how far they are, and who is building
/// right now (the scaffold works on their house, live).
///
/// shanStreets/{sid} (sid: 6 digits)
///   meta    = {host, name, at}
///   members = {uid: {n: name, all: bricks ever, on: building now, at}}
/// Each person writes only their own row; the host may remove a row. My
/// street's number is kept on the phone and at users/{uid}/shanStreet.

const shanStreetMax = 8;

/// A row older than this means the person is no longer building (the app
/// closed without saying so).
const shanStale = 3 * 60000;
const shanStreetKey = 'shan_street';

/// The least time between two "started building" notifications of mine.
const shanPushGap = 30 * 60000;

/// One person in the street.
class ShanMate {
  final String uid, name;
  final int all, at;
  final bool on;

  /// The week of [wb] (shanWeek) and the bricks laid in it.
  final int w, wb;
  const ShanMate({
    required this.uid,
    required this.name,
    required this.all,
    required this.on,
    required this.at,
    this.w = 0,
    this.wb = 0,
  });

  /// Bricks laid in the week of [now].
  int weekAt(int now) => w == shanWeek(now) ? wb : 0;

  /// Building right now: said so, and heard from lately.
  bool workingAt(int now) => on && now - at < shanStale;
  int get house => all ~/ shanHouse;
  double get progress => (all % shanHouse) / shanHouse;
  String get short => name.split(RegExp(r'\s+')).first;
}

int _n(Object? v) => v is num ? v.toInt() : 0;

/// The people of a street, the most bricks first.
List<ShanMate> shanMates(Map members) {
  final out = <ShanMate>[];
  for (final e in members.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final n = '${v['n'] ?? ''}'.trim();
    out.add(
      ShanMate(
        uid: '${e.key}',
        name: n.isEmpty ? 'طالب' : n,
        all: _n(v['all']).clamp(0, 1000000),
        on: v['on'] == true,
        at: _n(v['at']),
        w: _n(v['w']),
        wb: _n(v['wb']).clamp(0, 100000),
      ),
    );
  }
  out.sort((a, b) => b.all != a.all ? b.all - a.all : a.uid.compareTo(b.uid));
  return out;
}

/// This week's ranking: the most bricks this week first (ties: the most
/// bricks ever).
List<ShanMate> shanWeekRank(List<ShanMate> mates, int now) =>
    [...mates]..sort((a, b) {
      final d = b.weekAt(now) - a.weekAt(now);
      return d != 0 ? d : b.all - a.all;
    });

/// The neighbours to draw around my house: those building now first, then
/// the most bricks; at most [max].
List<ShanNeighbor> shanNeighbors(
  List<ShanMate> mates,
  String me,
  int now, {
  int max = 4,
}) {
  final others = mates.where((m) => m.uid != me).toList()
    ..sort((a, b) {
      final w = (b.workingAt(now) ? 1 : 0) - (a.workingAt(now) ? 1 : 0);
      return w != 0 ? w : b.all - a.all;
    });
  return [
    for (final m in others.take(max))
      (name: m.short, all: m.all, working: m.workingAt(now)),
  ];
}

class ShanStreet extends ChangeNotifier {
  ShanStreet(this.sid, {Map? seed, this.clock, this.meUid})
    : _seeded = seed != null {
    if (seed != null) _apply(seed);
  }

  final String sid;
  final bool _seeded;

  /// Who I am (tests); the signed-in student by default.
  final String? meUid;
  final int Function()? clock;

  Map meta = {};
  Map members = {};
  bool loaded = false;

  /// The street is gone (everyone left, or the host ended it).
  bool gone = false;

  /// The rows sent (tests read them).
  final sent = <Map<String, Object?>>[];

  LiveNode? _live;

  int get now => clock?.call() ?? Points.instance.now();
  String get me => meUid ?? Auth.instance.uid ?? '';
  String get name => '${meta['name'] ?? 'شارعنا'}';
  bool get isHost => meta['host'] == me && me.isNotEmpty;
  bool get inside => members[me] is Map;
  List<ShanMate> get mates => shanMates(members);
  int get working => mates.where((m) => m.workingAt(now)).length;
  List<ShanNeighbor> get neighbors => shanNeighbors(mates, me, now);

  void start() {
    if (_seeded || _live != null) return;
    final n = _live = LiveNode('shanStreets/$sid');
    n.addListener(() {
      if (!n.ready) return;
      final v = n.value;
      if (v is! Map || v['meta'] is! Map) {
        gone = true;
        loaded = true;
        notifyListeners();
        return;
      }
      _apply(v);
    });
  }

  void _apply(Map v) {
    meta = v['meta'] is Map ? v['meta'] as Map : {};
    members = v['members'] is Map
        ? Map<Object?, Object?>.from(v['members'] as Map)
        : {};
    loaded = true;
    notifyListeners();
  }

  /// My row: my bricks and whether I am building now.
  Future<void> beat({
    required int all,
    required bool on,
    int week = 0,
    int weekBricks = 0,
  }) async {
    final wasOn = members[me] is Map && (members[me] as Map)['on'] == true;
    final row = <String, Object?>{
      'all': all.clamp(0, 1000000),
      'on': on,
      'at': _seeded ? now : {'.sv': 'timestamp'},
    };
    final wk = {'w': week, 'wb': weekBricks.clamp(0, 100000)};
    sent.add({...row, ...wk});
    if (_seeded) {
      final m = members[me];
      if (m is Map) members[me] = {...m, ...row, ...wk};
      notifyListeners();
      return;
    }
    if (!inside) return;
    final a = Auth.instance;
    if (!await a.patchAs('shanStreets/$sid/members/$me', row)) return;
    // the week on its own write: a database without these fields yet
    // refuses only this one
    if (week > 0) unawaited(a.patchAs('shanStreets/$sid/members/$me', wk));
    if (on && !wasOn) unawaited(_tellStreet());
  }

  /// Started building: a notification to the others in the street (the
  /// server checks I really build now; at most once in [shanPushGap]).
  Future<void> _tellStreet() async {
    if (mates.length < 2) return;
    final p = await SharedPreferences.getInstance();
    final last = p.getInt('shan_push_at') ?? 0;
    final t = DateTime.now().millisecondsSinceEpoch;
    if (t - last < shanPushGap) return;
    await p.setInt('shan_push_at', t);
    await Auth.instance.notifyPush('shan', sid, 0);
  }

  /// The host takes someone out of the street.
  Future<void> remove(String uid) async {
    if (!isHost || uid == me) return;
    if (_seeded) {
      members.remove(uid);
      notifyListeners();
      return;
    }
    await Auth.instance.putAs('shanStreets/$sid/members/$uid', null);
  }

  /// Leaves the street (the last one out takes it away).
  Future<void> leave() async {
    final alone = mates.every((m) => m.uid == me);
    _live?.close();
    if (!_seeded) {
      final a = Auth.instance;
      await a.putAs('shanStreets/$sid/members/$me', null);
      if (alone) await a.putAs('shanStreets/$sid', null);
    }
    await remember(null);
  }

  @override
  void dispose() {
    _live?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- lobby

  /// My street's number, from the phone or the account.
  static Future<String?> mine() async {
    final p = await SharedPreferences.getInstance();
    final local = p.getString(shanStreetKey);
    if (local != null && local.isNotEmpty) return local;
    final a = Auth.instance;
    if (!a.signedIn) return null;
    try {
      final v = await a.getAs('users/${a.uid}/shanStreet');
      if (v is String && RegExp(r'^[0-9]{6}$').hasMatch(v)) {
        await p.setString(shanStreetKey, v);
        return v;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> remember(String? sid) async {
    final p = await SharedPreferences.getInstance();
    sid == null
        ? await p.remove(shanStreetKey)
        : await p.setString(shanStreetKey, sid);
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        await a.putAs('users/${a.uid}/shanStreet', sid);
      } catch (_) {}
    }
  }

  /// Makes a street with me in it; its number, or null.
  static Future<String?> create(String street, String name, int all) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return null;
    final rnd = Random();
    for (var i = 0; i < 4; i++) {
      final sid = '${100000 + rnd.nextInt(900000)}';
      final ok = await a.putAs('shanStreets/$sid', {
        'meta': {
          'host': uid,
          'name': _cut(street, 30, 'شارعنا'),
          'at': {'.sv': 'timestamp'},
        },
        'members': {
          uid: {
            'n': _cut(name, 40, 'طالب'),
            'all': all.clamp(0, 1000000),
            'on': false,
            'at': {'.sv': 'timestamp'},
          },
        },
      });
      if (ok) {
        await remember(sid);
        return sid;
      }
    }
    return null;
  }

  /// Moves into a friend's street; null when in, or why not.
  static Future<String?> join(String sid, String name, int all) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return 'سجّل دخولك أول';
    if (!RegExp(r'^[0-9]{6}$').hasMatch(sid)) return 'رقم الشارع 6 أرقام';
    final Object? v;
    try {
      v = await a.getAs('shanStreets/$sid');
    } catch (_) {
      return 'تأكد من النت وحاول مرة ثانية';
    }
    if (v is! Map || v['meta'] is! Map) return 'ما لكيت هذا الشارع';
    final m = v['members'] is Map ? v['members'] as Map : {};
    if (m[uid] is! Map) {
      if (m.length >= shanStreetMax) {
        return 'الشارع مليان ($shanStreetMax بيوت)';
      }
      final ok = await a.putAs('shanStreets/$sid/members/$uid', {
        'n': _cut(name, 40, 'طالب'),
        'all': all.clamp(0, 1000000),
        'on': false,
        'at': {'.sv': 'timestamp'},
      });
      if (!ok) return 'ما كدرت أدخل، حاول مرة ثانية';
    }
    await remember(sid);
    return null;
  }

  static String _cut(String s, int max, String empty) {
    final t = s.trim().isEmpty ? empty : s.trim();
    return t.length > max ? t.substring(0, max) : t;
  }
}
