import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/dreams.dart';
import '../data/models.dart' show timeAgo;
import '../widgets/common.dart';
import '../widgets/report_sheet.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile, filterBadWords;
import '../widgets/mascot.dart';

// سما الأحلام (website js/dreams.js DreamSky + the dreams part of app.js): an animated night
// sky where students' dreams float by, in one of four scenes that take turns:
//   lanterns  - warm lanterns rising and swaying at different depths
//   bubbles   - bubbles drifting, bouncing and popping into the next dream
//   stars     - dreams become stars that light up one by one and draw a constellation
//   spotlight - one dream at a time assembled from particles, then blown away upward

const _modes = ['lanterns', 'bubbles', 'stars', 'spotlight'];
const _modeNames = {
  'lanterns': 'فوانيس',
  'bubbles': 'فقاعات',
  'stars': 'نجوم',
  'spotlight': 'حلم بحلم',
};
const _modeIcons = {
  'lanterns': Icons.light_outlined,
  'bubbles': Icons.bubble_chart_outlined,
  'stars': Icons.auto_awesome_outlined,
  'spotlight': Icons.blur_on,
};
const _purple = Color(0xFFB4622D);
const _gold = Color(0xFFE9C987);

class _Item {
  _Item(this.d, this.kind);
  final Dream d;
  final String kind;
  double x = 0, y = 0, v = 0, depth = 1, ph = 0, w = 0, born = 0;
  double vx = 0, vy = 0, r = 0, life = 0;
  double opacity = 0;
  Matrix4 tf = Matrix4.identity();
}

class _Pt {
  _Pt(this.x, this.y, this.d);
  final double x, y;
  final Dream? d;
  double on = 0;
  bool shown = false, dim = false;
}

class _Line {
  _Line(this.a, this.b, this.t);
  final _Pt a, b;
  final double t;
}

class _Spark {
  _Spark(this.x, this.y, this.vx, this.vy, this.life, this.c);
  double x, y, vx, vy, t = 0;
  final double life;
  final List<int> c;
}

class _Part {
  _Part(this.sx, this.sy, this.tx, this.ty, this.d, this.c);
  double x = 0, y = 0, vx = 0, vy = 0;
  final double sx, sy, tx, ty, d;
  final List<int> c;
}

/// The sky's state, moved by [frame] and drawn by [_SkyPainter] plus cards on top.
class _Sky {
  _Sky(this.rnd) {
    stars = List.generate(
      150,
      (_) => [
        rnd.nextDouble(),
        rnd.nextDouble() * .85,
        rnd.nextDouble() * 1.3 + .3,
        rnd.nextDouble() * 6.28,
        .6 + rnd.nextDouble() * 1.8,
      ],
    );
    dust = List.generate(
      45,
      (_) => [
        rnd.nextDouble(),
        rnd.nextDouble(),
        .004 + rnd.nextDouble() * .012,
        rnd.nextDouble() * 1.6 + .4,
        rnd.nextDouble() * 6.28,
      ],
    );
  }
  final Random rnd;
  late final List<List<double>> stars, dust;
  List<Dream> pool = [];
  int idx = 0;
  List<_Item> items = [];
  List<_Spark> sparks = [];
  List<List<double>> shoot = [];
  List<_Part> parts = [];
  String mode = 'lanterns';
  double modeAt = 0, now = 0, last = 0, nextSpawn = 0;
  bool auto = true;
  double? manualAt;
  double w = 0, h = 0;
  // constellation
  List<_Pt> pts = [];
  List<_Line> lines = [];
  int k = 0;
  double next = 0;
  // spotlight
  String phase = '';
  double spotT = 0;
  Dream? spotD, forced;
  double spotTop = 0;
  bool spotOn = false;
  bool preparing = false;
  final List<double> _bubbleLater = [];
  void Function(Dream d)? needTargets;

  void setPool(List<Dream> list) {
    final had = pool.isNotEmpty;
    pool = list;
    if (!had && list.isNotEmpty && w > 0) enter(mode, now);
  }

  Dream? _next() {
    if (pool.isEmpty) return null;
    final d = pool[idx % pool.length];
    idx++;
    return d;
  }

  void setMode(String m, {bool manual = false}) {
    if (!_modes.contains(m)) return;
    if (manual) {
      auto = false;
      manualAt = now;
    }
    enter(m, now);
  }

  void enter(String m, double t) {
    items = [];
    pts = [];
    lines = [];
    parts = [];
    _bubbleLater.clear();
    phase = '';
    spotD = null;
    spotOn = false;
    mode = m;
    modeAt = t;
    if (pool.isEmpty || w == 0) return;
    if (m == 'stars') _initStars(t);
    if (m == 'bubbles') {
      for (var i = 0; i < 5; i++) {
        _spawnBubble(t, i);
      }
    }
    if (m == 'lanterns') {
      nextSpawn = t;
      for (var i = 0; i < 4; i++) {
        _spawnLantern(t, true);
      }
    }
    if (m == 'spotlight') {
      phase = 'idle';
      spotT = t;
    }
  }

  /// One dream right away as the big particle dream (after posting one).
  void featured(Dream d) {
    enter('spotlight', now);
    forced = d;
    auto = false;
    manualAt = now;
  }

  void _spawnLantern(double t, [bool scatter = false]) {
    final d = _next();
    if (d == null) return;
    final depth = .62 + rnd.nextDouble() * .45;
    final cw = min(w * .62, 150 + d.t.length * 2.2) * depth;
    items.add(
      _Item(d, 'lan')
        ..x = 16 + rnd.nextDouble() * max(10, w - cw - 32)
        ..y = scatter ? h * (.25 + rnd.nextDouble() * .7) : h + 30
        ..v = 16 + depth * 26
        ..depth = depth
        ..ph = rnd.nextDouble() * 6.28
        ..w = cw
        ..born = t,
    );
  }

  void _spawnBubble(double t, [int i = 0]) {
    final d = _next();
    if (d == null) return;
    final double r = min(w * .2, 64.0 + min(40.0, d.t.length * .5));
    double bx = 0, by = 0, best = -1;
    for (var k = 0; k < 14; k++) {
      final cx = 4 + rnd.nextDouble() * max(1.0, w - r * 2 - 8);
      final cy = 70 + rnd.nextDouble() * max(1.0, h - r * 2 - 220);
      var dmin = 1e9;
      for (final o in items) {
        dmin = min(
          dmin,
          sqrt(pow(o.x + o.r - cx - r, 2) + pow(o.y + o.r - cy - r, 2)) -
              o.r -
              r,
        );
      }
      if (dmin > best) {
        best = dmin;
        bx = cx;
        by = cy;
      }
    }
    final a = rnd.nextDouble() * 6.28;
    items.add(
      _Item(d, 'bub')
        ..x = bx
        ..y = by
        ..vx = cos(a) * (18 + rnd.nextDouble() * 22)
        ..vy = sin(a) * (14 + rnd.nextDouble() * 18) - 6
        ..r = r
        ..ph = rnd.nextDouble() * 6.28
        ..born = t + i * .12
        ..life = 7 + rnd.nextDouble() * 5,
    );
  }

  void _initStars(double t) {
    final n = min(12, max(1, pool.length));
    const cols = 3;
    final rows = (n / cols).ceil();
    pts = [
      for (var i = 0; i < n; i++)
        _Pt(
          w * (.16 + (i % cols + .5) / cols * .68) +
              (rnd.nextDouble() - .5) * w * .16,
          h * (.14 + ((i ~/ cols) + .5) / max(rows, 1) * .6) +
              (rnd.nextDouble() - .5) * h * .08,
          _next(),
        ),
    ];
    k = 0;
    next = t + .6;
    lines = [];
  }

  void burst(double x, double y, List<int> c, [int n = 26]) {
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * 6.28, s = 40 + rnd.nextDouble() * 160;
      sparks.add(
        _Spark(
          x,
          y,
          cos(a) * s,
          sin(a) * s - 30,
          .7 + rnd.nextDouble() * .6,
          c,
        ),
      );
    }
  }

  // A glowing orb from (fx, fy) into the sky, then a burst.
  double? _launchAt;
  double _lx = 0, _ly = 0;
  void launch(double fx, double fy) {
    _launchAt = now;
    _lx = fx;
    _ly = fy;
  }

  void frame(double t) {
    now = t;
    final dt = min(.05, t - (last == 0 ? t : last));
    last = t;
    if (!auto && manualAt != null && t - manualAt! > 60) auto = true;
    if (auto &&
        pool.isNotEmpty &&
        t - modeAt > (mode == 'spotlight' ? 26 : 20)) {
      enter(_modes[(_modes.indexOf(mode) + 1) % _modes.length], t);
    }
    for (final d in dust) {
      d[1] -= d[2] * .016;
      if (d[1] < -.02) {
        d[1] = 1.02;
        d[0] = rnd.nextDouble();
      }
    }
    if (pool.isNotEmpty) {
      switch (mode) {
        case 'lanterns':
          _lanterns(t, dt);
        case 'bubbles':
          _bubbles(t, dt);
        case 'stars':
          _constellation(t);
        default:
          _spotlight(t);
      }
    }
    if (_launchAt != null) {
      final kk = min(1.0, (t - _launchAt!) / 1.1), ez = 1 - pow(1 - kk, 3);
      final tx = w / 2, ty = h * .3;
      final x = _lx + (tx - _lx) * ez,
          y = _ly + (ty - _ly) * ez - sin(ez * pi) * 60;
      for (var i = 0; i < 3; i++) {
        sparks.add(
          _Spark(
            x,
            y,
            (rnd.nextDouble() - .5) * 40,
            (rnd.nextDouble() - .5) * 40,
            .5,
            const [255, 220, 150],
          ),
        );
      }
      if (kk >= 1) {
        _launchAt = null;
        burst(tx, ty, const [255, 225, 160], 70);
        burst(tx, ty, const [255, 150, 220], 40);
      }
    }
    sparks.removeWhere((s) {
      s.t += dt;
      if (s.t > s.life) return true;
      s.vy += 90 * dt;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.vx *= .985;
      return false;
    });
    if (rnd.nextDouble() < dt * .35) {
      shoot.add([
        w * (.3 + rnd.nextDouble() * .9),
        h * rnd.nextDouble() * .35,
        0,
      ]);
    }
    shoot.removeWhere((s) => (s[2] += dt) > .9);
  }

  void _lanterns(double t, double dt) {
    if (t >= nextSpawn && items.length < 9) {
      _spawnLantern(t);
      nextSpawn = t + 1.5 + rnd.nextDouble() * .8;
    }
    items.removeWhere((it) {
      it.y -= it.v * dt;
      final sway = sin(t * .9 + it.ph) * 14 * it.depth;
      final fadeIn = min(1.0, (t - it.born) / 1.2);
      final fadeTop = ((it.y + 60) / (h * .25)).clamp(0.0, 1.0);
      it.opacity = ((.55 + it.depth * .45) * min(fadeIn, fadeTop)).clamp(0, 1);
      it.tf = Matrix4.identity()
        ..translateByDouble(it.x + sway, it.y, 0, 1)
        ..rotateZ(sin(t * .9 + it.ph) * 3 * pi / 180)
        ..scaleByDouble(it.depth, it.depth, 1, 1);
      return it.y < -120;
    });
    items.sort((a, b) => a.depth.compareTo(b.depth));
  }

  void _bubbles(double t, double dt) {
    final its = items;
    for (var i = 0; i < its.length; i++) {
      for (var j = i + 1; j < its.length; j++) {
        final a = its[i], b = its[j];
        final dx = (b.x + b.r) - (a.x + a.r), dy = (b.y + b.r) - (a.y + a.r);
        final d = sqrt(dx * dx + dy * dy) == 0 ? 1.0 : sqrt(dx * dx + dy * dy);
        final gap = a.r + b.r + 6 - d;
        if (gap > 0) {
          final ux = dx / d, uy = dy / d, m = gap * .5;
          a.x -= ux * m;
          a.y -= uy * m;
          b.x += ux * m;
          b.y += uy * m;
          a.vx -= ux * 8;
          a.vy -= uy * 8;
          b.vx += ux * 8;
          b.vy += uy * 8;
        }
      }
    }
    for (final it in its) {
      final sp = sqrt(it.vx * it.vx + it.vy * it.vy);
      if (sp > 45) {
        it.vx *= 45 / sp;
        it.vy *= 45 / sp;
      }
    }
    var popped = 0;
    items.removeWhere((it) {
      final age = t - it.born;
      if (age < 0) {
        it.opacity = 0;
        return false;
      }
      it.x += it.vx * dt;
      it.y += it.vy * dt;
      if (it.x < 4 || it.x + it.r * 2 > w - 4) {
        it.vx *= -1;
        it.x = it.x.clamp(4, max(4, w - it.r * 2 - 4));
      }
      if (it.y < 70 || it.y + it.r * 2 > h - 150) {
        it.vy *= -1;
        it.y = it.y.clamp(70, max(70, h - it.r * 2 - 150));
      }
      final wob = 1 + sin(t * 2.2 + it.ph) * .035, grow = min(1.0, age / .6);
      if (age > it.life) {
        burst(it.x + it.r, it.y + it.r, const [170, 230, 255], 22);
        popped++;
        return true;
      }
      it.opacity = grow;
      final s = .4 + grow * .6;
      it.tf = Matrix4.identity()
        ..translateByDouble(it.x, it.y, 0, 1)
        ..scaleByDouble(wob * s, (2 - wob) * s, 1, 1);
      return false;
    });
    for (var i = 0; i < popped; i++) {
      _bubbleLater.add(t + .35);
    }
    _bubbleLater.removeWhere((at) {
      if (t < at) return false;
      _spawnBubble(t);
      return true;
    });
  }

  void _constellation(double t) {
    if (pts.isEmpty) return;
    if (t >= next && k < pts.length) {
      final p = pts[k];
      p.on = t;
      p.shown = p.d != null;
      if (k > 0) lines.add(_Line(pts[k - 1], p, t));
      if (k > 2 && rnd.nextDouble() < .5) {
        lines.add(_Line(pts[k - 3], p, t + .3));
      }
      burst(p.x, p.y, const [200, 210, 255], 14);
      k++;
      next = t + 2.3;
      for (var i = 0; i < pts.length; i++) {
        if (i < k - 3) pts[i].dim = true;
      }
    }
    if (k >= pts.length && t > next + 3) enter('stars', t);
  }

  void _spotlight(double t) {
    if (phase == 'idle') {
      if (preparing) return;
      final d = forced ?? _next();
      forced = null;
      if (d == null) return;
      preparing = true;
      needTargets?.call(d);
      return;
    }
    final e = t - spotT;
    if (phase == 'in' && e > 2.0) {
      phase = 'hold';
      spotT = t;
      spotOn = true;
    } else if (phase == 'hold' && e > 3.6) {
      phase = 'out';
      spotT = t;
      spotOn = false;
      for (final p in parts) {
        p.vx = (rnd.nextDouble() - .5) * 160;
        p.vy = -60 - rnd.nextDouble() * 220;
      }
    } else if (phase == 'out' && e > 1.5) {
      phase = 'idle';
      spotT = t;
    }
    final kk = t - spotT;
    for (final p in parts) {
      if (phase == 'in') {
        final f = ((kk - p.d) / 1.4).clamp(0.0, 1.0), ez = 1 - pow(1 - f, 3);
        p.x = p.sx + (p.tx - p.sx) * ez + sin(kk * 3 + p.tx) * (1 - ez) * 20;
        p.y = p.sy + (p.ty - p.sy) * ez;
      } else if (phase == 'hold') {
        p.x = p.tx + sin(t * 2 + p.ty * .1) * .6;
        p.y = p.ty + cos(t * 2 + p.tx * .1) * .6;
      } else {
        p.x = p.tx + p.vx * kk;
        p.y = p.ty + p.vy * kk + 40 * kk * kk;
      }
    }
  }

  /// The particle targets are ready: the dream assembles.
  void targetsReady(Dream d, List<Offset> tp, double top) {
    preparing = false;
    if (mode != 'spotlight' || phase != 'idle') return;
    final old = parts;
    parts = [
      for (var i = 0; i < tp.length; i++)
        () {
          final sx = i < old.length ? old[i].x : rnd.nextDouble() * w;
          final sy = i < old.length ? old[i].y : h + rnd.nextDouble() * 80;
          final hue = tp[i].dx / w;
          return _Part(sx, sy, tp[i].dx, tp[i].dy, rnd.nextDouble() * .5, [
            (255 - hue * 60).round(),
            (170 + hue * 60).round(),
            (120 + hue * 135).round(),
          ]);
        }(),
    ];
    for (final p in parts) {
      p.x = p.sx;
      p.y = p.sy;
    }
    spotD = d;
    spotTop = top;
    phase = 'in';
    spotT = now;
  }
}

const _tints = {
  'lanterns': [Color(0xFF0B0A24), Color(0xFF2A1340), Color(0xFF5A2A3A)],
  'bubbles': [Color(0xFF051428), Color(0xFF0B2F4A), Color(0xFF123E57)],
  'stars': [Color(0xFF03061A), Color(0xFF0C1440), Color(0xFF1D1F5A)],
  'spotlight': [Color(0xFF0A0620), Color(0xFF24104A), Color(0xFF431A5C)],
};
const _aurora = {
  'lanterns': [
    [255, 150, 90],
    [255, 90, 140],
  ],
  'bubbles': [
    [80, 220, 255],
    [90, 255, 200],
  ],
  'stars': [
    [120, 140, 255],
    [80, 220, 255],
  ],
  'spotlight': [
    [200, 110, 255],
    [255, 120, 200],
  ],
};

Color _rgba(List<int> c, double a) =>
    Color.fromRGBO(c[0], c[1], c[2], a.clamp(0.0, 1.0));

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _Sky s;

  @override
  void paint(Canvas x, Size size) {
    final w = size.width, h = size.height, now = s.now;
    final tint = _tints[s.mode]!;
    final r = Offset.zero & size;
    x.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), tint, const [
          0,
          .6,
          1,
        ]),
    );
    // moon glow and moon
    final mc = Offset(w * .2, h * .12), mr = min(w, h);
    x.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.radial(mc, w * .35, [
          const Color.fromRGBO(255, 240, 210, .28),
          const Color.fromRGBO(255, 240, 210, 0),
        ]),
    );
    x.drawCircle(
      mc,
      mr * .035,
      Paint()..color = const Color.fromRGBO(255, 246, 225, .92),
    );
    x.drawCircle(
      mc + Offset(mr * .014, -mr * .008),
      mr * .032,
      Paint()..color = tint[0],
    );
    // aurora ribbons
    final cols = _aurora[s.mode]!;
    for (var b = 0; b < 3; b++) {
      final c = cols[b % 2], base = h * (.22 + b * .12), amp = h * .05;
      final path = Path()..moveTo(0, h);
      for (var px = 0.0; px <= w; px += 12) {
        path.lineTo(
          px,
          base +
              sin(px / w * 5 + now * (.25 + b * .1) + b) * amp +
              sin(px / w * 11 - now * .4) * amp * .35,
        );
      }
      path
        ..lineTo(w, h)
        ..close();
      x.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(
            Offset(0, base - amp * 2),
            Offset(0, base + amp * 3),
            [_rgba(c, 0), _rgba(c, .09 - b * .02), _rgba(c, 0)],
            const [0, .5, 1],
          ),
      );
    }
    final p = Paint();
    for (final st in s.stars) {
      final a = .35 + .65 * (.5 + .5 * sin(now * st[4] + st[3]));
      p.color = Color.fromRGBO(255, 255, 255, a * .9);
      x.drawRect(Rect.fromLTWH(st[0] * w, st[1] * h, st[2], st[2]), p);
    }
    for (final d in s.dust) {
      final a = .25 + .25 * sin(now * 1.3 + d[4]);
      p.color = Color.fromRGBO(255, 220, 170, a.clamp(0, 1));
      x.drawCircle(
        Offset(d[0] * w + sin(now * .6 + d[4]) * 8, d[1] * h),
        d[3],
        p,
      );
    }
    // constellation
    if (s.mode == 'stars') {
      final lp = Paint()
        ..color = const Color.fromRGBO(170, 190, 255, .45)
        ..strokeWidth = 1;
      for (final l in s.lines) {
        final f = ((now - l.t) / 1.2).clamp(0.0, 1.0);
        final a = Offset(l.a.x, l.a.y);
        final b = Offset(
          l.a.x + (l.b.x - l.a.x) * f,
          l.a.y + (l.b.y - l.a.y) * f,
        );
        // dashed, moving
        final len = (b - a).distance;
        if (len == 0) continue;
        final u = (b - a) / len;
        var o = (now * 12) % 9;
        while (o < len) {
          x.drawLine(a + u * o, a + u * min(len, o + 4), lp);
          o += 9;
        }
      }
      for (final pt in s.pts) {
        final lit = pt.on > 0 ? min(1.0, (now - pt.on) / .8) : .25;
        final rr = 3 + lit * 3 + sin(now * 3 + pt.x) * .8;
        final c = Offset(pt.x, pt.y);
        x.drawCircle(
          c,
          rr * 6,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
              c,
              rr * 6,
              [
                Color.fromRGBO(255, 255, 255, .9 * lit + .1),
                Color.fromRGBO(160, 190, 255, .5 * lit),
                const Color.fromRGBO(160, 190, 255, 0),
              ],
              const [0, .25, 1],
            ),
        );
      }
    }
    // spotlight particles
    if (s.mode == 'spotlight' && s.parts.isNotEmpty) {
      final kk = now - s.spotT;
      for (final pt in s.parts) {
        var a = 1.0, sz = 1.9;
        if (s.phase == 'in') {
          a = .35 + .65 * ((kk - pt.d) / 1.4).clamp(0.0, 1.0);
        } else if (s.phase == 'hold') {
          a = .8 + .2 * sin(now * 4 + pt.tx * .05);
        } else {
          a = max(0, 1 - kk / 1.4);
          sz = 1.9 + kk * 1.2;
        }
        p.color = _rgba(pt.c, a);
        x.drawRect(
          Rect.fromCenter(center: Offset(pt.x, pt.y), width: sz, height: sz),
          p,
        );
      }
    }
    // sparks and shooting stars
    for (final sp in s.sparks) {
      final a = 1 - sp.t / sp.life;
      p.color = _rgba(sp.c, a);
      x.drawCircle(Offset(sp.x, sp.y), 1.2 + a * 1.8, p);
    }
    for (final sh in s.shoot) {
      final px = sh[0] - sh[2] * w * .55, py = sh[1] + sh[2] * h * .22;
      final a = 1 - sh[2] / .9;
      x.drawLine(
        Offset(px, py),
        Offset(px + 70, py - 28),
        Paint()
          ..strokeWidth = 1.6
          ..shader = ui.Gradient.linear(
            Offset(px, py),
            Offset(px + 70, py - 28),
            [
              Color.fromRGBO(255, 255, 255, a.clamp(0, 1)),
              const Color(0x00FFFFFF),
            ],
          ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) => true;
}

/// Where the particles go: the dream's text drawn off screen and sampled (website _textTargets).
Future<(List<Offset>, double)> _textTargets(
  String text,
  double w,
  double h,
) async {
  final size = max(22.0, min(34.0, w / 12));
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: Colors.white,
        height: 1.45,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.rtl,
    maxLines: 5,
  )..layout(maxWidth: w * .8);
  final lines = tp.computeLineMetrics().length.clamp(1, 5);
  final lh = size * 1.45, top = h * .42 - lines * lh / 2;
  final iw = w.ceil(), ih = h.ceil();
  final rec = ui.PictureRecorder();
  tp.paint(Canvas(rec), Offset((w - tp.width) / 2, top));
  final img = await rec.endRecording().toImage(iw, ih);
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  if (bd == null) return (<Offset>[], top + lh * lines + 12);
  final data = bd.buffer.asUint8List();
  bool on(int xx, int yy) => data[(yy * iw + xx) * 4 + 3] > 140;
  var step = 3;
  for (; step < 9; step++) {
    var c = 0;
    for (var yy = 0; yy < ih; yy += step) {
      for (var xx = 0; xx < iw; xx += step) {
        if (on(xx, yy)) c++;
      }
    }
    if (c < 1500) break;
  }
  final pts = <Offset>[
    for (var yy = 0; yy < ih; yy += step)
      for (var xx = 0; xx < iw; xx += step)
        if (on(xx, yy)) Offset(xx.toDouble(), yy.toDouble()),
  ];
  return (pts, top + lh * lines + 12);
}

class DreamsPage extends StatefulWidget {
  const DreamsPage({super.key});

  @override
  State<DreamsPage> createState() => _DreamsPageState();
}

class _DreamsPageState extends State<DreamsPage>
    with SingleTickerProviderStateMixin, McHold<DreamsPage> {
  @override
  String get mcHold => 'fun';

  final store = DreamStore.instance;
  final _sky = _Sky(Random());
  final _tick = ValueNotifier<int>(0);
  late final Ticker _ticker;
  final _fabKey = GlobalKey(), _rootKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _sky.needTargets = _prepare;
    store.addListener(_onDreams);
    store.listen();
    _onDreams();
    _ticker = createTicker((e) {
      _sky.frame(e.inMicroseconds / 1e6);
      _tick.value++;
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    store.removeListener(_onDreams);
    store.stop();
    _tick.dispose();
    super.dispose();
  }

  void _onDreams() {
    final ids = _sky.pool.map((d) => d.id).toSet();
    final now = store.dreams.map((d) => d.id).toSet();
    if (ids.length != now.length || !ids.containsAll(now)) {
      _sky.setPool(dreamPool(store.dreams));
    }
    if (mounted) setState(() {});
  }

  Future<void> _prepare(Dream d) async {
    try {
      final (pts, top) = await _textTargets(d.t, _sky.w, _sky.h);
      _sky.targetsReady(d, pts, top);
    } catch (_) {
      _sky.preparing = false;
    }
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final n = store.dreams.length;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0A24),
      body: LayoutBuilder(
        builder: (_, c) {
          if (_sky.w != c.maxWidth || _sky.h != c.maxHeight) {
            _sky.w = c.maxWidth;
            _sky.h = c.maxHeight;
            _sky.enter(_sky.mode, _sky.now);
          }
          return Stack(
            key: _rootKey,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _SkyPainter(_sky, _tick)),
                ),
              ),
              Positioned.fill(
                child: ValueListenableBuilder(
                  valueListenable: _tick,
                  builder: (_, _, _) => Stack(children: _cards()),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 12, 0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'رجوع',
                              onPressed: () => Navigator.maybePop(context),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                              ),
                            ),
                            const AkIcon(
                              Icons.nights_stay_rounded,
                              color: _gold,
                              size: 22,
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'سما الأحلام',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Material(
                              color: Colors.white.withValues(alpha: .12),
                              shape: const StadiumBorder(
                                side: BorderSide(color: Colors.white24),
                              ),
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: _mine,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AkIcon(
                                        Icons.person_outline,
                                        size: 17,
                                        color: _gold,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'أحلامي',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          !store.loaded
                              ? 'نجيب الأحلام...'
                              : n > 0
                              ? '$n حلم من طلاب العراق'
                              : 'كون أول واحد يطلق حلمه',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ValueListenableBuilder(
                          valueListenable: _tick,
                          builder: (_, _, _) => Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: const Color(0xF20B0A24),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                for (final m in _modes)
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          _sky.setMode(m, manual: true),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 220,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _sky.mode == m
                                              ? _gold
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Icon(
                                              _modeIcons[m],
                                              size: 17,
                                              color: _sky.mode == m
                                                  ? const Color(0xFF0E3522)
                                                  : Colors.white70,
                                            ),
                                            Text(
                                              _modeNames[m]!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                                color: _sky.mode == m
                                                    ? const Color(0xFF0E3522)
                                                    : Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (store.loaded && n == 0)
                const Center(
                  child: Text(
                    'السما فاضية لحد هسه.\nأطلق أول حلم وخليه يضوي.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
              Positioned(
                bottom: 24 + MediaQuery.paddingOf(context).bottom,
                left: 0,
                right: 0,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: _gold.withValues(alpha: .55),
                          blurRadius: 26,
                        ),
                      ],
                    ),
                    child: FilledButton.icon(
                      key: _fabKey,
                      style: FilledButton.styleFrom(
                        backgroundColor: _gold,
                        foregroundColor: const Color(0xFF0E3522),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 26,
                          vertical: 15,
                        ),
                      ),
                      onPressed: _writer,
                      icon: const Icon(Icons.rocket_launch_outlined),
                      label: const Text(
                        'أطلق حلمك',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _cards() {
    final s = _sky, out = <Widget>[];
    for (final it in s.items) {
      if (it.opacity <= 0) continue;
      if (it.kind == 'lan') {
        out.add(
          Positioned(
            left: 0,
            top: 0,
            child: Transform(
              transform: it.tf,
              child: Opacity(
                opacity: it.opacity,
                child: _tap(it.d, _lantern(it.d, it.w / it.depth)),
              ),
            ),
          ),
        );
      } else {
        out.add(
          Positioned(
            left: 0,
            top: 0,
            child: Transform(
              transform: it.tf,
              alignment: Alignment.center,
              child: Opacity(
                opacity: it.opacity.clamp(0, 1),
                child: _tap(it.d, _bubble(it.d, it.r)),
              ),
            ),
          ),
        );
      }
    }
    if (s.mode == 'stars') {
      for (final p in s.pts) {
        if (!p.shown || p.d == null) continue;
        out.add(
          Positioned(
            left: p.x - 70,
            top: p.y + 12,
            width: 140,
            child: AnimatedOpacity(
              opacity: p.dim ? .45 : 1,
              duration: const Duration(milliseconds: 600),
              child: _tap(p.d!, _starLabel(p.d!)),
            ),
          ),
        );
      }
    }
    if (s.mode == 'spotlight' && s.spotD != null) {
      final d = s.spotD!;
      out.add(
        Positioned(
          left: 0,
          right: 0,
          top: s.spotTop,
          child: AnimatedOpacity(
            opacity: s.spotOn ? 1 : 0,
            duration: const Duration(milliseconds: 500),
            child: Center(
              child: _tap(
                d,
                Column(
                  children: [
                    Text(d.by, style: const TextStyle(color: Colors.white70)),
                    if (d.amen > 0)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x33FFD68C),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${d.amen} آمين',
                          style: const TextStyle(color: Color(0xFFFFD68C)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _tap(Dream d, Widget child) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => _open(d),
    child: child,
  );

  Widget _lantern(Dream d, double w) => Container(
    width: w,
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFFD58A), Color(0xFFF59E0B), Color(0xFFC2410C)],
      ),
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(color: Color(0x88FFB347), blurRadius: 24, spreadRadius: 2),
      ],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          d.t,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xFF3B1200),
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          d.by,
          style: const TextStyle(color: Color(0xAA3B1200), fontSize: 11),
        ),
      ],
    ),
  );

  Widget _bubble(Dream d, double r) => Container(
    width: r * 2,
    height: r * 2,
    padding: EdgeInsets.all(r * .28),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const RadialGradient(
        center: Alignment(-.4, -.5),
        colors: [Color(0x55FFFFFF), Color(0x2250DCFF), Color(0x3390F0FF)],
        stops: [0, .6, 1],
      ),
      border: Border.all(color: const Color(0x88B4F0FF), width: 1.5),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: r * 1.4,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              d.t,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              d.by,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _starLabel(Dream d) => Container(
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: const Color(0x55101850),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0x44A0BEFF)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FullText(
          d.t,
          maxLines: 3,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
        Text(d.by, style: const TextStyle(color: Colors.white60, fontSize: 10)),
      ],
    ),
  );

  // ---------- one dream ----------
  Future<void> _open(Dream d) async {
    var said = await store.saidAmen(d.id);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF1B1240),
      builder: (bc) => StatefulBuilder(
        builder: (bc, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Chip(label: Text(d.catLabel)),
                const SizedBox(height: 8),
                Text(
                  d.t,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${d.by} · ${timeAgo(DateTime.fromMillisecondsSinceEpoch(d.at))}',
                  style: const TextStyle(color: Colors.white60),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: said
                            ? const Color(0xFFB45309)
                            : const Color(0xFFF59E0B),
                      ),
                      onPressed: () async {
                        if (!await store.amen(d)) {
                          _toast('كلت آمين قبل، الله يحققلهم');
                          return;
                        }
                        final box = _rootKey.currentContext?.findRenderObject();
                        if (box is RenderBox) {
                          _sky.burst(
                            box.size.width / 2,
                            box.size.height * .75,
                            const [255, 214, 120],
                            36,
                          );
                        }
                        set(() => said = true);
                      },
                      icon: const Icon(Icons.volunteer_activism_outlined),
                      label: Text('آمين ${d.amen}'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _share(d),
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('شارك'),
                    ),
                    if (d.o.isEmpty || d.o != Auth.instance.uid)
                      IconButton(
                        tooltip: 'إبلاغ',
                        color: Colors.white70,
                        onPressed: () => showReportSheet(
                          context,
                          type: 'dream',
                          targetUid: d.o,
                          ref: 'dreams/${d.id}',
                          snippet: d.t,
                        ),
                        icon: const Icon(Icons.flag_outlined),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _share(Dream d) async {
    final bytes = await dreamPicture(d);
    if (bytes == null) return _toast('ما كدرت أسوي الصورة');
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/png', name: 'حلم.png')],
        fileNameOverrides: ['حلم.png'],
        text: d.t,
      ),
    );
  }

  // ---------- writing ----------
  Future<void> _writer() async {
    final a = Auth.instance;
    if (!a.signedIn) {
      _toast('سجّل دخولك حتى تطلق حلمك');
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }
    if (store.mine.length >= 3) {
      _toast(
        'عندك 3 أحلام بالسما. احذف واحد من "أحلامي" حتى تكدر تطلق حلم جديد.',
      );
      return _mine();
    }
    final profile = await MyProfile.get();
    if (!mounted) return;
    final full = '${profile['fullName'] ?? ''}'.trim();
    final first = full.isEmpty ? '' : full.split(RegExp(r'\s+')).first;
    final gov = DreamStore.govFor(profile);
    final d = await showModalBottomSheet<Dream>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => _Writer(first: first, gov: gov),
    );
    if (d == null || !mounted) return;
    final fab = _fabKey.currentContext?.findRenderObject();
    final root = _rootKey.currentContext?.findRenderObject();
    if (fab is RenderBox && root is RenderBox) {
      final p = fab.localToGlobal(fab.size.center(Offset.zero), ancestor: root);
      _sky.launch(p.dx, p.dy);
    }
    _toast('حلمك طار للسما');
    await Future.delayed(const Duration(milliseconds: 1150));
    if (mounted) _sky.featured(d);
  }

  Future<void> _mine() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (bc) => ListenableBuilder(
        listenable: store,
        builder: (bc, _) {
          final mine = store.mine;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'أحلامي',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
                  const SizedBox(height: 8),
                  if (!Auth.instance.signedIn)
                    const Text('سجّل دخولك حتى تشوف أحلامك.')
                  else if (mine.isEmpty)
                    const Text('لحد هسه ما أطلقت أي حلم.'),
                  for (final d in mine)
                    Card(
                      child: ListTile(
                        title: Text(d.t),
                        subtitle: Text(
                          '${d.amen} آمين · ${timeAgo(DateTime.fromMillisecondsSinceEpoch(d.at))}',
                        ),
                        trailing: IconButton(
                          tooltip: 'حذف',
                          icon: const AkIcon(Icons.delete_outline),
                          onPressed: () => _delete(bc, d),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  if (Auth.instance.signedIn && mine.length < 3)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(bc);
                        _writer();
                      },
                      icon: const AkIcon(Icons.add),
                      label: const Text('حلم جديد'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(bc),
                    child: const Text('رجوع'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _delete(BuildContext bc, Dream d) async {
    final ok = await showDialog<bool>(
      context: bc,
      builder: (dc) => AlertDialog(
        title: const Text('تحذف حلمك؟'),
        content: const Text('يختفي من سما الأحلام وما يرجع.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc, false),
            child: const Text('لا'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dc, true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _toast(await store.delete(d) ? 'انحذف الحلم' : 'تعذر الحذف');
  }
}

class _Writer extends StatefulWidget {
  const _Writer({required this.first, required this.gov});
  final String first, gov;

  @override
  State<_Writer> createState() => _WriterState();
}

class _WriterState extends State<_Writer> {
  final _c = TextEditingController();
  String _cat = 'study';
  bool _showName = false, _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _send() async {
    final raw = _c.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (raw.length < 4) return _toast('اكتب حلمك أول');
    if (filterBadWords(raw).filtered) {
      return _toast('حلمك بيه كلمات غير مناسبة، عدّله');
    }
    var first = '';
    if (_showName && widget.first.isNotEmpty) {
      first = filterBadWords(widget.first).clean;
      if (first.length > 20) first = first.substring(0, 20);
    }
    setState(() => _busy = true);
    final (d, err) = await DreamStore.instance.post(
      raw,
      cat: _cat,
      firstName: first,
      gov: widget.gov,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) return _toast(err);
    Navigator.pop(context, d);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'شنو حلمك؟',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const Text(
              'اكتبه بجملة وحدة، وخلي طلاب العراق يشوفونه ويكولون "آمين"',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _c,
              autofocus: true,
              maxLength: 120,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'مثلاً: أصير طبيبة وأفتح عيادة مجانية بمدينتي',
                border: OutlineInputBorder(),
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (k, l) in dreamCats)
                  ChoiceChip(
                    selected: _cat == k,
                    label: Text(l),
                    onSelected: (_) => setState(() => _cat = k),
                  ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _showName,
              onChanged: (v) => setState(() => _showName = v == true),
              title: Text(
                'يطلع اسمي الأول${widget.first.isNotEmpty ? ' (${widget.first})' : ''}، وإلا يطلع "طالب${widget.gov.isNotEmpty ? ' من ${widget.gov}' : ''}"',
                style: const TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _purple),
              onPressed: _busy ? null : _send,
              icon: const AkIcon(Icons.send),
              label: const Text('أطلق حلمي'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A picture to share (the website's story card for a dream).
Future<Uint8List?> dreamPicture(Dream d) async {
  try {
    const w = 1080.0, h = 1920.0;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, h),
          const [Color(0xFF0A0620), Color(0xFF24104A), Color(0xFF431A5C)],
          const [0, .6, 1],
        ),
    );
    final rnd = Random(d.id.hashCode);
    final p = Paint();
    for (var i = 0; i < 160; i++) {
      p.color = Color.fromRGBO(255, 255, 255, .3 + rnd.nextDouble() * .6);
      c.drawCircle(
        Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * .9),
        rnd.nextDouble() * 2.4 + .6,
        p,
      );
    }
    double text(
      String s,
      double y,
      double size,
      Color col,
      FontWeight fw, {
      double maxW = w * .8,
    }) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: size,
            color: col,
            fontWeight: fw,
            height: 1.4,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: maxW);
      tp.paint(c, Offset((w - tp.width) / 2, y));
      return y + tp.height;
    }

    // badge
    final bp = TextPainter(
      text: const TextSpan(
        text: 'حلم من سما الأحلام',
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 40,
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final br = Rect.fromCenter(
      center: const Offset(w / 2, 520),
      width: bp.width + 60,
      height: bp.height + 30,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(br, const Radius.circular(60)),
      Paint()..color = _purple,
    );
    bp.paint(c, br.center - Offset(bp.width / 2, bp.height / 2));
    var y = text(d.t, 640, 76, Colors.white, FontWeight.w800);
    y = text(
      d.by + (d.amen > 0 ? ' · ${d.amen} طالب كالوا آمين' : ''),
      y + 40,
      40,
      Colors.white70,
      FontWeight.w400,
    );
    text(
      'اكتب حلمك إنت هم بأكـادمي السادس',
      h - 220,
      40,
      const Color(0xFFFFD68C),
      FontWeight.w700,
    );
    final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return bd?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}
