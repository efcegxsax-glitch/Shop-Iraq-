// جدولي (website js/table.js and app._tbGet/_tbSummary/_tbTick): the weekly
// lecture timetable, kept on the phone under the same key and in the same
// shape as the website (isp:tb:<uid>):
//   { v:1, days:{0..6: 0 off-table | 1 school | 2 holiday}, times:[[start,end]],
//     subs:[{id,n,c,k}], cells:{day:[{s,t}|null]}, set:{n,start,len,gap},
//     rem:{on,before} }
// Days are JS getDay() numbers (0 Sunday .. 6 Saturday).
import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';

const tbNames = [
  'الأحد',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
];

/// Iraq's week starts on Saturday in the table.
const tbOrder = [6, 0, 1, 2, 3, 4, 5];
const tbColors = [
  '#0D9488', '#2563EB', '#7C3AED', '#DB2777', '#EA580C', '#16A34A', //
  '#CA8A04', '#0891B2', '#DC2626', '#4F46E5', '#65A30D', '#C026D3',
];
const _defaultSubs = [
  ('الإسلامية', 2), ('العربي', 4), ('الإنكليزي', 4), ('الرياضيات', 5), //
  ('الفيزياء', 4), ('الكيمياء', 4), ('الأحياء', 4),
];

int tbMins(Object? t) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch('${t ?? ''}');
  return m == null ? 0 : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

String tbHhmm(num n) {
  final v = ((n.round() % 1440) + 1440) % 1440;
  return '${(v ~/ 60).toString().padLeft(2, '0')}:${(v % 60).toString().padLeft(2, '0')}';
}

List<List<String>> tbMakeTimes(int n, String start, int len, int gap) => [
  for (var i = 0; i < n; i++)
    [
      tbHhmm(tbMins(start) + i * (len + gap)),
      tbHhmm(tbMins(start) + i * (len + gap) + len),
    ],
];

int _n(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

/// The timetable, as the website's JSON (a Map) with a few readers.
class Timetable {
  Timetable(this.j);
  final Map<String, dynamic> j;

  factory Timetable.blank() => Timetable({
    'v': 1,
    'days': {for (final g in tbOrder) '$g': g <= 4 ? 1 : (g == 5 ? 2 : 0)},
    'times': tbMakeTimes(6, '08:00', 45, 5),
    'subs': [
      for (var i = 0; i < _defaultSubs.length; i++)
        {
          'id': 's$i',
          'n': _defaultSubs[i].$1,
          'c': tbColors[i % tbColors.length],
          'k': _defaultSubs[i].$2,
        },
    ],
    'cells': <String, dynamic>{},
    'set': {'n': 6, 'start': '08:00', 'len': 45, 'gap': 5},
  });

  /// A valid saved one, or null (website _tbGet).
  static Timetable? parse(Object? o) {
    if (o is! Map || o['v'] != 1 || o['times'] is! List || o['subs'] is! List) {
      return null;
    }
    if (o['days'] == null || o['cells'] == null) return null;
    final m = jsonDecode(jsonEncode(o)) as Map<String, dynamic>;
    // a JS array saved for days/cells (all keys 0..6) comes back as a list
    for (final k in ['days', 'cells']) {
      if (m[k] is List) {
        final l = m[k] as List;
        m[k] = {
          for (var i = 0; i < l.length; i++)
            if (l[i] != null) '$i': l[i],
        };
      }
    }
    return Timetable(m);
  }

  Timetable copy() =>
      Timetable(jsonDecode(jsonEncode(j)) as Map<String, dynamic>);

  Map<String, dynamic> get _days => j['days'] as Map<String, dynamic>;
  int day(int g) => _n(_days['$g']);
  void setDay(int g, int v) => _days['$g'] = v;

  List<List<String>> get times => [
    for (final t in j['times'] as List) ['${(t as List)[0]}', '${t[1]}'],
  ];
  set times(List<List<String>> t) => j['times'] = t;

  List<Map<String, dynamic>> get subs => [
    for (final s in j['subs'] as List) (s as Map).cast<String, dynamic>(),
  ];
  set subs(List<Map<String, dynamic>> l) => j['subs'] = l;

  Map<String, dynamic> get set => (j['set'] as Map).cast<String, dynamic>();
  Map<String, dynamic> get cellsMap =>
      (j['cells'] as Map).cast<String, dynamic>();
  set cellsMap(Map<String, dynamic> c) => j['cells'] = c;

  Map<String, dynamic> get rem => {
    'on': false,
    'before': 10,
    ...?(j['rem'] as Map?)?.cast<String, dynamic>(),
  };
  set rem(Map<String, dynamic> r) => j['rem'] = r;

  Map<String, dynamic>? sub(Object? id) =>
      subs.where((s) => s['id'] == id).firstOrNull;

  /// The lecture at day g, period p ({s, t}) or null.
  Map<String, dynamic>? cell(int g, int p) {
    final l = cellsMap['$g'];
    if (l is! List || p >= l.length || l[p] is! Map) return null;
    return (l[p] as Map).cast<String, dynamic>();
  }

  void setCell(int g, int p, Map<String, dynamic>? c) {
    final l = List<dynamic>.from(
      cellsMap['$g'] is List ? cellsMap['$g'] as List : const [],
    );
    while (l.length < times.length) {
      l.add(null);
    }
    l[p] = c;
    j['cells'] = {...cellsMap, '$g': l};
  }

  List<int> get workDays => [
    for (final g in tbOrder)
      if (day(g) == 1) g,
  ];
  List<int> get shownDays => [
    for (final g in tbOrder)
      if (day(g) == 1 || day(g) == 2) g,
  ];
}

/// Spreads each subject's weekly lectures over the school days, a subject
/// once a day when it can (website distribute(), the same order of choices).
Map<String, List<Map<String, dynamic>?>> tbDistribute(Timetable d) {
  final days = d.workDays, n = d.times.length;
  final grid = <int, List<Map<String, dynamic>?>>{
    for (final g in days) g: List.filled(n, null),
  };
  if (days.isEmpty) return {};
  var subs = [
    for (final s in d.subs)
      if (_n(s['k']) > 0) (id: '${s['id']}', k: _n(s['k'])),
  ];
  final total = subs.fold(0, (a, s) => a + s.k), cap = days.length * n;
  if (total > cap) {
    final f = cap / total;
    subs = [
      for (final s in subs)
        (id: s.id, k: (s.k * f).floor() < 1 ? 1 : (s.k * f).floor()),
    ];
  }
  // JS sort is stable: keep the original order for equal k
  final idx = [for (var i = 0; i < subs.length; i++) i]
    ..sort((a, b) {
      final c = subs[b].k.compareTo(subs[a].k);
      return c != 0 ? c : a.compareTo(b);
    });
  int fill(int g) => grid[g]!.where((c) => c != null).length;
  for (final i in idx) {
    final s = subs[i];
    var last = -1, lastP = -1;
    for (var k = 0; k < s.k; k++) {
      final ok = days.where((g) => fill(g) < n).toList();
      if (ok.isEmpty) break;
      final fresh = ok
          .where((g) => !grid[g]!.any((c) => c != null && c['s'] == s.id))
          .toList();
      final pool = fresh.isNotEmpty ? fresh : ok;
      final order = [for (var q = 0; q < pool.length; q++) q];
      order.sort((x, y) {
        final a = pool[x], b = pool[y];
        var c = fill(a) - fill(b);
        if (c != 0) return c;
        c = (days.indexOf(b) - last).abs() - (days.indexOf(a) - last).abs();
        if (c != 0) return c;
        c = days.indexOf(a) - days.indexOf(b);
        return c != 0 ? c : x.compareTo(y);
      });
      final g = pool[order.first];
      final free = [
        for (var p = 0; p < n; p++)
          if (grid[g]![p] == null) p,
      ];
      final p = free.firstWhere((q) => q != lastP, orElse: () => free.first);
      grid[g]![p] = {'s': s.id, 't': ''};
      last = days.indexOf(g);
      lastP = p;
    }
  }
  // the same key order as a JS object (number keys ascending)
  final keys = grid.keys.toList()..sort();
  return {for (final k in keys) '$k': grid[k]!};
}

/// The lecture now, or the next one today (website _tbNow).
typedef TbNow = ({
  int day,
  int p,
  bool now,
  bool done,
  int left,
  Map<String, dynamic>? s,
  String at,
});

TbNow? tbNow(Timetable d, DateTime now) {
  final g = now.weekday % 7, m = now.hour * 60 + now.minute;
  if (d.day(g) != 1) return null;
  final t = d.times;
  for (var p = 0; p < t.length; p++) {
    final a = tbMins(t[p][0]),
        b = tbMins(t[p][1]),
        c = d.cell(g, p),
        s = c == null ? null : d.sub(c['s']);
    if (s == null) continue;
    if (m >= a && m < b) {
      return (
        day: g,
        p: p,
        now: true,
        done: false,
        left: b - m,
        s: s,
        at: t[p][0],
      );
    }
    if (m < a) {
      return (
        day: g,
        p: p,
        now: false,
        done: false,
        left: a - m,
        s: s,
        at: t[p][0],
      );
    }
  }
  return (day: g, p: -1, now: false, done: true, left: 0, s: null, at: '');
}

/// What the tutor reads (website _tbSummary).
String tbSummary(Timetable? d, DateTime now) {
  if (d == null) return '';
  String nm(Object? id) => '${d.sub(id)?['n'] ?? ''}';
  final t = d.times;
  List<String> dayL(int g) {
    final l = cellsOf(d, g);
    return [
      for (var i = 0; i < l.length; i++)
        if (l[i] != null && nm(l[i]!['s']).isNotEmpty)
          '${nm(l[i]!['s'])} (${i < t.length ? t[i][0] : ''})',
    ];
  }

  final work = d.workDays;
  final per = <String, int>{};
  var total = 0;
  for (final g in work) {
    for (final c in cellsOf(d, g)) {
      if (c != null && nm(c['s']).isNotEmpty) {
        per[nm(c['s'])] = (per[nm(c['s'])] ?? 0) + 1;
        total++;
      }
    }
  }
  if (total == 0) return '';
  final l = <String>[
    'جدول محاضراته الأسبوعي ($total محاضرة): ${work.map((g) {
      final x = dayL(g).map((e) => e.replaceAll(RegExp(r' \(.*\)'), '')).join('، ');
      return '${tbNames[g]}: ${x.isEmpty ? 'فاضي' : x}';
    }).join(' | ')}',
    'عدد محاضرات كل مادة بالأسبوع: ${per.entries.map((e) => '${e.key} ${e.value}').join('، ')}',
  ];
  final off = [
    for (var g = 0; g < 7; g++)
      if (d.day(g) == 2) tbNames[g],
  ];
  if (off.isNotEmpty) l.add('أيام العطلة: ${off.join('، ')}');
  final g = now.weekday % 7, tm = now.add(const Duration(days: 1)).weekday % 7;
  String tx(int x) => d.day(x) == 2
      ? 'عطلة'
      : d.day(x) == 1
      ? (dayL(x).isEmpty ? 'ماكو محاضرات' : dayL(x).join('، '))
      : 'مو من أيام جدوله';
  l.add(
    'اليوم (${tbNames[g]}): ${tx(g)}. باچر (${tbNames[tm]}): ${tx(tm)}. الساعة هسه ${now.hour}:${now.minute.toString().padLeft(2, '0')}.',
  );
  final s = l.join('\n');
  return s.length > 1000 ? s.substring(0, 1000) : s;
}

List<Map<String, dynamic>?> cellsOf(Timetable d, int g) {
  final l = d.cellsMap['$g'];
  if (l is! List) return const [];
  return [for (final c in l) c is Map ? c.cast<String, dynamic>() : null];
}

/// Saving, and the reminder a few minutes before each lecture while the
/// app is open (the website also pushes through its server when the phone
/// has the website's notifications; the app shows it inside the app).
class TimetableStore {
  TimetableStore._();
  static final instance = TimetableStore._();

  String get _key => 'isp:tb:${Auth.instance.uid ?? 'guest'}';

  Future<Timetable?> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return Timetable.parse(jsonDecode(p.getString(_key) ?? 'null'));
    } catch (_) {
      return null;
    }
  }

  /// Told after every save (the phone's own reminders are planned again).
  void Function()? onSaved;

  Future<void> save(Timetable? d) async {
    final p = await SharedPreferences.getInstance();
    if (d == null) {
      await p.remove(_key);
    } else {
      await p.setString(_key, jsonEncode(d.j));
    }
    onSaved?.call();
  }

  Future<void> clearSent() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('isp:tb:sent:${Auth.instance.uid ?? 'guest'}');
  }

  Timer? _t;

  /// [show] gets (title, body) once per lecture.
  void startReminders(void Function(String title, String body) show) {
    _t ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => tick(DateTime.now(), show),
    );
  }

  Future<void> tick(DateTime now, void Function(String, String) show) async {
    final d = await load();
    if (d == null || d.rem['on'] != true) return;
    final g = now.weekday % 7, min = now.hour * 60 + now.minute;
    if (d.day(g) != 1) return;
    final before = _n(d.rem['before']);
    final dayKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final p0 = await SharedPreferences.getInstance(),
        key = 'isp:tb:sent:${Auth.instance.uid ?? 'guest'}';
    Map sent = {};
    try {
      final v = jsonDecode(p0.getString(key) ?? '{}');
      if (v is Map) sent = v;
    } catch (_) {}
    if (sent['d'] != dayKey) sent = {'d': dayKey, 'p': {}};
    final t = d.times;
    for (var p = 0; p < t.length; p++) {
      final c = d.cell(g, p), sb = c == null ? null : d.sub(c['s']);
      if (sb == null || (sent['p'] as Map)['$p'] != null) continue;
      final at = tbMins(t[p][0]);
      if (min >= at - before && min < at) {
        (sent['p'] as Map)['$p'] = 1;
        await p0.setString(key, jsonEncode(sent));
        final left = at - min;
        final note = '${c!['t'] ?? ''}';
        show(
          'محاضرة ${sb['n']}${left > 0 ? ' بعد $left دقيقة' : ' هسه'}',
          'الساعة ${t[p][0]}${note.isNotEmpty ? ' - $note' : ''}. جهّز كتابك ودفترك.',
        );
        return;
      }
    }
  }
}
