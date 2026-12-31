import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/mods.dart';
import 'marks.dart';
import 'honor_art.dart';

// إطار العنقاء: the moderators' photo frame (website js/phoenix.js). A
// rose-gold ring engraved with curling flames, four rubies, a small crown with
// a big ruby, gold points round it like a sun, and two phoenix wings of flame
// feathers that beat slowly: the wing rises and opens like a fan, then strikes
// down faster and folds, each row a moment behind the one before, every
// feather licking like a flame on its own clock. Behind the large ones turning
// rays and rising sparks.
//
// The drawing is 400 x 300 with the photo (radius 66) centred at 200,194, so
// against a photo of width D the frame is 3.03 D wide and 2.27 D tall.

const _cx = 200.0, _cy = 194.0, _beatMs = 3600.0, _d = math.pi / 180;

class _Feather {
  final int k;
  final double a, len, w, kk, ld, ldl;
  final Path flame, core;
  final Paint fill, glow;
  _Feather(this.k, this.a, this.len, this.w, this.kk, this.ld, this.ldl)
    : flame = _flame(len, w),
      core = _core(len, w),
      fill = Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(len, 0), _stops[k], [
          for (var i = 0; i < _stops[k].length; i++) i / (_stops[k].length - 1),
        ]),
      glow = Paint()
        ..color = const Color(0x73FF6E14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
}

Path _flame(double L, double W) => Path()
  ..moveTo(0, 0)
  ..cubicTo(L * .3, -W * .95, L * .72, -W * .7, L * 1.06, -W * 2.1)
  ..cubicTo(L * .93, -W * .6, L * .82, W * .55, L * .4, W * .62)
  ..cubicTo(L * .18, W * .6, L * .05, W * .3, 0, 0)
  ..close();

Path _core(double L, double W) => Path()
  ..moveTo(L * .2, W * .1)
  ..cubicTo(L * .5, -W * .1, L * .78, -W * .2, L * .98, -W * 1.6)
  ..cubicTo(L * .8, -W * .5, L * .55, W * .3, L * .2, W * .1)
  ..close();

const _stops = [
  [Color(0xFF9E1C10), Color(0xFFF2541A), Color(0xFFFFB52E), Color(0xFFFFF1B8)],
  [Color(0xFFB52814), Color(0xFFF56A1E), Color(0xFFFFC844), Color(0xFFFFF6D0)],
  [Color(0xFFC93A18), Color(0xFFFA8A2A), Color(0xFFFFD86A)],
  [Color(0xFFD85020), Color(0xFFFFB040)],
];

final List<_Feather> _feathers = () {
  final rows = <(int, double, double, double Function(double), double)>[
    (
      12,
      -86,
      10,
      (t) => 124 + 56 * math.sin(math.pi * math.min(1, t * 1.3)) - 54 * t,
      9,
    ),
    (11, -78, 16, (t) => 86 + 26 * math.sin(math.pi * t) - 24 * t, 9),
    (10, -70, 20, (t) => 56 + 10 * math.sin(math.pi * t), 8.5),
    (8, -58, 20, (_) => 32, 8),
  ];
  final out = <_Feather>[];
  for (var k = 0; k < rows.length; k++) {
    final (n, a0, a1, len, w) = rows[k];
    for (var i = 0; i < n; i++) {
      final t = i / (n - 1);
      out.add(
        _Feather(
          k,
          (a0 + (a1 - a0) * t) * _d,
          len(t),
          w,
          t * 2 - 1,
          0.8 + ((i * 37 + k * 13) % 10) / 20,
          -((i * 53 + k * 29) % 17) / 10,
        ),
      );
    }
  }
  return out;
}();

/// A CSS-like cubic-bezier easing.
double Function(double) _bez(double x1, double y1, double x2, double y2) {
  double a(double p, double q) => 1 - 3 * q + 3 * p;
  double b(double p, double q) => 3 * q - 6 * p;
  double c(double p) => 3 * p;
  double at(double t, double p, double q) =>
      ((a(p, q) * t + b(p, q)) * t + c(p)) * t;
  double slope(double t, double p, double q) =>
      3 * a(p, q) * t * t + 2 * b(p, q) * t + c(p);
  return (x) {
    var t = x;
    for (var i = 0; i < 6; i++) {
      final s = slope(t, x1, x2);
      if (s.abs() < 1e-6) break;
      t -= (at(t, x1, x2) - x) / s;
    }
    return at(t.clamp(0, 1), y1, y2);
  };
}

final _up = _bez(.35, 0, .45, 1),
    _down = _bez(.55, 0, .25, 1),
    _inout = _bez(.42, 0, .58, 1);

/// 0 at the bottom of the beat, 1 at its top.
double phxBeat(double ms) {
  final p = (((ms % _beatMs) + _beatMs) % _beatMs) / _beatMs;
  return p < .58 ? _up(p / .58) : 1 - _down((p - .58) / .42);
}

double _lerp(double a, double b, double t) => a + (b - a) * t;
const _rowAmp = [
  [6.0, -8.0, 300.0],
  [4.0, -5.0, 200.0],
  [2.0, -3.0, 100.0],
  [0.0, 0.0, 0.0],
];

// ---------------------------------------------------------------------------
// the ring: a still drawing, recorded once

ui.Picture? _ringPic;
ui.Picture _ring() => _ringPic ??= () {
  final rec = ui.PictureRecorder();
  final g = Canvas(rec);
  const c = Offset(_cx, _cy);
  Shader lin(Rect r, List<Color> cs, {bool vert = false, bool diag = false}) =>
      ui.Gradient.linear(
        r.topLeft,
        diag
            ? r.bottomRight
            : vert
            ? r.bottomLeft
            : r.topRight,
        cs,
        [for (var i = 0; i < cs.length; i++) i / (cs.length - 1)],
      );
  const bandC = [
    Color(0xFFFFD9B0),
    Color(0xFFE98A55),
    Color(0xFFA0391A),
    Color(0xFFD9774A),
    Color(0xFFFFC9A0),
  ];
  const rimC = [
    Color(0xFFFFF1E0),
    Color(0xFF8E2E10),
    Color(0xFFF5B07A),
    Color(0xFF7A220A),
  ];
  const gemC = [
    Color(0xFFFFE6E6),
    Color(0xFFFF5A5A),
    Color(0xFFC0102A),
    Color(0xFF6E0818),
  ];
  Shader bead(Rect r) => ui.Gradient.radial(
    r.topLeft + Offset(r.width * .35, r.height * .3),
    r.width * .75,
    const [Color(0xFFFFF4E6), Color(0xFFE58A4A), Color(0xFF8A2A0A)],
    const [0, .5, 1],
  );
  const dark = Color(0xFF5E1A08);
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..color = dark;
  // the sun of gold points
  for (var i = 0; i < 32; i++) {
    final L = i.isOdd ? 98.0 : 108.0, w = i.isOdd ? 4.5 : 6.5;
    final p = Path()
      ..moveTo(_cx - w, _cy - 84)
      ..lineTo(_cx, _cy - L)
      ..lineTo(_cx + w, _cy - 84)
      ..close();
    g.save();
    g.translate(_cx, _cy);
    g.rotate(i * 2 * math.pi / 32);
    g.translate(-_cx, -_cy);
    g.drawPath(
      p,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(_cx, _cy - 84),
          Offset(_cx, _cy - L),
          const [Color(0xFF9E2E10), Color(0xFFF08A3A), Color(0xFFFFE0A8)],
          const [0, .5, 1],
        ),
    );
    g.drawPath(p, stroke..strokeWidth = .5);
    g.restore();
  }
  // shadow and band
  g.drawCircle(
    c + const Offset(0, 2),
    78,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..color = const Color(0x4D000000),
  );
  final bandRect = Rect.fromCircle(center: c, radius: 86);
  g.drawCircle(
    c,
    76,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20
      ..shader = lin(bandRect, bandC, vert: true),
  );
  // the engraving: curling flames cut into the band
  final fl = Path()
    ..moveTo(-12, 6)
    ..cubicTo(-10, -2, -2, -2, 0, -8)
    ..cubicTo(2, -2, 6, -3, 5, 4)
    ..cubicTo(9, 0, 12, 2, 12, 6)
    ..moveTo(-3, 5)
    ..cubicTo(-3, 0, 1, 0, 1, -3)
    ..cubicTo(3, 1, 3, 3, 2, 5);
  final lip = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.7
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xB3FFD6AA);
  final cut = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.35
    ..strokeCap = StrokeCap.round
    ..color = dark;
  for (var i = 0; i < 14; i++) {
    g.save();
    g.translate(_cx, _cy);
    g.rotate(i * 2 * math.pi / 14);
    g.translate(0, -76);
    g.drawPath(fl.shift(const Offset(0, .7)), lip);
    g.drawPath(fl, cut);
    g.restore();
  }
  // rims
  for (final r in [87.0, 65.5]) {
    g.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..shader = lin(Rect.fromCircle(center: c, radius: r), rimC, diag: true),
    );
  }
  // beads
  for (var i = 0; i < 56; i++) {
    final a = i / 56 * math.pi * 2;
    final p = c + Offset(math.cos(a) * 91, math.sin(a) * 91);
    g.drawCircle(
      p,
      1.9,
      Paint()..shader = bead(Rect.fromCircle(center: p, radius: 1.9)),
    );
  }
  Path diamond(double w, double h) => Path()
    ..moveTo(0, -h)
    ..lineTo(w, 0)
    ..lineTo(0, h)
    ..lineTo(-w, 0)
    ..close();
  final gemLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .6
    ..color = const Color(0x99FFFFFF);
  // four rubies
  for (final a in [45.0, 135.0, 225.0, 315.0]) {
    g.save();
    g.translate(_cx, _cy);
    g.rotate(a * _d);
    g.translate(0, -76);
    g.drawCircle(
      Offset.zero,
      6.5,
      Paint()
        ..shader = lin(
          Rect.fromCircle(center: Offset.zero, radius: 6.5),
          bandC,
          vert: true,
        ),
    );
    g.drawCircle(Offset.zero, 6.5, stroke..strokeWidth = .8);
    final dm = diamond(4.3, 5);
    g.drawPath(
      dm,
      Paint()
        ..shader = lin(
          Rect.fromCenter(center: Offset.zero, width: 8.6, height: 10),
          gemC,
          diag: true,
        ),
    );
    g.drawPath(dm, gemLine);
    g.drawCircle(
      const Offset(-1.3, -1.6),
      1,
      Paint()..color = const Color(0xE6FFFFFF),
    );
    g.restore();
  }
  // the crown with a big ruby
  g.save();
  g.translate(_cx, _cy - 92);
  final crown = Path()
    ..moveTo(-30, 6)
    ..cubicTo(-24, -2, -14, -4, -10, -14)
    ..lineTo(-5, -4)
    ..lineTo(0, -22)
    ..lineTo(5, -4)
    ..lineTo(10, -14)
    ..cubicTo(14, -4, 24, -2, 30, 6)
    ..cubicTo(14, 10, -14, 10, -30, 6)
    ..close();
  g.drawPath(
    crown,
    Paint()..shader = lin(crown.getBounds(), bandC, vert: true),
  );
  g.drawPath(crown, stroke..strokeWidth = 1);
  for (final x in [-10.0, 10.0]) {
    final p = Offset(x, -15);
    g.drawCircle(
      p,
      2.4,
      Paint()..shader = bead(Rect.fromCircle(center: p, radius: 2.4)),
    );
  }
  final big = Path()
    ..moveTo(0, -6)
    ..lineTo(9, 4)
    ..lineTo(0, 16)
    ..lineTo(-9, 4)
    ..close();
  g.drawPath(big, Paint()..shader = lin(big.getBounds(), gemC, diag: true));
  g.drawPath(
    big,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..color = const Color(0xBFFFFFFF),
  );
  g.drawPath(
    Path()
      ..moveTo(0, -6)
      ..lineTo(3, 4)
      ..lineTo(0, 16)
      ..moveTo(-9, 4)
      ..lineTo(9, 4),
    gemLine..color = const Color(0x73FFFFFF),
  );
  g.restore();
  // the clasp under the photo
  g.save();
  g.translate(_cx, _cy + 90);
  final clasp = Path()
    ..moveTo(-22, -4)
    ..cubicTo(-12, 6, 12, 6, 22, -4)
    ..lineTo(16, 8)
    ..lineTo(22, 14)
    ..cubicTo(8, 10, -8, 10, -22, 14)
    ..lineTo(-16, 8)
    ..close();
  g.drawPath(
    clasp,
    Paint()..shader = lin(clasp.getBounds(), bandC, vert: true),
  );
  g.drawPath(clasp, stroke..strokeWidth = .9);
  g.drawCircle(
    Offset.zero,
    4,
    Paint()
      ..shader = lin(
        Rect.fromCircle(center: Offset.zero, radius: 4),
        gemC,
        diag: true,
      ),
  );
  g.drawCircle(
    Offset.zero,
    4,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0xCCFFFFFF),
  );
  g.restore();
  return rec.endRecording();
}();

// ---------------------------------------------------------------------------

/// The sizes the website uses: lg (profile), md (profile popup), pd (the
/// podium), sm (list rows).
const _wingScale = {'lg': 1.0, 'md': 1.0, 'pd': .95, 'sm': .55};

// sparks rising round the large frames: left %, top %, delay s, drift px, round
const _sparks = [
  (18.0, 40.0, 0.0, -8.0, false),
  (80.0, 22.0, -1.2, 6.0, false),
  (26.0, 62.0, -2.4, 10.0, true),
  (74.0, 64.0, -3.1, -6.0, true),
  (40.0, 30.0, -.7, 4.0, true),
  (62.0, 34.0, -1.9, -5.0, false),
  (10.0, 58.0, -3.4, 8.0, true),
  (90.0, 52.0, -.3, -8.0, false),
  (50.0, 18.0, -2.7, 0.0, true),
];

// The small frames (list rows, the podium) are drawn from pictures made
// once: each row of feathers and the ring are still drawings that only turn
// and stretch with the beat, so every frame draws 9 images instead of about
// 160 feather paths with their blurred glow. Shared by every frame of the same
// size on screen.
final _rowCache = <String, (ui.Image, Rect)>{};
final _ringCache = <String, ui.Image>{};

/// The feathers of row [k] round their root, recorded at [px] pixels per
/// drawing unit.
(ui.Image, Rect) _rowImage(int k, double px, bool glow) =>
    _rowCache.putIfAbsent('$k|$px|$glow', () {
      var b = Rect.zero;
      final fs = [
        for (final f in _feathers)
          if (f.k == k) f,
      ];
      for (final f in fs) {
        final m = Matrix4.rotationZ(f.a).storage;
        b = b.expandToInclude(f.flame.transform(m).getBounds());
      }
      b = b.inflate(10);
      final rec = ui.PictureRecorder();
      final g = Canvas(rec);
      g.scale(px, px);
      g.translate(-b.left, -b.top);
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .6
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x998C1E0A);
      final corePaint = Paint()..color = const Color(0x73FFECAA);
      for (final f in fs) {
        g.save();
        g.rotate(f.a);
        if (glow) g.drawPath(f.flame, f.glow);
        g.drawPath(f.flame, f.fill);
        g.drawPath(f.flame, edge);
        g.drawPath(f.core, corePaint);
        g.restore();
      }
      final img = rec.endRecording().toImageSync(
        (b.width * px).ceil(),
        (b.height * px).ceil(),
      );
      return (img, b);
    });

ui.Image _ringImage(double px) => _ringCache.putIfAbsent('$px', () {
  final rec = ui.PictureRecorder();
  final g = Canvas(rec);
  g.scale(px, px);
  g.drawPicture(_ring());
  return rec.endRecording().toImageSync((400 * px).ceil(), (300 * px).ceil());
});

final _imgPaint = Paint()..filterQuality = FilterQuality.medium;

void _drawImg(Canvas g, ui.Image img, Rect dst) => g.drawImageRect(
  img,
  Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
  dst,
  _imgPaint,
);

class PhoenixPainter extends CustomPainter {
  PhoenixPainter(
    this.size,
    this.ms, {
    this.still = false,
    this.back = false,
    this.dpr = 0,
  });
  final String size;
  final double ms;
  final bool still;

  /// The screen's pixel ratio: with it the small frames are drawn from
  /// pictures made once (0 = draw every feather, as for the big frames).
  final double dpr;

  bool get _cached => dpr > 0 && (size == 'sm' || size == 'pd');

  /// The layer behind the photo (rays and halo); the rest goes over it.
  final bool back;

  bool get _big => size == 'lg' || size == 'md';
  bool get _small => size == 'sm';

  @override
  void paint(Canvas canvas, Size s) {
    final sc = s.width / 400;
    canvas.save();
    canvas.scale(sc, sc);
    final b = phxBeat(ms);
    if (back) {
      if (_big) _rays(canvas, b);
      canvas.restore();
      return;
    }
    if (_cached) {
      // pixels per drawing unit, rounded up so a few sizes share pictures
      double q(double v) => (v * 4).ceil() / 4;
      final px = sc * dpr;
      _wingsCached(canvas, b, q(px * (_wingScale[size] ?? 1) * 1.05));
      _drawImg(canvas, _ringImage(q(px)), const Rect.fromLTWH(0, 0, 400, 300));
    } else {
      _wings(canvas, b);
      canvas.drawPicture(_ring());
    }
    _glint(canvas);
    _twinkle(canvas);
    if (size == 'lg') _sparkle(canvas);
    canvas.restore();
  }

  void _rays(Canvas g, double b) {
    const c = Offset(_cx, _cy), r = 191.4;
    final rect = Rect.fromCircle(center: c, radius: r);
    g.saveLayer(rect, Paint());
    g.save();
    g.translate(_cx, _cy);
    g.rotate((ms / 40000) * 2 * math.pi);
    final ray = Paint()..color = const Color(0x73FF7828);
    for (var i = 0; i < 24; i++) {
      final a0 = i * 15 * _d;
      g.drawPath(
        Path()
          ..moveTo(0, 0)
          ..arcTo(
            Rect.fromCircle(center: Offset.zero, radius: r),
            a0,
            5 * _d,
            false,
          )
          ..close(),
        ray,
      );
    }
    g.restore();
    g.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(
          c,
          r,
          const [
            Color(0x00000000),
            Color(0x00000000),
            Color(0xFF000000),
            Color(0x80000000),
            Color(0x00000000),
          ],
          const [0, .36, .44, .7, 1],
        ),
    );
    g.restore();
    // the halo breathes with the beat
    final hs = _lerp(.95, 1.05, b), ho = _lerp(.4, .95, b);
    g.drawCircle(
      c,
      r * .72 * hs,
      Paint()
        ..shader = ui.Gradient.radial(c, r * .72 * hs, [
          Color.fromRGBO(255, 110, 30, .55 * ho),
          const Color(0x00FF6E1E),
        ]),
    );
  }

  void _wings(Canvas g, double b) {
    final ws = _wingScale[size] ?? 1;
    final up = size == 'pd' ? -31 * _d : 0.0, amp = size == 'pd' ? .55 : 1.0;
    final rot = up + _lerp(13, -17, b) * amp * _d;
    final sx = _lerp(.95, 1.04, b), sy = _lerp(.94, 1.03, b);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .6
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0x998C1E0A);
    final corePaint = Paint()..color = const Color(0x73FFECAA);
    final rowBeat = <double>[
      for (final r in _rowAmp) r[2] > 0 ? phxBeat(ms + r[2]) : 0.0,
    ];
    final fanBeat = [for (var k = 0; k < 4; k++) phxBeat(ms + k * 100)];
    final lite = _small || still;
    for (final side in [1.0, -1.0]) {
      for (final fe in _feathers) {
        final ra = _rowAmp[fe.k];
        var fan = 0.0, lx = 1.0, ly = 1.0, sk = 0.0;
        if (!lite) {
          fan = fe.kk * _lerp(-5, 9, fanBeat[fe.k]) * _d;
          var q = (ms / 1000 - fe.ldl) / fe.ld;
          final n = q.floor();
          q -= n;
          if (n.isOdd) q = 1 - q;
          q = _inout(q);
          lx = _lerp(.97, 1.04, q);
          ly = _lerp(.9, 1.12, q);
          sk = math.tan(_lerp(-2, 2, q) * _d);
        }
        g.save();
        g.translate(_cx + side * 80, _cy - 18);
        if (side < 0) g.scale(-1, 1);
        if (ws != 1) g.scale(ws, ws);
        g.rotate(rot);
        g.scale(sx, sy);
        if (ra[2] > 0) g.rotate(_lerp(ra[0], ra[1], rowBeat[fe.k]) * _d);
        g.rotate(fe.a + fan);
        if (!lite) {
          g.skew(0, sk);
          g.scale(lx, ly);
        }
        if (!_small) g.drawPath(fe.flame, fe.glow);
        g.drawPath(fe.flame, fe.fill);
        g.drawPath(fe.flame, edge);
        g.drawPath(fe.core, corePaint);
        g.restore();
      }
    }
  }

  /// The wings from the row pictures: each row turns as one piece with the
  /// beat (the small frames' way: no fan, no flicker of single feathers).
  void _wingsCached(Canvas g, double b, double px) {
    final ws = _wingScale[size] ?? 1;
    final up = size == 'pd' ? -31 * _d : 0.0, amp = size == 'pd' ? .55 : 1.0;
    final rot = up + _lerp(13, -17, b) * amp * _d;
    final sx = _lerp(.95, 1.04, b), sy = _lerp(.94, 1.03, b);
    final glow = !_small;
    for (final side in [1.0, -1.0]) {
      for (var k = 0; k < _rowAmp.length; k++) {
        final ra = _rowAmp[k];
        final (img, rect) = _rowImage(k, px, glow);
        g.save();
        g.translate(_cx + side * 80, _cy - 18);
        if (side < 0) g.scale(-1, 1);
        if (ws != 1) g.scale(ws, ws);
        g.rotate(rot);
        g.scale(sx, sy);
        if (ra[2] > 0) {
          g.rotate(_lerp(ra[0], ra[1], phxBeat(ms + ra[2])) * _d);
        }
        _drawImg(g, img, rect);
        g.restore();
      }
    }
  }

  // a glint running round the ring
  void _glint(Canvas g) {
    const r = 86.0;
    final a = (ms / 5000) * 2 * math.pi;
    g.save();
    g.translate(_cx, _cy);
    g.rotate(a - math.pi / 2);
    g.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r * .88),
      .70 * 2 * math.pi,
      .16 * 2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .2
        ..blendMode = BlendMode.screen
        ..shader = ui.Gradient.sweep(
          Offset.zero,
          const [Color(0x00FFFFF5), Color(0xF2FFFFF5), Color(0x00FFFFF5)],
          const [.70, .78, .86],
        ),
    );
    g.restore();
  }

  static Path _star(double r) {
    final p = Path();
    const pts = [
      (0.5, 0.0),
      (0.6, 0.4),
      (1.0, 0.5),
      (0.6, 0.6),
      (0.5, 1.0),
      (0.4, 0.6),
      (0.0, 0.5),
      (0.4, 0.4),
    ];
    for (var i = 0; i < pts.length; i++) {
      final (x, y) = pts[i];
      final o = Offset((x - .5) * 2 * r, (y - .5) * 2 * r);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  // the star on the crown's ruby
  void _twinkle(Canvas g) {
    final p = ((ms % _beatMs) + _beatMs) % _beatMs / _beatMs;
    double o, s;
    if (p < .55) {
      return;
    } else if (p < .68) {
      final t = (p - .55) / .13;
      o = t;
      s = _lerp(.2, 1, t);
    } else if (p < .84) {
      final t = (p - .68) / .16;
      o = 1 - t;
      s = _lerp(1, .3, t);
    } else {
      return;
    }
    g.save();
    g.translate(199.2, 100.6);
    g.rotate(_lerp(0, 90, (p - .55) / .29) * _d);
    g.scale(s, s);
    g.drawPath(_star(6.4), Paint()..color = Color.fromRGBO(255, 255, 255, o));
    g.restore();
  }

  void _sparkle(Canvas g) {
    for (final (x, y, dl, dx, dot) in _sparks) {
      final t = (((ms / 1000 - dl) % 3.6) + 3.6) % 3.6 / 3.6;
      final o = t < .25
          ? t / .25
          : t < .7
          ? _lerp(1, .9, (t - .25) / .45)
          : _lerp(.9, 0, (t - .7) / .3);
      final e = _inout(t);
      final pos = Offset(x * 4 + dx * 1.4 * e, y * 3 + _lerp(14, -63, e));
      final sc = _lerp(.4, 1, e);
      g.save();
      g.translate(pos.dx, pos.dy);
      g.scale(sc, sc);
      if (dot) {
        g.drawCircle(
          Offset.zero,
          5,
          Paint()
            ..color = Color.fromRGBO(255, 122, 26, .6 * o)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
        g.drawCircle(
          Offset.zero,
          2.6,
          Paint()..color = Color.fromRGBO(255, 226, 160, o),
        );
      } else {
        g.rotate(_lerp(0, 120, e) * _d);
        g.drawPath(
          _star(6),
          Paint()
            ..color = Color.fromRGBO(255, 122, 26, .7 * o)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
        );
        g.drawPath(
          _star(4.8),
          Paint()..color = Color.fromRGBO(255, 226, 160, o),
        );
      }
      g.restore();
    }
  }

  @override
  bool shouldRepaint(PhoenixPainter old) =>
      old.ms != ms ||
      old.size != size ||
      old.still != still ||
      old.back != back ||
      old.dpr != dpr;
}

/// A photo of width [diameter] wearing the phoenix frame. The frame reaches
/// about one photo above it, one to each side and a third under it; it is
/// drawn outside the photo's box, so leave room round it.
class PhoenixFrame extends StatefulWidget {
  const PhoenixFrame({
    super.key,
    required this.child,
    required this.diameter,
    this.size = 'sm',
  });
  final Widget child;
  final double diameter;
  final String size;
  @override
  State<PhoenixFrame> createState() => _PhoenixFrameState();
}

class _PhoenixFrameState extends State<PhoenixFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 36),
  );
  final _clock = Stopwatch()..start();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.diameter;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget layer(bool back) => Positioned(
      left: -1.0152 * d,
      top: -0.9697 * d,
      width: 3.0303 * d,
      height: 2.2727 * d,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, _) => CustomPaint(
              painter: PhoenixPainter(
                widget.size,
                still ? 900 : _clock.elapsedMilliseconds.toDouble(),
                still: still,
                back: back,
                dpr: dpr,
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      width: d,
      height: d,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (widget.size == 'lg' || widget.size == 'md') layer(true),
          Positioned.fill(child: widget.child),
          layer(false),
        ],
      ),
    );
  }
}

/// [child] (a round photo of width [diameter]) in the phoenix frame when
/// [uid] is a moderator whose frame is on; otherwise just [child].
class PhxAvatar extends StatelessWidget {
  const PhxAvatar({
    super.key,
    required this.uid,
    required this.diameter,
    required this.child,
    this.size = 'sm',
    this.room = false,
  });
  final String? uid;
  final double diameter;
  final String size;
  final Widget child;

  /// Leave room above and under the photo for the frame (it reaches about
  /// one photo above it and a third under it).
  final bool room;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (_, _) {
      if (ModStore.instance.isBanned(uid)) return BanFace(size: diameter);
      if (!ModStore.instance.hasPhx(uid)) {
        return RankFrame(uid: uid, size: diameter, child: child);
      }
      final f = PhoenixFrame(diameter: diameter, size: size, child: child);
      return room
          ? Padding(
              padding: EdgeInsets.only(
                top: diameter * .78,
                bottom: diameter * .3,
              ),
              child: f,
            )
          : f;
    },
  );
}
