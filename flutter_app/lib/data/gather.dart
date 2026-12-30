import 'dart:math' as math;

import 'auth.dart';
import 'points.dart';

// تجمع دراسي, the website's js/gather.js: a student makes a study gathering
// and gets a 6-digit number and a 6-digit secret code to give friends; a
// friend types both and walks into the same room, sitting as the character
// they chose. Inside: names over heads, a shared timer, chat that pops over
// the writer's head, reactions, and study minutes that turn into points.
//
// gather/{id}/meta {n, o, at}                     the room
//            /m/{uid} {n, c, s, at, k, st, mins}  a member (at = 0 when gone)
//            /ch/{key} {u, n, t, at}              chat
//            /rx/{key} {u, e, at}                 reactions (short-lived)
//            /tm {end, dur, by, run}              the shared timer
// gatherKey/{id}                                  the secret code
// gatherMine/{uid}/{id} {n, at}                   my gatherings

/// The characters (file names in the website's g3d/, Arabic names).
const gtChars = [
  ('Sendagaya_Shino', 'شينو'),
  ('Vivi', 'فيفي'),
  ('HairSample_Female', 'ميكا'),
  ('Sendagaya_Shibu', 'شيبو'),
  ('Victoria_Rubin', 'روبين'),
  ('Vita', 'فيتا'),
  ('HairSample_Male', 'ريو'),
  ('Sakurada_Fumiriya', 'فومي'),
];

/// The reactions' keys (drawn by gatherGlyph in widgets/glyphs.dart).
const gtRx = {'heart', 'fire', 'clap', 'book', 'tea', 'star'};
const gtSeatsN = 6, gtHeart = 25000, gtGone = 70000, gtCharKey = 'isp:gt:char';

final _rnd = math.Random();
String gtDigits(int n) => List.generate(n, (_) => _rnd.nextInt(10)).join();
String gtNewKey() =>
    DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
    List.generate(6, (_) => _rnd.nextInt(36).toRadixString(36)).join();

/// mm:ss of what is left.
String gtClock(int ms) {
  final s = math.max(0, (ms / 1000).round()), m = s ~/ 60;
  return '${'$m'.padLeft(2, '0')}:${'${s % 60}'.padLeft(2, '0')}';
}

/// "123456" as "123 456".
String gtSpaced(String s) => RegExp(r'^\d{6}$').hasMatch(s)
    ? '${s.substring(0, 3)} ${s.substring(3)}'
    : s;

/// Digits typed in Arabic or Latin, everything else dropped.
String gtNum(String v) => v
    .replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}')
    .replaceAll(RegExp('[^0-9]'), '');

String gtCharName(String id) =>
    gtChars.firstWhere((c) => c.$1 == id, orElse: () => gtChars.first).$2;

String gtShareText(String id, String k, String n) =>
    'تعال ادرس ويّاي بتجمع «$n» بتطبيق أكادمي السادس\n'
    'رقم التجمع: $id\n'
    'الرمز السري: $k\n'
    'افتح التطبيق ← المزيد ← تجمع دراسي ← ادخل برمز\n'
    'https://efcegxsax-glitch.github.io/Asiacell-Iraq-/akadmy/';

int _int(Object? v) => v is num ? v.toInt() : 0;

/// One person in the room as the room shows them.
typedef GtSeat = ({
  String uid,
  String name,
  String char,
  int seat,
  bool me,
  int mins,
});

/// Who counts as inside: me, and anyone with a heartbeat in the last 70 s.
List<String> gtPresent(Map members, String me, int now) => [
  for (final e in members.entries)
    if (e.key == me ||
        (e.value is Map && now - _int((e.value as Map)['at']) < gtGone))
      '${e.key}',
];

/// A seat no one present is using (mine if I already have one).
int gtMySeat(Map members, String me, int now) {
  final mine = members[me] is Map ? members[me] as Map : null;
  final taken = {
    for (final u in gtPresent(members, me, now))
      if (u != me && members[u] is Map) (members[u] as Map)['s'],
  };
  final s = mine?['s'];
  if (s is int && _int(mine?['at']) > 0 && !taken.contains(s)) return s;
  for (var i = 0; i < gtSeatsN; i++) {
    if (!taken.contains(i)) return i;
  }
  return 0;
}

/// Everyone inside with a seat each, me first (website _gtSeats).
List<GtSeat> gtSeats(Map members, String me, String myChar, int now) {
  final present = gtPresent(members, me, now)
    ..sort((a, b) => a == me ? -1 : (b == me ? 1 : 0));
  final used = <int>{}, out = <GtSeat>[];
  for (final u in present) {
    final m = members[u] is Map ? members[u] as Map : const {};
    var s = u == me ? gtMySeat(members, me, now) : m['s'];
    if (s is! int || used.contains(s)) {
      s = null;
      for (var i = 0; i < gtSeatsN; i++) {
        if (!used.contains(i)) {
          s = i;
          break;
        }
      }
      if (s == null) continue;
    }
    used.add(s as int);
    out.add((
      uid: u,
      name: '${m['n'] ?? 'طالب'}',
      char: u == me ? myChar : '${m['c'] ?? gtChars.first.$1}',
      seat: s,
      me: u == me,
      mins: _int(m['mins']),
    ));
  }
  return out;
}

/// The shared timer: running and not over yet.
bool gtTimerOn(Map? tm, int now) =>
    tm != null && tm['run'] == true && _int(tm['end']) > now;

/// What the wall clock says (website _gtClock).
(String, String) gtClockText(Map? tm, int now) {
  if (gtTimerOn(tm, now)) {
    return (gtClock(_int(tm!['end']) - now), 'تركيز سوية');
  }
  if (tm != null && tm['run'] == true && now - _int(tm['end']) < 8000) {
    return ('00:00', 'خلص الوكت!');
  }
  return ('--:--', 'اضغط زر المؤقت وشغّله');
}

/// The database side of a gathering.
class GtApi {
  static final _a = Auth.instance;

  /// My gatherings, newest first (12 at most).
  static Future<List<(String, String)>> mine() async {
    final v = await _a.getAs('gatherMine/${_a.uid}');
    if (v is! Map) return [];
    final ids = v.keys.map((k) => '$k').toList()
      ..sort(
        (x, y) =>
            _int((v[y] as Map?)?['at']).compareTo(_int((v[x] as Map?)?['at'])),
      );
    return [
      for (final id in ids.take(12)) (id, '${(v[id] as Map?)?['n'] ?? 'تجمع'}'),
    ];
  }

  /// Makes a gathering; (id, code) or null. Another number is tried when
  /// the first is taken.
  static Future<(String, String)?> create(
    String n,
    String name,
    String char,
  ) async {
    final uid = _a.uid!,
        k = gtDigits(6),
        now = DateTime.now().millisecondsSinceEpoch;
    for (var tries = 0; tries < 5; tries++) {
      final id = '${100000 + _rnd.nextInt(900000)}';
      final ok = await _a.patchAs('', {
        'gatherKey/$id': k,
        'gather/$id/meta': {'n': n, 'o': uid, 'at': now},
        'gather/$id/m/$uid': {'n': name, 'c': char, 's': 0, 'at': 0, 'k': k},
        'gatherMine/$uid/$id': {'n': n, 'at': now},
      });
      if (ok) return (id, k);
    }
    return null;
  }

  /// Joins with the number and code; false when they are wrong.
  static Future<bool> join(
    String id,
    String k,
    String name,
    String char,
  ) async {
    final uid = _a.uid!;
    final ok = await _a.putAs('gather/$id/m/$uid', {
      'n': name,
      'c': char,
      's': 0,
      'at': 0,
      'k': k,
    });
    if (!ok) return false;
    Object? meta;
    try {
      meta = await _a.getAs('gather/$id/meta');
    } catch (_) {}
    final n = meta is Map ? '${meta['n'] ?? 'تجمع'}' : 'تجمع';
    await _a.putAs('gatherMine/$uid/$id', {
      'n': n.length > 40 ? n.substring(0, 40) : n,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    return true;
  }

  static Future<void> forget(String id) =>
      _a.putAs('gatherMine/${_a.uid}/$id', null);

  /// The room's state: meta, members, timer, the last messages and reactions.
  static Future<({Object? meta, Object? m, Object? tm, Object? ch, Object? rx})>
  poll(String id) async {
    Map<String, String> last(int n) => {
      'orderBy': r'"$key"',
      'limitToLast': '$n',
    };
    final r = await Future.wait([
      _a.getAs('gather/$id/meta'),
      _a.getAs('gather/$id/m'),
      _a.getAs('gather/$id/tm'),
      _a.getAs('gather/$id/ch', query: last(3)),
      _a.getAs('gather/$id/rx', query: last(6)),
    ]);
    return (meta: r[0], m: r[1], tm: r[2], ch: r[3], rx: r[4]);
  }

  /// I am here: my seat and a heartbeat (at = 0 when I leave).
  static Future<void> beat(
    String id,
    String name,
    String char,
    int seat, {
    bool gone = false,
  }) => _a.patchAs('gather/$id/m/${_a.uid}', {
    'at': gone ? 0 : {'.sv': 'timestamp'},
    'n': name,
    'c': char,
    's': seat,
    'st': 's',
  });

  static Future<bool> send(String id, String name, String t) =>
      _a.putAs('gather/$id/ch/${gtNewKey()}', {
        'u': _a.uid,
        'n': name,
        't': t,
        'at': DateTime.now().millisecondsSinceEpoch,
      });

  static Future<void> react(String id, String e) async {
    final path = 'gather/$id/rx/${gtNewKey()}';
    if (await _a.putAs(path, {
      'u': _a.uid,
      'e': e,
      'at': DateTime.now().millisecondsSinceEpoch,
    })) {
      Future.delayed(const Duration(seconds: 12), () => _a.putAs(path, null));
    }
  }

  /// Starts the shared timer for [min] minutes, or stops it (0).
  static Future<bool> timer(String id, String name, int min, Map? tm) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final v = min > 0
        ? {
            'end': now + min * 60000,
            'dur': min * 60000,
            'by': _a.uid,
            'run': true,
          }
        : {
            'end': now,
            'dur': tm?['dur'] is num ? tm!['dur'] : 1500000,
            'by': _a.uid,
            'run': false,
          };
    if (!await _a.putAs('gather/$id/tm', v)) return false;
    await send(
      id,
      name,
      min > 0 ? 'شغّلت المؤقت $min دقيقة، يلا نركز' : 'وقّفت المؤقت',
    );
    return true;
  }

  /// Study minutes inside a running timer become points (website _gtPay).
  static Future<int> pay(String id, int minutes, int mins0) async {
    final p = Points.instance;
    final got = await p.session(minutes), cm = got.paid;
    if (cm <= 0 && got.time <= 0) return 0;
    // the time first: the points may have to wait for their turn
    await p.logActivity(
      kind: 'gather',
      points: cm,
      studySessions: 1,
      minutes: got.time,
    );
    if (cm > 0) await p.add(cm);
    await _a.patchAs('gather/$id/m/${_a.uid}', {
      'mins': math.min(1440, mins0 + got.time),
    });
    return cm;
  }
}
