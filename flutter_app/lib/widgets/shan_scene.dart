import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/shan.dart';

/// The شناشيل scene: an old Iraqi house going up brick by brick in a street
/// of the houses already finished, under a sky that follows the real hour
/// (dawn, day, sunset, night with lit windows).

class ShanScene extends StatefulWidget {
  /// The house being built (its number) and how far (0..1).
  final int house;
  final double progress;

  /// Finished houses, the newest last (drawn along the street).
  final int finished;

  /// Studying right now (the pulley works, dust flies).
  final bool working;

  /// Bumped every time a brick is laid (a brick drops in).
  final int laid;

  /// Room the panel takes at the bottom.
  final double bottom;

  /// Friends in a shared street: their houses stand around mine, with a
  /// name over each (empty: my own finished houses stand there).
  final List<ShanNeighbor> neighbors;
  const ShanScene({
    super.key,
    required this.house,
    required this.progress,
    required this.finished,
    required this.working,
    required this.laid,
    this.bottom = 0,
    this.neighbors = const [],
  });

  /// For tests and pictures: the hour of the sky (null: the real hour).
  static double? debugHour;

  @override
  State<ShanScene> createState() => _ShanSceneState();
}

class _ShanSceneState extends State<ShanScene>
    with SingleTickerProviderStateMixin {
  final t = ValueNotifier(0.0);
  late final Ticker _tick;
  double _laidAt = -10;

  @override
  void initState() {
    super.initState();
    _tick = createTicker((d) => t.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void didUpdateWidget(ShanScene o) {
    super.didUpdateWidget(o);
    if (widget.laid != o.laid) _laidAt = t.value;
  }

  @override
  void dispose() {
    _tick.dispose();
    t.dispose();
    super.dispose();
  }

  double get _hour {
    final d = ShanScene.debugHour;
    if (d != null) return d;
    final n = DateTime.now();
    return n.hour + n.minute / 60;
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: ShanPainter(
        t: t,
        house: widget.house,
        progress: widget.progress,
        finished: widget.finished,
        working: widget.working,
        laidAt: () => _laidAt,
        hour: _hour,
        bottom: widget.bottom,
        neighbors: widget.neighbors,
      ),
    ),
  );
}

// ------------------------------------------------------------------ light

typedef ShanSky = ({Color top, Color mid, Color low, Color tint, double night});

const _skyKeys = <(double, ShanSky)>[
  (
    0,
    (
      top: Color(0xFF070D22),
      mid: Color(0xFF13204A),
      low: Color(0xFF2A3466),
      tint: Color(0xFF5A6A9E),
      night: 1,
    ),
  ),
  (
    4.5,
    (
      top: Color(0xFF0B1430),
      mid: Color(0xFF1D2B5C),
      low: Color(0xFF3D4377),
      tint: Color(0xFF66719F),
      night: 1,
    ),
  ),
  (
    6,
    (
      top: Color(0xFF3B5A94),
      mid: Color(0xFFE59A7A),
      low: Color(0xFFF7C48A),
      tint: Color(0xFFE8B49A),
      night: .25,
    ),
  ),
  (
    8,
    (
      top: Color(0xFF5E9BDB),
      mid: Color(0xFFA9CDEB),
      low: Color(0xFFEBDDBF),
      tint: Color(0xFFFFF4E4),
      night: 0,
    ),
  ),
  (
    13,
    (
      top: Color(0xFF4F92DA),
      mid: Color(0xFF9CC8EE),
      low: Color(0xFFE6E2D2),
      tint: Color(0xFFFFFFFF),
      night: 0,
    ),
  ),
  (
    16.5,
    (
      top: Color(0xFF5D8FCF),
      mid: Color(0xFFB7C9DE),
      low: Color(0xFFF3D7A8),
      tint: Color(0xFFFFEBCB),
      night: 0,
    ),
  ),
  (
    18,
    (
      top: Color(0xFF3A4E8C),
      mid: Color(0xFFE5865A),
      low: Color(0xFFF8B560),
      tint: Color(0xFFF2AE7E),
      night: .3,
    ),
  ),
  (
    19.3,
    (
      top: Color(0xFF101A3D),
      mid: Color(0xFF3B3263),
      low: Color(0xFF8A5468),
      tint: Color(0xFF7B6E9A),
      night: .85,
    ),
  ),
  (
    24,
    (
      top: Color(0xFF070D22),
      mid: Color(0xFF13204A),
      low: Color(0xFF2A3466),
      tint: Color(0xFF5A6A9E),
      night: 1,
    ),
  ),
];

ShanSky shanSky(double h) {
  h = h % 24;
  for (var i = 0; i + 1 < _skyKeys.length; i++) {
    final (h0, a) = _skyKeys[i];
    final (h1, b) = _skyKeys[i + 1];
    if (h >= h0 && h <= h1) {
      final f = h1 == h0 ? 0.0 : (h - h0) / (h1 - h0);
      Color c(Color x, Color y) => Color.lerp(x, y, f)!;
      return (
        top: c(a.top, b.top),
        mid: c(a.mid, b.mid),
        low: c(a.low, b.low),
        tint: c(a.tint, b.tint),
        night: a.night + (b.night - a.night) * f,
      );
    }
  }
  return _skyKeys.first.$2;
}

// ---------------------------------------------------------------- textures

final _tiles = <int, ui.Image>{};

/// A wall of bricks (or stone blocks) as a repeating picture, made once.
ui.Image _wallTile(ShanStyle s, int key) => _tiles.putIfAbsent(key, () {
  const w = 240.0, h = 120.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = s.mortar);
  final rnd = math.Random(key * 31 + 7);
  final bh = s.stone ? 30.0 : 15.0, bw = s.stone ? 60.0 : 40.0;
  const gap = 2.4;
  for (var row = 0; row * bh < h; row++) {
    final off = row.isOdd ? -bw / 2 : 0.0;
    for (var x = off; x < w; x += bw) {
      final r = Rect.fromLTWH(
        x + gap / 2,
        row * bh + gap / 2,
        bw - gap,
        bh - gap,
      );
      final f = rnd.nextDouble();
      final base = Color.lerp(s.brick, s.brickDark, f * .75)!;
      c.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(s.stone ? 2.5 : 1.5)),
        Paint()..color = base,
      );
      // a little wear: a lighter top edge and a few specks
      c.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, 1.6),
        Paint()..color = Colors.white.withValues(alpha: .18),
      );
      for (var k = 0; k < (s.stone ? 9 : 4); k++) {
        c.drawCircle(
          Offset(
            r.left + rnd.nextDouble() * r.width,
            r.top + rnd.nextDouble() * r.height,
          ),
          .6 + rnd.nextDouble() * 1.1,
          Paint()
            ..color = Colors.black.withValues(
              alpha: .08 + rnd.nextDouble() * .08,
            ),
        );
      }
    }
    // wrap the half brick on the right edge
    if (row.isOdd) {
      final r = Rect.fromLTWH(
        w - bw / 2 + gap / 2,
        row * bh + gap / 2,
        bw / 2 - gap,
        bh - gap,
      );
      c.drawRect(r, Paint()..color = Color.lerp(s.brick, s.brickDark, .4)!);
    }
  }
  return rec.endRecording().toImageSync(w.toInt(), h.toInt());
});

// ------------------------------------------------------------------ painter

class ShanPainter extends CustomPainter {
  final ValueNotifier<double> t;
  final int house, finished;
  final double progress, hour, bottom;
  final bool working;
  final double Function() laidAt;
  final List<ShanNeighbor> neighbors;
  ShanPainter({
    required this.t,
    required this.house,
    required this.progress,
    required this.finished,
    required this.working,
    required this.laidAt,
    required this.hour,
    this.bottom = 0,
    this.neighbors = const [],
  }) : super(repaint: t);

  double _h01(int a, int b) {
    final x = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas c, Size s) {
    final time = t.value;
    final sky = shanSky(hour);
    // a small picture (a list, a card) has no bar on top nor panel below
    final small = s.height < 300;
    final top = small ? 4.0 : 70.0;
    final bot = small
        ? s.height - bottom
        : math.max(top + 200, s.height - bottom);
    final avail = bot - top;
    final ground = top + avail * (small ? .9 : .88);
    final street = neighbors.isNotEmpty;
    _sky(c, s, sky, ground, time);
    _skyline(c, s, sky, ground);
    _street(c, s, sky, ground);

    // in a shared street my house steps back a little to leave room
    final scale = street
        ? math.min(s.width * .42, avail * .52)
        : math.min(s.width * .56, avail * (small ? .7 : .62));
    final cx = s.width / 2;

    // the street: friends' houses (a shared street) or my finished ones,
    // on both sides, a little back
    final n = street ? math.min(neighbors.length, 4) : math.min(finished, 4);
    final tags = <(Offset, String, bool)>[];
    for (var i = n - 1; i >= 0; i--) {
      final side = i.isEven ? -1 : 1;
      final step = i ~/ 2 + 1;
      final sc = scale * (.66 - step * .06);
      final x =
          cx + side * (scale * .5 + sc * .55 + (step - 1) * sc * 1.05) - sc / 2;
      final o = Offset(x, ground - scale * .05 * step);
      if (street) {
        final nb = neighbors[i];
        final p = (nb.all % shanHouse) / shanHouse;
        final building = p > 0 || nb.working;
        _house(
          c,
          o,
          sc,
          shanStyleOf(building ? nb.all ~/ shanHouse : nb.all ~/ shanHouse - 1),
          building ? p : (nb.all >= shanHouse ? 1 : 0),
          sky,
          time,
          far: .2 + step * .1,
          crew: building,
          work: nb.working,
        );
        final h = building ? _height(p) : (nb.all >= shanHouse ? 1.3 : .1);
        tags.add((
          Offset(x + sc * .5, o.dy - sc * h - 18),
          nb.name,
          nb.working,
        ));
      } else {
        _house(
          c,
          o,
          sc,
          shanStyleOf(finished - 1 - i), // newest nearest
          1,
          sky,
          time,
          far: .35 + step * .12,
        );
      }
    }
    if (!street && finished == 0) {
      // empty plots for the street to come
      for (final side in const [-1, 1]) {
        final x0 = cx + side * scale * .62;
        final w = scale * .55;
        final r = Rect.fromLTWH(
          side < 0 ? x0 - w : x0,
          ground - scale * .14,
          w,
          scale * .14,
        );
        c.drawRect(
          r,
          Paint()
            ..color = Color.lerp(
              const Color(0xFFB99B72),
              sky.tint,
              .25,
            )!.withValues(alpha: .55),
        );
      }
    }

    // my house
    final st = shanStyleOf(house);
    _house(
      c,
      Offset(cx - scale / 2, ground),
      scale,
      st,
      progress,
      sky,
      time,
      me: true,
      work: working,
    );
    if (!street && !small) {
      _palm(
        c,
        Offset(cx - scale * .78, ground + scale * .02),
        scale * 1.05,
        sky,
        time,
      );
    }
    for (final (at, name, w) in tags) {
      _tag(c, at, name, w, time);
    }
    if (street) {
      _tag(
        c,
        Offset(cx, ground - scale * _height(progress) - 18),
        'بيتك',
        working,
        time,
      );
    }
  }

  /// How tall a house stands (in house widths) at [p] built, with its
  /// scaffold.
  static double _height(double p) {
    if (p >= 1) return 1.3;
    final g0 = (p / .40).clamp(0.0, 1.0);
    final g1 = ((p - .40) / .22).clamp(0.0, 1.0);
    final wall = g0 < 1 ? .5 * g0 : .5 + .5 * g1;
    return math.min(1.12, wall + .2) + .06;
  }

  /// A name over a friend's house; green and bobbing while they build.
  void _tag(Canvas c, Offset at, String name, bool working, double time) {
    final tp = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: working ? const Color(0xFF1C5B3A) : const Color(0xFF3B2412),
        ),
      ),
      textDirection: TextDirection.rtl,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 110);
    final bob = working ? math.sin(time * 3) * 2 : 0.0;
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: at + Offset(0, bob),
        width: tp.width + 16,
        height: tp.height + 6,
      ),
      const Radius.circular(10),
    );
    if (working) {
      c.drawRRect(
        r.inflate(3),
        Paint()
          ..color = const Color(0x88FFB347)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
    c.drawRRect(
      r,
      Paint()
        ..color = working ? const Color(0xFFFFE2B0) : const Color(0xE6FFF8EC),
    );
    c.drawPath(
      Path()
        ..moveTo(r.center.dx - 5, r.bottom)
        ..lineTo(r.center.dx + 5, r.bottom)
        ..lineTo(r.center.dx, r.bottom + 5)
        ..close(),
      Paint()
        ..color = working ? const Color(0xFFFFE2B0) : const Color(0xE6FFF8EC),
    );
    tp.paint(c, Offset(r.left + 8, r.top + 3));
  }

  // ---------------------------------------------------------------- sky

  void _sky(Canvas c, Size s, ShanSky k, double ground, double time) {
    final r = Offset.zero & s;
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, ground),
          [k.top, k.mid, k.low],
          [0, .62, 1],
        ),
    );
    // stars
    if (k.night > .2) {
      final p = Paint();
      for (var i = 0; i < 90; i++) {
        final tw = .5 + .5 * math.sin(time * (1 + _h01(i, 3) * 2) + i);
        p.color = Colors.white.withValues(
          alpha: k.night * tw * (.25 + _h01(i, 4) * .6),
        );
        c.drawCircle(
          Offset(_h01(i, 1) * s.width, _h01(i, 2) * ground * .7),
          .5 + _h01(i, 5),
          p,
        );
      }
    }
    // the sun from east (right) to west, the moon at night
    final h = hour % 24;
    final day = (h - 5.5) / 13.5; // 0 at sunrise, 1 at sunset
    if (day > -.05 && day < 1.05) {
      final x = s.width * (.92 - day * .84);
      final y =
          ground - math.sin(day.clamp(0, 1) * math.pi) * ground * .78 - 10;
      final low = 1 - math.sin(day.clamp(0, 1) * math.pi);
      final col = Color.lerp(
        const Color(0xFFFFF6D8),
        const Color(0xFFFF9A4A),
        low,
      )!;
      c.drawCircle(
        Offset(x, y),
        90,
        Paint()
          ..shader = ui.Gradient.radial(Offset(x, y), 90, [
            col.withValues(alpha: .5),
            col.withValues(alpha: 0),
          ]),
      );
      c.drawCircle(Offset(x, y), 20, Paint()..color = col);
    } else {
      final f = ((h + 24 - 19) % 24) / 10.5;
      final x = s.width * (.88 - f * .76);
      final y = ground * (.42 - math.sin(f * math.pi) * .3);
      final m = Offset(x, y);
      c.drawCircle(
        m,
        60,
        Paint()
          ..shader = ui.Gradient.radial(m, 60, [
            const Color(0x40FFF3C4),
            const Color(0x00FFF3C4),
          ]),
      );
      c.saveLayer(Rect.fromCircle(center: m, radius: 24), Paint());
      c.drawCircle(m, 16, Paint()..color = const Color(0xFFFFF1C9));
      c.drawCircle(
        m + const Offset(7, -3),
        14.5,
        Paint()..blendMode = BlendMode.dstOut,
      );
      c.restore();
    }
  }

  /// Far away: domes, minarets and palms in the haze.
  void _skyline(Canvas c, Size s, ShanSky k, double ground) {
    final col = Color.lerp(k.low, k.top, .55)!.withValues(alpha: .55);
    final col2 = Color.lerp(k.low, k.top, .35)!.withValues(alpha: .6);
    final p = Path()..moveTo(0, ground);
    var x = 0.0;
    var i = 0;
    while (x < s.width) {
      final w = 26 + _h01(i, 9) * 40;
      final h = 18 + _h01(i, 8) * 34;
      p.lineTo(x, ground - h);
      p.lineTo(x + w, ground - h);
      x += w;
      i++;
    }
    p
      ..lineTo(s.width, ground)
      ..close();
    c.drawPath(p, Paint()..color = col);
    // a dome and a minaret
    final dx = s.width * .78, dy = ground - 44;
    c.drawPath(
      Path()
        ..moveTo(dx - 30, dy)
        ..quadraticBezierTo(dx - 30, dy - 40, dx, dy - 52)
        ..quadraticBezierTo(dx + 30, dy - 40, dx + 30, dy)
        ..close(),
      Paint()..color = col2,
    );
    c.drawRect(Rect.fromLTWH(dx - 34, dy, 68, 44), Paint()..color = col2);
    c.drawRect(Rect.fromLTWH(dx + 44, dy - 70, 9, 114), Paint()..color = col2);
    c.drawRect(Rect.fromLTWH(dx + 40, dy - 54, 17, 5), Paint()..color = col2);
    c.drawPath(
      Path()
        ..moveTo(dx + 44, dy - 70)
        ..lineTo(dx + 48.5, dy - 84)
        ..lineTo(dx + 53, dy - 70),
      Paint()..color = col2,
    );
  }

  void _street(Canvas c, Size s, ShanSky k, double ground) {
    final dusk = 1 - k.night * .55;
    final base = Color.lerp(const Color(0xFF8E7558), k.tint, .2)!;
    c.drawRect(
      Rect.fromLTWH(0, ground, s.width, s.height - ground),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, ground), Offset(0, s.height), [
          Color.lerp(Colors.black, base, dusk)!,
          Color.lerp(Colors.black, const Color(0xFF6E5A44), dusk)!,
        ]),
    );
    // cobbles
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.black.withValues(alpha: .16);
    for (var row = 0; row < 14; row++) {
      final y = ground + 6 + row * (8 + row * 1.6);
      if (y > s.height) break;
      final w = 18 + row * 4.0;
      for (var x = (row.isOdd ? -w / 2 : 0.0); x < s.width; x += w) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 1, y, w - 2, 6 + row * 1.4),
            const Radius.circular(3),
          ),
          p,
        );
      }
    }
  }

  // ---------------------------------------------------------------- palm

  void _palm(Canvas c, Offset base, double h, ShanSky k, double time) {
    final dark = Color.lerp(
      const Color(0xFF3E2A18),
      Colors.black,
      k.night * .55,
    )!;
    final leaf = Color.lerp(
      const Color(0xFF3F6B2A),
      const Color(0xFF0E1A16),
      k.night * .7,
    )!;
    final sway = math.sin(time * .7) * .02;
    final topP = base + Offset(h * (.08 + sway), -h);
    final trunk = Path()
      ..moveTo(base.dx - h * .028, base.dy)
      ..quadraticBezierTo(
        base.dx + h * .01,
        base.dy - h * .5,
        topP.dx - h * .016,
        topP.dy,
      )
      ..lineTo(topP.dx + h * .016, topP.dy)
      ..quadraticBezierTo(
        base.dx + h * .05,
        base.dy - h * .5,
        base.dx + h * .028,
        base.dy,
      )
      ..close();
    c.drawPath(trunk, Paint()..color = dark);
    // the trunk's rings
    final ring = Paint()
      ..color = Colors.black.withValues(alpha: .25)
      ..strokeWidth = 1.2;
    for (var i = 1; i < 22; i++) {
      final f = i / 22;
      final x = base.dx + (topP.dx - base.dx) * f * f;
      final y = base.dy - h * f;
      c.drawLine(Offset(x - h * .025, y), Offset(x + h * .025, y + 2), ring);
    }
    // fronds
    for (var i = 0; i < 11; i++) {
      final a = -math.pi / 2 + (i - 5) * .32 + sway * 3;
      final len = h * (.36 + _h01(i, 21) * .1);
      final droop = len * (.25 + (i - 5).abs() * .07);
      final tip =
          topP + Offset(math.cos(a) * len, math.sin(a) * len * .55 + droop);
      final mid = topP + Offset(math.cos(a) * len * .5, math.sin(a) * len * .5);
      final fr = Path()
        ..moveTo(topP.dx, topP.dy)
        ..quadraticBezierTo(mid.dx, mid.dy - len * .12, tip.dx, tip.dy);
      c.drawPath(
        fr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = leaf,
      );
      // leaflets
      for (var k2 = 1; k2 < 9; k2++) {
        final f = k2 / 9;
        final q = Offset.lerp(
          Offset.lerp(topP, mid, f)!,
          Offset.lerp(mid, tip, f)!,
          f,
        )!;
        final n = len * .1 * (1 - f * .6);
        c.drawLine(
          q,
          q + Offset(-n * .4, n),
          Paint()
            ..color = leaf
            ..strokeWidth = 1.4,
        );
        c.drawLine(
          q,
          q + Offset(n * .4, n),
          Paint()
            ..color = leaf
            ..strokeWidth = 1.4,
        );
      }
    }
    // dates
    for (var i = 0; i < 6; i++) {
      c.drawCircle(
        topP + Offset(-6 + i * 2.6, 8 + (i % 2) * 3),
        2.6,
        Paint()
          ..color = Color.lerp(
            const Color(0xFFB8621B),
            Colors.black,
            k.night * .6,
          )!,
      );
    }
  }

  // --------------------------------------------------------------- house

  /// A house at [o] (its front's bottom-left on the ground), [s] wide.
  /// [p] how far it is built; [far] how much the haze covers it.
  void _house(
    Canvas c,
    Offset o,
    double s,
    ShanStyle st,
    double p,
    ShanSky k,
    double time, {
    bool me = false,
    double far = 0,
    bool crew = false,
    bool work = false,
  }) {
    // the house's own points: x across, y up, z out toward me
    Offset P(double x, double y, [double z = 0]) =>
        Offset(o.dx + (x + z * -.5) * s, o.dy - (y - z * .22) * s);
    const depth = .36; // the side wall, going back
    Offset B(double x, double y) =>
        Offset(o.dx + (x + depth * .55) * s, o.dy - (y + depth * .26) * s);

    final night = k.night;
    final g0 = (p / .40).clamp(0.0, 1.0); // ground floor
    final g1 = ((p - .40) / .22).clamp(0.0, 1.0); // upper floor
    final g2 = ((p - .62) / .30).clamp(0.0, 1.0); // shanasheel
    final g3 = ((p - .92) / .08).clamp(0.0, 1.0); // roof
    final done = p >= 1;
    const gf = .50, uf = 1.0; // floor heights
    final wallTop = g0 < 1 ? gf * g0 : gf + (uf - gf) * g1;

    // the light of the hour on the house
    c.saveLayer(
      Rect.fromLTWH(o.dx - s, o.dy - s * 1.6, s * 3.2, s * 1.8),
      Paint()..colorFilter = ColorFilter.mode(k.tint, BlendMode.modulate),
    );

    // a shadow on the ground
    final sh = Path()
      ..moveTo(P(0, 0).dx, P(0, 0).dy)
      ..lineTo(P(1, 0).dx, P(1, 0).dy)
      ..lineTo(B(1, 0).dx + s * .18, B(1, 0).dy + s * .05)
      ..lineTo(B(0, 0).dx - s * .05, B(0, 0).dy + s * .06)
      ..close();
    c.drawPath(
      sh,
      Paint()
        ..color = Colors.black.withValues(alpha: .25 * (wallTop / uf + .2))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    final tile = _wallTile(st, shanStyles.indexOf(st));
    Paint wall(double shade) {
      final m = Matrix4.identity()..scaleByDouble(s / 900, s / 900, 1, 1);
      return Paint()
        ..shader = ImageShader(
          tile,
          TileMode.repeated,
          TileMode.repeated,
          m.storage,
        )
        ..colorFilter = ColorFilter.mode(
          Color.lerp(Colors.white, Colors.black, shade)!,
          BlendMode.modulate,
        );
    }

    // the foundation
    c.drawPath(
      Path()
        ..moveTo(P(-.02, 0).dx, P(-.02, 0).dy)
        ..lineTo(P(1.02, 0).dx, P(1.02, 0).dy)
        ..lineTo(B(1.02, 0).dx, B(1.02, 0).dy)
        ..lineTo(B(1.02, .04).dx, B(1.02, .04).dy)
        ..lineTo(P(1.02, .04).dx, P(1.02, .04).dy)
        ..lineTo(P(-.02, .04).dx, P(-.02, .04).dy)
        ..close(),
      Paint()..color = Color.lerp(st.brickDark, Colors.black, .35)!,
    );

    if (me && p < 1) _ghost(c, P, B, uf);

    // the side wall (in shade)
    if (wallTop > 0) {
      final side = Path()
        ..moveTo(P(1, 0).dx, P(1, 0).dy)
        ..lineTo(B(1, 0).dx, B(1, 0).dy)
        ..lineTo(B(1, wallTop).dx, B(1, wallTop).dy)
        ..lineTo(P(1, wallTop).dx, P(1, wallTop).dy)
        ..close();
      c.drawPath(side, wall(.38));
      // the front wall
      final front = Rect.fromPoints(P(0, wallTop), P(1, 0));
      c.drawRect(front, wall(0));
      // light from the sky: brighter up high
      c.drawRect(
        front,
        Paint()
          ..shader = ui.Gradient.linear(front.topLeft, front.bottomRight, [
            Colors.white.withValues(alpha: .10),
            Colors.black.withValues(alpha: .10),
          ]),
      );
      // while it goes up: an open box, the inside in shade, the walls'
      // tops lit
      if (!done && wallTop < uf) {
        Path quad(Offset a, Offset b, Offset c2, Offset d) => Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(c2.dx, c2.dy)
          ..lineTo(d.dx, d.dy)
          ..close();
        final y = wallTop;
        c.drawPath(
          quad(P(0, y), P(1, y), B(1, y), B(0, y)),
          Paint()..color = Color.lerp(st.brickDark, Colors.black, .55)!,
        );
        final top = Paint()..color = Color.lerp(st.mortar, st.brick, .35)!;
        const th = .035; // the wall's thickness
        Offset bi(double x, double f) => Offset.lerp(P(x, y), B(x, y), f)!;
        // front, back, left and right wall tops
        c.drawPath(
          quad(P(0, y), P(1, y), bi(1, th / depth), bi(0, th / depth)),
          top,
        );
        c.drawPath(
          quad(bi(0, 1 - th / depth), bi(1, 1 - th / depth), B(1, y), B(0, y)),
          top,
        );
        c.drawPath(
          quad(P(0, y), P(th, y), Offset.lerp(P(th, y), B(th, y), 1)!, B(0, y)),
          top,
        );
        c.drawPath(
          quad(
            P(1 - th, y),
            P(1, y),
            B(1, y),
            Offset.lerp(P(1 - th, y), B(1 - th, y), 1)!,
          ),
          top,
        );
      }
      // dirt and shade at the bottom of the wall
      c.drawRect(
        Rect.fromPoints(P(0, math.min(.12, wallTop)), P(1, 0)),
        Paint()
          ..shader = ui.Gradient.linear(P(0, .12), P(0, 0), [
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: .28),
          ]),
      );
      // a strip of light on the corner
      c.drawLine(
        P(1, 0),
        P(1, wallTop),
        Paint()
          ..color = Colors.white.withValues(alpha: .12)
          ..strokeWidth = 1.2,
      );
    }

    // ground floor: the door and two windows, framed as the wall passes them
    _door(c, P, st, wallTop, night, s, time, done);
    for (final wx in const [.11, .73]) {
      _lowWindow(c, P, st, wx, wallTop, night, me && done || !me);
    }

    // the floor's beams
    if (g0 >= 1) {
      final beam = Rect.fromPoints(P(-.02, gf + .03), P(1.02, gf));
      c.drawRect(beam, Paint()..color = st.wood);
      for (var i = 0; i < 12; i++) {
        final x = .02 + i * .088;
        c.drawCircle(
          P(x, gf + .015),
          s * .008,
          Paint()..color = Color.lerp(st.wood, Colors.black, .4)!,
        );
      }
    }

    // the shanasheel
    if (g2 > 0) _shanasheel(c, P, s, st, g2, night, time, me, done);

    // the roof: a parapet of open brickwork, then the lantern
    if (g3 > 0) {
      final n = 16;
      final shown = (n * g3).ceil();
      c.drawRect(
        Rect.fromPoints(P(-.01, uf + .025), P(1.01, uf)),
        Paint()..color = Color.lerp(st.brickDark, Colors.black, .15)!,
      );
      for (var i = 0; i < shown; i++) {
        final x = i / n;
        final r = Rect.fromPoints(
          P(x + .008, uf + .09),
          P(x + 1 / n - .008, uf + .025),
        );
        c.drawRect(r, wall(.05));
        // a diamond opening
        final m = r.center;
        final d = r.width * .22;
        c.drawPath(
          Path()
            ..moveTo(m.dx, m.dy - d)
            ..lineTo(m.dx + d, m.dy)
            ..lineTo(m.dx, m.dy + d)
            ..lineTo(m.dx - d, m.dy)
            ..close(),
          Paint()..color = Colors.black.withValues(alpha: .45),
        );
      }
      // the parapet on the side
      c.drawPath(
        Path()
          ..moveTo(P(1, uf).dx, P(1, uf).dy)
          ..lineTo(B(1, uf).dx, B(1, uf).dy)
          ..lineTo(B(1, uf + .09 * g3).dx, B(1, uf + .09 * g3).dy)
          ..lineTo(P(1, uf + .09 * g3).dx, P(1, uf + .09 * g3).dy)
          ..close(),
        wall(.4),
      );
    }

    c.restore();

    // lights that the dusk doesn't dim
    if (done || !me) _lantern(c, P, s, night, time);
    if (night > .3 && (done || !me)) {
      final glow = P(.5, gf + .28);
      c.drawCircle(
        glow,
        s * .5,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(glow, s * .5, [
            st.glass.withValues(alpha: .18 * night),
            st.glass.withValues(alpha: 0),
          ]),
      );
    }

    // the haze over far houses
    if (far > 0) {
      c.drawRect(
        Rect.fromPoints(P(-.05, uf + .12), B(1.05, -.02)),
        Paint()..color = k.low.withValues(alpha: far * .55),
      );
    }

    if ((me || crew) && !done) {
      _scaffold(c, P, s, st, wallTop, time, work: work, drop: me);
    }
  }

  /// The outline of what is still to build.
  void _ghost(
    Canvas c,
    Offset Function(double, double, [double]) P,
    Offset Function(double, double) B,
    double uf,
  ) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: .35);
    final pts = [
      P(0, 0),
      P(0, uf + .09),
      P(1, uf + .09),
      B(1, uf + .09),
      B(1, 0),
    ];
    for (var i = 0; i + 1 < pts.length; i++) {
      _dash(c, pts[i], pts[i + 1], paint);
    }
    _dash(c, P(1, uf + .09), P(1, 0), paint);
    _dash(c, P(.08, .56), P(.92, .56), paint);
  }

  void _dash(Canvas c, Offset a, Offset b, Paint p) {
    final d = (b - a).distance;
    final n = (d / 9).floor();
    for (var i = 0; i < n; i += 2) {
      c.drawLine(Offset.lerp(a, b, i / n)!, Offset.lerp(a, b, (i + 1) / n)!, p);
    }
  }

  void _door(
    Canvas c,
    Offset Function(double, double, [double]) P,
    ShanStyle st,
    double wallTop,
    double night,
    double s,
    double time,
    bool done,
  ) {
    const x0 = .39, x1 = .61, h = .36;
    if (wallTop <= .02) return;
    final topY = math.min(h, wallTop);
    // the dark opening
    final open = Path()..addRect(Rect.fromPoints(P(x0, topY), P(x1, 0)));
    if (wallTop >= h) {
      final arc = Rect.fromPoints(P(x0, h + .11), P(x1, h - .11));
      open
        ..addRect(Rect.fromPoints(P(x0, h), P(x1, h - .001)))
        ..addArc(arc, math.pi, math.pi);
    }
    // the arch's frame of bricks on end
    if (wallTop >= h + .11) {
      c.drawArc(
        Rect.fromPoints(P(x0 - .025, h + .135), P(x1 + .025, h - .135)),
        math.pi,
        math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * .03
          ..color = st.brickDark,
      );
    }
    c.drawPath(open, Paint()..color = const Color(0xFF1A110A));
    if (wallTop < h * .9) return;
    // the wooden door, its planks and nails
    final door = Rect.fromPoints(P(x0 + .012, h), P(x1 - .012, 0));
    c.save();
    c.clipPath(open);
    c.drawRect(
      door.inflate(s * .05),
      Paint()
        ..shader = ui.Gradient.linear(
          door.topLeft,
          door.topRight,
          [st.wood, st.woodLight, st.wood],
          const [0, .5, 1],
        ),
    );
    final line = Paint()
      ..color = Colors.black.withValues(alpha: .3)
      ..strokeWidth = 1;
    for (var i = 1; i < 6; i++) {
      final x = door.left + door.width * i / 6;
      c.drawLine(Offset(x, door.top - s * .12), Offset(x, door.bottom), line);
    }
    c.drawLine(
      Offset(door.center.dx, door.top - s * .12),
      Offset(door.center.dx, door.bottom),
      line..strokeWidth = 2,
    );
    final nail = Paint()..color = const Color(0xFFD9B25A);
    for (var r = 0; r < 4; r++) {
      for (var i = 0; i < 4; i++) {
        c.drawCircle(
          Offset(
            door.left + door.width * (.15 + i * .233),
            door.top + door.height * (.18 + r * .22),
          ),
          s * .0055,
          nail,
        );
      }
    }
    c.restore();
    // the knocker
    c.drawCircle(
      Offset(door.center.dx + door.width * .2, door.center.dy),
      s * .012,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xFFD9B25A),
    );
    // a step
    c.drawRect(
      Rect.fromPoints(P(x0 - .03, .03, .03), P(x1 + .03, 0, .03)),
      Paint()..color = Color.lerp(st.brickDark, Colors.black, .2)!,
    );
  }

  void _lowWindow(
    Canvas c,
    Offset Function(double, double, [double]) P,
    ShanStyle st,
    double x,
    double wallTop,
    double night,
    bool lit,
  ) {
    const y0 = .17, y1 = .33, w = .16;
    if (wallTop <= y0) return;
    final top = math.min(y1, wallTop);
    final r = Rect.fromPoints(P(x, top), P(x + w, y0));
    final light = lit && night > .3;
    c.drawRect(
      r,
      Paint()
        ..color = light
            ? Color.lerp(const Color(0xFF2A1A0E), st.glass, night * .8)!
            : const Color(0xFF22170F),
    );
    if (wallTop < y1) return;
    // iron bars and a lintel
    final bar = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..strokeWidth = 1.6;
    for (var i = 1; i < 5; i++) {
      final bx = r.left + r.width * i / 5;
      c.drawLine(Offset(bx, r.top), Offset(bx, r.bottom), bar);
    }
    c.drawLine(Offset(r.left, r.center.dy), Offset(r.right, r.center.dy), bar);
    c.drawRect(
      Rect.fromPoints(P(x - .015, y1 + .025), P(x + w + .015, y1)),
      Paint()..color = st.wood,
    );
    c.drawRect(
      Rect.fromPoints(P(x - .01, y0), P(x + w + .01, y0 - .015)),
      Paint()..color = Color.lerp(st.mortar, Colors.black, .15)!,
    );
  }

  /// The wooden bay window of the upper floor: brackets, then the frame,
  /// then the lattice panels one by one, then the coloured glass.
  void _shanasheel(
    Canvas c,
    Offset Function(double, double, [double]) P,
    double s,
    ShanStyle st,
    double g,
    double night,
    double time,
    bool me,
    bool done,
  ) {
    const x0 = .07, x1 = .93, y0 = .53, y1 = .96, out = .1;
    final dark = Color.lerp(st.wood, Colors.black, .45)!;
    // its shadow on the wall
    c.drawRect(
      Rect.fromPoints(P(x0, y0), P(x1, y0 - .1)),
      Paint()
        ..shader = ui.Gradient.linear(P(0, y0), P(0, y0 - .1), [
          Colors.black.withValues(alpha: .35),
          Colors.black.withValues(alpha: 0),
        ]),
    );
    // brackets
    final nb = 5;
    for (var i = 0; i < nb; i++) {
      if (g < i / nb * .2) break;
      final x = x0 + .03 + i * (x1 - x0 - .06) / (nb - 1);
      c.drawPath(
        Path()
          ..moveTo(P(x - .012, y0).dx, P(x - .012, y0).dy)
          ..lineTo(P(x + .012, y0).dx, P(x + .012, y0).dy)
          ..lineTo(P(x + .012, y0, out).dx, P(x + .012, y0, out).dy)
          ..lineTo(P(x, y0 - .08).dx, P(x, y0 - .08).dy)
          ..close(),
        Paint()..color = dark,
      );
    }
    if (g < .2) return;
    final f = ((g - .2) / .8).clamp(0.0, 1.0);
    // the floor of the bay and its side
    final base = Path()
      ..moveTo(P(x0, y0).dx, P(x0, y0).dy)
      ..lineTo(P(x1, y0).dx, P(x1, y0).dy)
      ..lineTo(P(x1, y0, out).dx, P(x1, y0, out).dy)
      ..lineTo(P(x0, y0, out).dx, P(x0, y0, out).dy)
      ..close();
    c.drawPath(base, Paint()..color = dark);
    final front = Rect.fromPoints(P(x0, y1, out), P(x1, y0, out));
    // the side of the bay (seen on the right)
    final side = Path()
      ..moveTo(P(x1, y0, out).dx, P(x1, y0, out).dy)
      ..lineTo(P(x1, y0).dx, P(x1, y0).dy)
      ..lineTo(
        P(x1, y0 + (y1 - y0) * math.min(1, f * 1.5)).dx,
        P(x1, y0 + (y1 - y0) * math.min(1, f * 1.5)).dy,
      )
      ..lineTo(
        P(x1, y0 + (y1 - y0) * math.min(1, f * 1.5), out).dx,
        P(x1, y0 + (y1 - y0) * math.min(1, f * 1.5), out).dy,
      )
      ..close();
    c.drawPath(side, Paint()..color = Color.lerp(st.wood, Colors.black, .3)!);
    // the frame
    final frame = Paint()..color = st.wood;
    final fh = front.height * math.min(1, f * 1.5);
    c.drawRect(
      Rect.fromLTWH(front.left, front.bottom - fh, s * .018, fh),
      frame,
    );
    c.drawRect(
      Rect.fromLTWH(front.right - s * .018, front.bottom - fh, s * .018, fh),
      frame,
    );
    // the panels: kneeling boards below, lattice and glass above
    const cols = 6;
    final pw = front.width / cols;
    final shown = ((f - .15) / .85 * cols).clamp(0, cols).floor();
    final part = ((f - .15) / .85 * cols - shown).clamp(0.0, 1.0);
    for (var i = 0; i < cols; i++) {
      // right to left, as Arabic writes
      final k = cols - 1 - i;
      final amount = i < shown ? 1.0 : (i == shown ? part : 0.0);
      if (amount <= 0) continue;
      final r = Rect.fromLTWH(front.left + k * pw, front.top, pw, front.height);
      final low = Rect.fromLTRB(
        r.left,
        r.bottom - r.height * .3,
        r.right,
        r.bottom,
      );
      final up = Rect.fromLTRB(
        r.left,
        r.top,
        r.right,
        r.bottom - r.height * .3,
      );
      c.save();
      c.clipRect(
        Rect.fromLTRB(r.left, r.bottom - r.height * amount, r.right, r.bottom),
      );
      // kneeling board with a carved square
      c.drawRect(low, Paint()..color = st.woodLight);
      c.drawRect(
        low.deflate(pw * .14),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = dark,
      );
      // glass behind the lattice
      final glassOn = night > .3 && (done || !me);
      c.drawRect(
        up,
        Paint()
          ..shader = ui.Gradient.linear(up.topCenter, up.bottomCenter, [
            Color.lerp(const Color(0xFF26323A), st.glass, glassOn ? .9 : .35)!,
            Color.lerp(const Color(0xFF1A2228), st.glass, glassOn ? .7 : .2)!,
          ]),
      );
      // a reflection of the sky by day
      if (!glassOn) {
        c.drawPath(
          Path()
            ..moveTo(up.left, up.top + up.height * .2)
            ..lineTo(up.left + up.width * .5, up.top)
            ..lineTo(up.left + up.width * .8, up.top)
            ..lineTo(up.left, up.top + up.height * .55)
            ..close(),
          Paint()..color = Colors.white.withValues(alpha: .12),
        );
      }
      // the lattice (mashrabiya)
      c.save();
      c.clipRect(up);
      final lat = Paint()
        ..color = st.wood
        ..strokeWidth = math.max(1.2, s * .006);
      final step = pw / 3.2;
      for (var d = -up.height; d < up.width + up.height; d += step) {
        c.drawLine(
          Offset(up.left + d, up.top),
          Offset(up.left + d - up.height, up.bottom),
          lat,
        );
        c.drawLine(
          Offset(up.left + d - up.height, up.top),
          Offset(up.left + d, up.bottom),
          lat,
        );
      }
      c.restore();
      // panel frame
      c.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, s * .008)
          ..color = st.wood,
      );
      c.drawLine(
        Offset(r.left, low.top),
        Offset(r.right, low.top),
        Paint()
          ..strokeWidth = math.max(2, s * .012)
          ..color = st.wood,
      );
      c.restore();
    }
    // the top cornice
    if (f >= .98) {
      c.drawPath(
        Path()
          ..moveTo(P(x0 - .02, y1, out + .02).dx, P(x0 - .02, y1, out + .02).dy)
          ..lineTo(P(x1 + .02, y1, out + .02).dx, P(x1 + .02, y1, out + .02).dy)
          ..lineTo(
            P(x1 + .02, y1 + .035, out + .02).dx,
            P(x1 + .02, y1 + .035, out + .02).dy,
          )
          ..lineTo(
            P(x0 - .02, y1 + .035, out + .02).dx,
            P(x0 - .02, y1 + .035, out + .02).dy,
          )
          ..close(),
        Paint()..color = dark,
      );
      c.drawPath(
        Path()
          ..moveTo(
            P(x0 - .02, y1 + .035, out + .02).dx,
            P(x0 - .02, y1 + .035, out + .02).dy,
          )
          ..lineTo(
            P(x1 + .02, y1 + .035, out + .02).dx,
            P(x1 + .02, y1 + .035, out + .02).dy,
          )
          ..lineTo(P(x1 + .02, y1 + .035).dx, P(x1 + .02, y1 + .035).dy)
          ..lineTo(P(x0 - .02, y1 + .035).dx, P(x0 - .02, y1 + .035).dy)
          ..close(),
        Paint()..color = st.woodLight,
      );
    }
  }

  void _lantern(
    Canvas c,
    Offset Function(double, double, [double]) P,
    double s,
    double night,
    double time,
  ) {
    final at = P(.66, .4);
    final w = s * .028;
    c.drawLine(
      at,
      at + Offset(0, -s * .03),
      Paint()
        ..color = const Color(0xFF222222)
        ..strokeWidth = 1.5,
    );
    final body = Rect.fromCenter(
      center: at + Offset(0, w * .9),
      width: w,
      height: w * 1.5,
    );
    final on = night > .25;
    if (on) {
      final g = body.center;
      final fl = .85 + .15 * math.sin(time * 7);
      c.drawCircle(
        g,
        s * .16,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(g, s * .16, [
            const Color(0xFFFFC56B).withValues(alpha: .55 * night * fl),
            const Color(0x00FFC56B),
          ]),
      );
    }
    c.drawRRect(
      RRect.fromRectAndRadius(body, Radius.circular(w * .2)),
      Paint()..color = on ? const Color(0xFFFFE3A3) : const Color(0xFF6E6A60),
    );
    c.drawRect(
      Rect.fromLTWH(body.left - 1, body.top - 2, body.width + 2, 3),
      Paint()..color = const Color(0xFF222222),
    );
  }

  /// Poles, planks, a pulley and a basket of bricks going up and down.
  void _scaffold(
    Canvas c,
    Offset Function(double, double, [double]) P,
    double s,
    ShanStyle st,
    double wallTop,
    double time, {
    bool work = false,
    bool drop = false,
  }) {
    final working = work;
    final wood = Paint()
      ..color = const Color(0xFF7A5230)
      ..strokeWidth = math.max(2, s * .012)
      ..strokeCap = StrokeCap.round;
    final top = math.min(1.12, wallTop + .2);
    for (final x in const [-.06, 1.06]) {
      c.drawLine(P(x, 0, .05), P(x, top, .05), wood);
    }
    final ty = (wallTop + .02).clamp(.06, 1.1);
    c.drawLine(P(-.08, ty, .05), P(1.08, ty, .05), wood);
    c.drawLine(
      P(-.08, ty * .5, .05),
      P(1.08, ty * .5, .05),
      wood..strokeWidth = math.max(1.5, s * .008),
    );
    // the pulley on a beam above the wall, a rope and a basket
    final beamY = top;
    c.drawLine(
      P(.62, beamY, .05),
      P(1.12, beamY, .05),
      wood..strokeWidth = math.max(2, s * .012),
    );
    final pul = P(1.1, beamY - .01, .05);
    c.drawCircle(pul, s * .016, Paint()..color = const Color(0xFF3A3A3A));
    final cyc = working ? (math.sin(time * .9) * .5 + .5) : .15;
    final by = .04 + (beamY - .16) * cyc;
    final bk = P(1.1, by, .05);
    final rope = Paint()
      ..color = const Color(0xFFB9A27A)
      ..strokeWidth = 1.2;
    c.drawLine(pul, bk, rope);
    c.drawLine(pul, P(1.16, 0, .05), rope);
    final basket = Rect.fromCenter(
      center: bk + Offset(0, s * .03),
      width: s * .07,
      height: s * .045,
    );
    c.drawRect(basket, Paint()..color = const Color(0xFF5E4026));
    for (var i = 0; i < 3; i++) {
      c.drawRect(
        Rect.fromLTWH(
          basket.left + 2 + i * basket.width * .3,
          basket.top - s * .012,
          basket.width * .27,
          s * .014,
        ),
        Paint()..color = st.brick,
      );
    }
    // the brick just laid: it drops into place with a puff of dust
    final since = drop ? t.value - laidAt() : -1.0;
    if (since >= 0 && since < 1.4) {
      final f = (since / .5).clamp(0.0, 1.0);
      final land = P(.5 + _h01(laidAt().floor(), 1) * .3 - .15, wallTop);
      final from = land + Offset(0, -s * .25);
      final at = Offset.lerp(from, land, Curves.easeIn.transform(f))!;
      final bw = s * .07, bh = s * .03;
      c.drawRect(
        Rect.fromCenter(center: at + Offset(0, -bh / 2), width: bw, height: bh),
        Paint()..color = Color.lerp(st.brick, Colors.white, .15)!,
      );
      if (since > .5) {
        final d = ((since - .5) / .9).clamp(0.0, 1.0);
        for (var i = 0; i < 9; i++) {
          final a = math.pi + i / 8 * math.pi;
          c.drawCircle(
            land + Offset(math.cos(a) * s * .08 * d, math.sin(a) * s * .04 * d),
            s * .012 * (1 - d) + 1,
            Paint()
              ..color = const Color(0xFFE8D6B5).withValues(alpha: (1 - d) * .8),
          );
        }
      }
    }
    // a glimmer on the next brick's place while studying
    if (working) {
      final g = P(.5, wallTop);
      c.drawCircle(
        g,
        s * .05,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(g, s * .05, [
            const Color(0x44FFE0A0),
            const Color(0x00FFE0A0),
          ]),
      );
    }
  }

  @override
  bool shouldRepaint(ShanPainter o) =>
      o.house != house ||
      o.progress != progress ||
      o.finished != finished ||
      o.working != working ||
      o.hour != hour ||
      o.bottom != bottom ||
      !_same(o.neighbors, neighbors);

  static bool _same(List<ShanNeighbor> a, List<ShanNeighbor> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
