// رحلة الطالب الجوية: the engine (website: js/flights.js). The camera, the
// plane, the route and the other students' planes, drawn over [TileMap]
// every frame. Every position comes from the clock (flight_math.dart), so
// nothing is sent while flying.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/flight_math.dart';
import '../data/flight_store.dart';
import 'tile_map.dart';

const _iraqBox = (s: 28.9, n: 37.6, w: 38.7, e: 48.9);
double _lerp(double a, double b, double t) => a + (b - a) * t;
double _ease(double t) => t < 0 ? 0 : (t > 1 ? 1 : t * t * (3 - 2 * t));

const flAccent = {
  'modern': Color(0xFF0EA5E9),
  'classic': Color(0xFFDC2626),
  'minimal': Color(0xFFF8FAFC),
};
const flStyles = {'modern': 'عصري', 'classic': 'كلاسيكي', 'minimal': 'بسيط'};

class FlReplay {
  FlReplay(this.rec);
  final Flight rec;
  double speed = 1, base = 0;
  bool paused = false;
}

typedef FlPin = ({double lat, double lng, String label, Color color});
typedef _Hit = ({
  double x,
  double y,
  double r,
  String? id,
  bool hero,
  List<FlOther>? cluster,
});
typedef FlView = ({double lat, double lng, double z});

class FlightScene {
  FlightScene(this.map);
  final TileMapController map;
  final _sw = Stopwatch()..start();
  double ms() => _sw.elapsedMicroseconds / 1000;
  int now() => FlightStore.instance.now();
  FlightStore get store => FlightStore.instance;

  Flight? hero;
  FlReplay? replay;
  String cam = 'free';
  double camT0 = 0;
  FlView? camGoal;
  LatLng? introFrom;
  double? zGoal;
  bool landZ = false;
  ({double t, double b, double l, double r}) pad = (
    t: 80,
    b: 220,
    l: 20,
    r: 20,
  );
  bool showOthers = false, perf = false, perfAuto = false;
  String filter = 'all';
  LatLng? me;
  List<FlPin> pins = [];
  (LatLng, LatLng)? preview;
  void Function(LatLng)? pick;
  final hits = <_Hit>[];

  /// Things the page wants to know: cam, tap-hero, tap-flight, tap-empty,
  /// perf, stunt.
  void Function(String name, [Object? data])? onEvent;
  void _emit(String n, [Object? d]) => onEvent?.call(n, d);

  bool get night => map.night;
  Flight? get heroFlight => replay?.rec ?? hero;
  FlightState? heroState() {
    final f = heroFlight;
    if (f == null) return null;
    final r = replay;
    return stateAt(f, r != null ? f.s + r.base.round() : now());
  }

  /// Dark map at night (19:00 to 05:00, the phone's clock).
  void autoNight() {
    final h = DateTime.now().hour;
    map.night = h >= 19 || h < 5;
  }

  // ---------- the camera ----------

  void setCam(String mode) {
    cam = mode;
    camT0 = ms();
    if (mode == 'overview') camGoal = routeView();
    _emit('cam', mode);
  }

  FlView? routeView() {
    final f = heroFlight;
    if (f == null) return null;
    return fitView([f.o, f.d], map.w, map.h, pad, 12);
  }

  /// The opening move: out from the departure city, the whole route, then
  /// onto the plane.
  void intro() {
    landZ = false;
    zGoal = null;
    cam = 'intro';
    camT0 = ms();
    final f = heroFlight;
    if (f == null) return;
    camGoal = routeView();
    introFrom = f.o;
    _emit('cam', 'intro');
  }

  double followZ(double goalZ) =>
      map.sat ? fmClamp(goalZ + 5, 11, 14) : fmClamp(goalZ + 2, 6.5, 11);

  void setSatellite(bool on) {
    map.sat = on;
    final rv = heroFlight != null ? routeView() : null;
    if (cam == 'follow' && rv != null) zGoal = followZ(rv.z);
    map.tick();
  }

  Offset visCenter() => Offset(
    pad.l + (map.w - pad.l - pad.r) / 2,
    pad.t + (map.h - pad.t - pad.b) / 2,
  );

  /// The map centre that puts [pos] in the middle of the visible part.
  LatLng shiftCenter(LatLng pos, double z) {
    final c = visCenter();
    final vv = (lat: pos.$1, lng: pos.$2, z: z, w: map.w, h: map.h);
    return unproject(
      vv,
      map.w / 2 - (c.dx - map.w / 2),
      map.h / 2 - (c.dy - map.h / 2),
    );
  }

  void _cameraStep(double dt, FlightState? hs) {
    if (hs == null || cam == 'free') return;
    final v = map.view;
    if (cam == 'intro') {
      final t = (ms() - camT0) / 1000;
      final g = camGoal ?? (lat: hs.pos.$1, lng: hs.pos.$2, z: 7.0);
      final zS = math.min(9.0, g.z + 2.6), zF = followZ(g.z);
      final from = introFrom ?? hs.pos;
      if (t < .9) {
        final k = _ease(t / .9);
        map.setView(
          _lerp(from.$1, g.lat, k),
          _lerp(from.$2, g.lng, k),
          _lerp(zS, g.z, k),
        );
      } else if (t < 1.7) {
        map.setView(g.lat, g.lng, g.z);
      } else if (t < 2.9) {
        final k = _ease((t - 1.7) / 1.2), z = _lerp(g.z, zF, k);
        final sc = shiftCenter(hs.pos, z);
        map.setView(_lerp(g.lat, sc.$1, k), _lerp(g.lng, sc.$2, k), z);
      } else {
        cam = 'follow';
        _emit('cam', 'follow');
      }
      return;
    }
    if (cam == 'follow') {
      final k = 1 - math.exp(-dt * 3.2), vc = visCenter();
      final p = project(v, hs.pos.$1, hs.pos.$2);
      final ll = unproject(
        v,
        v.w / 2 + (p.$1 - vc.dx),
        v.h / 2 + (p.$2 - vc.dy),
      );
      double? zz;
      final zg = zGoal;
      if (zg != null) {
        zz = _lerp(v.z, zg, 1 - math.exp(-dt * 2.4));
        if ((v.z - zg).abs() < .06) zGoal = null;
      } else if (hs.status == 'landing' && !landZ) {
        landZ = true;
        zGoal = math.min(16, followZ(routeView()?.z ?? 7) + 1.6);
      }
      var dLng = ll.$2 - v.lng;
      if (dLng > 180) dLng -= 360;
      if (dLng < -180) dLng += 360;
      map.setView(_lerp(v.lat, ll.$1, k), v.lng + dLng * k, zz);
    } else if (cam == 'overview') {
      final g = camGoal ?? routeView();
      if (g == null) return;
      final k = 1 - math.exp(-dt * 4);
      map.setView(
        _lerp(v.lat, g.lat, k),
        _lerp(v.lng, g.lng, k),
        _lerp(v.z, g.z, k),
      );
    }
  }

  /// The view moved: read the grid cells it covers (when shown).
  void syncCells() {
    if (!showOthers || replay != null) {
      store.stopCells();
      return;
    }
    final v = map.view;
    final tl = unproject(v, 0, 0), br = unproject(v, v.w, v.h);
    var w = tl.$2, e = br.$2;
    if (e < w) e += 360; // the view crosses the date line
    final span = v.w / worldSize(v.z) * 360;
    if (span >= 360) (w, e) = (-180, 180);
    store.watchCells(
      cellsForBounds(
        math.min(tl.$1, br.$1),
        math.max(tl.$1, br.$1),
        w,
        e > 180 ? 179.99 : e,
        v.z < 4.5 ? 16 : 10,
      ),
      heroId: hero?.fid,
      perf: perf,
    );
  }

  void setShowOthers(bool on) {
    showOthers = on;
    syncCells();
  }

  // ---------- tapping ----------

  void tap(Offset p) {
    final pk = pick;
    if (pk != null) {
      pick = null;
      pk(unproject(map.view, p.dx, p.dy));
      return;
    }
    _Hit? best;
    var bd = 34.0 * 34;
    for (final h in hits) {
      final d = math.pow(h.x - p.dx, 2) + math.pow(h.y - p.dy, 2);
      if (d < bd && d < math.pow(h.r + 14, 2)) {
        bd = d.toDouble();
        best = h;
      }
    }
    if (best == null) return _emit('tap-empty');
    final cl = best.cluster;
    if (cl != null) {
      final pts = [
        for (final o in cl) gcPoint(o.f.o, o.f.d, stateAt(o.f, now()).p),
      ];
      final g = fitView(
        pts.length > 1 ? pts : [pts[0], (pts[0].$1 + .5, pts[0].$2 + .5)],
        map.w,
        map.h,
        (t: 120, b: 260, l: 40, r: 40),
        11,
      );
      setCam('free');
      map.setView(g.lat, g.lng, g.z);
      return;
    }
    if (best.hero) {
      _emit('tap-hero');
    } else {
      _emit('tap-flight', best.id);
    }
  }

  // ---------- stunts: a roll, a spin, a wing wave, a dive ----------

  static const _stunts = {
    'roll': 2300,
    'spin': 2600,
    'wave': 2000,
    'dive': 2400,
  };
  ({String k, double t0, int dur})? _st;
  double _nextSt = 0;
  final _rnd = math.Random();

  bool stunt([String? kind]) {
    if (_st != null) return false;
    final ks = _stunts.keys.toList();
    final k = _stunts.containsKey(kind) ? kind! : ks[_rnd.nextInt(ks.length)];
    _st = (k: k, t0: ms(), dur: _stunts[k]!);
    _emit('stunt', k);
    return true;
  }

  ({double sx, double rot, double scale, double bank, double k, bool dive})?
  _stuntNow() {
    final st = _st;
    if (st == null) return null;
    final k = (ms() - st.t0) / st.dur;
    if (k >= 1) {
      _st = null;
      return null;
    }
    final e = _ease(k), s = math.sin(math.pi * k);
    return switch (st.k) {
      'roll' => (
        sx: math.cos(e * 4 * math.pi),
        rot: 0.0,
        scale: 1 + .12 * s,
        bank: 0.0,
        k: k,
        dive: false,
      ),
      'spin' => (
        sx: 1.0,
        rot: 360 * e,
        scale: 1 + .3 * s,
        bank: 0.0,
        k: k,
        dive: false,
      ),
      'wave' => (
        sx: 1.0,
        rot: 0.0,
        scale: 1.0,
        bank: 26 * math.sin(k * 6 * math.pi) * (1 - k),
        k: k,
        dive: false,
      ),
      _ => (sx: 1.0, rot: 0.0, scale: 1 + .5 * s, bank: 0.0, k: k, dive: true),
    };
  }

  // ---------- one frame ----------

  double _last = 0, _t = 0;
  final _ft = <double>[];

  /// Called by the page's ticker; moves the camera and asks for a repaint.
  void frame() {
    final t = ms();
    final dt = math.min(.1, (t - (_last == 0 ? t : _last)) / 1000);
    _last = t;
    _dt = dt;
    if (t > 6000 && !perf && !perfAuto) {
      _ft.add(dt);
      if (_ft.length > 150) _ft.removeAt(0);
      if (_ft.length == 150) {
        final m = ([..._ft]..sort())[75];
        if (m > .042) {
          perfAuto = true;
          perf = true;
          _emit('perf', true);
        }
      }
    }
    final r = replay;
    if (r != null && !r.paused) {
      r.base = math.min(r.rec.du + 2000.0, r.base + dt * 1000 * r.speed);
    }
    _cameraStep(dt, heroState());
    map.tick();
  }

  double _dt = 0;

  void paint(Canvas g, Size size) {
    _t = ms();
    final v = map.view, t = _t, dt = _dt, nw = now();
    final hs = heroState(), f = heroFlight;
    hits.clear();
    final pv = preview;
    if (pv != null && f == null) {
      _dashed(
        g,
        [for (final p in gcPath(pv.$1, pv.$2, 64)) _px(v, p)],
        [7, 8],
        0,
        Paint()
          ..color = const Color(0xFF38BDF8).withValues(alpha: .9)
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
    if (hs != null && f != null) _drawRoute(g, v, f, hs);
    final follow = cam == 'follow' || cam == 'intro';
    if (hs != null &&
        follow &&
        (hs.status == 'flying' || hs.status == 'landing')) {
      _drawClouds(
        g,
        v.w,
        v.h,
        hs.head,
        dt,
        fmClamp(hs.left / 9000, .12, 1) *
            fmClamp(hs.el / 7000, 0, 1) *
            fmClamp(1.5 - (v.z - 9) / 5, .25, 1),
      );
    }
    if (hs != null && follow && hs.status == 'flying') {
      _drawStreaks(
        g,
        v.w,
        v.h,
        hs.head,
        dt,
        fmClamp(hs.left / 9000, .1, 1) *
            fmClamp(hs.el / 7000, 0, 1) *
            fmClamp(1.4 - (v.z - 8) / 6, .35, 1),
      );
    }
    if (f != null && hs != null) _drawFlow(g, v, f, hs, t);
    if (hs != null &&
        hs.status == 'flying' &&
        replay == null &&
        cam == 'follow') {
      if (_nextSt == 0) {
        _nextSt = ms() + 25000;
      } else if (ms() > _nextSt && _st == null) {
        stunt('wave');
        _nextSt = ms() + 40000 + _rnd.nextDouble() * 50000;
      }
    }
    _drawOthers(g, v, nw);
    if (f != null && hs != null) _drawHero(g, v, f, hs, t);
    for (final p in pins) {
      final q = project(v, p.lat, p.lng);
      _pin(g, q.$1, q.$2, p.label, p.color);
    }
  }

  Offset _px(MapView v, LatLng p) {
    final q = project(v, p.$1, p.$2);
    return Offset(q.$1, q.$2);
  }

  Path _arc(MapView v, Flight f, double a, double b, int n) {
    final path = Path();
    for (var i = 0; i <= n; i++) {
      final q = _px(v, gcPoint(f.o, f.d, a + (b - a) * (i / n)));
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    return path;
  }

  void _drawRoute(Canvas g, MapView v, Flight f, FlightState hs) {
    final p = hs.p;
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..strokeWidth = w
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (p > .004) {
      g.drawPath(
        _arc(v, f, 0, p, math.max(6, (p * 40).round())),
        line(night ? const Color(0x9994A3B8) : const Color(0xA664748B), 3),
      );
    }
    if (p < .999) {
      final path = _arc(v, f, p, 1, 40);
      g.drawPath(path, line(const Color(0x59020617), 6.5));
      g.drawPath(
        path,
        line(night ? const Color(0xFF38BDF8) : const Color(0xFF0EA5E9), 4),
      );
    }
  }

  /// Pulses of light running along the route ahead of the plane.
  void _drawFlow(Canvas g, MapView v, Flight f, FlightState hs, double t) {
    if (hs.status == 'done' || hs.p >= .999) return;
    final a = hs.p, b = math.min(1.0, hs.p + .22);
    final pts = [
      for (var i = 0; i <= 18; i++)
        _px(v, gcPoint(f.o, f.d, a + (b - a) * (i / 18))),
    ];
    _dashed(
      g,
      pts,
      [2, 15],
      -((t / 1000) * 26) % 17,
      Paint()
        ..color = Colors.white.withValues(alpha: .9)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawHero(Canvas g, MapView v, Flight f, FlightState hs, double t) {
    final done = hs.status == 'done';
    // contrail
    if (hs.status != 'boarding' && hs.status != 'prepare' && !done) {
      final n = perf ? 5 : 12;
      for (var i = n; i >= 1; i--) {
        final step = .0042 * (1 + v.z / 8);
        final q = _px(v, gcPoint(f.o, f.d, math.max(0, hs.p - i * step)));
        final p = _px(v, gcPoint(f.o, f.d, math.max(0, hs.p - (i - 1) * step)));
        g.drawLine(
          q,
          p,
          Paint()
            ..color = Colors.white.withValues(alpha: .5 * (1 - i / (n + 1)))
            ..strokeWidth = _lerp(1, 3.4, 1 - i / n)
            ..strokeCap = StrokeCap.round,
        );
        if (!perf && v.z >= 7.5) {
          final s = p - q, l = s.distance == 0 ? 1 : s.distance;
          final off =
              fmClamp(_lerp(46, 92, fmClamp((v.z - 5) / 6, 0, 1)), 40, 96) * .3;
          final nn = Offset(-s.dy / l * off, s.dx / l * off);
          final pt = Paint()
            ..color = Colors.white.withValues(alpha: .22 * (1 - i / (n + 1)))
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round;
          g.drawLine(q + nn, p + nn, pt);
          g.drawLine(q - nn, p - nn, pt);
        }
      }
    }
    // end points
    final po = _px(v, f.o), pd = _px(v, f.d);
    _pin(g, po.dx, po.dy, f.on, const Color(0xFF0EA5E9));
    _pin(g, pd.dx, pd.dy, f.dn, const Color(0xFF22C55E));
    if (!perf && !done) {
      _cityRing(g, pd, const Color(0xFF22C55E), t, 0);
      if (hs.p < .25) _cityRing(g, po, const Color(0xFF0EA5E9), t, .5);
    }
    if (done) {
      final k = (ms() % 2200) / 2200;
      g.drawCircle(
        pd,
        10 + k * 46,
        Paint()
          ..color = const Color(0xFF22C55E).withValues(alpha: 1 - k)
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );
    }
    // the plane: rises from the apron at the start, settles at the end
    final p = _px(v, hs.pos);
    final born = fmClamp(hs.el / 3500, 0, 1),
        land = done ? 0.0 : fmClamp(hs.left / 5000, 0, 1);
    final alt = math.min(_ease(born), done ? 0.0 : 1.0) * (.35 + .65 * land);
    final size =
        fmClamp(_lerp(46, 92, fmClamp((v.z - 5) / 6, 0, 1)), 40, 96) *
        (.84 + .16 * _ease(born)) *
        (.92 + .08 * land);
    final spawn = replay != null ? 1.0 : _ease(born);
    final tm = DateTime.now().millisecondsSinceEpoch.toDouble();
    final sway = hs.status == 'flying'
        ? math.sin(tm / 1500) * 3.2 + math.sin(tm / 620) * 1.1
        : 0.0;
    final breathe = 1 + math.sin(tm / 1100) * .012;
    final sn = _stuntNow();
    final px = p.dx + math.sin(tm / 900) * .7,
        py = p.dy + math.cos(tm / 1300) * .7;
    if (sn != null) _drawSparks(g, px, py, sn.k, size, _st?.k);
    drawPlane(
      g,
      px,
      py,
      hs.head + (sn?.rot ?? 0),
      size * breathe * (sn?.scale ?? 1),
      sn != null && sn.bank != 0 ? sn.bank : hs.bank + sway,
      f.sty,
      fmClamp(.15 + spawn, 0, 1),
      alt *
          size *
          .34 *
          (1 + math.sin(tm / 1700) * .06) *
          (sn != null && sn.dive ? 1 + 1.6 * math.sin(math.pi * sn.k) : 1),
      sx: sn?.sx ?? 1,
    );
    _lights(g, p.dx, p.dy, hs.head, size, tm);
    hits.add((
      x: p.dx,
      y: p.dy,
      r: size / 2,
      id: null,
      hero: true,
      cluster: null,
    ));
  }

  void _cityRing(Canvas g, Offset c, Color color, double t, double phase) {
    final k = (t / 2600 + phase) % 1;
    g.drawCircle(
      c,
      8 + k * 34,
      Paint()
        ..color = color.withValues(alpha: .55 * (1 - k))
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  void _lights(
    Canvas g,
    double x,
    double y,
    double head,
    double size,
    double now,
  ) {
    final rot = head * math.pi / 180, c = math.cos(rot), s = math.sin(rot);
    final wx = size * .34, wy = size * .1;
    for (final d in [
      (-wx, wy, const Color(0xFFFF3B3B)),
      (wx, wy, const Color(0xFF2CFF7A)),
    ]) {
      g.drawCircle(
        Offset(x + d.$1 * c - d.$2 * s, y + d.$1 * s + d.$2 * c),
        night ? 2.4 : 1.6,
        Paint()..color = d.$3.withValues(alpha: night ? .95 : .55),
      );
    }
    if (night && now % 1400 < 120) {
      g.drawCircle(
        Offset(x, y + size * .02),
        3,
        Paint()..color = Colors.white.withValues(alpha: .95),
      );
    }
  }

  void _drawSparks(
    Canvas g,
    double x,
    double y,
    double k,
    double size,
    String? kind,
  ) {
    final n = perf ? 8 : 18;
    for (var i = 0; i < n; i++) {
      final a = (i / n) * 6.2832 + k * 3, ph = (k * 1.4 + i * .173) % 1;
      final r = size * (.2 + .9 * ph), al = 1 - ph;
      g.drawCircle(
        Offset(x + math.cos(a) * r, y + math.sin(a) * r),
        1.6 + 2 * al,
        Paint()
          ..color =
              (i % 3 == 0
                      ? const Color(0xFFFDE047)
                      : i % 3 == 1
                      ? const Color(0xFF38BDF8)
                      : Colors.white)
                  .withValues(alpha: al * .9),
      );
    }
    if (kind == 'spin') {
      g.drawCircle(
        Offset(x, y),
        size * (.4 + .5 * k),
        Paint()
          ..color = Colors.white.withValues(alpha: .5 * (1 - k))
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );
    }
  }

  // ---------- other students' planes ----------

  bool passFilter(FlOther o, FlightState st) {
    bool inb(LatLng p) =>
        p.$1 >= _iraqBox.s &&
        p.$1 <= _iraqBox.n &&
        p.$2 >= _iraqBox.w &&
        p.$2 <= _iraqBox.e;
    return switch (filter) {
      'iraq' => inb(o.f.o) || inb(o.f.d),
      'mine' => false,
      'near' => haversine(me ?? (map.lat, map.lng), st.pos) < 300,
      'active' => st.status != 'done',
      'done' => st.status == 'done',
      _ => true,
    };
  }

  void _drawOthers(Canvas g, MapView v, int now) {
    if (!showOthers || replay != null) return;
    final near = <({FlOther o, FlightState st, double x, double y})>[];
    final cap = perf ? 40 : 160;
    final cellPx = v.z < 5 ? 86.0 : (v.z < 7 ? 60.0 : 46.0);
    for (final o in store.others.values) {
      final st = stateAt(o.f, now);
      if (st.status == 'done' && now - st.end > 40000) continue;
      if (!passFilter(o, st)) continue;
      final p = project(v, st.pos.$1, st.pos.$2);
      if (p.$1 < -60 || p.$1 > v.w + 60 || p.$2 < -60 || p.$2 > v.h + 60) {
        continue;
      }
      if (near.length >= 600) break;
      near.add((o: o, st: st, x: p.$1, y: p.$2));
    }
    // too many to show one by one: groups on a pixel grid ("×24")
    final cluster = near.length > (perf ? 18 : 34) || v.z < 5.2;
    final singles = <({FlOther o, FlightState st, double x, double y})>[];
    if (cluster) {
      final grid =
          <String, List<({FlOther o, FlightState st, double x, double y})>>{};
      for (final it in near) {
        grid
            .putIfAbsent(
              '${(it.x / cellPx).floor()},${(it.y / cellPx).floor()}',
              () => [],
            )
            .add(it);
      }
      for (final c in grid.values) {
        if (c.length >= 3 || (v.z < 5.2 && c.length >= 2)) {
          final x = c.fold(0.0, (a, it) => a + it.x) / c.length;
          final y = c.fold(0.0, (a, it) => a + it.y) / c.length;
          final r = 15.0 + math.min(10.0, math.log(c.length) / math.ln2 * 3);
          g.drawCircle(
            Offset(x, y),
            r,
            Paint()
              ..color =
                  (night ? const Color(0xFF0EA5E9) : const Color(0xFF0369A1))
                      .withValues(alpha: .95),
          );
          g.drawCircle(
            Offset(x, y),
            r,
            Paint()
              ..color = Colors.white
              ..strokeWidth = 2
              ..style = PaintingStyle.stroke,
          );
          _text(g, '×${c.length}', x, y, 12, Colors.white, null, middle: true);
          hits.add((
            x: x,
            y: y,
            r: r,
            id: null,
            hero: false,
            cluster: [for (final it in c) it.o],
          ));
        } else {
          singles.addAll(c);
        }
      }
    } else {
      singles.addAll(near);
    }
    double d2(({FlOther o, FlightState st, double x, double y}) a) =>
        math.pow(a.x - v.w / 2, 2) + math.pow(a.y - v.h / 2, 2).toDouble();
    singles.sort((a, b) => d2(a).compareTo(d2(b)));
    for (final it in singles.take(cap)) {
      final st = it.st, o = it.o, dd = d2(it);
      final lod = (v.z >= 8 || (dd < 190 * 190 && v.z >= 6.5)) && !perf
          ? 0
          : (v.z >= 6.2 ? 1 : 2);
      if (o.born == 0) o.born = ms().round();
      final sp = _ease((ms() - o.born) / 1300);
      final alpha =
          (st.status == 'done'
              ? fmClamp(1 - (now - st.end) / 40000, 0, 1)
              : 1) *
          sp;
      final size = lod == 0
          ? _lerp(28, 44, fmClamp((v.z - 7) / 4, 0, 1))
          : (lod == 1 ? 22.0 : 0.0);
      if (lod == 2) {
        g.drawCircle(
          Offset(it.x, it.y),
          3.2,
          Paint()
            ..color =
                (night ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1))
                    .withValues(alpha: alpha * .9),
        );
      } else {
        drawPlane(
          g,
          it.x,
          it.y,
          st.head,
          size * (.7 + .3 * sp),
          lod == 0 ? st.bank : 0,
          o.f.sty,
          alpha,
          lod == 0 ? (1 - .5 * (1 - sp)) * size * .16 : 0,
        );
      }
      hits.add((
        x: it.x,
        y: it.y,
        r: math.max(12, size / 2),
        id: o.id,
        hero: false,
        cluster: null,
      ));
    }
  }

  // ---------- a sense of speed ----------

  static ui.Image? _cloudImg;
  static ui.Image _cloud() {
    final r = ui.PictureRecorder(), g = Canvas(r);
    for (final b in [
      (96.0, 70.0, 56.0),
      (150.0, 62.0, 62.0),
      (196.0, 76.0, 44.0),
      (64.0, 82.0, 38.0),
      (128.0, 84.0, 50.0),
    ]) {
      g.drawRect(
        const Rect.fromLTWH(0, 0, 256, 128),
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(b.$1, b.$2),
            b.$3,
            [
              Colors.white.withValues(alpha: .95),
              Colors.white.withValues(alpha: .45),
              Colors.white.withValues(alpha: 0),
            ],
            [0, .6, 1],
          ),
      );
    }
    return r.endRecording().toImageSync(256, 128);
  }

  final _clouds = <List<double>>[], _streaks = <List<double>>[];
  static List<double> Function() _seq(int seed) {
    var r = seed;
    return () {
      r = (r * 16807) % 2147483647;
      return [r / 2147483647];
    };
  }

  void _drawClouds(
    Canvas g,
    double w,
    double h,
    double head,
    double dt,
    double k,
  ) {
    final img = _cloudImg ??= _cloud();
    if (_clouds.isEmpty) {
      final rnd = _seq(7);
      for (var i = 0; i < 12; i++) {
        _clouds.add([
          rnd()[0],
          rnd()[0],
          90 + rnd()[0] * 130,
          .16 + rnd()[0] * .2,
        ]);
      }
    }
    final n = perf ? 3 : 7, rad = head * math.pi / 180;
    final dx = -math.sin(rad), dy = math.cos(rad);
    for (var i = 0; i < n; i++) {
      final c = _clouds[i], sp = (18 + c[2] * .32) * k;
      c[0] += dx * sp * dt / w;
      c[1] += dy * sp * dt / h;
      final m = c[2] / w;
      if (c[0] < -m) c[0] += 1 + 2 * m;
      if (c[0] > 1 + m) c[0] -= 1 + 2 * m;
      if (c[1] < -m) c[1] += 1 + 2 * m;
      if (c[1] > 1 + m) c[1] -= 1 + 2 * m;
      g.drawImageRect(
        img,
        const Rect.fromLTWH(0, 0, 256, 128),
        Rect.fromLTWH(c[0] * w - c[2], c[1] * h - c[2] * .5, c[2] * 2, c[2]),
        Paint()
          ..color = Colors.white.withValues(
            alpha: fmClamp(c[3] * (night ? .45 : 1) * k, 0, 1),
          ),
      );
    }
  }

  void _drawStreaks(
    Canvas g,
    double w,
    double h,
    double head,
    double dt,
    double k,
  ) {
    if (_streaks.isEmpty) {
      final rnd = _seq(11);
      for (var i = 0; i < 16; i++) {
        _streaks.add([
          rnd()[0],
          rnd()[0],
          26 + rnd()[0] * 60,
          380 + rnd()[0] * 420,
          .12 + rnd()[0] * .18,
        ]);
      }
    }
    final rad = head * math.pi / 180, dx = -math.sin(rad), dy = math.cos(rad);
    final n = perf ? 5 : _streaks.length;
    for (var i = 0; i < n; i++) {
      final c = _streaks[i];
      c[0] += dx * c[3] * k * dt / w;
      c[1] += dy * c[3] * k * dt / h;
      if (c[0] < -.2) c[0] += 1.4;
      if (c[0] > 1.2) c[0] -= 1.4;
      if (c[1] < -.2) c[1] += 1.4;
      if (c[1] > 1.2) c[1] -= 1.4;
      final x = c[0] * w, y = c[1] * h;
      g.drawLine(
        Offset(x, y),
        Offset(x - dx * c[2] * k, y - dy * c[2] * k),
        Paint()
          ..color = Colors.white.withValues(
            alpha: fmClamp(c[4] * k * (night ? .6 : 1), 0, 1),
          )
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  // ---------- labels ----------

  final _tp = <String, (TextPainter, TextPainter?)>{};
  void _text(
    Canvas g,
    String s,
    double x,
    double y,
    double size,
    Color fill,
    Color? stroke, {
    bool middle = false,
  }) {
    final key = '$s|$size|${fill.toARGB32()}|${stroke?.toARGB32()}';
    if (_tp.length > 300) _tp.clear();
    final tp = _tp.putIfAbsent(key, () {
      TextPainter make(TextStyle st) => TextPainter(
        text: TextSpan(text: s, style: st),
        textDirection: TextDirection.rtl,
      )..layout();
      final base = TextStyle(
        fontFamily: 'Tajawal',
        fontSize: size,
        fontWeight: FontWeight.w800,
        height: 1.1,
      );
      return (
        make(base.copyWith(color: fill)),
        stroke == null
            ? null
            : make(
                base.copyWith(
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 3.5
                    ..strokeJoin = StrokeJoin.round
                    ..color = stroke,
                ),
              ),
      );
    });
    final w = tp.$1.width, h = tp.$1.height;
    final o = Offset(x - w / 2, middle ? y - h / 2 : y - h);
    tp.$2?.paint(g, o);
    tp.$1.paint(g, o);
  }

  void _pin(Canvas g, double x, double y, String label, Color color) {
    g.drawCircle(Offset(x, y), 6, Paint()..color = color);
    g.drawCircle(
      Offset(x, y),
      6,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
    _text(
      g,
      label,
      x,
      y - 9,
      12,
      night ? const Color(0xFFE5EDFF) : const Color(0xFF0F172A),
      night ? const Color(0xD9080C16) : const Color(0xEBFFFFFF),
    );
  }
}

/// A polyline drawn with a dash pattern (Canvas has no setLineDash).
void _dashed(
  Canvas g,
  List<Offset> pts,
  List<double> dash,
  double offset,
  Paint p,
) {
  final period = dash.fold(0.0, (a, b) => a + b);
  var pos =
      ((offset % period) + period) % period; // where in the pattern we start
  var i = 0, left = dash[0];
  // move to the right place in the pattern
  while (pos > 0) {
    if (pos >= left) {
      pos -= left;
      i = (i + 1) % dash.length;
      left = dash[i];
    } else {
      left -= pos;
      pos = 0;
    }
  }
  final path = Path();
  for (var k = 1; k < pts.length; k++) {
    var a = pts[k - 1];
    final b = pts[k];
    var seg = (b - a).distance;
    if (seg == 0) continue;
    final dir = (b - a) / seg;
    while (seg > 0) {
      final step = math.min(seg, left);
      final c = a + dir * step;
      if (i.isEven) {
        path
          ..moveTo(a.dx, a.dy)
          ..lineTo(c.dx, c.dy);
      }
      seg -= step;
      left -= step;
      a = c;
      if (left <= 1e-9) {
        i = (i + 1) % dash.length;
        left = dash[i];
      }
    }
  }
  g.drawPath(path, p);
}

/// The plane's flat silhouette (website FLAT), unit size, nose up.
final Path _flat = () {
  final p = Path()
    ..moveTo(0, -.5)
    ..cubicTo(.03, -.5, .05, -.42, .055, -.3);
  for (final q in const [
    (.055, -.12), (.62, .18), (.62, .25), (.055, .06), (.045, .3), //
    (.2, .43), (.2, .5), (.02, .44), (0, .5), (-.02, .44), (-.2, .5),
    (-.2, .43), (-.045, .3), (-.055, .06), (-.62, .25), (-.62, .18),
    (-.055, -.12), (-.055, -.3),
  ]) {
    p.lineTo(q.$1.toDouble(), q.$2.toDouble());
  }
  p
    ..cubicTo(-.05, -.42, -.03, -.5, 0, -.5)
    ..close();
  return p;
}();

/// Draws a plane at (x, y): heading in degrees (0 = up), size = wing span
/// in pixels, lift = pixels of "altitude" (the shadow's offset).
void drawPlane(
  Canvas g,
  double x,
  double y,
  double head,
  double size,
  double bank,
  String sty,
  double alpha,
  double lift, {
  double sx = 1,
}) {
  if (size <= 0 || alpha <= 0) return;
  final rot = head * math.pi / 180, s = size * .82;
  final a = fmClamp(alpha, 0, 1);
  if (lift > .5) {
    g
      ..save()
      ..translate(x + lift * .35, y + lift * .9)
      ..rotate(rot)
      ..scale(s * sx.abs().clamp(.2, 1.0), s);
    g.drawPath(_flat, Paint()..color = Colors.black.withValues(alpha: a * .28));
    g.restore();
  }
  final b = fmClamp(bank, -28, 28) / 28;
  final accent = flAccent[sty] ?? flAccent['modern']!;
  g
    ..save()
    ..translate(x, y)
    ..rotate(rot)
    // a bank turns one wing towards the light and shortens the span a little
    ..scale(s * sx * (1 - .1 * b.abs()), s);
  final lo = Color.lerp(
    const Color(0xFFC9D3DE),
    const Color(0xFFF8FAFC),
    .5 + .5 * b,
  )!;
  final hi = Color.lerp(
    const Color(0xFFC9D3DE),
    const Color(0xFFF8FAFC),
    .5 - .5 * b,
  )!;
  g.drawPath(
    _flat,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(-.62, 0),
        const Offset(.62, 0),
        [
          lo.withValues(alpha: a),
          Colors.white.withValues(alpha: a),
          hi.withValues(alpha: a),
        ],
        [0, .5, 1],
      ),
  );
  g.drawPath(
    _flat,
    Paint()
      ..color = (sty == 'minimal' ? const Color(0xFF94A3B8) : accent)
          .withValues(alpha: a)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .05
      ..strokeJoin = StrokeJoin.round,
  );
  // a stripe along the body and the cockpit
  g.drawLine(
    const Offset(0, -.28),
    const Offset(0, .34),
    Paint()
      ..color = accent.withValues(alpha: a * (sty == 'minimal' ? .0 : .85))
      ..strokeWidth = .035,
  );
  g.drawOval(
    Rect.fromCenter(center: const Offset(0, -.4), width: .05, height: .08),
    Paint()..color = const Color(0xFF0F172A).withValues(alpha: a * .8),
  );
  g.restore();
}
