import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_data.dart';
import 'auth.dart';
import 'models.dart';
import 'rtdb.dart';

// سما الأحلام (website app.js dreams part). dreams/{id} = { id, t, c, g, n, o, at, amen }:
// text, category, governorate, optional first name, owner uid, time, and how many said "آمين".
// Up to 3 dreams per student.

/// key → (label)
const dreamCats = <(String, String)>[
  ('study', 'دراسة'),
  ('career', 'مهنة'),
  ('family', 'عائلة'),
  ('travel', 'سفر'),
  ('other', 'حلم آخر'),
];

class Dream {
  Dream({
    required this.id,
    required this.t,
    required this.c,
    required this.g,
    required this.o,
    required this.at,
    required this.amen,
    required this.by,
  });
  final String id, t, c, g, o, by;
  final int at;
  int amen;

  static final _idRe = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

  static Dream? parse(Object? d) {
    if (d is! Map) return null;
    final t = d['t'];
    if (t is! String || t.trim().isEmpty) return null;
    if (!_idRe.hasMatch('${d['id'] ?? ''}')) return null;
    final gov = iraqGovernorates.contains(d['g']) ? '${d['g']}' : '';
    var name = '${d['n'] ?? ''}'.trim();
    if (name.length > 20) name = name.substring(0, 20);
    final tt = t.trim();
    int n(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
    return Dream(
      id: '${d['id']}',
      t: tt.length > 120 ? tt.substring(0, 120) : tt,
      c: '${d['c'] ?? 'other'}',
      g: gov,
      o: '${d['o'] ?? ''}',
      at: n(d['at']),
      amen: n(d['amen']),
      by: '${name.isEmpty ? 'طالب' : name}${gov.isNotEmpty ? ' من $gov' : ''}',
    );
  }

  /// Newest first, the 150 newest (website listenForDreams).
  static List<Dream> parseAll(Object? v) {
    final list = <Dream>[
      if (v is Map)
        for (final x in v.values) ?parse(x),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return list.length > 150 ? list.sublist(0, 150) : list;
  }

  String get catLabel =>
      dreamCats.firstWhere((x) => x.$1 == c, orElse: () => dreamCats[4]).$2;
}

/// Newest six first, then the rest shuffled (website _dreamPool).
List<Dream> dreamPool(List<Dream> list, [Random? rnd]) {
  final fresh = list.take(6).toList(), rest = list.skip(6).toList();
  rest.shuffle(rnd ?? Random());
  return [...fresh, ...rest];
}

class DreamStore extends ChangeNotifier {
  DreamStore._();
  static final instance = DreamStore._();

  List<Dream> dreams = [];
  bool loaded = false;
  Timer? _poll;
  int _users = 0;

  /// While a page shows the sky: read now and every 20 seconds.
  void listen() {
    _users++;
    refresh();
    _poll ??= Timer.periodic(const Duration(seconds: 20), (_) => refresh());
  }

  void stop() {
    if (--_users > 0) return;
    _users = 0;
    _poll?.cancel();
    _poll = null;
  }

  Future<void> refresh() async {
    try {
      if (!loaded) {
        final c = await Rtdb.instance.cached('dreams');
        if (c != null && !loaded) {
          dreams = Dream.parseAll(c);
          notifyListeners();
        }
      }
      final v = await Rtdb.instance.get('dreams');
      dreams = Dream.parseAll(v);
      loaded = true;
      notifyListeners();
    } catch (_) {}
  }

  String get owner => Auth.instance.uid ?? '';

  List<Dream> get mine =>
      owner.isEmpty ? [] : dreams.where((d) => d.o == owner).toList();

  /// Posts a dream. Returns null when saved (with the new dream), else an error text.
  Future<(Dream?, String?)> post(
    String text, {
    required String cat,
    required String firstName,
    required String gov,
  }) async {
    final raw = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (raw.length < 4) return (null, 'اكتب حلمك أول');
    final p = await SharedPreferences.getInstance();
    final last = int.tryParse(p.getString('isp_dream_last') ?? '') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - last < 5 * 60000) {
      return (null, 'انتظر شوية قبل ما تطلق حلم ثاني');
    }
    final id =
        'd$now${Random().nextInt(1 << 30).toRadixString(36).padLeft(4, '0').substring(0, 4)}';
    final g = iraqGovernorates.contains(gov) ? gov : '';
    final rec = <String, dynamic>{
      'id': id,
      't': raw.length > 120 ? raw.substring(0, 120) : raw,
      'c': dreamCats.any((x) => x.$1 == cat) ? cat : 'other',
      'g': g,
      'n': firstName,
      'o': owner,
      'at': now,
      'amen': 0,
    };
    if (!await Auth.instance.putAs('dreams/$id', rec)) {
      return (null, 'تعذر الإرسال، حاول مرة ثانية');
    }
    await p.setString('isp_dream_last', '$now');
    final d = Dream.parse(rec)!;
    dreams = [d, ...dreams];
    notifyListeners();
    return (d, null);
  }

  Future<bool> delete(Dream d) async {
    if (d.o != owner || owner.isEmpty) return false;
    final ok = await Auth.instance.putAs('dreams/${d.id}', null);
    if (ok) {
      dreams = dreams.where((x) => x.id != d.id).toList();
      notifyListeners();
    }
    return ok;
  }

  Future<Set<String>> _amens() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString('isp_amen') ?? '[]');
      if (v is List) return {for (final x in v) '$x'};
    } catch (_) {}
    return {};
  }

  Future<bool> saidAmen(String id) async => (await _amens()).contains(id);

  /// False when this phone already said it.
  Future<bool> amen(Dream d) async {
    final p = await SharedPreferences.getInstance();
    List list = [];
    try {
      final v = jsonDecode(p.getString('isp_amen') ?? '[]');
      if (v is List) list = v;
    } catch (_) {}
    if (list.contains(d.id)) return false;
    list.add(d.id);
    if (list.length > 500) list = list.sublist(list.length - 500);
    await p.setString('isp_amen', jsonEncode(list));
    d.amen++;
    notifyListeners();
    unawaited(
      Auth.instance.transact(
        'dreams/${d.id}/amen',
        (c) => (c is num ? c.toInt() : 0) + 1,
        guest: true,
      ),
    );
    return true;
  }

  /// The governorate shown under a new dream: the profile's, else the one picked on the home page.
  static String govFor(Map profile) {
    final g = normalizeGov('${profile['governorate'] ?? ''}'.trim());
    if (iraqGovernorates.contains(g)) return g;
    final s = AppData.instance.governorate;
    return iraqGovernorates.contains(s) ? s : '';
  }
}
