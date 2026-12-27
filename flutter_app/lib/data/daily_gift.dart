import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'points.dart';
import 'rtdb.dart';

/// الهدية اليومية: a scratch card a student may open once every 24 hours.
/// The prize is drawn by the Worker (tutor-worker/src/gift.js, mode "gift")
/// into giftDraw/{uid}/{day}; the app only claims its points, marking the
/// draw claimed in the same write, as the database rules ask (POINTS_GIFT).
/// These points are a prize, so they sit outside the daily points limit.
const giftGap = 24 * 3600000;

/// What the Worker answered.
class GiftDraw {
  final int pts, streak, next;
  final String day;
  const GiftDraw({
    required this.pts,
    required this.streak,
    required this.next,
    required this.day,
  });
}

/// Today's place in the streak row: [streak] days in a row, shown as a
/// week of 7 (the 8th day starts a new week). 0..6.
int giftDayIndex(int streak) => ((streak < 1 ? 1 : streak) - 1) % 7;

/// "23:59:59" for the time left, in Arabic digits.
String giftLeft(int ms) {
  if (ms < 0) ms = 0;
  final s = ms ~/ 1000;
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(s ~/ 3600)}:${p(s % 3600 ~/ 60)}:${p(s % 60)}';
}

class DailyGift extends ChangeNotifier {
  DailyGift._();
  static final instance = DailyGift._();

  bool on = false, auto = true, x7 = true;
  int lastAt = 0, streak = 0;
  bool _pending = false; // a draw not yet claimed (the app closed too soon)
  String? _uid;
  bool loaded = false;

  int get next => lastAt + giftGap;
  bool get signedIn => _testIn ?? Auth.instance.signedIn;
  bool get ready =>
      on &&
      signedIn &&
      (_pending || lastAt == 0 || Points.instance.now() >= next);

  Future<void> load() async {
    if (_testIn != null) return;
    final a = Auth.instance;
    try {
      final c = await Rtdb.instance.get('gift/cfg');
      // on unless the panel switched it off
      on = !(c is Map && c['on'] == false);
      auto = !(c is Map && c['auto'] == false);
      x7 = !(c is Map && c['x7'] == false);
    } catch (_) {
      on = false;
    }
    if (!a.signedIn) {
      lastAt = streak = 0;
      _pending = false;
      _uid = null;
    } else {
      try {
        await Points.instance.syncClock();
        final l = await a.getAs('giftLast/${a.uid}');
        lastAt = l is Map && l['at'] is num ? (l['at'] as num).toInt() : 0;
        streak = l is Map && l['s'] is num ? (l['s'] as num).toInt() : 0;
        _pending = false;
        if (lastAt > 0 && Points.instance.now() - lastAt < giftGap) {
          final d = await a.getAs('giftDraw/${a.uid}/${_bagDay(lastAt)}');
          _pending = d is Map && d['c'] != true;
        }
        _uid = a.uid;
      } catch (_) {}
    }
    loaded = true;
    notifyListeners();
  }

  /// Should the card open by itself now (first open of the day)?
  Future<bool> shouldAutoOpen() async {
    if (!loaded || !auto || !ready) return false;
    if (_uid == null || _uid != Auth.instance.uid) return false;
    final sp = await SharedPreferences.getInstance();
    final k = 'giftAuto_${Auth.instance.uid}';
    final today = _bagDay(Points.instance.now());
    if (sp.getString(k) == today) return false;
    await sp.setString(k, today);
    return true;
  }

  /// Ask the Worker for today's gift. Returns the draw, or a reason:
  /// 'wait' (already taken; [next] says when), 'off', or 'net'.
  Future<(GiftDraw?, String?)> open() async {
    if (testOpen case final f?) return f();
    try {
      final (code, j) = await Auth.instance.workerPost({'mode': 'gift'});
      if (code != 200) return (null, 'net');
      if (j['ok'] != true) {
        if (j['why'] == 'wait') {
          lastAt = (j['next'] as num).toInt() - giftGap;
          if (j['s'] is num) streak = (j['s'] as num).toInt();
          _pending = false;
          notifyListeners();
          return (null, 'wait');
        }
        if (j['why'] == 'off') {
          on = false;
          notifyListeners();
          return (null, 'off');
        }
        return (null, 'net');
      }
      final d = GiftDraw(
        pts: (j['pts'] as num).toInt(),
        streak: (j['s'] as num).toInt(),
        next: (j['next'] as num).toInt(),
        day: '${j['day']}',
      );
      lastAt = d.next - giftGap;
      streak = d.streak;
      _pending = true;
      notifyListeners();
      return (d, null);
    } catch (_) {
      return (null, 'net');
    }
  }

  /// Put the drawn points into the account. True when they went in.
  Future<bool> claim(GiftDraw d) async {
    if (testClaim case final f?) return f(d);
    final a = Auth.instance;
    final path = 'giftDraw/${a.uid}/${d.day}';
    final np = await Points.instance.add(
      d.pts,
      claim: true,
      extra: {'$path/c': true, 'users/${a.uid}/pc': path},
    );
    if (np == null) return false;
    _pending = false;
    notifyListeners();
    unawaited(addWalletTx(title: 'الهدية اليومية', amount: '+${d.pts} نقطة'));
    return true;
  }

  static String _bagDay(int t) {
    final d = DateTime.fromMillisecondsSinceEpoch(t + 3 * 3600000, isUtc: true);
    String p(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)}';
  }

  /// Tests stand in for the Worker and the points write.
  bool? _testIn;
  @visibleForTesting
  Future<(GiftDraw?, String?)> Function()? testOpen;
  @visibleForTesting
  Future<bool> Function(GiftDraw d)? testClaim;

  @visibleForTesting
  void setForTest({
    bool on = true,
    int lastAt = 0,
    int streak = 0,
    bool signedIn = true,
  }) {
    this.on = on;
    this.lastAt = lastAt;
    this.streak = streak;
    _testIn = signedIn;
    loaded = true;
    notifyListeners();
  }

  @visibleForTesting
  static String bagDayForTest(int t) => _bagDay(t);
}
