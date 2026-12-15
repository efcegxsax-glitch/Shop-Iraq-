import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'models.dart';
import 'points.dart';

/// Shared parts of the two live map pages (js/app.js, js/maps.js):
/// حرب المحافظات (govWar/{week}/{gov} = {minutes, sessions}) and
/// غابة العراق (forest/govs/{gov} = {t, m}, forest/gold, forest/last).
/// focusLive/{uid} = {gov, until, dev} says who is studying right now.

num _n(Object? v) => v is num ? v : 0;

int _u32(int x) => x & 0xFFFFFFFF;
int _imul(int a, int b) {
  a = _u32(a);
  b = _u32(b);
  final lo = (a & 0xFFFF) * b;
  final hi = ((a >> 16) * b) & 0xFFFF;
  return _u32(lo + (hi << 16));
}

const botGovs = [
  ('بغداد', 8.8), ('نينوى', 4.0), ('البصرة', 3.1), ('ذي قار', 2.2),
  ('بابل', 2.1), ('السليمانية', 2.2), ('أربيل', 1.9), ('الأنبار', 1.9),
  ('ديالى', 1.7), ('كركوك', 1.7), ('صلاح الدين', 1.6), ('النجف', 1.5),
  ('واسط', 1.4), ('القادسية', 1.3), ('ميسان', 1.1), ('كربلاء', 1.3),
  ('دهوك', 1.4), ('المثنى', 0.85), ('حلبجة', 0.3), //
];
const botNames = [
  'علي', 'حسين', 'زينب', 'مريم', 'محمد', 'فاطمة', 'أحمد', 'نور', 'عباس',
  'رقية', 'حسن', 'سارة', 'مصطفى', 'زهراء', 'يوسف', 'آية', 'عمر', 'هبة',
  'كرار', 'دعاء', 'سجاد', 'ملاك', 'مرتضى', 'بنين', 'آرام', 'شيلان',
  'عبدالله', 'رسل', 'حيدر', 'تبارك', 'ياسر', 'غدير', 'منتظر', 'إسراء',
  'زيد', 'أسماء', //
];

typedef BotEvent = ({String g, String n, int m, int at});
typedef BotSim = ({
  Map<String, int> live,
  Map<String, int> trees,
  Map<String, int> mins,
  List<BotEvent> recent,
  int liveTotal,
  int treeTotal,
});

const BotSim emptySim = (
  live: {},
  trees: {},
  mins: {},
  recent: [],
  liveTotal: 0,
  treeTotal: 0,
);

/// Companions (website: forestBotSim): students simulated from
/// {on, n, level, since, seed} so the maps never feel empty. Every phone
/// works out the same numbers from the clock; nothing is written for them.
BotSim botSim(Object? cfg, int now) {
  if (cfg is! Map || cfg['on'] != true) return emptySim;
  final n = (_n(cfg['n']).floor()).clamp(0, 100).toInt();
  final since = cfg['since'] is num ? (cfg['since'] as num).toInt() : now;
  final seed = cfg['seed'] is num ? (cfg['seed'] as num).floor() : 1;
  final lvl =
      const {'calm': .6, 'normal': 1.0, 'busy': 1.45}[cfg['level']] ?? 1.0;
  const sl = 5400000;
  double hs(int a, int b) {
    var x = _u32(
      _imul(a ^ 0x9e3779b9, 374761393) +
          _imul(b, 668265263) +
          _imul(seed, 1013904223),
    );
    x = _imul(x ^ (x >> 13), 1274126177);
    return _u32(x ^ (x >> 16)) / 4294967296;
  }

  final tw = botGovs.fold<double>(0, (s, g) => s + g.$2);
  double pHour(int t) {
    final hr = ((t / 3600000 + 3) % 24).floor();
    return hr < 2
        ? .14
        : hr < 7
        ? .02
        : hr < 12
        ? .16
        : hr < 16
        ? .24
        : .42;
  }

  final live = <String, int>{}, trees = <String, int>{}, mins = <String, int>{};
  final recent = <BotEvent>[];
  var liveTotal = 0, treeTotal = 0;
  for (var i = 0; i < n; i++) {
    final off = (hs(i, 4) * sl).floor();
    final k0 = ((since - off) / sl).floor(), k1 = ((now - off) / sl).floor();
    var pick = hs(i, 1) * tw;
    var g = botGovs.first.$1;
    for (final (name, w) in botGovs) {
      pick -= w;
      if (pick <= 0) {
        g = name;
        break;
      }
    }
    final who = botNames[(hs(i, 2) * botNames.length).floor()];
    final energy = .6 + .8 * hs(i, 3);
    for (var k = k0; k <= k1; k++) {
      final ts = k * sl + off;
      if (hs(i * 7919 + 11, k) > pHour(ts + sl ~/ 2) * lvl * energy) continue;
      final dur = const [25, 45, 60][(hs(i + 3, k * 3 + 1) * 3).floor()];
      final start = ts + (hs(i + 5, k * 5 + 2) * (sl - dur * 60000)).floor();
      final end = start + dur * 60000;
      if (start < since || start > now) continue;
      if (now < end) {
        live[g] = (live[g] ?? 0) + 1;
        liveTotal++;
      } else {
        trees[g] = (trees[g] ?? 0) + 1;
        mins[g] = (mins[g] ?? 0) + dur;
        treeTotal++;
        if (now - end < 180000) recent.add((g: g, n: who, m: dur, at: end));
      }
    }
  }
  recent.sort((a, b) => a.at.compareTo(b.at));
  return (
    live: live,
    trees: trees,
    mins: mins,
    recent: recent,
    liveTotal: liveTotal,
    treeTotal: treeTotal,
  );
}

/// The study week runs Saturday to Friday (website: _weekStart).
DateTime weekStart(DateTime d) {
  final x = DateTime(d.year, d.month, d.day);
  return DateTime(x.year, x.month, x.day - (x.weekday % 7 + 1) % 7);
}

/// Who is studying right now, by governorate.
Map<String, int> liveCounts(Object? raw, int now) {
  final c = <String, int>{};
  if (raw is Map) {
    for (final v in raw.values) {
      if (v is Map &&
          iraqGovernorates.contains(v['gov']) &&
          _n(v['until']) > now) {
        c['${v['gov']}'] = (c['${v['gov']}'] ?? 0) + 1;
      }
    }
  }
  return c;
}

/// "ل" + name, joining "ال" the Arabic way (للبصرة, not لالبصرة).
String toGov(String g) => g.startsWith('ال') ? 'لل${g.substring(2)}' : 'ل$g';

String hrs(num m) => m >= 60 ? '${(m / 6).round() / 10} ساعة' : '$m دقيقة';

String fmtLeft(int ms) {
  final s = math.max(0, ms ~/ 1000);
  String p(int n) => n.toString().padLeft(2, '0');
  final d = s ~/ 86400;
  return '${d > 0 ? '$d يوم ' : ''}\u2066${p(s % 86400 ~/ 3600)}:${p(s % 3600 ~/ 60)}:${p(s % 60)}\u2069';
}

String mmss(int ms) {
  final s = (ms / 1000).ceil().clamp(0, 1 << 30);
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

String forestStage(double p) => p < .1
    ? 'بذرة'
    : p < .35
    ? 'برعم'
    : p < .7
    ? 'شتلة'
    : p < 1
    ? 'شجرة صغيرة'
    : 'شجرة';

String warStage(double p) => p < .15
    ? 'تجهيز'
    : p < .4
    ? 'قصف'
    : p < .75
    ? 'تقدّم'
    : p < 1
    ? 'اقتحام'
    : 'نصر';

bool goldenNow(int t) {
  final w = goldenWindow(t);
  return t >= w.start && t < w.end;
}

final _rnd = math.Random();

/// Minutes until the next "still studying?" check: the first comes sooner,
/// and more often in the golden hour (website: _frGap).
int liveGap(bool first, int now) =>
    ((goldenNow(now)
                ? 4 + _rnd.nextDouble() * 3
                : first
                ? 4 + _rnd.nextDouble() * 4
                : 6 + _rnd.nextDouble() * 5) *
            60000)
        .round();

const liveDurs = [25, 45, 60, 90];
const liveCheckSec = 60, liveGraceMs = 3000;
const forestWords = [
  'شجرة',
  'نخلة',
  'غيمة',
  'نجمة',
  'وردة',
  'قمر',
  'نهر',
  'جبل',
];
const warWords = ['قلعة', 'راية', 'درع', 'سيف', 'حصن', 'نجمة', 'نسر', 'برج'];
const warPrize = 50;

/// One study session on a live page (the forest or the war).
class LiveRun {
  final int start, dur, minutes;
  final String g;
  int next;
  int shot = 0;
  int golden = 0;
  ({int until, String right, List<String> words, bool flip})? check;
  int? hiddenAt, hiddenWall;
  final steady = Stopwatch()..start();
  LiveRun(this.start, this.minutes, this.g, this.next) : dur = minutes * 60000;

  void ask(List<String> pool, int now) {
    final w = [...pool]..shuffle(_rnd);
    final three = w.take(3).toList();
    check = (
      until: now + liveCheckSec * 1000,
      right: three[_rnd.nextInt(3)],
      words: three,
      flip: _rnd.nextBool(),
    );
  }
}

/// Completed minutes count for the governorate this week (website:
/// _govWarAdd): govWar/{week}/{gov} and users/{uid}/govWarMine/{week}.
Future<void> govWarAdd(String gov, int minutes) async {
  final a = Auth.instance;
  if (gov.isEmpty || !a.signedIn || minutes <= 0) return;
  final wk = weekKey(DateTime.now());
  try {
    await a.transact('govWar/$wk/$gov', (cur) {
      final c = cur is Map ? cur : const {};
      return {
        'minutes': _n(c['minutes']) + minutes,
        'sessions': _n(c['sessions']) + 1,
      };
    });
  } catch (_) {}
  try {
    await a.transact('users/${a.uid}/govWarMine/$wk', (c) => _n(c) + minutes);
  } catch (_) {}
}

// ---------- real weather (Open-Meteo, free, no key) ----------

typedef GovWx = ({
  int code,
  double cc,
  double pr,
  double t,
  double rh,
  double ws,
  double wd,
  double dust,
  double pm,
  bool day,
});

/// [icon, label] for a governorate's weather (website: wxCodeInfo).
(IconData, String) wxInfo(GovWx v) {
  final c = v.code, dusty = math.max(v.dust, v.pm * .5);
  if (dusty > 320) return (Icons.air, 'عاصفة ترابية');
  if (c >= 95) return (Icons.thunderstorm_outlined, 'عاصفة رعدية');
  if ((c >= 71 && c <= 77) || c == 85 || c == 86) return (Icons.ac_unit, 'ثلج');
  if (c >= 80) return (Icons.water_drop_outlined, 'زخات مطر');
  if (c >= 61) return (Icons.water_drop_outlined, 'مطر');
  if (c >= 51) return (Icons.grain, 'رذاذ');
  if (c == 45 || c == 48) return (Icons.foggy, 'ضباب');
  if (dusty > 140) return (Icons.air, 'غبار');
  if (c == 3) return (Icons.cloud_outlined, 'غائم');
  if (c == 2) return (Icons.wb_cloudy_outlined, 'غائم جزئياً');
  return (
    v.day ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
    c == 1 ? 'صحو غالباً' : 'صحو',
  );
}

GovWx _wx(Map c, Map d) => (
  code: _n(c['weather_code']).toInt(),
  cc: _n(c['cloud_cover']).toDouble(),
  pr: _n(c['precipitation']).toDouble(),
  t: _n(c['temperature_2m']).toDouble(),
  rh: _n(c['relative_humidity_2m']).toDouble(),
  ws: _n(c['wind_speed_10m']).toDouble(),
  wd: _n(c['wind_direction_10m']).toDouble(),
  dust: _n(d['dust']).toDouble(),
  pm: _n(d['pm10']).toDouble(),
  day: c['is_day'] != 0,
);

/// One request for the centres of all governorates; kept 15 minutes.
/// [centers]: gov → (lat, lon).
Future<Map<String, GovWx>> loadIraqWeather(
  Map<String, (double, double)> centers,
) async {
  const key = 'isp_wx_flutter_v1';
  final p = await SharedPreferences.getInstance();
  Map<String, GovWx> parse(Map j) => {
    for (final e in (j['govs'] as Map).entries)
      '${e.key}': _wx(e.value['c'] as Map, e.value['d'] as Map),
  };
  try {
    final c = jsonDecode(p.getString(key) ?? 'null');
    if (c is Map &&
        DateTime.now().millisecondsSinceEpoch - _n(c['at']) < 15 * 60000) {
      return parse(c);
    }
  } catch (_) {}
  final names = centers.keys.toList();
  final lat = names.map((g) => centers[g]!.$1.toStringAsFixed(2)).join(',');
  final lon = names.map((g) => centers[g]!.$2.toStringAsFixed(2)).join(',');
  final a = await http
      .get(
        Uri.parse(
          'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon'
          '&current=temperature_2m,relative_humidity_2m,precipitation,weather_code,'
          'cloud_cover,cloud_cover_low,wind_speed_10m,wind_direction_10m,is_day'
          '&timezone=Asia%2FBaghdad',
        ),
      )
      .timeout(const Duration(seconds: 12));
  if (a.statusCode != 200) throw Exception('weather ${a.statusCode}');
  List q = const [];
  try {
    final r = await http
        .get(
          Uri.parse(
            'https://air-quality-api.open-meteo.com/v1/air-quality?latitude=$lat'
            '&longitude=$lon&current=dust,pm10',
          ),
        )
        .timeout(const Duration(seconds: 12));
    if (r.statusCode == 200) {
      final j = jsonDecode(r.body);
      q = j is List ? j : [j];
    }
  } catch (_) {}
  final j = jsonDecode(a.body);
  final arr = j is List ? j : [j];
  final govs = <String, Object>{};
  for (var i = 0; i < names.length && i < arr.length; i++) {
    govs[names[i]] = {
      'c': (arr[i] as Map)['current'] ?? const {},
      'd': i < q.length ? ((q[i] as Map)['current'] ?? const {}) : const {},
    };
  }
  final out = {'at': DateTime.now().millisecondsSinceEpoch, 'govs': govs};
  await p.setString(key, jsonEncode(out));
  return parse(out);
}
