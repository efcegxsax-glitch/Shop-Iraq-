// مراجعة اليوم: one short round a day built from what the student already
// has: questions due in دفتر الغلطات (data/mistakes.dart) and cards due in
// بطاقات المراجعة (data/cards_store.dart), up to 10, taken in turns. An
// answer here changes the same mistake or card, so both keep their own
// spaced repetition. Nothing new in the database: the streak stays on the
// phone (isp_dr_<uid>), points are the notebook's own (its daily cap).
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'cards_store.dart';
import 'mistakes.dart';
import 'points.dart' show dayKey;

const drMax = 10;

typedef DrItem = ({String kind, String id});

num _n(Object? v) => v is num ? v : 0;

/// The round: due mistakes (oldest due first, the most missed first on a
/// tie) and due cards (missed and low boxes first), in turns, at most [max].
List<DrItem> drPick(
  List<Map> mistakes,
  List<Map> cards,
  int now, {
  int max = drMax,
}) {
  final mk =
      mistakes.where((x) => x['done'] == null && _n(x['due']) <= now).toList()
        ..sort((a, b) {
          final d = _n(a['due']).compareTo(_n(b['due']));
          return d != 0 ? d : _n(b['miss']).compareTo(_n(a['miss']));
        });
  final kd = cards.where((c) => c['x'] == null && _n(c['due']) <= now).toList()
    ..sort((a, b) {
      final d = _n(a['box']).compareTo(_n(b['box']));
      return d != 0 ? d : _n(a['due']).compareTo(_n(b['due']));
    });
  final out = <DrItem>[];
  var i = 0, j = 0;
  while (out.length < max && (i < mk.length || j < kd.length)) {
    if (i < mk.length) out.add((kind: 'mk', id: '${mk[i++]['id']}'));
    if (out.length < max && j < kd.length) {
      out.add((kind: 'kd', id: '${kd[j++]['id']}'));
    }
  }
  return out;
}

/// The streak after a round done on [today]: the same day keeps it, the
/// day after adds one, a gap starts again at 1.
int drStreakAfter(String? last, int n, String today, String yesterday) =>
    last == today
    ? (n < 1 ? 1 : n)
    : last == yesterday
    ? n + 1
    : 1;

/// The streak to show now: kept while the last round was today or
/// yesterday.
int drStreakNow(String? last, int n, String today, String yesterday) =>
    last == today || last == yesterday ? n : 0;

/// The weakest subjects: the notebook's open questions per subject, the
/// times missed counted, most first.
List<({String name, int n})> drWeak(List<Map> mistakes, {int take = 2}) {
  final m = <String, int>{};
  for (final x in mistakes) {
    if (x['done'] != null) continue;
    final s = '${x['s'] ?? ''}'.trim();
    final k = s.isEmpty ? 'عام' : s;
    m[k] = (m[k] ?? 0) + _n(x['miss']).toInt().clamp(1, 99);
  }
  final l = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in l.take(take)) (name: e.key, n: e.value)];
}

/// About 40 seconds an item.
int drMinutes(int n) => n == 0 ? 0 : ((n * 40) / 60).ceil();

class DailyReview extends ChangeNotifier {
  DailyReview._();
  static final instance = DailyReview._();

  List<DrItem> items = const [];
  int mkDue = 0, kdDue = 0, streak = 0;

  /// The student has something in the notebook or the cards at all.
  bool any = false;
  bool doneToday = false;

  String get _key => 'isp_dr_${Auth.instance.uid ?? 'guest'}';

  static String _day(int add) =>
      dayKey(DateTime.now().add(Duration(days: add)));

  Future<void> refresh() async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final mk = await Mistakes.instance.list();
      final kd = (await KdStore.instance.load()).cardsOf(null);
      items = drPick(mk, kd, now);
      mkDue = items.where((x) => x.kind == 'mk').length;
      kdDue = items.length - mkDue;
      any = mk.any((x) => x['done'] == null) || kd.isNotEmpty;
      final s = await _streak();
      streak = drStreakNow(s.last, s.n, _day(0), _day(-1));
      doneToday = s.last == _day(0);
    } catch (_) {}
    notifyListeners();
  }

  Future<({String? last, int n})> _streak() async {
    final p = await SharedPreferences.getInstance();
    try {
      final o = jsonDecode(p.getString(_key) ?? 'null');
      if (o is Map) return (last: o['d'] as String?, n: _n(o['n']).toInt());
    } catch (_) {}
    return (last: null, n: 0);
  }

  /// A round was done: the streak moves on. Returns the new streak.
  Future<int> markDone() async {
    final s = await _streak();
    final n = drStreakAfter(s.last, s.n, _day(0), _day(-1));
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode({'d': _day(0), 'n': n}));
    return n;
  }
}
