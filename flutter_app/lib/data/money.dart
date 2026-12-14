import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';

// مصاريفي: the student's money manager, the same data and the same sums as
// the website's js/money.js, so both read each other's numbers:
//   { v, w: [{id, n, c, b}], x: [{i, t, a, w, w2?, c, n, d, g?, r?}],
//     bud: {t, c: {cat: limit}}, g: [{id, n, target, ic, due}],
//     rc: [{id, t, a, c, w, n, day, last, on}], nx, u }
// t: e = expense, i = income, m = move between wallets, g = goal saving.
// Kept on the phone, with a copy as a JSON string in userMoney/{uid}
// (the newest copy wins, as on the website).

typedef Cat = (String id, String name, int color);

const expenseCats = <Cat>[
  ('food', 'أكل وشرب', 0xFFF97316),
  ('cafe', 'كافيه ومطاعم', 0xFFB45309),
  ('transport', 'مواصلات', 0xFF2563EB),
  ('study', 'دراسة وقرطاسية', 0xFF0D9488),
  ('phone', 'موبايل وإنترنت', 0xFF7C3AED),
  ('rent', 'سكن وفواتير', 0xFF0891B2),
  ('clothes', 'ملابس', 0xFFDB2777),
  ('health', 'صحة', 0xFFDC2626),
  ('fun', 'ترفيه', 0xFFC026D3),
  ('gifts', 'هدايا', 0xFFEA580C),
  ('other', 'أخرى', 0xFF64748B),
];
const incomeCats = <Cat>[
  ('allow', 'مصروف من الأهل', 0xFF16A34A),
  ('salary', 'راتب أو شغل', 0xFF0D9488),
  ('gift', 'هدية', 0xFFDB2777),
  ('sell', 'بيع', 0xFF2563EB),
  ('oth', 'دخل آخر', 0xFF64748B),
];
const walletColors = [
  '#0F766E',
  '#2563EB',
  '#7C3AED',
  '#DB2777',
  '#EA580C',
  '#CA8A04',
];
const goalPresets = [
  ('مصاريف الجامعة', 'graduation-cap'),
  ('لابتوب', 'laptop'),
  ('سفرة', 'plane'),
  ('طوارئ', 'shield-check'),
  ('هدف ثاني', 'target'),
];
const moneyMonths = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

Cat catOf(String? id) {
  for (final c in [...expenseCats, ...incomeCats]) {
    if (c.$1 == id) return c;
  }
  return expenseCats.last;
}

// ----- small helpers (same as the website) -----
String _pad(int n) => n.toString().padLeft(2, '0');
String ymd(Object d) {
  final t = d is DateTime
      ? d
      : DateTime.fromMillisecondsSinceEpoch((d as num).toInt());
  return '${t.year}-${_pad(t.month)}-${_pad(t.day)}';
}

String ymOf(Object d) => ymd(d).substring(0, 7);
String todayStr() => ymd(DateTime.now());
DateTime? parseYmd(String? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s ?? '');
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), 12);
}

int dayDiff(Object a, Object b) =>
    (parseYmd(ymd(b))!.difference(parseYmd(ymd(a))!).inHours / 24).round();
int daysIn(String ym) {
  final p = ym.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1] + 1, 0).day;
}

String shiftYm(String ym, int k) {
  final p = ym.split('-').map(int.parse).toList();
  final d = DateTime(p[0], p[1] - 1 + k + 1, 1);
  return '${d.year}-${_pad(d.month)}';
}

String monthName(String ym) {
  final p = ym.split('-').map(int.parse).toList();
  return '${moneyMonths[p[1] - 1]} ${p[0]}';
}

String fmtMoney(num n) {
  final s = n.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${n < 0 && n.round() != 0 ? '-' : ''}$b';
}

String shortMoney(num n) {
  final v = n.abs().round();
  if (v >= 1000000) {
    return '${(v / 1e6).toStringAsFixed(v % 1000000 == 0 ? 0 : 1)}م';
  }
  if (v >= 1000) {
    return '${(v / 1e3).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}ألف';
  }
  return '$v';
}

/// Reads a typed amount: Arabic or Persian digits, commas, anything else ignored.
num parseMoney(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩', fa = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = ar.indexOf(ch), j = fa.indexOf(ch);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (RegExp(r'[\d.]').hasMatch(ch)) {
      b.write(ch);
    }
  }
  return num.tryParse(b.toString()) ?? 0;
}

String newId() {
  final r = Random();
  const a = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  return List.generate(6, (_) => a[r.nextInt(36)]).join() +
      t.substring(max(0, t.length - 3));
}

num _n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

// ----- the data -----

class MoneyData {
  final Map<String, dynamic> raw;
  MoneyData(this.raw);

  static MoneyData blank() => MoneyData({
    'v': 1,
    'w': [
      {'id': 'w1', 'n': 'كاش', 'c': walletColors[0], 'b': 0},
    ],
    'x': [],
    'bud': {'t': 0, 'c': {}},
    'g': [],
    'rc': [],
    'nx': '',
    'u': DateTime.now().millisecondsSinceEpoch,
    'ok': 0,
  });

  static MoneyData? fromJson(dynamic j) {
    if (j is! Map || j['w'] is! List || j['x'] is! List) return null;
    final m = Map<String, dynamic>.from(jsonDecode(jsonEncode(j)));
    m['g'] ??= [];
    m['rc'] ??= [];
    m['bud'] ??= {'t': 0, 'c': {}};
    if (m['bud']['c'] is! Map) m['bud']['c'] = {};
    if ((m['w'] as List).isEmpty) return null;
    return MoneyData(m);
  }

  List<Map> get wallets => (raw['w'] as List).cast<Map>();
  List<Map> get tx => (raw['x'] as List).cast<Map>();
  List<Map> get goals => (raw['g'] as List).cast<Map>();
  List<Map> get recurring => (raw['rc'] as List).cast<Map>();
  Map get budget => raw['bud'] as Map;
  num get budgetTotal => _n(budget['t']);
  Map get budgetCats => budget['c'] as Map;
  String get nextIncome => '${raw['nx'] ?? ''}';
  set nextIncome(String v) => raw['nx'] = v;
  int get updated => _n(raw['u']).toInt();

  Map? walletById(String? id) {
    for (final w in wallets) {
      if (w['id'] == id) return w;
    }
    return null;
  }

  static num effect(Map t, String wid) {
    final a = _n(t['a']);
    switch (t['t']) {
      case 'i':
        return t['w'] == wid ? a : 0;
      case 'e':
      case 'g':
        return t['w'] == wid ? -a : 0;
      case 'm':
        return (t['w'] == wid ? -a : 0) + (t['w2'] == wid ? a : 0);
    }
    return 0;
  }

  num walletBal(Map w) =>
      _n(w['b']) + tx.fold<num>(0, (s, t) => s + effect(t, '${w['id']}'));
  num get totalBal => wallets.fold<num>(0, (s, w) => s + walletBal(w));
  num goalSaved(Map g) => tx.fold<num>(
    0,
    (s, t) => s + (t['t'] == 'g' && t['g'] == g['id'] ? _n(t['a']) : 0),
  );
  List<Map> inMonth(String ym) =>
      tx.where((t) => ymOf(_n(t['d'])) == ym).toList();

  ({num inc, num exp, Map<String, num> by, int n}) monthStats(String ym) {
    num inc = 0, exp = 0;
    final by = <String, num>{};
    final l = inMonth(ym);
    for (final t in l) {
      if (t['t'] == 'i') {
        inc += _n(t['a']);
      } else if (t['t'] == 'e') {
        exp += _n(t['a']);
        by['${t['c']}'] = (by['${t['c']}'] ?? 0) + _n(t['a']);
      }
    }
    return (inc: inc, exp: exp, by: by, n: l.length);
  }

  num spentOn(String ds) => tx.fold<num>(
    0,
    (s, t) => s + (t['t'] == 'e' && ymd(_n(t['d'])) == ds ? _n(t['a']) : 0),
  );

  /// Daily allowance: the money on hand (plus today's spending) over the days
  /// until the next income; and how long the money lasts at the recent rate.
  ({num bal, int days, num base, num sp, num avg, int? runway, bool custom})
  plan([DateTime? at]) {
    final nowD = at ?? DateTime.now();
    final now = nowD.millisecondsSinceEpoch;
    final bal = totalBal;
    var end = parseYmd(nextIncome);
    if (end == null || dayDiff(now, end) < 1) {
      final ym = ymOf(now);
      end = parseYmd('$ym-${_pad(daysIn(ym))}')!.add(const Duration(days: 1));
    }
    final days = max(1, dayDiff(now, end));
    final sp = spentOn(ymd(now));
    final base = max<num>(0, bal + sp) / days;
    final since = now - 14 * 86400000;
    final first = tx.fold<num>(
      now,
      (m, t) => t['t'] == 'e' && _n(t['d']) < m ? _n(t['d']) : m,
    );
    final span = max(3, min(14, dayDiff(max(first, since), now) + 1));
    final last14 = tx.fold<num>(
      0,
      (s, t) => s + (t['t'] == 'e' && _n(t['d']) >= since ? _n(t['a']) : 0),
    );
    final avg = last14 / span;
    final nx = parseYmd(nextIncome);
    return (
      bal: bal,
      days: days,
      base: base,
      sp: sp,
      avg: avg,
      runway: avg > 0 ? (max<num>(0, bal) / avg).floor() : null,
      custom: nx != null && dayDiff(now, nx) >= 1,
    );
  }

  /// The tutor's notes, same wording and order as the website.
  List<({String k, String t})> insights() {
    final out = <({String k, String t})>[];
    void add(String k, String t) => out.add((k: k, t: t));
    if (tx.isEmpty) {
      add('tip', 'سجّل أول مصروف لك وأنا أتابعك وأقولك وين تروح فلوسك.');
      return out;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final p = plan();
    final ym = ymOf(now);
    final s = monthStats(ym);
    if (p.bal <= 0) {
      add(
        'bad',
        'رصيدك خلص أو سالب. شوف إذا مسجل كل دخلك، وقلل المصروف الجاي.',
      );
    } else if (p.runway != null && p.runway! < p.days) {
      add(
        'bad',
        'بمعدل صرفك فلوسك تكفي ${p.runway} يوم بس، وباقي ${p.days} يوم للمصروف الجاي. قلل شوية.',
      );
    } else if (p.runway != null) {
      add(
        'ok',
        'بمعدل صرفك الحالي فلوسك تكفيك ${p.runway! > 365 ? 'أكثر من سنة' : '${p.runway} يوم'}. وضعك مريح.',
      );
    }
    if (p.sp > p.base && p.base > 0) {
      add(
        'warn',
        'صرفت اليوم ${fmtMoney(p.sp)} وحدك اليومي ${fmtMoney(p.base)}. خفف باقي اليوم.',
      );
    }
    if (budgetTotal > 0) {
      final pct = s.exp / budgetTotal;
      final day = DateTime.now().day, dim = daysIn(ym);
      if (pct >= 1) {
        add('bad', 'تجاوزت ميزانية الشهر بـ ${fmtMoney(s.exp - budgetTotal)}.');
      } else if (pct >= .8) {
        add(
          'warn',
          'صرفت ${(pct * 100).round()}% من ميزانية الشهر وباقي ${dim - day} يوم.',
        );
      } else if (pct > day / dim + .2) {
        add(
          'warn',
          'صرفك أسرع من وتيرة الشهر: ${(pct * 100).round()}% من الميزانية بعد ${(day / dim * 100).round()}% من الشهر.',
        );
      }
    }
    budgetCats.forEach((k, lim) {
      final sp = s.by['$k'] ?? 0;
      if (_n(lim) > 0 && sp > _n(lim)) {
        add(
          'warn',
          'تجاوزت حد "${catOf('$k').$2}" بـ ${fmtMoney(sp - _n(lim))}.',
        );
      }
    });
    final keys = s.by.keys.toList()
      ..sort((a, b) => s.by[b]!.compareTo(s.by[a]!));
    if (keys.isNotEmpty &&
        s.exp > 0 &&
        s.by[keys.first]! / s.exp >= .4 &&
        s.exp > 20000) {
      add(
        'tip',
        '${(s.by[keys.first]! / s.exp * 100).round()}% من مصروفك هذا الشهر على "${catOf(keys.first).$2}". هذا أكبر باب تقدر توفر منه.',
      );
    }
    final w0 = now - 7 * 86400000, w1 = now - 14 * 86400000;
    num a = 0, b = 0;
    for (final t in tx) {
      if (t['t'] != 'e') continue;
      final d = _n(t['d']);
      if (d >= w0) {
        a += _n(t['a']);
      } else if (d >= w1) {
        b += _n(t['a']);
      }
    }
    if (b > 0 && a > b * 1.3) {
      add(
        'warn',
        'صرفك هالأسبوع أعلى من الأسبوع الماضي بـ ${((a / b - 1) * 100).round()}%.',
      );
    } else if (b > 0 && a < b * .8) {
      add(
        'ok',
        'أحسنت، صرفك هالأسبوع أقل من الأسبوع الماضي بـ ${((1 - a / b) * 100).round()}%.',
      );
    }
    final lastTx = tx.fold<num>(0, (m, t) => max(m, _n(t['d'])));
    final idle = dayDiff(lastTx, now);
    if (idle >= 3) {
      add(
        'tip',
        'ما سجلت شي من $idle أيام. سجل مصروفك حتى تبقى الأرقام صحيحة.',
      );
    }
    final open = goals.where((g) => goalSaved(g) < _n(g['target'])).toList()
      ..sort(
        (x, y) => (goalSaved(y) / _n(y['target'])).compareTo(
          goalSaved(x) / _n(x['target']),
        ),
      );
    if (open.isNotEmpty) {
      final g = open.first;
      add(
        'tip',
        'هدف "${g['n']}": وصلت ${(goalSaved(g) / _n(g['target']) * 100).round()}%، باقي ${fmtMoney(_n(g['target']) - goalSaved(g))}.',
      );
    }
    // stable: same rank keeps the order it was added in (as on the website)
    const rank = {'bad': 0, 'warn': 1, 'tip': 2, 'ok': 3};
    final idx = [for (var i = 0; i < out.length; i++) i]
      ..sort((a, b) {
        final r = rank[out[a].k]!.compareTo(rank[out[b].k]!);
        return r != 0 ? r : a.compareTo(b);
      });
    return [for (final i in idx) out[i]];
  }

  /// Repeating payments are added by themselves on their day.
  bool applyRecurring([DateTime? at]) {
    final now = at ?? DateTime.now();
    final cur = ymOf(now);
    var changed = false;
    for (final r in recurring) {
      if (r['on'] == null || r['on'] == 0 || r['on'] == false) continue;
      var guard = 0;
      while ('${r['last']}'.compareTo(cur) < 0 && guard++ < 24) {
        final ym = shiftYm('${r['last']}', 1);
        final day = min(_n(r['day']).toInt(), daysIn(ym));
        final when = parseYmd('$ym-${_pad(day)}')!;
        if (when.isAfter(now)) break;
        tx.add({
          'i': newId(),
          't': r['t'],
          'a': r['a'],
          'w': walletById('${r['w']}') != null ? r['w'] : wallets.first['id'],
          'c': r['c'],
          'n': r['n'],
          'd': when.millisecondsSinceEpoch,
          'r': r['id'],
        });
        r['last'] = ym;
        changed = true;
      }
    }
    return changed;
  }
}

// ----- storage: the phone, plus the copy in userMoney/{uid} -----

class MoneyStore {
  MoneyStore._();
  static final instance = MoneyStore._();
  bool _cloudOff = false;
  String? _pulled;

  String get _key => 'isp:mn:${Auth.instance.uid ?? 'guest'}';

  Future<MoneyData?> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      return MoneyData.fromJson(jsonDecode(p.getString(_key) ?? 'null'));
    } catch (_) {
      return null;
    }
  }

  Future<void> save(MoneyData d, {bool cloud = true}) async {
    d.raw['u'] = DateTime.now().millisecondsSinceEpoch;
    if (d.tx.length > 4000) {
      d.tx.sort((a, b) => _n(b['d']).compareTo(_n(a['d'])));
      d.raw['x'] = d.tx.sublist(0, 4000);
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(d.raw));
    if (cloud) await _push(d);
  }

  Future<void> _push(MoneyData d) async {
    final a = Auth.instance;
    if (!a.signedIn || _cloudOff) return;
    if (!await a.putAs('userMoney/${a.uid}', jsonEncode(d.raw))) {
      _cloudOff = true;
    }
  }

  /// The account's copy, when it is newer than the phone's. Same rule as the website.
  Future<MoneyData?> pull(MoneyData? mine) async {
    final a = Auth.instance;
    if (!a.signedIn || _cloudOff || _pulled == a.uid) return null;
    _pulled = a.uid;
    try {
      final v = await a.getAs('userMoney/${a.uid}');
      if (v == null) {
        if (mine != null) await _push(mine);
        return null;
      }
      final c = MoneyData.fromJson(jsonDecode('$v'));
      if (c != null && (mine == null || c.updated > mine.updated)) {
        await save(c, cloud: false);
        return c;
      }
      if (mine != null && c != null && mine.updated > c.updated) {
        await _push(mine);
      }
    } catch (_) {
      _cloudOff = true;
    }
    return null;
  }

  Future<void> reset() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
    final a = Auth.instance;
    if (a.signedIn && !_cloudOff) await a.putAs('userMoney/${a.uid}', null);
    _pulled = null;
  }
}
