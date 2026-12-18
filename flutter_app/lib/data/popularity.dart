import 'dart:math';

import 'auth.dart';
import 'rtdb.dart';

/// الشعبية: every day (Baghdad time) a student has [daily] free roses to
/// give to other students; each rose raises the receiver's popularity by one.
/// The database rules hold the same limits, so a changed app can't cheat:
///   popGive/{me}    = {d: the day's number, n: roses given that day, t: last receiver}
///   popScore/{uid}  = {s: popularity}               (public)
///   popLog/{uid}/k  = {f: giver, at: time}           (read by the receiver)
class Popularity {
  Popularity._();
  static final instance = Popularity._();

  static const daily = 5;

  /// The day's number in Baghdad (UTC+3), as the rules count it.
  static int today([DateTime? at]) =>
      ((at ?? DateTime.now()).millisecondsSinceEpoch + 10800000) ~/ 86400000;

  /// When today's roses end (Baghdad midnight).
  static DateTime nextDay([DateTime? at]) =>
      DateTime.fromMillisecondsSinceEpoch(
        (today(at) + 1) * 86400000 - 10800000,
      );

  /// Roses left today from a popGive record.
  static int leftFrom(Object? give, [DateTime? at]) {
    if (give is! Map) return daily;
    final d = give['d'], n = give['n'];
    if (d is! num || n is! num || d.toInt() != today(at)) return daily;
    return max(0, daily - n.toInt());
  }

  /// Everyone's popularity: uid -> score.
  Future<Map<String, int>> scores() async {
    final d = await Rtdb.instance.get('popScore');
    final out = <String, int>{};
    if (d is Map) {
      d.forEach((k, v) {
        final s = v is Map ? v['s'] : null;
        if (s is num && s > 0) out['$k'] = s.toInt();
      });
    }
    return out;
  }

  /// My own record for today (null when signed out or unread).
  Future<Map?> mine() async {
    final a = Auth.instance;
    if (!a.signedIn) return null;
    try {
      final v = await a.getAs('popGive/${a.uid}');
      return v is Map ? v : {};
    } catch (_) {
      return null;
    }
  }

  /// Who gave me roses lately, newest first: (uid, time).
  Future<List<({String uid, int at})>> givers() async {
    final a = Auth.instance;
    if (!a.signedIn) return const [];
    try {
      final v = await a.getAs(
        'popLog/${a.uid}',
        query: {'orderBy': '"at"', 'limitToLast': '30'},
      );
      if (v is! Map) return const [];
      final list = <({String uid, int at})>[];
      v.forEach((_, x) {
        if (x is Map && x['f'] is String) {
          list.add((
            uid: x['f'] as String,
            at: x['at'] is num ? (x['at'] as num).toInt() : 0,
          ));
        }
      });
      list.sort((a, b) => b.at.compareTo(a.at));
      return list;
    } catch (_) {
      return const [];
    }
  }

  static String _key() {
    final r = Random();
    const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
        List.generate(6, (_) => c[r.nextInt(c.length)]).join();
  }

  /// Gives one rose to [to]. Returns the receiver's new score and my record,
  /// or an error to show.
  Future<({String? error, int score, Map give})> give(String to) async {
    final a = Auth.instance;
    final me = a.uid;
    if (!a.signedIn || me == null) {
      return (error: 'سجّل دخولك حتى تدز ورد', score: 0, give: const {});
    }
    if (to == me) {
      return (error: 'ما تكدر تدز ورد لنفسك 😄', score: 0, give: const {});
    }
    // two tries: someone else may give the same student a rose at the same moment
    for (var i = 0; i < 3; i++) {
      Map g;
      Object? cur;
      try {
        final r = await Future.wait([
          a.getAs('popGive/$me'),
          Rtdb.instance.get('popScore/$to/s'),
        ]);
        g = r[0] is Map ? r[0] as Map : {};
        cur = r[1];
      } catch (_) {
        return (error: 'تأكد من النت وجرب مرة ثانية', score: 0, give: const {});
      }
      final day = today();
      final sameDay = g['d'] is num && (g['d'] as num).toInt() == day;
      final n = sameDay && g['n'] is num ? (g['n'] as num).toInt() : 0;
      if (n >= daily) {
        return (
          error: 'خلصت ورودك اليوم 🌹 ترجع تتجدد باچر',
          score: 0,
          give: g,
        );
      }
      final s = (cur is num ? cur.toInt() : 0) + 1;
      final next = {'d': day, 'n': n + 1, 't': to};
      final code = await a.patchCode('', {
        'popGive/$me': next,
        'popScore/$to/s': s,
        'popLog/$to/${_key()}': {
          'f': me,
          'at': {'.sv': 'timestamp'},
        },
      });
      if (code == 200) return (error: null, score: s, give: next);
      if (code == 0) {
        return (error: 'تأكد من النت وجرب مرة ثانية', score: 0, give: g);
      }
      // refused: most likely the score moved meanwhile; read again
    }
    return (error: 'ما وصلت الوردة، جرب مرة ثانية', score: 0, give: const {});
  }
}
