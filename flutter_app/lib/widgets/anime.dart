import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// رسم الشخصيات (js/anime.js): soft, cute anime busts painted in code, in
/// layers (hair behind, body, head with its expression, hair in front, a
/// hand writing, a hand on the cheek) that the study room stands at the
/// desks and moves a little. A bust is a 512×512 box; every layer shares it.

class AnimeChar {
  final String id, n, g, about;
  final int unlock;
  final Map<String, String> s;
  final bool wink;
  const AnimeChar(
    this.id,
    this.n,
    this.g,
    this.unlock,
    this.about,
    this.s, {
    this.wink = false,
  });
  String operator [](String k) => s[k] ?? '';
  Color c(String k) => hexColor(s[k] ?? '#000000');
}

const animeChars = [
  AnimeChar('lulu', 'لولو', 'f', 0, 'بنت خجولة ودودة', {
    'hair': 'long', 'bangs': 'center', 'hc': '#EFD7A3', 'hs': '#FFF2D2', //
    'skin': '#FFE9DE',
    'eye': '#5B6CF2',
    'eye2': '#9AA8FF',
    'outfit': 'cardigan',
    'top': '#F6C3D2', 'topD': '#E39FB6', 'inner': '#FFFFFF', 'ears': 'dog',
    'earC': '#E6C690', 'acc': 'bow', 'accC': '#F27A9E',
  }, wink: true),
  AnimeChar('rio', 'ريو', 'm', 0, 'ولد نشيط وهادي', {
    'hair': 'short', 'bangs': 'spiky', 'hc': '#7A5238', 'hs': '#A5764F', //
    'skin': '#FFE0CC', 'eye': '#2E9577', 'eye2': '#7FE0BF', 'outfit': 'hoodie',
    'top': '#5A8FE0', 'topD': '#3F6FC0', 'inner': '#FFFFFF', 'ears': '',
    'acc': 'headphones', 'accC': '#F4F1EA',
  }),
  AnimeChar('mimi', 'ميمي', 'f', 15, 'قطوة شقية', {
    'hair': 'twin', 'bangs': 'straight', 'hc': '#F7A9CB', 'hs': '#FFD3E6', //
    'skin': '#FFE9DE', 'eye': '#E0539F', 'eye2': '#FFA0D0', 'outfit': 'sailor',
    'top': '#FFFFFF', 'topD': '#E6DFF0', 'inner': '#FFFFFF', 'coll': '#F27AAB',
    'ears': 'cat', 'earC': '#F7A9CB', 'acc': 'band', 'accC': '#FFFFFF',
  }),
  AnimeChar('soma', 'سوما', 'm', 30, 'ذكي ورزين', {
    'hair': 'short', 'bangs': 'side', 'hc': '#C8D2E0', 'hs': '#EEF3FA', //
    'skin': '#FFE5D5', 'eye': '#7B5CF0', 'eye2': '#B9A8FF', 'outfit': 'uniform',
    'top': '#34405F', 'topD': '#262F49', 'inner': '#FFFFFF', 'coll': '#C8423B',
    'ears': '', 'acc': 'glasses', 'accC': '#2B2B38',
  }),
  AnimeChar('nana', 'نانا', 'f', 60, 'جدّية وقوية', {
    'hair': 'bob', 'bangs': 'straight', 'hc': '#2D2433', 'hs': '#5A4B68', //
    'skin': '#FFE6D8', 'eye': '#D4493F', 'eye2': '#FF9A8F', 'outfit': 'sailor',
    'top': '#F7F7FB', 'topD': '#DCDCEA', 'inner': '#FFFFFF', 'coll': '#2E3C75',
    'ears': '', 'acc': 'ribbon', 'accC': '#D4493F',
  }),
  AnimeChar('yuki', 'يوكي', 'f', 100, 'هادية مثل الثلج', {
    'hair': 'ponytail', 'bangs': 'center', 'hc': '#BCE2F7', 'hs': '#EAF8FF', //
    'skin': '#FFEDE3', 'eye': '#4AA3E8', 'eye2': '#9BD5FF', 'outfit': 'scarf',
    'top': '#F2FAFF', 'topD': '#CFE6F5', 'inner': '#FFFFFF', 'ears': '',
    'acc': 'scarf', 'accC': '#E86A7A',
  }),
  AnimeChar('hiro', 'هيرو', 'm', 160, 'حماسي ما يكل', {
    'hair': 'short', 'bangs': 'spiky', 'hc': '#F28A2E', 'hs': '#FFC27A', //
    'skin': '#FFDCC4', 'eye': '#E8A100', 'eye2': '#FFD966', 'outfit': 'hoodie',
    'top': '#F7D54A', 'topD': '#DDB92B', 'inner': '#FFFFFF', 'ears': '',
    'acc': 'band', 'accC': '#D9402B',
  }),
  AnimeChar('koko', 'كوكو', 'm', 240, 'دبدوب لطيف', {
    'hair': 'short', 'bangs': 'center', 'hc': '#7ACB8C', 'hs': '#B2EBBE', //
    'skin': '#FFE5D5', 'eye': '#3A9E73', 'eye2': '#8CE8BF', 'outfit': 'bear',
    'top': '#C99C6C', 'topD': '#A98050', 'inner': '#FFFFFF', 'ears': 'bear',
    'earC': '#C99C6C', 'acc': '',
  }),
  AnimeChar('remi', 'ريمي', 'f', 360, 'دودة كتب', {
    'hair': 'bun', 'bangs': 'center', 'hc': '#9D7DDD', 'hs': '#C9B3F5', //
    'skin': '#FFE9DE', 'eye': '#7F5AE0', 'eye2': '#B9A0FF', 'outfit': 'sweater',
    'top': '#D9CDF6', 'topD': '#B9A8E6', 'inner': '#FFFFFF', 'ears': '',
    'acc': 'glasses', 'accC': '#F4F1EA',
  }),
  AnimeChar('saki', 'ساكي', 'f', 520, 'نار وحماس', {
    'hair': 'buns', 'bangs': 'straight', 'hc': '#E2483C', 'hs': '#FF8A7B', //
    'skin': '#FFE6D8',
    'eye': '#F29B1D',
    'eye2': '#FFD27A',
    'outfit': 'cardigan',
    'top': '#FFF1F3', 'topD': '#EBCBD2', 'inner': '#FFFFFF', 'ears': 'cat',
    'earC': '#E2483C', 'acc': 'ribbon', 'accC': '#FFFFFF',
  }),
  AnimeChar('ren', 'رين', 'm', 700, 'ثعلب غامض', {
    'hair': 'long', 'bangs': 'side', 'hc': '#F4F1EA', 'hs': '#FFFFFF', //
    'skin': '#FFE9DE', 'eye': '#E0734A', 'eye2': '#FFB38F', 'outfit': 'robe',
    'top': '#3D3552', 'topD': '#2B253F', 'inner': '#E9E4F2', 'ears': 'fox',
    'earC': '#F4F1EA', 'acc': '',
  }),
];

AnimeChar charById(String? id) =>
    animeChars.where((c) => c.id == id).firstOrNull ?? animeChars.first;

// ---------- colour helpers (the website's tone / rgba) ----------

Color hexColor(String h) =>
    Color(0xFF000000 | int.parse(h.substring(1), radix: 16));

List<double> _hsl(Color c) {
  final r = (c.r), g = (c.g), b = (c.b);
  final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
  double h = 0, s = 0;
  final l = (mx + mn) / 2;
  if (mx != mn) {
    final d = mx - mn;
    s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
    h = mx == r
        ? (g - b) / d + (g < b ? 6 : 0)
        : mx == g
        ? (b - r) / d + 2
        : (r - g) / d + 4;
    h /= 6;
  }
  return [h, s, l];
}

Color _fromHsl(double h, double s, double l) {
  int f(double n) {
    final k = (n + h * 12) % 12, a = s * math.min(l, 1 - l);
    return (255 * (l - a * math.max(-1, math.min(math.min(k - 3, 9 - k), 1))))
        .round();
  }

  return Color.fromARGB(255, f(0), f(8), f(4));
}

/// Lighter / darker (and more or less saturated) by HSL steps.
Color tone(Color c, double dl, [double ds = 0, double dh = 0]) {
  final x = _hsl(c);
  return _fromHsl(
    (x[0] + dh + 1) % 1,
    (x[1] + ds).clamp(0, 1),
    (x[2] + dl).clamp(0.03, 0.97),
  );
}

Color _a(Color c, double a) => c.withValues(alpha: a.clamp(0, 1));

// ---------- path helpers ----------

typedef P = List<double>;

const double _box = 512;

/// A smooth closed (or open) curve through the points.
Path _curve(List<P> pts, {bool closed = true, double k = 0.5}) {
  final n = pts.length, p = Path()..moveTo(pts[0][0], pts[0][1]);
  P at(int i) => pts[closed ? (i + n) % n : i.clamp(0, n - 1)];
  final m = closed ? n : n - 1;
  for (var i = 0; i < m; i++) {
    final p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
    p.cubicTo(
      p1[0] + (p2[0] - p0[0]) * k / 3,
      p1[1] + (p2[1] - p0[1]) * k / 3,
      p2[0] - (p3[0] - p1[0]) * k / 3,
      p2[1] - (p3[1] - p1[1]) * k / 3,
      p2[0],
      p2[1],
    );
  }
  if (closed) p.close();
  return p;
}

void _shape(
  Canvas g,
  List<P> pts, {
  required Color c,
  Color? c1,
  Color? c2,
  Color? shade,
  double shadeA = 0.35,
  double shadeFrom = 0.62,
  Color? line,
  bool noLine = false,
  double lw = 4,
  double k = 0.5,
  bool closed = true,
}) {
  final path = _curve(pts, closed: closed, k: k);
  final ys = pts.map((p) => p[1]);
  final y0 = ys.reduce(math.min), y1 = ys.reduce(math.max);
  g.drawPath(
    path,
    Paint()
      ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1 + .01), [
        c1 ?? c,
        c2 ?? tone(c, -0.1),
      ]),
  );
  if (shade != null) {
    g.save();
    g.clipPath(path);
    final f = y0 + (y1 - y0) * shadeFrom;
    g.drawRect(
      Rect.fromLTRB(0, f, _box, y1),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, f), Offset(0, y1 + .01), [
          _a(shade, 0),
          _a(shade, shadeA),
        ]),
    );
    g.restore();
  }
  if (!noLine) {
    g.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = lw
        ..strokeJoin = StrokeJoin.round
        ..color = line ?? tone(c, -0.28, 0.05),
    );
  }
}

void _strand(
  Canvas g,
  List<P> pts,
  Color col,
  double w, [
  double a = 1,
  double blur = 0,
]) {
  final p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..color = _a(col, a);
  if (blur > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
  g.drawPath(_curve(pts, closed: false, k: 0.6), p);
}

void _blob(
  Canvas g,
  double x,
  double y,
  double rx,
  double ry,
  Color col, [
  double a = 1,
  double rot = 0,
]) {
  final p = Paint()..color = _a(col, a);
  if (rot == 0) {
    g.drawOval(
      Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
      p,
    );
    return;
  }
  g.save();
  g.translate(x, y);
  g.rotate(rot);
  g.drawOval(
    Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
    p,
  );
  g.restore();
}

void _glow(Canvas g, double x, double y, double r, Color col, double a) {
  g.drawCircle(
    Offset(x, y),
    r,
    Paint()
      ..shader = ui.Gradient.radial(Offset(x, y), r, [_a(col, a), _a(col, 0)]),
  );
}

Rect _ov(double x, double y, double rx, double ry) =>
    Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2);

Paint _stroke(Color c, double w, {bool round = true}) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..color = c
  ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
  ..strokeJoin = StrokeJoin.round;

// ---------- hair: the part behind the head ----------

void _hairBack(Canvas g, AnimeChar d) {
  final hc = d.c('hc'), lineC = tone(hc, -0.3);
  void l(List<P> pts, {Color? c, double k = 0.5}) => _shape(
    g,
    pts,
    c: c ?? hc,
    c1: tone(c ?? hc, 0.04),
    c2: tone(c ?? hc, -0.12),
    shade: tone(c ?? hc, -0.35),
    line: lineC,
    k: k,
  );
  void strands(List<List<P>> arr) {
    for (final a in arr) {
      _strand(g, a, tone(hc, -0.2), 3, 0.5);
    }
  }

  if (d['ears'] == 'cat' || d['ears'] == 'fox') {
    for (final s in [1.0, -1.0]) {
      final x = s > 0 ? 345.0 : 167.0;
      final tip = s > 0 ? [405.0, 22.0] : [107.0, 22.0];
      final ec = d.c('earC');
      _shape(
        g,
        [
          [x - 55 * s, 120],
          tip,
          [x + 52 * s, 130],
        ],
        c: ec,
        c2: tone(ec, -0.08),
        k: 0.15,
        lw: 4,
      );
      _shape(
        g,
        [
          [x - 28 * s, 112],
          [tip[0] - 4 * s, 56],
          [x + 26 * s, 120],
        ],
        c: d['ears'] == 'fox' ? hexColor('#4A3F5E') : hexColor('#FFC8D8'),
        k: 0.15,
        noLine: true,
      );
    }
  }
  if (d['ears'] == 'bear') {
    for (final s in [-1, 1]) {
      final x = 256.0 + s * 130, ec = d.c('earC');
      _blob(g, x, 80, 56, 56, tone(ec, -0.2));
      _blob(g, x, 80, 52, 52, ec);
      _blob(g, x, 84, 30, 28, hexColor('#F5CFA7'));
    }
  }
  final hair = d['hair'];
  if (hair == 'long') {
    l([
      [84, 170], [58, 260], [48, 380], [66, 470], [130, 508], [256, 516], //
      [382, 508], [446, 470], [464, 380], [454, 260], [428, 170], [256, 60],
    ]);
    strands([
      [
        [120, 240],
        [100, 340],
        [92, 450],
      ],
      [
        [170, 250],
        [160, 360],
        [150, 480],
      ],
      [
        [342, 250],
        [352, 360],
        [362, 480],
      ],
      [
        [392, 240],
        [412, 340],
        [420, 450],
      ],
    ]);
  } else if (hair == 'twin') {
    for (final s in [-1, 1]) {
      double x(double v) => 256 + s * (v - 256);
      l([
        [x(120), 120],
        [x(40), 190],
        [x(14), 300],
        [x(30), 410],
        [x(78), 490], //
        [x(112), 440], [x(100), 360], [x(120), 270], [x(150), 190],
      ], k: 0.6);
      _strand(
        g,
        [
          [x(66), 230],
          [x(46), 320],
          [x(70), 440],
        ],
        tone(hc, -0.2),
        3,
        0.5,
      );
      _strand(
        g,
        [
          [x(90), 250],
          [x(84), 340],
          [x(96), 430],
        ],
        tone(hc, 0.1),
        4,
        0.5,
      );
    }
    l([
      [100, 160],
      [256, 60],
      [412, 160],
      [420, 300],
      [256, 330],
      [92, 300],
    ]);
  } else if (hair == 'bob') {
    l([
      [84, 190], [70, 290], [92, 372], [150, 404], [256, 412], [362, 404], //
      [420, 372], [442, 290], [428, 190], [256, 50],
    ], k: 0.55);
  } else if (hair == 'ponytail') {
    l([
      [96, 190],
      [84, 280],
      [130, 330],
      [256, 340],
      [382, 330],
      [428, 280],
      [416, 190],
      [256, 50],
    ]);
    l([
      [392, 120], [470, 170], [496, 290], [470, 420], [420, 500], [408, 430], //
      [430, 330], [410, 240], [380, 170],
    ], k: 0.6);
    _strand(
      g,
      [
        [440, 190],
        [462, 300],
        [440, 430],
      ],
      tone(hc, -0.2),
      3,
      0.5,
    );
  } else if (hair == 'bun') {
    _blob(g, 256, 56, 64, 60, tone(hc, -0.28));
    _blob(g, 256, 56, 60, 56, hc);
    _strand(
      g,
      [
        [220, 40],
        [256, 28],
        [292, 40],
      ],
      d.c('hs'),
      6,
      0.6,
    );
    l([
      [96, 190],
      [84, 280],
      [130, 320],
      [256, 330],
      [382, 320],
      [428, 280],
      [416, 190],
      [256, 50],
    ]);
  } else if (hair == 'buns') {
    for (final s in [-1, 1]) {
      final x = 256.0 + s * 150;
      _blob(g, x, 78, 62, 60, tone(hc, -0.28));
      _blob(g, x, 78, 58, 56, hc);
      _strand(
        g,
        [
          [x - 30, 58],
          [x, 46],
          [x + 30, 58],
        ],
        d.c('hs'),
        6,
        0.6,
      );
    }
    l([
      [96, 190],
      [84, 280],
      [130, 330],
      [256, 340],
      [382, 330],
      [428, 280],
      [416, 190],
      [256, 50],
    ]);
  } else {
    l([
      [92, 190],
      [86, 262],
      [124, 296],
      [256, 306],
      [388, 296],
      [426, 262],
      [420, 190],
      [256, 50],
    ]);
  }
}

// ---------- the head: skin and the face (expression drawn in) ----------

const List<P> _face = [
  [256, 92], [338, 106], [396, 168], [410, 244], [386, 306], [322, 348], //
  [256, 360], [190, 348], [126, 306], [102, 244], [116, 168], [174, 106],
];

void _eye(Canvas g, AnimeChar d, double cx, double cy, double s, String ex) {
  const dark = Color(0xFF3A2430);
  void closedArc(bool up) {
    final p = Path();
    if (up) {
      p.addArc(
        Rect.fromCircle(center: Offset(cx, cy + 22), radius: 36),
        1.12 * math.pi,
        0.76 * math.pi,
      );
    } else {
      p.addArc(
        Rect.fromCircle(center: Offset(cx, cy - 14), radius: 36),
        0.12 * math.pi,
        0.76 * math.pi,
      );
    }
    g.drawPath(p, _stroke(dark, 9));
    g.drawLine(
      Offset(cx + s * 34, cy + (up ? 10 : 8)),
      Offset(cx + s * 52, cy + (up ? 0 : 20)),
      _stroke(dark, 6),
    );
  }

  if (ex == 'happy' || ex == 'cute-closed') return closedArc(true);
  if (ex == 'blink') return closedArc(false);
  final big = ex == 'surprised' ? 1.12 : 1.0, rx = 38 * big, ry = 52 * big;
  final eyeC = d.c('eye'), eye2 = d.c('eye2');
  g.save();
  g.translate(cx, cy);
  if (ex == 'angry') g.rotate(s * 0.1);
  final white = Path()..addOval(_ov(0, 0, rx, ry));
  g.drawPath(white, Paint()..color = Colors.white);
  g.save();
  g.clipPath(white);
  g.drawRect(
    Rect.fromLTWH(-rx, -ry, rx * 2, ry),
    Paint()
      ..shader = ui.Gradient.linear(Offset(0, -ry), Offset.zero, [
        const Color.fromRGBO(120, 90, 110, .45),
        const Color.fromRGBO(120, 90, 110, 0),
      ]),
  );
  g.restore();
  final irx = rx * (ex == 'surprised' ? 0.66 : 0.86);
  final iry = ry * (ex == 'surprised' ? 0.74 : 0.9), iy = ry * 0.06;
  g.save();
  g.clipPath(Path()..addOval(_ov(0, 0, rx - 1, ry - 1)));
  final iris = _ov(0, iy, irx, iry);
  g.drawOval(
    iris,
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, iy - iry),
        Offset(0, iy + iry),
        [tone(eyeC, -0.34), eyeC, eye2],
        [0, .5, 1],
      ),
  );
  g.drawOval(iris, _stroke(tone(eyeC, -0.4), 3));
  if (ex == 'cute' || ex == 'love') {
    const h = 20.0;
    g.drawPath(
      Path()
        ..moveTo(0, iy + h * 1.1)
        ..cubicTo(
          -h * 1.7,
          iy - h * 0.2,
          -h * 0.7,
          iy - h * 1.5,
          0,
          iy - h * 0.5,
        )
        ..cubicTo(
          h * 0.7,
          iy - h * 1.5,
          h * 1.7,
          iy - h * 0.2,
          0,
          iy + h * 1.1,
        ),
      Paint()..color = const Color(0xFFFF5A8E),
    );
  } else {
    _blob(
      g,
      0,
      iy + 2,
      irx * (ex == 'surprised' ? 0.3 : 0.46),
      iry * (ex == 'surprised' ? 0.34 : 0.52),
      const Color(0xFF21122A),
    );
  }
  _glow(g, 0, iy + iry * 0.55, irx * 0.9, eye2, 0.55);
  _blob(
    g,
    -irx * 0.3,
    iy - iry * 0.4,
    irx * 0.34,
    iry * 0.28,
    Colors.white,
    1,
    -0.2,
  );
  _blob(
    g,
    irx * 0.36,
    iy + iry * 0.42,
    irx * 0.15,
    iry * 0.12,
    Colors.white,
    .95,
  );
  g.drawCircle(
    Offset(irx * 0.5, iy - iry * 0.1),
    4,
    Paint()..color = _a(Colors.white, .8),
  );
  if (ex == 'sad') {
    _glow(g, 0, iy + iry * 0.8, irx, const Color(0xFFCFEFFF), 0.72);
  }
  g.restore();
  if (ex == 'sleepy' || ex == 'angry') {
    final cut = ex == 'sleepy' ? 0.0 : -0.28;
    g.drawRect(
      Rect.fromLTWH(-rx - 6, -ry - 6, rx * 2 + 12, ry * (1 + cut) + 6),
      Paint()..color = d.c('skin'),
    );
  }
  final lash = Path();
  if (ex == 'sleepy') {
    lash
      ..moveTo(-rx, 2)
      ..quadraticBezierTo(0, 14, rx, 2);
  } else if (ex == 'angry') {
    lash
      ..moveTo(-rx, -ry * 0.28)
      ..quadraticBezierTo(0, -ry * 0.22, rx, -ry * 0.22);
  } else {
    lash.addArc(_ov(0, 0, rx + 1, ry + 1), math.pi * 1.06, math.pi * 0.88);
  }
  g.drawPath(lash, _stroke(dark, ex == 'sleepy' ? 9 : 11));
  g.drawPath(
    Path()
      ..moveTo(s * rx * 0.88, -ry * 0.58)
      ..quadraticBezierTo(s * rx * 1.2, -ry * 0.78, s * rx * 1.3, -ry * 1.0),
    _stroke(dark, 7),
  );
  g.drawPath(
    Path()..addArc(_ov(0, 0, rx, ry), math.pi * 0.12, math.pi * 0.76),
    _stroke(_a(dark, .55), 3),
  );
  g.restore();
}

void _brows(Canvas g, AnimeChar d, String ex) {
  final col = tone(d.c('hc'), -0.34);
  for (final (s, cx) in [(-1.0, 190.0), (1.0, 322.0)]) {
    final y = ex == 'surprised' ? 156.0 : 172.0;
    final p = Path();
    if (ex == 'angry') {
      p
        ..moveTo(cx - s * 34, y - 10)
        ..lineTo(cx + s * 34, y + 14);
    } else if (ex == 'sad' || ex == 'sleepy') {
      p
        ..moveTo(cx - s * 34, y + 6)
        ..quadraticBezierTo(cx, y - 8, cx + s * 34, y - 6);
    } else {
      p
        ..moveTo(cx - 32, y + 4)
        ..quadraticBezierTo(cx, y - 8, cx + 32, y + 2);
    }
    g.drawPath(p, _stroke(col, 6));
  }
}

void _mouth(Canvas g, String ex) {
  const x = 256.0, y = 322.0, dark = Color(0xFF8A4152);
  final st = _stroke(dark, 5);
  if (ex == 'happy' || ex == 'cute' || ex == 'love') {
    final p = Path()
      ..moveTo(x - 24, y - 6)
      ..quadraticBezierTo(x, y + 36, x + 24, y - 6)
      ..close();
    g.drawPath(p, Paint()..color = const Color(0xFFE9707F));
    g.drawPath(p, st);
    g.save();
    g.clipPath(p);
    _blob(g, x, y + 22, 14, 10, const Color(0xFFFF9AA8));
    g.restore();
  } else if (ex == 'angry') {
    g.drawPath(
      Path()
        ..moveTo(x - 22, y + 10)
        ..lineTo(x - 11, y - 2)
        ..lineTo(x, y + 10)
        ..lineTo(x + 11, y - 2)
        ..lineTo(x + 22, y + 10),
      st,
    );
  } else if (ex == 'surprised') {
    final r = _ov(x, y + 6, 13, 18);
    g.drawOval(r, Paint()..color = const Color(0xFFB34A5C));
    g.drawOval(r, st);
  } else if (ex == 'sad') {
    g.drawPath(
      Path()
        ..moveTo(x - 20, y + 10)
        ..quadraticBezierTo(x, y - 8, x + 20, y + 10),
      st,
    );
  } else if (ex == 'sleepy') {
    g.drawOval(_ov(x, y + 4, 9, 7), st);
  } else {
    g.drawPath(
      Path()
        ..moveTo(x - 20, y - 2)
        ..quadraticBezierTo(x - 10, y + 12, x, y + 1)
        ..quadraticBezierTo(x + 10, y + 12, x + 20, y - 2),
      st,
    );
  }
}

/// The face with an expression: norm, blink, happy, wink, cute, love,
/// angry, surprised, sad or sleepy.
void drawHead(Canvas g, AnimeChar d, String ex) {
  final skin = d.c('skin');
  for (final s in [-1, 1]) {
    _blob(g, 256.0 + s * 148, 262, 24, 34, tone(skin, -0.04));
  }
  _shape(
    g,
    _face,
    c: skin,
    c1: tone(skin, 0.03),
    c2: tone(skin, -0.05, 0.02),
    line: tone(skin, -0.22, 0.06),
    lw: 3,
    shade: tone(skin, -0.18, 0.06),
    shadeA: 0.35,
    shadeFrom: 0.8,
    k: 0.55,
  );
  g.save();
  g.clipPath(_curve(_face, k: 0.55));
  final fr = tone(skin, -0.28, 0.1);
  g.drawRect(
    const Rect.fromLTWH(0, 80, _box, 130),
    Paint()
      ..shader = ui.Gradient.linear(const Offset(0, 90), const Offset(0, 200), [
        _a(fr, .55),
        _a(fr, 0),
      ]),
  );
  final bl = ex == 'cute' || ex == 'love'
      ? 0.85
      : ex == 'angry'
      ? 0.65
      : 0.5;
  final bc = ex == 'angry' ? const Color(0xFFFF4F5E) : const Color(0xFFFF7C9C);
  _glow(g, 168, 292, 56, bc, bl);
  _glow(g, 344, 292, 56, bc, bl);
  if (ex == 'cute' || ex == 'love') {
    for (final (x, y) in [(150.0, 300.0), (346.0, 300.0)]) {
      for (var i = 0; i < 3; i++) {
        g.drawLine(
          Offset(x + i * 14, y),
          Offset(x + i * 14 + 8, y + 18),
          _stroke(_a(const Color(0xFFFF4F7B), .6), 3, round: false),
        );
      }
    }
  }
  g.restore();
  g.drawPath(
    Path()
      ..moveTo(252, 292)
      ..quadraticBezierTo(256, 298, 261, 292),
    _stroke(_a(tone(skin, -0.3, 0.15), .7), 3.5),
  );
  final e = ex == 'wink' ? 'norm' : ex;
  _brows(g, d, ex);
  _eye(g, d, 190, 252, -1, e);
  _eye(g, d, 322, 252, 1, ex == 'wink' ? 'happy' : e);
  _mouth(g, ex == 'wink' ? 'happy' : ex);
  if (ex == 'sad') {
    g.drawPath(
      Path()
        ..moveTo(352, 292)
        ..quadraticBezierTo(364, 316, 352, 330)
        ..quadraticBezierTo(340, 316, 352, 292),
      Paint()..color = const Color.fromRGBO(160, 220, 255, .85),
    );
  }
}

// ---------- the front hair: cap, fringe, side locks, things worn on the head ----------

List<List<double>> _bangsFor(String style) => switch (style) {
  'spiky' => [
    [126, 34, 104, 186], [176, 34, 156, 206], [226, 30, 214, 180], //
    [262, 28, 268, 166],
    [304, 30, 344, 200],
    [350, 34, 384, 190],
    [392, 30, 408, 178],
  ],
  'straight' => [
    [130, 36, 122, 180], [182, 32, 178, 188], [232, 32, 232, 184], //
    [282, 32, 284, 188], [332, 32, 338, 184], [382, 34, 392, 178],
  ],
  'side' => [
    [128, 36, 152, 196], [184, 38, 224, 190], [244, 38, 296, 182], //
    [306, 36, 346, 168], [366, 32, 388, 178], [404, 24, 408, 188],
  ],
  _ => [
    [130, 34, 116, 182], [182, 34, 178, 196], [230, 28, 238, 170], //
    [256, 22, 256, 150],
    [282, 28, 274, 170],
    [330, 34, 334, 196],
    [382, 34, 396, 182],
  ],
};

void drawFront(Canvas g, AnimeChar d) {
  final hc = d.c('hc'), hs = d.c('hs'), lineC = tone(hc, -0.32);
  void l(List<P> pts, {Color? c, Color? c1, double k = 0.5, double lw = 4}) {
    final cc = c ?? hc;
    _shape(
      g,
      pts,
      c: cc,
      c1: c1 ?? tone(cc, 0.05),
      c2: tone(cc, -0.1),
      shade: tone(cc, -0.3),
      shadeA: 0.3,
      line: c == null ? lineC : tone(cc, -0.3),
      k: k,
      lw: lw,
    );
  }

  if (d['ears'] == 'dog') {
    final ec = d.c('earC');
    for (final s in [-1, 1]) {
      double x(double v) => 256 + s * (v - 256);
      l(
        [
          [x(142), 110], [x(98), 128], [x(58), 196], [x(40), 290], //
          [x(66), 346], [x(112), 316], [x(132), 236], [x(150), 160],
        ],
        c: ec,
        c1: tone(ec, 0.04),
        k: 0.6,
      );
      _strand(
        g,
        [
          [x(100), 150],
          [x(76), 240],
          [x(86), 314],
        ],
        tone(ec, -0.16),
        4,
        0.5,
      );
      _blob(g, x(98), 230, 14, 48, tone(ec, 0.1), 0.45, s * 0.1);
    }
  }
  l([
    [96, 238],
    [88, 172],
    [110, 108],
    [168, 60],
    [256, 40],
    [344, 60],
    [402, 108], //
    [424, 172],
    [416, 238],
    [392, 186],
    [330, 150],
    [256, 136],
    [182, 150],
    [120, 186],
  ], k: 0.55);
  g.save();
  g.clipPath(
    _curve([
      [96, 238], [88, 172], [110, 108], [168, 60], [256, 40], [344, 60], //
      [402, 108], [424, 172], [416, 238], [256, 140],
    ], k: 0.55),
  );
  _strand(
    g,
    [
      [116, 150],
      [180, 100],
      [256, 88],
      [332, 100],
      [396, 150],
    ],
    hs,
    26,
    0.85,
    6,
  );
  final tops = [
    [150.0, 60.0],
    [200.0, 48.0],
    [256.0, 42.0],
    [312.0, 48.0],
    [362.0, 60.0],
  ];
  for (var i = 0; i < tops.length; i++) {
    final p = tops[i];
    _strand(
      g,
      [
        p,
        [p[0] + (i - 2) * 14, p[1] + 60],
        [p[0] + (i - 2) * 26, p[1] + 120],
      ],
      tone(hc, -0.2),
      2.4,
      0.3,
    );
  }
  g.restore();
  final bangs = _bangsFor(d['bangs']);
  for (var i = 0; i < bangs.length; i++) {
    final [rx, hw, tx, ty] = bangs[i];
    const y0 = 120.0;
    final mid = (y0 + ty) / 2;
    l(
      [
        [rx - hw, y0], [rx - hw - 6, mid], [tx - 6, ty - 8], [tx, ty], //
        [tx + 6, ty - 8], [rx + hw + 6, mid], [rx + hw, y0],
      ],
      k: 0.4,
      lw: 3.5,
      c1: i.isOdd ? tone(hc, 0.07) : tone(hc, 0.02),
    );
    _strand(
      g,
      [
        [rx - hw * 0.35, y0 + 14],
        [(rx + tx) / 2 - hw * 0.2, mid],
        [tx - 2, ty - 18],
      ],
      hs,
      2.6,
      0.38,
    );
  }
  final hair = d['hair'];
  final sl = hair == 'long'
      ? 470.0
      : hair == 'bob'
      ? 372.0
      : hair == 'short'
      ? 300.0
      : 360.0;
  for (final s in [-1, 1]) {
    double x(double v) => 256 + s * (v - 256);
    l(
      [
        [x(110), 150], [x(92), 230], [x(96), 300], [x(84), (sl + 300) / 2], //
        [x(72), sl],
        [x(112), sl - 40],
        [x(128), 320],
        [x(130), 230],
        [x(142), 160],
      ],
      k: 0.55,
      lw: 3.5,
    );
    _strand(
      g,
      [
        [x(108), 200],
        [x(104), 290],
        [x(94), sl - 40],
      ],
      hs,
      3.5,
      0.5,
    );
  }
  if (hair == 'short' && d['bangs'] == 'spiky') {
    for (final [x, y, tx, ty] in [
      [200.0, 54.0, 188.0, 6.0],
      [256.0, 40.0, 262.0, -6.0],
      [312.0, 54.0, 330.0, 8.0], //
      [150.0, 76.0, 124.0, 34.0], [362.0, 76.0, 392.0, 34.0],
    ]) {
      l(
        [
          [x - 28, y + 20],
          [tx, ty],
          [x + 28, y + 20],
        ],
        k: 0.2,
        lw: 3.5,
      );
    }
  }
  final acc = d['acc'], accC = d['accC'].isEmpty ? Colors.white : d.c('accC');
  if (acc == 'band') {
    final p = _curve(
      [
        [100, 150],
        [150, 100],
        [256, 82],
        [362, 100],
        [412, 150],
      ],
      closed: false,
      k: 0.6,
    );
    g.drawPath(p, _stroke(tone(accC, -0.2), 20));
    g.drawPath(p, _stroke(accC, 14));
  }
  if (acc == 'headphones') {
    g.drawPath(
      _curve(
        [
          [80, 250],
          [90, 130],
          [256, 50],
          [422, 130],
          [432, 250],
        ],
        closed: false,
        k: 0.6,
      ),
      _stroke(const Color(0xFF33415F), 16),
    );
    for (final s in [-1, 1]) {
      double x(double v) => 256.0 + s * v;
      _shape(
        g,
        [
          [x(164), 214],
          [x(190), 244],
          [x(190), 300],
          [x(164), 330],
          [x(140), 300],
          [x(140), 244],
        ],
        c: const Color(0xFF4A5C86),
        c2: const Color(0xFF33415F),
        k: 0.4,
      );
      _blob(g, x(170), 272, 9, 22, const Color(0xFF7C93C8), 0.6);
    }
  }
  if (acc == 'bow' || acc == 'ribbon') {
    final bx = acc == 'bow' ? 128.0 : 256.0, by = acc == 'bow' ? 112.0 : 90.0;
    final sc = acc == 'bow' ? 0.9 : 1.0;
    for (final s in [-1, 1]) {
      _shape(
        g,
        [
          [bx, by],
          [bx + s * 56 * sc, by - 38 * sc],
          [bx + s * 64 * sc, by + 8 * sc], //
          [bx + s * 52 * sc, by + 44 * sc],
        ],
        c: accC,
        c2: tone(accC, -0.12),
        k: 0.4,
        lw: 3.5,
      );
    }
    _blob(g, bx, by, 15 * sc, 15 * sc, tone(accC, -0.12));
    _blob(g, bx - 3, by - 3, 11 * sc, 11 * sc, tone(accC, 0.05));
  }
  if (acc == 'glasses') {
    for (final cx in [190.0, 322.0]) {
      final r = _ov(cx, 252, 56, 62);
      g.drawOval(r, Paint()..color = _a(Colors.white, .12));
      g.drawOval(r, _stroke(accC, 8, round: false));
    }
    g.drawPath(
      Path()
        ..moveTo(246, 244)
        ..quadraticBezierTo(256, 232, 266, 244),
      _stroke(accC, 8, round: false),
    );
    g.drawLine(
      const Offset(134, 240),
      const Offset(104, 232),
      _stroke(accC, 5, round: false),
    );
    g.drawLine(
      const Offset(378, 240),
      const Offset(408, 232),
      _stroke(accC, 5, round: false),
    );
    _strand(
      g,
      [
        [160, 222],
        [186, 214],
        [208, 218],
      ],
      Colors.white,
      5,
      0.55,
    );
    _strand(
      g,
      [
        [292, 222],
        [318, 214],
        [340, 218],
      ],
      Colors.white,
      5,
      0.55,
    );
  }
}

// ---------- the body: neck, shoulders and the outfit ----------

void drawBody(Canvas g, AnimeChar d) {
  final skin = d.c('skin'), top = d.c('top'), topD = d.c('topD');
  final inner = d.c('inner'), sw = d.g == 'm' ? 142.0 : 124.0;
  _shape(
    g,
    [
      [222, 330],
      [290, 330],
      [296, 412],
      [216, 412],
    ],
    c: tone(skin, -0.03),
    c2: tone(skin, -0.14, 0.05),
    line: tone(skin, -0.22, 0.06),
    lw: 3,
    k: 0.3,
  );
  _glow(g, 256, 345, 46, tone(skin, -0.3, 0.1), 0.35);
  final torsoPts = <P>[
    [256 - sw, 420],
    [256 - sw - 10, 470],
    [256 - sw - 14, 520],
    [256 + sw + 14, 520], //
    [256 + sw + 10, 470], [256 + sw, 420], [292, 392], [256, 398], [220, 392],
  ];
  void torso(Color c1, Color c2, {Color? line}) => _shape(
    g,
    torsoPts,
    c: c1,
    c1: c1,
    c2: c2,
    shade: tone(c1, -0.25),
    shadeA: 0.3,
    shadeFrom: 0.5,
    k: 0.45,
    lw: 4,
    line: line,
  );
  void innerShape(List<P> pts, {double k = 0.5, Color? line, double lw = 3}) =>
      _shape(
        g,
        pts,
        c: inner,
        c2: tone(inner, -0.06),
        line: line ?? tone(inner, -0.22),
        lw: lw,
        k: k,
      );
  final o = d['outfit'];
  if (o == 'cardigan') {
    innerShape([
      [196, 392],
      [256, 410],
      [316, 392],
      [330, 520],
      [182, 520],
    ]);
    torso(top, topD, line: tone(top, -0.3));
    innerShape([
      [196, 392],
      [226, 420],
      [256, 520],
      [188, 520],
      [172, 440],
    ], k: 0.4);
    innerShape([
      [316, 392],
      [286, 420],
      [256, 520],
      [324, 520],
      [340, 440],
    ], k: 0.4);
    for (final s in [-1, 1]) {
      for (var i = 0; i < 9; i++) {
        _blob(
          g,
          256 + s * (28 + i * 2.2),
          430.0 + i * 10,
          7,
          5,
          Colors.white,
          0.9,
        );
      }
    }
    const bow = Color(0xFFF27A9E);
    for (final s in [-1, 1]) {
      _shape(
        g,
        [
          [256, 420],
          [256.0 + s * 40, 404],
          [256.0 + s * 46, 432],
          [256.0 + s * 36, 452],
        ],
        c: bow,
        c2: tone(bow, -0.12),
        k: 0.4,
        lw: 3,
      );
    }
    _blob(g, 256, 424, 11, 11, tone(bow, -0.12));
    for (final y in [470.0, 500.0]) {
      _blob(g, 268, y, 6, 6, Colors.white, 0.95);
    }
  } else if (o == 'hoodie' || o == 'bear') {
    _shape(
      g,
      [
        [182, 372],
        [256, 360],
        [330, 372],
        [362, 420],
        [150, 420],
      ],
      c: tone(top, -0.1),
      c2: tone(topD, -0.1),
      k: 0.5,
      line: tone(topD, -0.2),
    );
    torso(top, topD);
    _shape(
      g,
      [
        [206, 380],
        [256, 398],
        [306, 380],
        [296, 430],
        [256, 446],
        [216, 430],
      ],
      c: tone(top, -0.06),
      c2: tone(topD, -0.04),
      k: 0.5,
      line: tone(topD, -0.25),
      lw: 3,
    );
    for (final s in [-1, 1]) {
      _strand(
        g,
        [
          [256.0 + s * 22, 430],
          [256.0 + s * 26, 470],
          [256.0 + s * 20, 500],
        ],
        inner,
        6,
        0.95,
      );
      _blob(g, 256.0 + s * 20, 504, 6, 8, inner);
    }
    if (o == 'bear') {
      _blob(g, 256, 470, 36, 26, tone(top, 0.12), 0.9);
      _blob(g, 256, 462, 14, 10, const Color(0xFF5A4033));
    }
  } else if (o == 'uniform') {
    final coll = d['coll'].isEmpty ? const Color(0xFFC8423B) : d.c('coll');
    torso(top, topD);
    innerShape(
      [
        [210, 392],
        [256, 440],
        [302, 392],
        [330, 420],
        [256, 470],
        [182, 420],
      ],
      k: 0.3,
      line: tone(inner, -0.25),
    );
    _shape(
      g,
      [
        [236, 418],
        [276, 418],
        [284, 520],
        [228, 520],
      ],
      c: coll,
      c2: tone(coll, -0.12),
      k: 0.2,
      lw: 3,
    );
    _shape(
      g,
      [
        [238, 410],
        [274, 410],
        [266, 436],
        [246, 436],
      ],
      c: tone(coll, 0.04),
      k: 0.2,
      lw: 3,
    );
    _shape(
      g,
      [
        [210, 392],
        [256, 446],
        [196, 520],
        [150, 450],
      ],
      c: top,
      c2: topD,
      k: 0.4,
      lw: 3.5,
      line: tone(top, -0.3),
    );
    _shape(
      g,
      [
        [302, 392],
        [256, 446],
        [316, 520],
        [362, 450],
      ],
      c: top,
      c2: topD,
      k: 0.4,
      lw: 3.5,
      line: tone(top, -0.3),
    );
  } else if (o == 'sailor') {
    final coll = d['coll'].isEmpty ? const Color(0xFF2E3C75) : d.c('coll');
    torso(top, topD);
    _shape(
      g,
      [
        [196, 392],
        [256, 440],
        [316, 392],
        [372, 420],
        [352, 470],
        [256, 500],
        [160, 470],
        [140, 420],
      ],
      c: coll,
      c2: tone(coll, -0.12),
      line: tone(coll, -0.25),
      lw: 3.5,
      k: 0.4,
    );
    for (final s in [-1, 1]) {
      _strand(
        g,
        [
          [256.0 + s * 100, 424],
          [256.0 + s * 72, 462],
          [256.0 + s * 30, 484],
        ],
        Colors.white,
        6,
        0.95,
      );
    }
    final rb = d['acc'] == 'ribbon' ? d.c('accC') : const Color(0xFFF2557A);
    for (final s in [-1, 1]) {
      _shape(
        g,
        [
          [256, 446],
          [256.0 + s * 50, 424],
          [256.0 + s * 58, 460],
          [256.0 + s * 44, 484],
        ],
        c: rb,
        c2: tone(rb, -0.14),
        k: 0.4,
        lw: 3,
      );
    }
    _blob(g, 256, 454, 12, 12, tone(rb, -0.14));
    _shape(
      g,
      [
        [248, 462],
        [264, 462],
        [270, 512],
        [242, 512],
      ],
      c: tone(rb, -0.04),
      k: 0.2,
      lw: 3,
    );
  } else if (o == 'sweater') {
    torso(top, topD);
    g.save();
    g.clipPath(
      _curve([
        [256 - sw, 420],
        [256 - sw - 14, 520],
        [256 + sw + 14, 520],
        [256 + sw, 420], //
        [292, 392], [256, 398], [220, 392],
      ], k: 0.45),
    );
    for (var y = 410.0; y < 520; y += 16) {
      g.drawPath(
        Path()
          ..moveTo(100, y)
          ..quadraticBezierTo(256, y + 8, 412, y),
        _stroke(_a(topD, .35), 3, round: false),
      );
    }
    g.restore();
    _shape(
      g,
      [
        [206, 384],
        [256, 406],
        [306, 384],
        [310, 418],
        [256, 436],
        [202, 418],
      ],
      c: tone(top, 0.04),
      c2: tone(topD, 0.02),
      k: 0.5,
      lw: 3.5,
      line: tone(topD, -0.25),
    );
  } else if (o == 'scarf') {
    final ac = d.c('accC');
    torso(top, topD);
    _shape(
      g,
      [
        [150, 390],
        [256, 420],
        [362, 390],
        [376, 436],
        [256, 470],
        [136, 436],
      ],
      c: ac,
      c2: tone(ac, -0.14),
      line: tone(ac, -0.3),
      lw: 3.5,
      k: 0.5,
    );
    _shape(
      g,
      [
        [300, 440],
        [346, 452],
        [352, 520],
        [310, 520],
      ],
      c: tone(ac, 0.02),
      c2: tone(ac, -0.14),
      line: tone(ac, -0.3),
      lw: 3.5,
      k: 0.3,
    );
    for (var i = 0; i < 4; i++) {
      _strand(
        g,
        [
          [158.0 + i * 60, 408.0 + i % 2 * 6],
          [170.0 + i * 60, 432],
        ],
        tone(ac, -0.25),
        4,
        0.5,
      );
    }
  } else if (o == 'robe') {
    torso(top, topD);
    _shape(
      g,
      [
        [196, 392],
        [256, 450],
        [316, 392],
        [300, 520],
        [212, 520],
      ],
      c: inner,
      c2: tone(inner, -0.08),
      line: tone(inner, -0.26),
      lw: 3,
      k: 0.4,
    );
    _shape(
      g,
      [
        [196, 392],
        [262, 460],
        [226, 520],
        [170, 520],
        [150, 440],
      ],
      c: top,
      c2: topD,
      k: 0.4,
      lw: 3.5,
      line: tone(top, -0.3),
    );
    _shape(
      g,
      [
        [316, 392],
        [250, 460],
        [286, 520],
        [342, 520],
        [362, 440],
      ],
      c: top,
      c2: topD,
      k: 0.4,
      lw: 3.5,
      line: tone(top, -0.3),
    );
    _strand(
      g,
      [
        [200, 400],
        [258, 462],
      ],
      const Color(0xFFF2C46A),
      5,
      0.9,
    );
    _strand(
      g,
      [
        [312, 400],
        [254, 462],
      ],
      const Color(0xFFF2C46A),
      5,
      0.9,
    );
  } else {
    torso(top, topD);
  }
  _glow(g, 160, 430, 50, Colors.white, 0.18);
}

// ---------- hands ----------

/// A hand writing with a pencil, in the 512 box (the website draws it on a
/// 256 canvas at half scale).
void drawHandWrite(Canvas g, AnimeChar d) {
  final top = d.c('top'), topD = d.c('topD'), skin = d.c('skin');
  _shape(
    g,
    [
      [150, 330],
      [200, 280],
      [260, 296],
      [250, 360],
      [190, 392],
    ],
    c: top,
    c2: topD,
    line: tone(top, -0.3),
    lw: 4,
    k: 0.45,
  );
  _shape(
    g,
    [
      [250, 300],
      [310, 276],
      [352, 304],
      [336, 350],
      [276, 356],
    ],
    c: skin,
    c2: tone(skin, -0.07, 0.03),
    line: tone(skin, -0.28, 0.08),
    lw: 4,
    k: 0.5,
  );
  for (final [x, y] in [
    [300.0, 292.0],
    [322.0, 300.0],
    [338.0, 316.0],
  ]) {
    _strand(
      g,
      [
        [x, y],
        [x + 6, y + 16],
      ],
      tone(skin, -0.22, 0.06),
      3,
      0.6,
    );
  }
  g.save();
  g.translate(344, 318);
  g.rotate(0.9);
  _shape(
    g,
    [
      [-9, -90],
      [9, -90],
      [9, 14],
      [0, 36],
      [-9, 14],
    ],
    c: const Color(0xFFF2C94C),
    c2: const Color(0xFFE0A82E),
    line: const Color(0xFF8A5A12),
    lw: 3,
    k: 0.1,
  );
  _shape(
    g,
    [
      [-9, -90],
      [9, -90],
      [9, -70],
      [-9, -70],
    ],
    c: const Color(0xFFF28FAD),
    line: const Color(0xFF8A5A12),
    lw: 3,
    k: 0.1,
  );
  g.restore();
}

void drawHandCheek(Canvas g, AnimeChar d) {
  final top = d.c('top'), topD = d.c('topD'), skin = d.c('skin');
  _shape(
    g,
    [
      [318, 530],
      [330, 452],
      [372, 400],
      [432, 420],
      [446, 530],
    ],
    c: top,
    c2: topD,
    line: tone(top, -0.3),
    lw: 4,
    k: 0.45,
  );
  _shape(
    g,
    [
      [338, 410],
      [350, 346],
      [396, 306],
      [450, 336],
      [452, 408],
      [412, 438],
      [362, 440],
    ],
    c: skin,
    c2: tone(skin, -0.07, 0.03),
    line: tone(skin, -0.28, 0.08),
    lw: 4,
    k: 0.5,
  );
  for (final [x, y] in [
    [372.0, 330.0],
    [398.0, 320.0],
    [424.0, 332.0],
    [442.0, 354.0],
  ]) {
    _strand(
      g,
      [
        [x, y],
        [x - 2, y + 26],
      ],
      tone(skin, -0.22, 0.06),
      3,
      0.6,
    );
  }
}

void drawBack(Canvas g, AnimeChar d) => _hairBack(g, d);

/// The whole bust for the pickers: hair, body, face, fringe.
void drawPortrait(Canvas g, AnimeChar d, double size, [String? ex]) {
  g.save();
  g.translate(-size * 0.05, -size * 0.02);
  g.scale(size * 1.1 / _box);
  drawBack(g, d);
  drawBody(g, d);
  drawHead(g, d, ex ?? (d.wink ? 'wink' : 'happy'));
  drawFront(g, d);
  g.restore();
}

/// Small effect pictures (128 box): heart, vein, zzz, steam, sweat, star.
void drawFx(Canvas g, String kind) {
  final white = _stroke(Colors.white, 8);
  if (kind == 'heart') {
    final p = Path()
      ..moveTo(64, 108)
      ..cubicTo(8, 70, 18, 18, 64, 44)
      ..cubicTo(110, 18, 120, 70, 64, 108)
      ..close();
    g.drawPath(p, white);
    g.drawPath(p, Paint()..color = const Color(0xFFFF5D8F));
    _blob(g, 44, 48, 9, 6, Colors.white, .55, -0.6);
  } else if (kind == 'vein') {
    const seg = [
      [18.0, 18.0, 50.0, 50.0], [110.0, 18.0, 78.0, 50.0], //
      [18.0, 110.0, 50.0, 78.0], [110.0, 110.0, 78.0, 78.0],
    ];
    for (final s in seg) {
      g.drawLine(
        Offset(s[0], s[1]),
        Offset(s[2], s[3]),
        _stroke(const Color(0xFFE11D2E), 15),
      );
    }
    for (final s in seg) {
      g.drawLine(
        Offset(s[0] + 2, s[1] + 2),
        Offset(s[2], s[3]),
        _stroke(Colors.white, 4),
      );
    }
  } else if (kind == 'zzz') {
    for (final (x, y, f) in [
      (40.0, 100.0, 64.0),
      (84.0, 66.0, 44.0),
      (108.0, 36.0, 30.0),
    ]) {
      for (final fill in [false, true]) {
        final tp = TextPainter(
          text: TextSpan(
            text: 'z',
            style: TextStyle(
              fontSize: f,
              fontWeight: FontWeight.w900,
              height: 1,
              foreground: fill
                  ? (Paint()..color = const Color(0xFF6C7AE0))
                  : (Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 6
                      ..color = Colors.white),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(g, Offset(x - tp.width / 2, y - tp.height * .8));
      }
    }
  } else if (kind == 'steam') {
    for (final [x, y, r] in [
      [40.0, 84.0, 24.0],
      [70.0, 70.0, 30.0],
      [92.0, 92.0, 20.0],
      [60.0, 100.0, 22.0],
    ]) {
      g.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = const Color.fromRGBO(255, 255, 255, .92),
      );
      g.drawCircle(
        Offset(x, y),
        r,
        _stroke(const Color.fromRGBO(190, 200, 215, .9), 5),
      );
    }
  } else if (kind == 'sweat') {
    final p = Path()
      ..moveTo(64, 14)
      ..cubicTo(100, 62, 96, 110, 64, 112)
      ..cubicTo(32, 110, 28, 62, 64, 14)
      ..close();
    g.drawPath(p, _stroke(Colors.white, 6));
    g.drawPath(p, Paint()..color = const Color(0xFF9ADCFF));
    _blob(g, 52, 80, 6, 14, Colors.white, .7, 0.2);
  } else if (kind == 'star') {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isOdd ? 22 : 52, a = -math.pi / 2 + i * math.pi / 5;
      final pt = Offset(64 + math.cos(a) * r, 64 + math.sin(a) * r);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    g.drawPath(p, _stroke(Colors.white, 6));
    g.drawPath(p, Paint()..color = const Color(0xFFFFE066));
  }
}

/// Layers turned into pictures once and reused every frame.
class AnimeArt {
  AnimeArt._();
  static final _cache = <String, ui.Image>{};

  static ui.Image _make(
    String key,
    int px,
    double box,
    void Function(Canvas) draw,
  ) => _cache.putIfAbsent(key, () {
    final r = ui.PictureRecorder(), c = Canvas(r);
    c.scale(px / box);
    draw(c);
    final pic = r.endRecording(), img = pic.toImageSync(px, px);
    pic.dispose();
    return img;
  });

  /// back, body, front, cheek, write, or `head:<expression>`.
  static ui.Image layer(AnimeChar d, String kind, {int px = 256}) =>
      _make('${d.id}|$kind|$px', px, _box, (c) {
        if (kind.startsWith('head:')) return drawHead(c, d, kind.substring(5));
        switch (kind) {
          case 'back':
            drawBack(c, d);
          case 'body':
            drawBody(c, d);
          case 'front':
            drawFront(c, d);
          case 'cheek':
            drawHandCheek(c, d);
          case 'write':
            drawHandWrite(c, d);
        }
      });

  static ui.Image fx(String kind, {int px = 96}) =>
      _make('fx|$kind|$px', px, 128, (c) => drawFx(c, kind));
}

/// A character's portrait, for the pickers and the lobby.
class AnimePortrait extends StatelessWidget {
  final AnimeChar char;
  final double size;
  final String? ex;
  const AnimePortrait(this.char, {super.key, this.size = 80, this.ex});
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: size,
      child: ClipRect(child: CustomPaint(painter: _PortraitPainter(char, ex))),
    ),
  );
}

class _PortraitPainter extends CustomPainter {
  final AnimeChar d;
  final String? ex;
  _PortraitPainter(this.d, this.ex);
  @override
  void paint(Canvas canvas, Size size) =>
      drawPortrait(canvas, d, size.width, ex);
  @override
  bool shouldRepaint(_PortraitPainter o) => o.d.id != d.id || o.ex != ex;
}
