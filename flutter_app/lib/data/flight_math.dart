import 'dart:math' as math;

/// رحلة الطالب الجوية: the maths of a flight (js/flightmath.js), with no
/// dependency on the page. A flight is only {s: start (ms, server clock),
/// du: duration (ms), o: [lat, lng], d: [lat, lng]}: where the plane is,
/// how far it has gone and the time left all come from those and the
/// clock, so every phone sees the same plane.

const _rad = math.pi / 180, _deg = 180 / math.pi, _rKm = 6371.0088;

double fmClamp(num x, num a, num b) => (x < a ? a : (x > b ? b : x)).toDouble();

typedef LatLng = (double, double);

double haversine(LatLng a, LatLng b) {
  final dLat = (b.$1 - a.$1) * _rad, dLng = (b.$2 - a.$2) * _rad;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(a.$1 * _rad) *
          math.cos(b.$1 * _rad) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * _rKm * math.asin(math.min(1, math.sqrt(h)));
}

/// A point a fraction f of the way along the great circle from a to b.
LatLng gcPoint(LatLng a, LatLng b, double f) {
  final la1 = a.$1 * _rad,
      lo1 = a.$2 * _rad,
      la2 = b.$1 * _rad,
      lo2 = b.$2 * _rad;
  final d = haversine(a, b) / _rKm;
  if (d < 1e-9) return a;
  final A = math.sin((1 - f) * d) / math.sin(d),
      B = math.sin(f * d) / math.sin(d);
  final x =
      A * math.cos(la1) * math.cos(lo1) + B * math.cos(la2) * math.cos(lo2);
  final y =
      A * math.cos(la1) * math.sin(lo1) + B * math.cos(la2) * math.sin(lo2);
  final z = A * math.sin(la1) + B * math.sin(la2);
  return (
    math.atan2(z, math.sqrt(x * x + y * y)) * _deg,
    math.atan2(y, x) * _deg,
  );
}

/// The compass heading (0 = north, clockwise) at fraction f.
double gcHeading(LatLng a, LatLng b, double f) {
  const e = .002;
  final p = gcPoint(a, b, fmClamp(f - e, 0, 1)),
      q = gcPoint(a, b, fmClamp(f + e, 0, 1));
  final la1 = p.$1 * _rad, la2 = q.$1 * _rad, dl = (q.$2 - p.$2) * _rad;
  final y = math.sin(dl) * math.cos(la2);
  final x =
      math.cos(la1) * math.sin(la2) -
      math.sin(la1) * math.cos(la2) * math.cos(dl);
  return (math.atan2(y, x) * _deg + 360) % 360;
}

List<LatLng> gcPath(LatLng a, LatLng b, int n) => [
  for (var i = 0; i <= n; i++) gcPoint(a, b, i / n),
];

/// Slow at both ends (take-off and landing), faster in the middle.
const _ease = .55;
double warp(double x) => x <= 0
    ? 0
    : (x >= 1 ? 1 : x - (_ease * math.sin(2 * math.pi * x)) / (2 * math.pi));
const boardMs = 4000;

class Flight {
  final String fid;
  final int s, du;
  final LatLng o, d;
  final String on, dn, sty;
  final bool sh;
  final int? n;
  const Flight({
    required this.fid,
    required this.s,
    required this.du,
    required this.o,
    required this.d,
    this.on = '',
    this.dn = '',
    this.sty = 'modern',
    this.sh = false,
    this.n,
  });
  Flight withStart(int s2) => Flight(
    fid: fid,
    s: s2,
    du: du,
    o: o,
    d: d,
    on: on,
    dn: dn,
    sty: sty,
    sh: sh,
    n: n,
  );

  Map<String, Object> toJson() => {
    'fid': fid, 's': s, 'du': du, 'o': [o.$1, o.$2], 'd': [d.$1, d.$2],
    'on': on, 'dn': dn, 'sty': sty, 'sh': sh, //
  };
  static Flight? fromJson(Object? j) {
    if (j is! Map || j['o'] is! List || j['d'] is! List) return null;
    final o = j['o'] as List, d = j['d'] as List;
    return Flight(
      fid: '${j['fid']}',
      s: (j['s'] as num).toInt(),
      du: (j['du'] as num).toInt(),
      o: ((o[0] as num).toDouble(), (o[1] as num).toDouble()),
      d: ((d[0] as num).toDouble(), (d[1] as num).toDouble()),
      on: '${j['on'] ?? ''}',
      dn: '${j['dn'] ?? ''}',
      sty: '${j['sty'] ?? 'modern'}',
      sh: j['sh'] == true,
    );
  }
}

typedef FlightState = ({
  double x,
  double p,
  int el,
  int left,
  double dist,
  double distLeft,
  LatLng pos,
  double head,
  double bank,
  String status,
  int end,
});

/// Everything the screen shows about a flight at the moment [now].
FlightState stateAt(Flight f, int now) {
  final du = math.max(1, f.du),
      el = now - f.s,
      x = fmClamp(el / du, 0, 1),
      p = warp(x);
  final dist = haversine(f.o, f.d);
  final pos = gcPoint(f.o, f.d, p), head = gcHeading(f.o, f.d, p);
  final h2 = gcHeading(f.o, f.d, warp(fmClamp(x + .004, 0, 1)));
  var turn = h2 - head;
  if (turn > 180) turn -= 360;
  if (turn < -180) turn += 360;
  final bank = fmClamp(turn * 9 + math.sin(now / 2300) * 1.6, -28, 28);
  var status = 'flying';
  if (el < 0) {
    status = 'prepare';
  } else if (el < boardMs) {
    status = 'boarding';
  } else if (x >= 1) {
    status = 'done';
  } else if (x > .965) {
    status = 'landing';
  }
  return (
    x: x,
    p: p,
    el: math.max(0, el),
    left: math.max(0, du - el),
    dist: dist,
    distLeft: dist * (1 - p),
    pos: pos,
    head: head,
    bank: bank,
    status: status,
    end: f.s + du,
  );
}

/// Altitude and speed on the screen: take-off, cruise, landing.
({int alt, int spd}) flightSim(FlightState st) {
  final x = st.x,
      up = fmClamp(x / .12, 0, 1),
      down = fmClamp((1 - x) / .12, 0, 1),
      k = math.min(up, down);
  final sm = k * k * (3 - 2 * k);
  return (
    alt: (sm * 10500 / 50).round() * 50,
    spd: ((120 + sm * 700) / 5).round() * 5,
  );
}

// ---------- map cells (what a phone reads) ----------

const cellDeg = 4;
String cellKey(double lat, double lng) =>
    '${((fmClamp(lat, -89.99, 89.99) + 90) / cellDeg).floor()}_${((fmClamp(lng, -179.99, 179.99) + 180) / cellDeg).floor()}';

List<String> cellsForPath(LatLng a, LatLng b, [int cap = 14]) {
  final set = <String>{}, n = math.max(8, (haversine(a, b) / 80).ceil());
  for (var i = 0; i <= n; i++) {
    final p = gcPoint(a, b, i / n);
    set.add(cellKey(p.$1, p.$2));
  }
  return set.take(cap).toList();
}

List<String> cellsForBounds(
  double s0,
  double n0,
  double w0,
  double e0, [
  int cap = 16,
]) {
  final s = fmClamp(s0, -89.99, 89.99), n = fmClamp(n0, -89.99, 89.99);
  var w = w0, e = e0;
  if (e - w >= 360) {
    w = -179.99;
    e = 179.99;
  }
  final l0 = ((s + 90) / cellDeg).floor(), l1 = ((n + 90) / cellDeg).floor();
  final o0 = ((fmClamp(w, -179.99, 179.99) + 180) / cellDeg).floor();
  final o1 = ((fmClamp(e, -179.99, 179.99) + 180) / cellDeg).floor();
  final all = <(int, int)>[
    for (var la = l0; la <= l1; la++)
      for (var lo = o0; lo <= o1; lo++) (la, lo),
  ];
  if (all.length > cap) {
    final cl = (l0 + l1) / 2, co = (o0 + o1) / 2;
    double dd((int, int) x) =>
        math.pow(x.$1 - cl, 2) + math.pow(x.$2 - co, 2).toDouble();
    // stable, like the JS sort: ties keep their scan order
    final idx = {for (var i = 0; i < all.length; i++) all[i]: i};
    all.sort((x, y) {
      final c = dd(x).compareTo(dd(y));
      return c != 0 ? c : idx[x]!.compareTo(idx[y]!);
    });
    all.length = cap;
  }
  return [for (final c in all) '${c.$1}_${c.$2}'];
}

// ---------- Web Mercator ----------

typedef MapView = ({double lat, double lng, double z, double w, double h});

double worldSize(double z) => 256 * math.pow(2, z).toDouble();
double _mY(double lat) {
  final s = math.sin(fmClamp(lat, -85.05, 85.05) * _rad);
  return .5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
}

/// The pixel of a point in a w x h box showing view v.
(double, double) project(MapView v, double lat, double lng) {
  final ws = worldSize(v.z);
  final x = (lng / 360 + .5) * ws, y = _mY(lat) * ws;
  final x0 = (v.lng / 360 + .5) * ws, y0 = _mY(v.lat) * ws;
  var dx = x - x0;
  if (dx > ws / 2) {
    dx -= ws;
  } else if (dx < -ws / 2) {
    dx += ws;
  }
  return (v.w / 2 + dx, v.h / 2 + (y - y0));
}

LatLng unproject(MapView v, double px, double py) {
  final ws = worldSize(v.z);
  final x0 = (v.lng / 360 + .5) * ws, y0 = _mY(v.lat) * ws;
  final x = x0 + (px - v.w / 2),
      y = y0 + (py - v.h / 2),
      n = math.pi - (2 * math.pi * y) / ws;
  final sinh = (math.exp(n) - math.exp(-n)) / 2;
  return (_deg * math.atan(sinh), ((x / ws - .5) * 360 + 540) % 360 - 180);
}

/// Zoom and centre that fit points in a w x h box with padding (t, b, l, r).
({double lat, double lng, double z}) fitView(
  List<LatLng> pts,
  double w,
  double h,
  ({double t, double b, double l, double r}) pad, [
  double maxZ = 15,
]) {
  var la0 = 90.0, la1 = -90.0, lo0 = 360.0, lo1 = -360.0;
  for (final p in pts) {
    la0 = math.min(la0, p.$1);
    la1 = math.max(la1, p.$1);
    lo0 = math.min(lo0, p.$2);
    lo1 = math.max(lo1, p.$2);
  }
  final fw = math.max(1e-6, (lo1 - lo0) / 360),
      fh = math.max(1e-6, _mY(la0) - _mY(la1));
  final aw = math.max(40, w - pad.l - pad.r),
      ah = math.max(40, h - pad.t - pad.b);
  double log2(num x) => math.log(x) / math.ln2;
  final z = fmClamp(
    math.min(log2(aw / 256 / fw), log2(ah / 256 / fh)),
    2,
    maxZ,
  );
  final v = (lat: (la0 + la1) / 2, lng: (lo0 + lo1) / 2, z: z, w: w, h: h);
  final o = unproject(
    v,
    w / 2 - (pad.l - pad.r) / 2,
    h / 2 - (pad.t - pad.b) / 2,
  );
  return (lat: o.$1, lng: o.$2, z: z);
}

// ---------- names, numbers, clocks ----------

int fmHash(String s) {
  var h = 2166136261;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

int anonNo(String fid) => 100 + fmHash('n$fid') % 900;
String flightNo(String fid) => 'IRQ-${1000 + fmHash('f$fid') % 9000}';
String _p2(int n) => n.toString().padLeft(2, '0');
String fmtHMS(int ms) {
  final s = math.max(0, (ms / 1000).ceil());
  return '${_p2(s ~/ 3600)}:${_p2(s % 3600 ~/ 60)}:${_p2(s % 60)}';
}

String fmtDur(int ms) {
  final m = (ms / 60000).round(), h = m ~/ 60;
  return h > 0 ? '$h س ${m % 60 > 0 ? '${_p2(m % 60)} د' : ''}' : '$m د';
}

String fmtClock(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${_p2(d.hour)}:${_p2(d.minute)}';
}

String fmtKm(double km) =>
    '${km >= 100 ? km.round() : (km * 10).round() / 10} كم';

/// Privacy: a place on a ~1 km grid, "my location" on a ~11 km one.
double coarse(double v, bool my) {
  final step = my ? .1 : .01;
  return ((v / step).round() * step * 1000).round() / 1000;
}

int suggestMinutes(double km) =>
    math.max(10, ((km / 800 * 60 + 25) / 5).round() * 5);

String weatherText(int? c) => c == null
    ? ''
    : c == 0
    ? 'صافي'
    : c <= 3
    ? 'غائم جزئياً'
    : c <= 48
    ? 'ضباب'
    : c <= 67
    ? 'مطر'
    : c <= 77
    ? 'ثلج'
    : c <= 82
    ? 'زخات مطر'
    : 'عاصفة رعدية';

typedef Place = ({String name, double lat, double lng});

const List<Place> flPlaces = [
  (name: 'بغداد', lat: 33.3152, lng: 44.3661),
  (name: 'البصرة', lat: 30.5085, lng: 47.7835),
  (name: 'الموصل', lat: 36.34, lng: 43.13),
  (name: 'أربيل', lat: 36.1912, lng: 44.0092),
  (name: 'النجف', lat: 32.0, lng: 44.34),
  (name: 'كربلاء', lat: 32.616, lng: 44.024),
  (name: 'السليمانية', lat: 35.5613, lng: 45.4305),
  (name: 'كركوك', lat: 35.4681, lng: 44.3922),
  (name: 'الناصرية', lat: 31.05, lng: 46.26),
  (name: 'الرمادي', lat: 33.4258, lng: 43.2995),
  (name: 'دهوك', lat: 36.8679, lng: 42.9885),
  (name: 'الحلة', lat: 32.4833, lng: 44.4333),
  (name: 'الديوانية', lat: 31.9889, lng: 44.9258),
  (name: 'العمارة', lat: 31.8356, lng: 47.145),
  (name: 'الكوت', lat: 32.5128, lng: 45.8182),
  (name: 'السماوة', lat: 31.319, lng: 45.287),
  (name: 'تكريت', lat: 34.6071, lng: 43.6789),
  (name: 'بعقوبة', lat: 33.7467, lng: 44.6436),
  (name: 'حلبجة', lat: 35.1778, lng: 45.9861),
  (name: 'إسطنبول', lat: 41.0082, lng: 28.9784),
  (name: 'دبي', lat: 25.2048, lng: 55.2708),
  (name: 'عمّان', lat: 31.9454, lng: 35.9284),
  (name: 'الرياض', lat: 24.7136, lng: 46.6753),
  (name: 'الكويت', lat: 29.3759, lng: 47.9774),
  (name: 'طهران', lat: 35.6892, lng: 51.389),
  (name: 'القاهرة', lat: 30.0444, lng: 31.2357),
  (name: 'أنقرة', lat: 39.9334, lng: 32.8597),
  (name: 'بيروت', lat: 33.8938, lng: 35.5018),
  (name: 'باريس', lat: 48.8566, lng: 2.3522),
  (name: 'لندن', lat: 51.5074, lng: -0.1278),
  (name: 'برلين', lat: 52.52, lng: 13.405),
  (name: 'نيويورك', lat: 40.7128, lng: -74.006),
  (name: 'طوكيو', lat: 35.6762, lng: 139.6503), //
];

({Place place, double km})? nearestPlace(
  double lat,
  double lng, [
  double maxKm = 120,
]) {
  Place? best;
  var bd = 1e9;
  for (final p in flPlaces) {
    final d = haversine((lat, lng), (p.lat, p.lng));
    if (d < bd) {
      bd = d;
      best = p;
    }
  }
  return best != null && bd <= maxKm ? (place: best, km: bd) : null;
}

/// A name for a point, worked out on the phone: "near Basra".
String labelFor(double lat, double lng, [bool my = false]) {
  final n = nearestPlace(lat, lng, 90);
  if (my) return n != null ? 'موقعي (قرب ${n.place.name})' : 'موقعي الحالي';
  return n != null
      ? (n.km < 8 ? n.place.name : 'قرب ${n.place.name}')
      : 'نقطة على الخريطة';
}

String normAr(String s) => s
    .replaceAll(RegExp('[ً-ٟـ]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .toLowerCase()
    .trim();

List<Place> searchPresets(String q) {
  final n = normAr(q);
  if (n.isEmpty) return flPlaces.take(12).toList();
  return [
    for (final p in flPlaces)
      if (normAr(p.name).contains(n)) p,
  ];
}

// ---------- badges, from the list of finished flights ----------

/// A finished flight in the history.
typedef FlRec = ({
  String id,
  String on,
  String dn,
  int s,
  int du,
  int dist,
  String st,
});

final _iraq = {for (final p in flPlaces.take(19)) p.name};
Set<String> _iraqCities(List<FlRec> h) => {
  for (final x in h) ...[
    if (_iraq.contains(x.on)) x.on,
    if (_iraq.contains(x.dn)) x.dn,
  ],
};
bool _night(FlRec x) {
  final h = DateTime.fromMillisecondsSinceEpoch(x.s).hour;
  return h >= 21 || h < 5;
}

typedef FlBadge = ({String id, String n, String d, bool ok, double v});

List<FlBadge> flBadges(List<FlRec> hist) {
  final h = [
    for (final x in hist)
      if (x.st == 'done') x,
  ];
  final maxDist = h.fold<int>(0, (a, x) => math.max(a, x.dist));
  final maxDu = h.fold<int>(0, (a, x) => math.max(a, x.du));
  final cities = _iraqCities(h).length;
  final night = h.any(_night);
  return [
    (
      id: 'first',
      n: 'أول رحلة',
      d: 'أكمل رحلتك الأولى',
      ok: h.isNotEmpty,
      v: math.min(1, h.length).toDouble(),
    ),
    (
      id: 'ten',
      n: '10 رحلات',
      d: 'أكمل 10 رحلات',
      ok: h.length >= 10,
      v: math.min(1, h.length / 10),
    ),
    (
      id: 'far',
      n: 'مسافة طويلة',
      d: 'رحلة 1000 كم أو أكثر',
      ok: maxDist >= 1000,
      v: math.min(1, maxDist / 1000),
    ),
    (
      id: 'night',
      n: 'رحلة ليلية',
      d: 'ابدأ رحلة بين التاسعة ليلاً والخامسة فجراً',
      ok: night,
      v: night ? 1 : 0,
    ),
    (
      id: 'explorer',
      n: 'مستكشف العراق',
      d: 'سافر بين 6 مدن عراقية مختلفة',
      ok: cities >= 6,
      v: math.min(1, cities / 6),
    ),
    (
      id: 'marathon',
      n: 'ماراثون',
      d: 'رحلة ساعتين أو أكثر',
      ok: maxDu >= 7200000,
      v: math.min(1, maxDu / 7200000),
    ),
  ];
}
