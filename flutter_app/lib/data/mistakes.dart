import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'points.dart';

// دفتر الغلطات, the website's js/mistakes.js and app._mkAdd: questions the
// student got wrong come back after 1, 3 and 7 days, and leave the notebook
// once answered right three times in a row. The list is kept on the phone
// (isp_mistakes_<uid>) in the website's own shape:
// {id, at, due, ok, miss, src: quiz|duel|photo, s, q, ans?, ch?, a?, why?,
//  pick?, img?, n?, last?, done?}. Photos are kept on the phone too.

const mkSteps = [1, 3, 7];
const mkPtsRight = 2, mkPtsDone = 5, mkPtsDayCap = 20;
const mkLetters = ['أ', 'ب', 'ج', 'د', 'هـ'];

/// Midnight, [days] from today, in milliseconds (website: _mkDay).
int mkDay(int days, [DateTime? now]) {
  final d = now ?? DateTime.now();
  return DateTime(d.year, d.month, d.day + days).millisecondsSinceEpoch;
}

bool mkIsChoice(Map x) => x['ch'] is List && x['a'] is int;

/// "due today", "tomorrow" or "in N days" (and whether it is due now).
(String, bool) mkWhen(Map x, [DateTime? now]) {
  final due = x['due'] is num ? (x['due'] as num).toInt() : 0;
  final d = ((due - mkDay(0, now)) / 86400000).floor();
  return d <= 0
      ? ('مستحق اليوم', true)
      : d == 1
      ? ('باجر', false)
      : ('بعد $d أيام', false);
}

/// One answer (website: _mkGrade). Changes [x]; returns the days until it
/// comes back and whether it left the notebook.
({int days, bool done}) mkGrade(Map x, bool right, {int? pick, DateTime? now}) {
  final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
  x['n'] = (x['n'] is num ? (x['n'] as num).toInt() : 0) + 1;
  x['last'] = t;
  var days = 1, done = false;
  if (right) {
    final ok = (x['ok'] is num ? (x['ok'] as num).toInt() : 0) + 1;
    x['ok'] = ok;
    if (ok >= 3) {
      x['done'] = t;
      done = true;
    } else {
      days = mkSteps[ok];
      x['due'] = mkDay(days, now);
    }
  } else {
    x['ok'] = 0;
    x['miss'] = (x['miss'] is num ? (x['miss'] as num).toInt() : 1) + 1;
    x['due'] = mkDay(1, now);
    if (pick != null) x['pick'] = pick;
  }
  return (days: days, done: done);
}

class Mistakes {
  Mistakes._();
  static final instance = Mistakes._();

  String get _key => 'isp_mistakes_${Auth.instance.uid ?? 'guest'}';

  Future<List<Map<String, dynamic>>> list() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString(_key) ?? '[]');
      if (v is List) {
        return [
          for (final x in v)
            if (x is Map) Map<String, dynamic>.from(x),
        ];
      }
    } catch (_) {}
    return [];
  }

  Future<void> store(List<Map<String, dynamic>> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode(l.length > 400 ? l.sublist(l.length - 400) : l),
    );
  }

  /// Adds a wrong answer (website: _mkAdd). The same question still in the
  /// notebook comes back tomorrow instead of being added twice.
  Future<Map<String, dynamic>> add(Map<String, dynamic> it) async {
    final l = await list();
    var q = '${it['q'] ?? ''}';
    if (q.length > 600) q = q.substring(0, 600);
    if (q.isNotEmpty) {
      for (final x in l) {
        if (x['q'] == q && x['done'] == null) {
          x['ok'] = 0;
          x['due'] = mkDay(1);
          x['miss'] = (x['miss'] is num ? (x['miss'] as num).toInt() : 1) + 1;
          await store(l);
          return x;
        }
      }
    }
    final r = Random();
    final now = DateTime.now().millisecondsSinceEpoch;
    final item = <String, dynamic>{
      'id':
          now.toRadixString(36) +
          List.generate(4, (_) => r.nextInt(36).toRadixString(36)).join(),
      'at': now,
      'due': mkDay(1),
      'ok': 0,
      'miss': 1,
      ...it,
      'q': q,
    };
    l.add(item);
    await store(l);
    return item;
  }

  Future<int> dueCount() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (await list())
        .where((x) => x['done'] == null && (x['due'] as num? ?? 0) <= now)
        .length;
  }

  // photos: {big, thumb} data URLs under the item's id
  Future<void> putImage(String id, String big, String thumb) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'isp_mk_img_$id',
      jsonEncode({'big': big, 'thumb': thumb}),
    );
  }

  Future<({String big, String thumb})?> image(String id) async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString('isp_mk_img_$id') ?? 'null');
      if (v is Map) return (big: '${v['big']}', thumb: '${v['thumb']}');
    } catch (_) {}
    return null;
  }

  Future<void> deleteImage(String id) async {
    final p = await SharedPreferences.getInstance();
    await p.remove('isp_mk_img_$id');
  }

  /// Points for questions the app marked itself, within today's cap of 20.
  Future<int> takePoints(int n) async {
    final p = await SharedPreferences.getInstance();
    final key = 'isp_mk_pts_${Auth.instance.uid}',
        today = dayKey(DateTime.now());
    var used = 0;
    try {
      final o = jsonDecode(p.getString(key) ?? 'null');
      if (o is Map && o['d'] == today) used = (o['p'] as num).toInt();
    } catch (_) {}
    final give = max(0, min(n, mkPtsDayCap - used));
    await p.setString(key, jsonEncode({'d': today, 'p': used + give}));
    return give;
  }
}
