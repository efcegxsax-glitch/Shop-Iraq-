import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'points.dart';

/// بطاقات المراجعة (js/cards.js): decks per subject and spaced repetition.
/// Kept on the phone (isp_cards_{uid}) and mirrored to userCards/{uid}
/// = {decks, cards, days}, the website's own shape, so the cards follow
/// the student. A deleted deck or card stays as {x: 1, u} so every copy
/// agrees. Every item has u (last change); the newer one wins.

const kdSubjects = [
  ('s0', 'الإسلامية', Color(0xFF10B981), Icons.menu_book_outlined),
  ('s1', 'العربي', Color(0xFFF59E0B), Icons.edit_outlined),
  ('s2', 'الإنكليزي', Color(0xFF3B82F6), Icons.translate),
  ('s3', 'الرياضيات', Color(0xFF8B5CF6), Icons.functions),
  ('s4', 'الفيزياء', Color(0xFF06B6D4), Icons.science_outlined),
  ('s5', 'الكيمياء', Color(0xFFEC4899), Icons.biotech_outlined),
  ('s6', 'الأحياء', Color(0xFF22C55E), Icons.eco_outlined),
];
const kdColors = [
  '#F97316',
  '#0EA5E9',
  '#A855F7',
  '#EF4444',
  '#14B8A6',
  '#EAB308',
  '#6366F1',
  '#84CC16',
];

/// Days until a card comes back, by level (0 = new or missed).
const kdDays = [0, 1, 2, 4, 8, 16, 32, 64];
const kdMax = 7, kdDay = 86400000;

num _n(Object? v) => v is num ? v : 0;
final _rnd = math.Random();
String kdNewId(String p) =>
    p +
    DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
    List.generate(4, (_) => _rnd.nextInt(36).toRadixString(36)).join();

int kdDayStart(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
}

Color kdHex(String h) =>
    Color(0xFF000000 | (int.tryParse(h.replaceFirst('#', ''), radix: 16) ?? 0));

typedef KdDeck = ({
  String id,
  String name,
  Color color,
  IconData icon,
  bool fixed,
});

class KdData {
  final Map<String, Map> decks, cards;
  final Map<String, num> days;
  KdData(this.decks, this.cards, this.days);

  static KdData parse(Object? v) {
    Map<String, Map> m(Object? x) => {
      if (x is Map)
        for (final e in x.entries)
          if (e.value is Map) '${e.key}': Map.of(e.value as Map),
    };
    final j = v is Map ? v : const {};
    return KdData(m(j['decks']), m(j['cards']), {
      if (j['days'] is Map)
        for (final e in (j['days'] as Map).entries) '${e.key}': _n(e.value),
    });
  }

  Map toJson() => {'decks': decks, 'cards': cards, 'days': days};

  List<KdDeck> get deckList {
    final out = <KdDeck>[];
    for (final s in kdSubjects) {
      final o = decks[s.$1];
      if (o != null && o['x'] != null) continue;
      final n = '${o?['n'] ?? ''}';
      out.add((
        id: s.$1,
        name: n.isEmpty ? s.$2 : n,
        color: s.$3,
        icon: s.$4,
        fixed: true,
      ));
    }
    final mine =
        decks.entries
            .where((e) => e.key.startsWith('d') && e.value['x'] == null)
            .toList()
          ..sort((a, b) => _n(a.value['at']).compareTo(_n(b.value['at'])));
    for (final e in mine) {
      final n = '${e.value['n'] ?? ''}';
      out.add((
        id: e.key,
        name: n.isEmpty ? 'مجموعة' : n,
        color: kdHex('${e.value['c'] ?? kdColors[0]}'),
        icon: Icons.layers_outlined,
        fixed: false,
      ));
    }
    return out;
  }

  KdDeck? deck(String? id) => deckList.where((d) => d.id == id).firstOrNull;

  /// Cards of a deck (all decks when null), newest first.
  List<Map> cardsOf(String? deckId) {
    final ids = {for (final d in deckList) d.id};
    return [
      for (final c in cards.values)
        if (c['x'] == null &&
            (deckId == null ? ids.contains(c['d']) : c['d'] == deckId))
          c,
    ]..sort((a, b) => _n(b['at']).compareTo(_n(a['at'])));
  }

  List<Map> due(String? deckId, int now) => [
    for (final c in cardsOf(deckId))
      if (_n(c['due']) <= now) c,
  ];

  int streak(DateTime now) {
    var n = 0;
    var t = now;
    if (_n(days[dayKey(t)]) == 0) t = t.subtract(const Duration(days: 1));
    while (_n(days[dayKey(t)]) > 0) {
      n++;
      t = t.subtract(const Duration(days: 1));
    }
    return n;
  }

  /// Takes in a copy from another phone. Returns the paths to send up.
  ({bool changed, Map<String, Object> up}) merge(Object? remote) {
    final r = KdData.parse(remote);
    final up = <String, Object>{};
    var changed = false;
    for (final (mine, theirs, k) in [
      (decks, r.decks, 'decks'),
      (cards, r.cards, 'cards'),
    ]) {
      theirs.forEach((id, t) {
        if (mine[id] == null || _n(t['u']) > _n(mine[id]!['u'])) {
          mine[id] = t;
          changed = true;
        }
      });
      mine.forEach((id, m) {
        if (theirs[id] == null || _n(m['u']) > _n(theirs[id]!['u'])) {
          up['$k/$id'] = m;
        }
      });
    }
    r.days.forEach((k, v) {
      if (v > _n(days[k])) {
        days[k] = v;
        changed = true;
      }
    });
    days.forEach((k, v) {
      if (v > _n(r.days[k])) up['days/$k'] = v;
    });
    return (changed: changed, up: up);
  }
}

/// A rating changes the card (website: kdRate). In a free round ("cram")
/// the dates stay as they are.
void kdRate(Map c, String r, int now, {bool cram = false}) {
  c['n'] = _n(c['n']) + 1;
  if (!cram) {
    if (r == 'ok') {
      final b = math.min(kdMax, _n(c['box']).toInt() + 1);
      c['box'] = b;
      c['ok'] = _n(c['ok']) + 1;
      c['due'] = kdDayStart(now) + kdDays[b] * kdDay;
    } else if (r == 'hard') {
      c['box'] = math.max(1, _n(c['box']).toInt());
      c['due'] = kdDayStart(now) + kdDay;
    } else {
      c['box'] = 0;
      c['bad'] = _n(c['bad']) + 1;
      c['due'] = now;
    }
  } else if (r == 'bad') {
    c['bad'] = _n(c['bad']) + 1;
  }
  c['u'] = now;
}

/// Missed and new cards first, then the rest, a little shuffled.
List<String> kdOrder(List<Map> list, [math.Random? r]) {
  final g = r ?? _rnd;
  final k = [for (final c in list) (c, _n(c['box']) * 10 + g.nextDouble() * 14)]
    ..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final x in k.take(60)) '${x.$1['id']}'];
}

class KdStore {
  KdStore._();
  static final instance = KdStore._();
  KdData? _d;
  String _for = '';
  String? _synced;

  String get _key => 'isp_cards_${Auth.instance.uid ?? 'guest'}';

  Future<KdData> load() async {
    if (_d != null && _for == _key) return _d!;
    final p = await SharedPreferences.getInstance();
    try {
      _d = KdData.parse(jsonDecode(p.getString(_key) ?? 'null'));
    } catch (_) {
      _d = KdData.parse(null);
    }
    _for = _key;
    return _d!;
  }

  /// Keeps it on the phone, and sends what changed (paths relative to
  /// userCards/{uid}).
  Future<void> save([Map<String, Object>? paths]) async {
    final d = await load();
    final p = await SharedPreferences.getInstance();
    await p.setString(_for, jsonEncode(d.toJson()));
    final uid = Auth.instance.uid;
    if (paths != null && paths.isNotEmpty && uid != null) {
      Auth.instance.patchAs('userCards/$uid', paths);
    }
  }

  /// Once per sign-in: bring in cards made on another phone and send up the
  /// ones made here. True when something came in.
  Future<bool> sync() async {
    final uid = Auth.instance.uid;
    if (uid == null || _synced == uid) return false;
    _synced = uid;
    try {
      final r = await Auth.instance.getAs('userCards/$uid');
      final d = await load();
      final m = d.merge(r);
      await save(m.up);
      return m.changed;
    } catch (_) {
      _synced = null;
      return false;
    }
  }
}
