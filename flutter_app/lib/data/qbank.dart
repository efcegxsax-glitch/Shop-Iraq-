import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'duel_bank.dart';

// بنك الأسئلة: the panel adds, changes and hides the questions of
// «تحدي مباشر» without an update of the app. qbank/{subject}/{id} is
// {q, o: [right, wrong, wrong, wrong], at} or {off: true}. A question built
// into the app has the id [idOf] its text, so a record with that id changes
// it or hides it. Without internet the last copy is used, or the built-in ones.

class QBank {
  QBank._();
  static final instance = QBank._();

  static const _key = 'isp:qbank:v1';

  Map _data = const {};
  int _at = 0;
  bool _loaded = false;
  Future<void>? _busy;

  @visibleForTesting
  set dataForTest(Map v) => _data = v;

  /// The panel's id of a built-in question (qbHash in admin.html): FNV-1a over
  /// the UTF-16 units, base 36. The multiplication is split so it stays exact
  /// on the web, where numbers have 53 bits.
  static String idOf(String q) {
    var h = 2166136261;
    for (final c in q.codeUnits) {
      h ^= c;
      h = (((h & 0xFF) * 0x1000000) + h * 403) % 0x100000000;
    }
    return 'b${h.toRadixString(36)}';
  }

  /// Reads the bank, at most every 10 minutes. Never throws.
  Future<void> refresh() => _busy ??= _refresh().whenComplete(() {
    _busy = null;
  });

  Future<void> _refresh() async {
    if (!_loaded) {
      _loaded = true;
      try {
        final p = await SharedPreferences.getInstance();
        final v = jsonDecode(p.getString(_key) ?? 'null');
        if (v is Map) _data = v;
      } catch (_) {}
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!Auth.instance.signedIn || (now - _at).abs() < 600000) return;
    try {
      final v = await Auth.instance.getAs('qbank');
      _at = now;
      _data = v is Map ? v : const {};
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(_data));
    } catch (_) {
      // offline: the last copy stays
    }
  }

  static List<String>? _row(Object? v) {
    if (v is! Map || v['q'] is! String || v['o'] is! List) return null;
    final o = [
      for (final x in v['o'] as List)
        if (x is String && x.trim().isNotEmpty) x,
    ];
    final q = v['q'] as String;
    // the limits of a match in the database rules
    if (o.length != 4 || q.trim().isEmpty || q.length > 300) return null;
    return [q, ...o];
  }

  /// The questions of a subject as they are now: [question, right, 3 wrong].
  List<List<String>> of(String subj) {
    final mine = _data[subj] is Map ? Map.of(_data[subj] as Map) : {};
    final out = <List<String>>[];
    for (final s in duelSubjects.where((s) => s.$1 == subj)) {
      for (final q in s.$4) {
        final v = mine.remove(idOf(q[0]));
        if (v is Map && v['off'] == true) continue;
        out.add(_row(v) ?? q);
      }
    }
    for (final v in mine.values) {
      if (v is Map && v['off'] == true) continue;
      final r = _row(v);
      if (r != null) out.add(r);
    }
    return out;
  }
}
