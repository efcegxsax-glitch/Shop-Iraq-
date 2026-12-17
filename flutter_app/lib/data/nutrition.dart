import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'points.dart';

part 'nutrition_lists.dart';

// غذائي ومائي (website js/food.js and the nut* part of js/app.js). Everything stays on the
// phone, under the website's key and shape:
// isp:nut:<uid> = { set, days: { 'YYYY-MM-DD': { m: [meals], w: [cup times], g } }, sent }.

/// key → (name, default time, icon name on the website)
const nutMeals = <String, (String, String)>{
  'breakfast': ('الفطور', '07:30'),
  'lunch': ('الغدا', '14:00'),
  'dinner': ('العشا', '20:30'),
  'snack': ('وجبة خفيفة', '17:00'),
};
const nutMealOrder = ['breakfast', 'lunch', 'snack', 'dinner'];

/// verdict → (label, colour)
const nutVerdicts = <String, (String, int)>{
  'good': ('زين', 0xFF16A34A),
  'ok': ('عادي', 0xFFD97706),
  'bad': ('يضر إذا يكثر', 0xFFDC2626),
};

String nutNorm(String? s) => (s ?? '')
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll('گ', 'ك')
    .replaceAll('چ', 'ج')
    .replaceAll('ڤ', 'ف');

String nutDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int nutMin(Object? hhmm) {
  final p = '${hhmm ?? '0:0'}'.split(':');
  int n(int i) => i < p.length ? (int.tryParse(p[i]) ?? 0) : 0;
  return n(0) * 60 + n(1);
}

String nutFmt12(String hhmm) {
  final p = hhmm.split(':');
  final h = int.tryParse(p[0]) ?? 0, m = p.length > 1 ? p[1] : '00';
  return '${h % 12 == 0 ? 12 : h % 12}:${m.padLeft(2, '0')}${h < 12 ? ' ص' : ' م'}';
}

int _jsRound(double x) => (x + 0.5).floor();

/// The built-in list's verdict, when the tutor can't be asked (website localRate).
Map<String, dynamic> nutLocalRate(String text) {
  var t = ' ${nutNorm(text)} ';
  final hits = <(int, int)>[];
  final seen = <int>{};
  // longer names first (stable, like JS), and a matched name is blanked out of the text
  final words = <(String, int, int)>[];
  for (var i = 0; i < nutFoods.length; i++) {
    for (final w in nutFoods[i].$1) {
      words.add((nutNorm(w), i, words.length));
    }
  }
  words.sort((a, b) {
    final c = b.$1.length.compareTo(a.$1.length);
    return c != 0 ? c : a.$3.compareTo(b.$3);
  });
  for (final (w, i, _) in words) {
    final at = t.indexOf(w);
    if (at < 0) continue;
    t = t.substring(0, at) + ' ' * w.length + t.substring(at + w.length);
    if (!seen.add(i)) continue;
    hits.add((at, i));
  }
  hits.sort((a, b) => a.$1.compareTo(b.$1));
  final found = [
    for (final (_, i) in hits)
      {'name': nutFoods[i].$2, 'v': nutFoods[i].$3, 'why': nutFoods[i].$4},
  ];
  const pts = {'good': 9, 'ok': 6, 'bad': 3};
  final score = found.isEmpty
      ? 0
      : _jsRound(found.fold<int>(0, (a, x) => a + pts[x['v']]!) / found.length);
  final bad = found.where((x) => x['v'] == 'bad').length;
  final good = found.where((x) => x['v'] == 'good').length;
  final brain = found.isEmpty
      ? ''
      : bad > 0 && good == 0
      ? 'هالوجبة تعطيك طاقة سريعة وتروح، وبعدها تحس بتعب ونعاس وتركيزك يقل.'
      : bad > 0
      ? 'بيها زين وبيها شي يثقلك، قلل الثاني وراح تحس الفرق بتركيزك.'
      : good >= 2
      ? 'وجبة تخدم دماغك: طاقة ثابتة وتركيز أحسن بالساعات الجاية.'
      : 'وجبة معقولة، زيد عليها خضرة أو بروتين حتى تكمل.';
  final tip = bad > 0
      ? 'بدل ${found.firstWhere((x) => x['v'] == 'bad')['name']} جرب شي من الاقتراحات تحت.'
      : 'اشرب كوب ماي ويا الأكل.';
  return {
    'items': found,
    'score': score,
    'brain': brain,
    'tip': tip,
    'next': <String>[],
    'local': true,
  };
}

/// Today's six ideas (the same six as the website shows that day).
List<(String, String, String)> nutDailyIdeas(String today) {
  final seed = int.parse(today.replaceAll('-', '')) % nutIdeas.length;
  return [
    for (var i = 0; i < 6; i++) nutIdeas[(seed + i * 5) % nutIdeas.length],
  ];
}

/// The website's `{ set, days, sent }` object.
class NutData {
  NutData(this.j);
  final Map<String, dynamic> j;

  Map<String, dynamic> get set => j['set'];
  Map<String, dynamic> get days => j['days'];
  Map<String, dynamic> get sent => j['sent'];
  Map<String, dynamic> get meals => set['meals'];

  bool get mealOn => set['mealOn'] == true;
  bool get waterOn => set['waterOn'] == true;
  int get goal => _n(set['goal'], 8);
  int get cup => _n(set['cup'], 250);
  int get every => _n(set['every'], 90);
  String get from => '${set['from']}';
  String get to => '${set['to']}';

  static int _n(Object? v, int d) =>
      v is num && v > 0 ? v.round() : (int.tryParse('$v') ?? d);

  static NutData parse(Object? v) {
    final o = v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    final s = <String, dynamic>{
      'meals': <String, dynamic>{},
      'mealOn': true,
      'waterOn': true,
      'goal': 8,
      'cup': 250,
      'every': 90,
      'from': '08:00',
      'to': '23:00',
    };
    if (o['set'] is Map) s.addAll(Map<String, dynamic>.from(o['set']));
    final m = s['meals'] is Map
        ? Map<String, dynamic>.from(s['meals'])
        : <String, dynamic>{};
    for (final k in nutMeals.keys) {
      if (!RegExp(r'^\d\d:\d\d$').hasMatch('${m[k] ?? ''}')) {
        m[k] = nutMeals[k]!.$2;
      }
    }
    s['meals'] = m;
    o['set'] = s;
    final days = <String, dynamic>{};
    if (o['days'] is Map) {
      (o['days'] as Map).forEach((k, v) {
        if (v is Map) days['$k'] = _day(v);
      });
    }
    o['days'] = days;
    o['sent'] = o['sent'] is Map
        ? Map<String, dynamic>.from(o['sent'])
        : <String, dynamic>{};
    return NutData(o);
  }

  static Map<String, dynamic> _day(Map v) {
    final d = Map<String, dynamic>.from(v);
    d['m'] = [
      for (final x in (d['m'] is List ? d['m'] as List : const []))
        if (x is Map) Map<String, dynamic>.from(x),
    ];
    d['w'] = [
      for (final x in (d['w'] is List ? d['w'] as List : const []))
        if (x is num) x,
    ];
    return d;
  }

  /// A day, without adding it.
  Map<String, dynamic> peek(String d) =>
      days[d] ?? {'m': <Map<String, dynamic>>[], 'w': <num>[]};

  /// A day, added when missing (website _nutDayOf).
  Map<String, dynamic> dayOf(String d) =>
      days[d] ??= {'m': <Map<String, dynamic>>[], 'w': <num>[]};

  static List<Map<String, dynamic>> mealsOf(Map<String, dynamic> day) =>
      (day['m'] as List).cast<Map<String, dynamic>>();
  static List<num> cupsOf(Map<String, dynamic> day) =>
      (day['w'] as List).cast<num>();

  static int scoreOf(Map e) {
    final r = e['r'];
    final s = r is Map ? r['score'] : null;
    return s is num ? s.round() : 0;
  }

  /// The day's average meal score, 0 when nothing was scored.
  static int avgOf(Map<String, dynamic> day) {
    final sc = mealsOf(day)
        .map(scoreOf)
        .where((x) => x > 0)
        .toList(growable: false);
    if (sc.isEmpty) return 0;
    return _jsRound(sc.reduce((a, b) => a + b) / sc.length);
  }

  /// When the next water reminder comes (website _fdNextWater), '' when none today.
  String nextWater(DateTime now) {
    final day = peek(nutDate(now));
    final min = now.hour * 60 + now.minute;
    final f = nutMin(from), t = nutMin(to);
    if (!waterOn || cupsOf(day).length >= goal) return '';
    final start = DateTime(
      now.year,
      now.month,
      now.day,
      f ~/ 60,
      f % 60,
    ).millisecondsSinceEpoch;
    final cups = cupsOf(day);
    final last = [
      cups.isEmpty ? 0 : cups.last.toInt(),
      _n(sent['${nutDate(now)}:w'], 0),
      start,
    ].reduce(max);
    final at = DateTime.fromMillisecondsSinceEpoch(
      max(last + every * 60000, now.millisecondsSinceEpoch + 60000),
    );
    final atMin = at.hour * 60 + at.minute;
    if (at.day != now.day || atMin > t || min > t) return '';
    return nutFmt12(
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
    );
  }
}

/// A reminder: kind is 'meal' or 'water'.
typedef NutNote = void Function(
  String kind,
  String? meal,
  String title,
  String body,
);

class NutStore extends ChangeNotifier {
  NutStore._();
  static final instance = NutStore._();

  String get _key => 'isp:nut:${Auth.instance.uid ?? 'guest'}';

  Future<NutData> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return NutData.parse(jsonDecode(p.getString(_key) ?? 'null'));
    } catch (_) {
      return NutData.parse(null);
    }
  }

  /// Two weeks are enough for the page and the tutor (website _nutSave).
  Future<void> save(NutData o) async {
    final keep = (o.days.keys.toList()..sort());
    final kept = keep.length > 14 ? keep.sublist(keep.length - 14) : keep;
    o.days.removeWhere((k, _) => !kept.contains(k));
    if (kept.isNotEmpty) {
      o.sent.removeWhere(
        (k, _) =>
            (k.length > 10 ? k.substring(0, 10) : k).compareTo(kept[0]) < 0,
      );
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(o.j));
    notifyListeners();
  }

  /// A cup of water (n = -1 takes the last one back). Reaching the day's goal gives 5 points
  /// once. Returns (cups now, points given).
  Future<(int, bool)> drink(int n, {DateTime? now}) async {
    final o = await load();
    final day = o.dayOf(nutDate(now ?? DateTime.now()));
    final w = day['w'] as List;
    if (n < 0) {
      if (w.isNotEmpty) w.removeLast();
    } else {
      w.add((now ?? DateTime.now()).millisecondsSinceEpoch);
    }
    final reached = w.length >= o.goal && day['g'] == null;
    if (reached) day['g'] = 1;
    await save(o);
    var given = false;
    if (reached && Auth.instance.signedIn) {
      given = await Points.instance.add(5) != null;
    }
    return (w.length, given);
  }

  Future<void> addMeal(Map<String, dynamic> entry, {DateTime? now}) async {
    final o = await load();
    NutData.mealsOf(o.dayOf(nutDate(now ?? DateTime.now()))).add(entry);
    await save(o);
  }

  Future<void> deleteMeal(String id) async {
    final o = await load();
    final day = o.days[nutDate(DateTime.now())];
    if (day == null) return;
    NutData.mealsOf(day).removeWhere((x) => x['id'] == id);
    await save(o);
  }

  /// A settings change (website fdSet).
  Future<void> setField(String field, Object value) async {
    final o = await load();
    if (field.startsWith('meal.')) {
      o.meals[field.substring(5)] = value;
    } else {
      o.set[field] = value;
    }
    // a new meal time may bring today's reminder again
    if (field.startsWith('meal')) {
      final today = nutDate(DateTime.now());
      o.sent.removeWhere((k, _) => k.startsWith(today));
    }
    await save(o);
  }

  /// The tutor's server; null when it is off, busy or there is no internet.
  Future<Map?> ask(Map<String, dynamic> body) async {
    try {
      final token = await Auth.instance.token();
      if (token == null) return null;
      final url = await Auth.instance.tutorUrl();
      if (!RegExp(r'^https://\S+$').hasMatch(url)) return null;
      final r = await http
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
      if (r.statusCode != 200) return null;
      final v = jsonDecode(utf8.decode(r.bodyBytes));
      return v is Map ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// Rates a meal: the tutor, else the built-in list (website fdRate). Returns the saved entry.
  Future<Map<String, dynamic>> rate(String meal, String text) async {
    text = text.length > 400 ? text.substring(0, 400) : text;
    final got = await ask({'mode': 'food', 'text': text, 'meal': meal});
    Map<String, dynamic> r;
    final items = got?['items'];
    if (got != null && items is List && items.isNotEmpty) {
      r = Map<String, dynamic>.from(got);
      r['items'] = [
        for (final i in items)
          if (i is Map)
            {
              'name': '${i['name'] ?? ''}',
              'v': nutVerdicts.containsKey(i['v']) ? i['v'] : 'ok',
              'why': '${i['why'] ?? ''}',
            },
      ];
    } else {
      final loc = nutLocalRate(text);
      if (got != null && got['items'] is List) {
        loc['brain'] = _str(got['brain']) ?? loc['brain'];
        loc['tip'] = _str(got['tip']) ?? loc['tip'];
        loc['next'] = got['next'] is List ? got['next'] : <String>[];
      }
      r = loc;
    }
    if (r['next'] is! List || (r['next'] as List).isEmpty) {
      final pool = nutIdeas
          .where((x) => x.$2 == meal || meal == 'snack')
          .toList();
      r['next'] = ((pool.isEmpty ? nutIdeas.toList() : pool)..shuffle())
          .take(3)
          .map((x) => x.$1)
          .toList();
    }
    final entry = <String, dynamic>{
      'id': DateTime.now().millisecondsSinceEpoch.toRadixString(36),
      'meal': meal,
      'text': text,
      'at': DateTime.now().millisecondsSinceEpoch,
      'r': r,
    };
    await addMeal(entry);
    return entry;
  }

  static String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;

  /// Ideas for the meal that fits the hour (website fdIdeas): (list of (name, why), tip).
  Future<(List<(String, String)>, String)> ideas(String meal) async {
    final r = await ask({'mode': 'food', 'ideas': true, 'meal': meal});
    final items = r?['items'];
    final list = items is List && items.isNotEmpty
        ? [
            for (final x in items)
              if (x is Map) ('${x['name'] ?? ''}', '${x['why'] ?? ''}'),
          ]
        : [
            ...nutIdeas.where((x) => x.$2 == meal),
            ...nutIdeas.where((x) => x.$2 != meal),
          ].take(5).map((x) => (x.$1, x.$3)).toList();
    return (
      list,
      _str(r?['tip']) ??
          'نوّع: بروتين ويا خضرة ويا حبوب كاملة، وكوب ماي ويا كل وجبة.',
    );
  }

  // ---------- reminders (website _nutTick), while the app is open ----------
  Timer? _t;

  void startReminders(NutNote show) {
    _t ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => tick(DateTime.now(), show),
    );
    Timer(const Duration(seconds: 20), () => tick(DateTime.now(), show));
  }

  Future<void> tick(DateTime now, NutNote show) async {
    final o = await load(), d = nutDate(now);
    final min = now.hour * 60 + now.minute;
    final day = o.peek(d);
    if (o.mealOn) {
      for (final k in const ['breakfast', 'lunch', 'dinner']) {
        final t = nutMin(o.meals[k]);
        final key = '$d:$k';
        if (min >= t - 15 &&
            min <= t + 45 &&
            o.sent[key] == null &&
            !NutData.mealsOf(day).any((x) => x['meal'] == k)) {
          o.sent[key] = 1;
          await save(o);
          final name = nutMeals[k]!.$1, inMin = t - min;
          show(
            'meal',
            k,
            'قرب موعد $name',
            '${inMin > 0 ? 'باقي $inMin دقيقة على $name. ' : ''}لا تفوّت $name، الأكل الزين يقوي ذاكرتك. سجّل شنو أكلت حتى أكلك رأيي بيه.',
          );
          return;
        }
      }
    }
    final cups = NutData.cupsOf(day);
    if (o.waterOn && cups.length < o.goal) {
      final f = nutMin(o.from), to = nutMin(o.to);
      if (min < f || min > to) return;
      final start = DateTime(
        now.year,
        now.month,
        now.day,
        f ~/ 60,
        f % 60,
      ).millisecondsSinceEpoch;
      final last = [
        cups.isEmpty ? 0 : cups.last.toInt(),
        NutData._n(o.sent['$d:w'], 0),
        start,
      ].reduce(max);
      if (now.millisecondsSinceEpoch - last >= o.every * 60000) {
        o.sent['$d:w'] = now.millisecondsSinceEpoch;
        await save(o);
        show(
          'water',
          null,
          'وكت الماي',
          'شربت ${cups.length} من ${o.goal} أكواب اليوم. كوب ماي هسه يصحّي مخك ويرجعلك التركيز.',
        );
      }
    }
  }
}

/// For the tutor (website _nutSummary).
String nutSummary(NutData o, DateTime now) {
  final d = o.days[nutDate(now)];
  if (d == null) return '';
  final l = <String>[
    'شرب ماي اليوم: ${NutData.cupsOf(d).length} من ${o.goal} أكواب.',
  ];
  final meals = NutData.mealsOf(d).where((x) {
    final r = x['r'];
    return r is Map && r['items'] is List && (r['items'] as List).isNotEmpty;
  }).toList();
  if (meals.isNotEmpty) {
    l.add(
      'أكله اليوم: ${meals.map((x) => '${nutMeals[x['meal']]?.$1 ?? ''}: ${((x['r'] as Map)['items'] as List).map((i) => '${i['name']}${i['v'] == 'bad' ? ' (يضر)' : ''}').join('، ')}').join(' / ')}',
    );
  }
  return l.join(' ');
}
