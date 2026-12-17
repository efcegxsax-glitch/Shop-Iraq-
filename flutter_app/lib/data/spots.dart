import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as im;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'rtdb.dart';

// أماكن الدراسة (website js/spots.js): libraries, quiet cafés, study halls and university
// libraries in each governorate. Students suggest places (spotsPending, approved by the admin
// into spots), rate them (spotRates) and mark that they are studying there now (spotHere, for
// 3 hours). The student's location stays on the phone, only to sort by distance.

const spHereMs = 3 * 3600000;

/// type → (name, colour)
const spTypes = <String, (String, int)>{
  'lib': ('مكتبة', 0xFF2563EB),
  'cafe': ('مقهى هادئ', 0xFFB45309),
  'hall': ('قاعة دراسة', 0xFF7C3AED),
  'uni': ('مكتبة جامعة', 0xFF0F766E),
  'other': ('مكان ثاني', 0xFFE11D48),
};
const spFeats = <String, String>{
  'wifi': 'واي فاي',
  'power': 'كهرباء دائمة',
  'ac': 'تبريد',
  'quiet': 'هادئ',
  'coffee': 'مشروبات',
  'free': 'مجاني',
};
const spSex = <String, String>{'all': 'للجميع', 'f': 'للبنات', 'm': 'للأولاد'};

/// What to look for on Google Maps: (plural, singular).
const spGq = <String, (String, String)>{
  'lib': ('مكتبات', 'مكتبة'),
  'cafe': ('كافيهات', 'كافيه'),
  'hall': ('قاعات دراسية', 'قاعة دراسية'),
  'uni': ('مكتبات الجامعات', 'مكتبة جامعة'),
};

/// Each governorate's centre.
const spGovC = <String, (double, double)>{
  'بغداد': (33.3152, 44.3661),
  'البصرة': (30.5085, 47.7804),
  'نينوى': (36.345, 43.145),
  'أربيل': (36.1911, 44.0092),
  'السليمانية': (35.5613, 45.4309),
  'دهوك': (36.8671, 42.9885),
  'حلبجة': (35.1778, 45.9861),
  'كركوك': (35.4681, 44.3922),
  'الأنبار': (33.4206, 43.307),
  'صلاح الدين': (34.6071, 43.6782),
  'ديالى': (33.75, 44.6333),
  'بابل': (32.4637, 44.4196),
  'كربلاء': (32.616, 44.0249),
  'النجف': (32.0259, 44.3462),
  'واسط': (32.5128, 45.8182),
  'القادسية': (31.9929, 44.9253),
  'ذي قار': (31.0439, 46.2575),
  'ميسان': (31.8356, 47.144),
  'المثنى': (31.3099, 45.2806),
};

String spImgOk(Object? u) =>
    RegExp(r'^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$')
        .hasMatch('${u ?? ''}')
    ? '$u'
    : '';

String spFmtKm(double m) => m < 1000
    ? '${(m / 10).round() * 10} م'
    : '${(m / 1000).toStringAsFixed(m < 10000 ? 1 : 0)} كم';

/// Distance in metres (haversine).
double spHav((double, double) a, (double, double) b) {
  const r = 6371000.0, d = pi / 180;
  final dLa = (b.$1 - a.$1) * d, dLo = (b.$2 - a.$2) * d;
  final x =
      pow(sin(dLa / 2), 2) +
      cos(a.$1 * d) * cos(b.$1 * d) * pow(sin(dLo / 2), 2);
  return 2 * r * asin(sqrt(x));
}

int? spToMin(Object? hm) {
  final m = RegExp(r'^(\d\d):(\d\d)$').firstMatch('${hm ?? ''}');
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

String spHm12(Object? hm) {
  final t = spToMin(hm);
  if (t == null) return '';
  final h = (t ~/ 60) % 24, mm = (t % 60).toString().padLeft(2, '0');
  return '${h % 12 == 0 ? 12 : h % 12}:$mm${h < 12 ? ' ص' : ' م'}';
}

/// Open now, and when that changes (website openState). Null when the hours are unknown.
({bool open, bool soon, String txt})? spOpenState(Object? h, DateTime now) {
  if (h is! Map) return null;
  if (h['fri'] == true && now.weekday == DateTime.friday) {
    return (open: false, soon: false, txt: 'مسدود اليوم (الجمعة)');
  }
  if (h['a24'] == true) return (open: true, soon: false, txt: 'مفتوح 24 ساعة');
  final o = spToMin(h['o']), c = spToMin(h['c']);
  if (o == null || c == null) return null;
  final n = now.hour * 60 + now.minute;
  final open = c > o ? n >= o && n < c : n >= o || n < c;
  final soon = open
      ? ((c - n + 1440) % 1440) <= 45
      : ((o - n + 1440) % 1440) <= 45;
  return (
    open: open,
    soon: soon,
    txt: open
        ? '${soon ? 'يسد قريب · ' : 'مفتوح هسه · يسد '}${spHm12(h['c'])}'
        : '${soon ? 'يفتح قريب · ' : 'مسدود هسه · يفتح '}${spHm12(h['o'])}',
  );
}

/// The nearest governorate centre: (name, metres).
(String, double) spNearestGov((double, double) p) {
  var best = ('بغداد', double.infinity);
  for (final e in spGovC.entries) {
    final d = spHav(p, e.value);
    if (d < best.$2) best = (e.key, d);
  }
  return best;
}

class Spot {
  Spot(this.id, this.j);
  final String id;
  final Map j;
  String get n => '${j['n']}';
  String get t => spTypes.containsKey(j['t']) ? '${j['t']}' : 'other';
  String get g => '${j['g']}';
  double get lat => (j['lat'] as num).toDouble();
  double get lng => (j['lng'] as num).toDouble();
  (double, double) get ll => (lat, lng);
  bool get feat => j['feat'] == true;
  String get sex => '${j['sex'] ?? 'all'}';
  Map get h => j['h'] is Map ? j['h'] : const {};
  bool hasFeat(String k) => j['f'] is Map && (j['f'] as Map)[k] == true;
  String get img => spImgOk(j['img']);
  String get addr => '${j['addr'] ?? ''}';
  String get price => '${j['price'] ?? ''}';
  String get ph => '${j['ph'] ?? ''}';

  static Spot? parse(String id, Object? x) {
    if (x is! Map) return null;
    if ('${x['n'] ?? ''}'.isEmpty || !spGovC.containsKey(x['g'])) return null;
    if (x['lat'] is! num || x['lng'] is! num) return null;
    if (!(x['lat'] as num).isFinite || !(x['lng'] as num).isFinite) return null;
    return Spot(id, x);
  }
}

class SpRate {
  SpRate(this.n, this.avg, this.list);
  final int n;
  final double avg;
  final List<Map> list;
}

/// The list's filters (website s.on): open, `t_<type>`, `f_<feat>`, s_f, s_m.
typedef SpFilters = Map<String, bool>;

class SpotsStore extends ChangeNotifier {
  SpotsStore._();
  static final instance = SpotsStore._();

  Map<String, Spot> spots = {};
  Map rates = {}, here = {};
  final Map<String, String> full = {};
  bool loaded = false;
  Timer? _poll;
  int _users = 0;

  void listen() {
    _users++;
    refresh();
    _poll ??= Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  void stop() {
    if (--_users > 0) return;
    _users = 0;
    _poll?.cancel();
    _poll = null;
  }

  @visibleForTesting
  void setSample(Map s, {Map r = const {}, Map h = const {}}) {
    spots = _parse(s);
    rates = r;
    here = h;
    loaded = true;
    notifyListeners();
  }

  static Map<String, Spot> _parse(Object? v) {
    final out = <String, Spot>{};
    if (v is Map) {
      v.forEach((k, x) {
        final s = Spot.parse('$k', x);
        if (s != null) out[s.id] = s;
      });
    }
    return out;
  }

  Future<void> refresh() async {
    final r = await Future.wait(
      [
        Rtdb.instance.get('spots'),
        Rtdb.instance.get('spotRates'),
        Rtdb.instance.get('spotHere'),
      ].map((f) => f.catchError((_) => null)),
    );
    spots = _parse(r[0]);
    rates = r[1] is Map ? r[1] : {};
    here = r[2] is Map ? r[2] : {};
    loaded = true;
    notifyListeners();
  }

  List<Spot> inGov(String gov) =>
      spots.values.where((x) => x.g == gov).toList();

  SpRate rate(String id) {
    final r = rates[id] is Map ? rates[id] as Map : const {};
    final list = <Map>[
      for (final e in r.entries)
        if (e.value is Map &&
            (e.value as Map)['s'] is num &&
            (e.value as Map)['s'] >= 1 &&
            (e.value as Map)['s'] <= 5)
          {'u': '${e.key}', ...(e.value as Map)},
    ];
    final n = list.length;
    final avg = n == 0
        ? 0.0
        : list.fold<double>(0, (a, x) => a + (x['s'] as num)) / n;
    int at(Map x) => x['at'] is num ? (x['at'] as num).toInt() : 0;
    list.sort((a, b) => at(b).compareTo(at(a)));
    return SpRate(n, avg, list);
  }

  List<Map> hereAt(String id, [int? nowMs]) {
    final h = here[id] is Map ? here[id] as Map : const {};
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return [
      for (final e in h.entries)
        if (e.value is Map &&
            now -
                    ((e.value as Map)['t'] is num
                        ? ((e.value as Map)['t'] as num).toInt()
                        : 0) <
                spHereMs)
          {'u': '${e.key}', ...(e.value as Map)},
    ];
  }

  /// The governorate's places after the filters, sorted (website _spFiltered).
  List<Spot> filtered(
    String gov,
    SpFilters on,
    (double, double)? me,
    DateTime now,
  ) {
    final types = spTypes.keys.where((k) => on['t_$k'] == true).toList();
    final list = inGov(gov).where((x) {
      if (types.isNotEmpty && !types.contains(x.t)) return false;
      for (final k in spFeats.keys) {
        if (on['f_$k'] == true && !x.hasFeat(k)) return false;
      }
      if (on['s_f'] == true && x.sex == 'm') return false;
      if (on['s_m'] == true && x.sex == 'f') return false;
      if (on['open'] == true && spOpenState(x.h, now)?.open != true) {
        return false;
      }
      return true;
    }).toList();
    final ms = now.millisecondsSinceEpoch;
    final d = {for (final x in list) x.id: me == null ? 0.0 : spHav(me, x.ll)};
    final r = {for (final x in list) x.id: rate(x.id).avg};
    final hh = {for (final x in list) x.id: hereAt(x.id, ms).length};
    list.sort((a, b) {
      var c = (b.feat ? 1 : 0) - (a.feat ? 1 : 0);
      if (c != 0) return c;
      if (me != null) {
        c = d[a.id]!.compareTo(d[b.id]!);
        if (c != 0) return c;
      }
      c = hh[b.id]! - hh[a.id]!;
      if (c != 0) return c;
      c = r[b.id]!.compareTo(r[a.id]!);
      if (c != 0) return c;
      return a.n.compareTo(b.n);
    });
    return list;
  }

  Future<String> fullImg(String id) async {
    if (full[id] != null) return full[id]!;
    full[id] = '';
    try {
      full[id] = spImgOk(await Rtdb.instance.getFresh('spotImgs/$id'));
    } catch (_) {}
    return full[id]!;
  }

  static String _first(Map profile) {
    final s = '${profile['fullName'] ?? ''}'.trim();
    final f = s.isEmpty ? 'طالب' : s.split(' ').first;
    return f.length > 40 ? f.substring(0, 40) : f;
  }

  Future<bool> saveRate(Spot x, int s, String c, Map profile) async {
    final uid = Auth.instance.uid;
    if (uid == null) return false;
    c = c.trim();
    final o = <String, dynamic>{
      's': s,
      'n': _first(profile),
      'at': {'.sv': 'timestamp'},
      if (c.isNotEmpty) 'c': c.length > 200 ? c.substring(0, 200) : c,
    };
    final ok = await Auth.instance.putAs('spotRates/${x.id}/$uid', o);
    if (ok) {
      final m = rates[x.id] is Map ? Map.from(rates[x.id]) : {};
      m[uid] = {...o, 'at': DateTime.now().millisecondsSinceEpoch};
      rates = {...rates, x.id: m};
      notifyListeners();
    }
    return ok;
  }

  /// "I'm studying here now" on or off; one place at a time. Returns (ok, now here).
  Future<(bool, bool)> toggleHere(Spot x, Map profile) async {
    final uid = Auth.instance.uid;
    if (uid == null) return (false, false);
    final meHere = hereAt(x.id).any((h) => h['u'] == uid);
    final upd = <String, dynamic>{};
    for (final e in here.entries) {
      if (e.value is Map && (e.value as Map)[uid] != null) {
        upd['spotHere/${e.key}/$uid'] = null;
      }
    }
    if (!meHere) {
      upd['spotHere/${x.id}/$uid'] = {
        'n': _first(profile),
        't': {'.sv': 'timestamp'},
      };
    }
    if (!await Auth.instance.patchAs('', upd)) return (false, meHere);
    final h = <String, dynamic>{};
    here.forEach((k, v) {
      if (v is Map) h['$k'] = Map.from(v)..remove(uid);
    });
    if (!meHere) {
      (h[x.id] ??= <String, dynamic>{})[uid] = {
        'n': _first(profile),
        't': DateTime.now().millisecondsSinceEpoch,
      };
    }
    here = h;
    notifyListeners();
    return (true, !meHere);
  }

  /// Sends a suggested place for the admin to review. Returns the HTTP status (200 = sent).
  Future<int> submit(Map<String, dynamic> o, {String? fullImage}) async {
    final r = Random();
    final id =
        'p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${List.generate(4, (_) => r.nextInt(36).toRadixString(36)).join()}';
    final upd = <String, dynamic>{
      'spotsPending/$id': o,
      'spotsPendingImgs/$id': ?fullImage,
    };
    return Auth.instance.patchCode('', upd);
  }

  static Future<String> savedGov() async {
    final p = await SharedPreferences.getInstance();
    return p.getString('isp_sp_gov') ?? '';
  }

  static Future<void> saveGov(String g) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('isp_sp_gov', g);
  }
}

/// A JPEG data URL no longer than [limit] characters, the longest side at most [maxSide].
String? spShrink(Uint8List bytes, int maxSide, int quality, int limit) {
  final src = im.decodeImage(bytes);
  if (src == null) return null;
  var side = min(maxSide, max(src.width, src.height)), q = quality;
  for (var i = 0; i < 7; i++) {
    final k = side / max(src.width, src.height);
    final w = max(1, (src.width * k).round()),
        h = max(1, (src.height * k).round());
    final flat = im.Image(width: w, height: h);
    im.fill(flat, color: im.ColorRgb8(255, 255, 255));
    im.compositeImage(flat, im.copyResize(src, width: w, height: h));
    final out =
        'data:image/jpeg;base64,${base64Encode(im.encodeJpg(flat, quality: q))}';
    if (out.length <= limit) return out;
    side = (side * .8).round();
    q = max(45, q - 6);
  }
  return null;
}
