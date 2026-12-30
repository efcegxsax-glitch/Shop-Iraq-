import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'points.dart';
import 'study_block.dart';

/// What المؤقت (timer_page.dart) gives the account: the minutes of its focus
/// rounds, countdowns and stopwatch go to the ranking, the day and جلساتي,
/// with a point for every [every] of them, like ساعة الحصاد. Breaks give
/// nothing, and a round counts its first [blockMax] minutes.
///
/// Each saved run remembers what was sent already (`log`), so the same
/// minute is never sent twice, whoever sends it: the page, or the app with
/// the page closed ([settleSaved]).
class TimerCount {
  TimerCount._();

  static const key = 'isp:tm:flutter:v1';

  /// Minutes for one point; whole pieces this long are sent as they come.
  static const every = 20;

  /// Timer pages open now: they send for themselves.
  static int open = 0;

  @visibleForTesting
  static Future<void> Function(int minutes, int points, bool end, int at) sink =
      _toAccount;
  static const toAccount = _toAccount;
  static Future<void> send(int minutes, int points, bool end, int at) =>
      sink(minutes, points, end, at);

  static Future<void> _toAccount(
    int minutes,
    int points,
    bool end,
    int at,
  ) async {
    if (!Auth.instance.signedIn) return;
    try {
      // the time first: a point may have to wait for its turn
      await Points.instance.logActivity(
        kind: 'timer',
        at: at,
        points: points,
        minutes: minutes,
        studySessions: end ? 1 : 0,
      );
      if (points > 0) await Points.instance.add(points);
    } catch (_) {}
  }

  static int _n(Object? v) => v is num ? v.toInt() : 0;

  static int _ms(Map r, int now) {
    final on = r['running'] == true;
    final int ms;
    switch (r['ph']) {
      case 'sw':
        ms = _n(r['acc']) + (on ? now - _n(r['t0']) : 0);
      case 'f' || 'cd':
        final total = _n(r['total']);
        final left = on ? _n(r['end']) - now : _n(r['left']);
        ms = total - min(total, max(0, left));
      default:
        return 0; // a break
    }
    return min(max(0, ms), blockMax * 60000);
  }

  /// Whole minutes studied in this run's round so far.
  static int studied(Map r, int now) => _ms(r, now) ~/ 60000;

  /// When the minutes counted so far ended: now, or the round's own end when
  /// that passed with the app closed.
  static int until(Map r, int now) {
    if (r['running'] != true) return now;
    final from = r['ph'] == 'sw'
        ? _n(r['t0']) - _n(r['acc'])
        : _n(r['end']) - _n(r['total']);
    return min(now, from + _ms(r, now));
  }

  /// The minutes and points of [r] not sent yet, marked as sent; null when
  /// there are none. Without [all] only whole pieces of [every] go.
  static ({int minutes, int points, int at})? take(
    Map r,
    int now, {
    bool all = false,
  }) {
    final e = studied(r, now);
    if (r['log'] is! num) {
      // left by an older version: a round still on counts whole, a stopped
      // one or a stopwatch (maybe days old) counts from now on
      r['log'] = r['running'] == true && r['ph'] != 'sw' ? 0 : e;
    }
    final m = e - _n(r['log']);
    if (m <= 0 || (!all && m < every && e < blockMax)) return null;
    final carry = _n(r['pm']) + m;
    r['log'] = e;
    r['pm'] = carry % every;
    return (minutes: m, points: carry ~/ every, at: until(r, now));
  }

  /// Nothing more will come from this round for now.
  static bool _still(Map r, int now) =>
      r['running'] != true || (r['ph'] != 'sw' && _n(r['end']) <= now);

  /// With the page closed the clock goes on: what came due is sent from the
  /// saved runs (StudyClock looks every few seconds, on any page).
  static Future<void> settleSaved() async {
    if (open > 0) return;
    final p = await SharedPreferences.getInstance();
    if (open > 0) return;
    try {
      final o = jsonDecode(p.getString(key) ?? 'null');
      if (o is! Map || o['runs'] is! Map) return;
      final now = Points.instance.now();
      var changed = false;
      final due = <({int minutes, int points, int at})>[];
      for (final r in (o['runs'] as Map).values) {
        if (r is! Map) continue;
        final had = r['log'];
        final g = take(r, now, all: _still(r, now));
        if (g != null) due.add(g);
        if (r['log'] != had) changed = true;
      }
      if (!changed) return;
      // marked as sent before sending, so it can't go twice
      await p.setString(key, jsonEncode(o));
      for (final g in due) {
        await sink(g.minutes, g.points, false, g.at);
      }
    } catch (_) {}
  }
}
