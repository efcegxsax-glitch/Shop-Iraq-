import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'shan_scene.dart' show shanSky, ShanSky;

/// غرفتي's room, drawn through a real camera: the back wall with its window
/// (the city outside, rain on the glass), the side walls, the wooden floor,
/// the desk with its lamp, books and tea, and the things the student has
/// earned (a cat, shelves, a rug, little lights…). The light follows the real
/// hour; at night only the lamp lights the room.
class MyRoomScene extends StatefulWidget {
  /// The things in the room (roomItems ids).
  final Set<String> has;

  /// Studying now: the lamp is on and the cat sleeps; else it sits up and
  /// looks at you.
  final bool studying;

  /// Rain outside (else a clear sky).
  final bool rain;

  /// Room the panel takes at the bottom, and the bar at the top.
  final double bottom, top;
  const MyRoomScene({
    super.key,
    required this.has,
    required this.studying,
    required this.rain,
    this.bottom = 0,
    this.top = 70,
  });

  /// For tests and pictures: the hour of the sky (null: the real hour).
  static double? debugHour;

  @override
  State<MyRoomScene> createState() => _MyRoomSceneState();
}

class _MyRoomSceneState extends State<MyRoomScene>
    with SingleTickerProviderStateMixin {
  final t = ValueNotifier(0.0);
  late final Ticker _tick;

  @override
  void initState() {
    super.initState();
    _tick = createTicker((d) => t.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _tick.dispose();
    t.dispose();
    super.dispose();
  }

  double get _hour {
    final d = MyRoomScene.debugHour;
    if (d != null) return d;
    final n = DateTime.now();
    return n.hour + n.minute / 60;
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: MyRoomPainter(
        t: t,
        has: widget.has,
        studying: widget.studying,
        rain: widget.rain,
        hour: _hour,
        bottom: widget.bottom,
        top: widget.top,
      ),
    ),
  );
}

// ------------------------------------------------------------------ camera

/// A pinhole camera looking at the back wall (z = 0) from z = [z0], at
/// [eye] metres up; the room's vanishing point at ([vx], [vy]).
class _Cam {
  final double f, z0, eye, vx, vy;
  const _Cam(this.f, this.z0, this.eye, this.vx, this.vy);

  Offset p(double x, double y, double z) =>
      Offset(vx + f * x / (z0 - z), vy + f * (eye - y) / (z0 - z));

  /// Pixels per metre at depth [z].
  double k(double z) => f / (z0 - z);

  /// The canvas matrix that draws a flat thing whose local (0, 0) is at
  /// [o] and whose local unit (a centimetre) runs along [u] and [v].
  Float64List plane(List<double> o, List<double> u, List<double> v) {
    final p = Matrix4.zero()
      ..setEntry(0, 0, f)
      ..setEntry(0, 2, -vx)
      ..setEntry(0, 3, vx * z0)
      ..setEntry(1, 1, -f)
      ..setEntry(1, 2, -vy)
      ..setEntry(1, 3, f * eye + vy * z0)
      ..setEntry(2, 2, 1)
      ..setEntry(3, 2, -1)
      ..setEntry(3, 3, z0);
    final m = Matrix4.zero()
      ..setEntry(0, 0, u[0] / 100)
      ..setEntry(1, 0, u[1] / 100)
      ..setEntry(2, 0, u[2] / 100)
      ..setEntry(0, 1, v[0] / 100)
      ..setEntry(1, 1, v[1] / 100)
      ..setEntry(2, 1, v[2] / 100)
      ..setEntry(2, 2, 1)
      ..setEntry(0, 3, o[0])
      ..setEntry(1, 3, o[1])
      ..setEntry(2, 3, o[2])
      ..setEntry(3, 3, 1);
    return (p * m as Matrix4).storage;
  }
}

// the room, in metres
const _rw = 1.45, _rh = 2.7; // half its width, its height
const _deskY = .76, _deskZ0 = .05, _deskZ1 = .8, _deskX = .82;
const _winX = .56, _winY0 = 1.04, _winY1 = 2.2;

// ---------------------------------------------------------------- textures

ui.Image? _floorTile, _wallTile;

/// Wooden planks, 128 cm square (one pixel a half centimetre).
ui.Image _floor() => _floorTile ??= () {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final rnd = math.Random(3);
  const plank = 32.0; // 16 cm
  for (var i = 0; i < 8; i++) {
    final x = i * plank;
    final base = Color.lerp(
      const Color(0xFF8A5A34),
      const Color(0xFF6E4426),
      rnd.nextDouble(),
    )!;
    // two lengths in each row, their joints at different places
    final cut = 40 + rnd.nextDouble() * 170;
    for (final (y0, y1) in [(0.0, cut), (cut, 256.0)]) {
      final r = Rect.fromLTRB(x, y0, x + plank, y1);
      c.drawRect(
        r,
        Paint()
          ..color = Color.lerp(
            base,
            const Color(0xFF9C6A40),
            rnd.nextDouble() * .35,
          )!,
      );
      // the grain
      for (var g = 0; g < 7; g++) {
        final gx = x + 3 + rnd.nextDouble() * (plank - 6);
        c.drawLine(
          Offset(gx, y0),
          Offset(gx + rnd.nextDouble() * 3 - 1.5, y1),
          Paint()
            ..color = const Color(0xFF4A2C16).withValues(alpha: .12)
            ..strokeWidth = .6 + rnd.nextDouble(),
        );
      }
      c.drawLine(
        Offset(x, y0),
        Offset(x + plank, y0),
        Paint()
          ..color = const Color(0x66301A0A)
          ..strokeWidth = 1,
      );
    }
    c.drawLine(
      Offset(x, 0),
      Offset(x, 256),
      Paint()
        ..color = const Color(0x88301A0A)
        ..strokeWidth = 1.2,
    );
  }
  return rec.endRecording().toImageSync(256, 256);
}();

/// Plaster, a metre square: soft blotches of a warm white.
ui.Image _wall() => _wallTile ??= () {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final rnd = math.Random(5);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 200, 200),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  for (var i = 0; i < 160; i++) {
    final o = Offset(rnd.nextDouble() * 200, rnd.nextDouble() * 200);
    final r = 4 + rnd.nextDouble() * 14;
    final p = Paint()
      ..color = (rnd.nextBool() ? Colors.black : Colors.white).withValues(
        alpha: .025 + rnd.nextDouble() * .03,
      )
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r / 2);
    // drawn again across the edges, so it tiles
    for (final d in const [Offset.zero, Offset(200, 0), Offset(-200, 0)]) {
      for (final e in const [Offset.zero, Offset(0, 200), Offset(0, -200)]) {
        c.drawCircle(o + d + e, r, p);
      }
    }
  }
  return rec.endRecording().toImageSync(200, 200);
}();

// ----------------------------------------------------------------- painter

class MyRoomPainter extends CustomPainter {
  final ValueNotifier<double> t;
  final Set<String> has;
  final bool studying, rain;
  final double hour, bottom, top;
  MyRoomPainter({
    required this.t,
    required this.has,
    required this.studying,
    required this.rain,
    required this.hour,
    this.bottom = 0,
    this.top = 70,
  }) : super(repaint: t);

  static double _h01(int a, int b) {
    final x = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  late _Cam _cam;
  late ShanSky sky;
  late double time, night;

  /// The lamp is on: while studying, and at night anyway (dimmer).
  double get lamp => studying ? 1 : (night > .45 ? .55 : 0);

  @override
  void paint(Canvas c, Size s) {
    time = t.value;
    sky = shanSky(hour);
    night = sky.night;
    final small = s.height < 300;
    final top0 = small ? 0.0 : top;
    final bot = small ? s.height : math.max(top0 + 220, s.height - bottom);
    final avail = bot - top0;
    // the camera: the back wall takes most of the width, and fits the height
    // sitting at the desk, looking at the window
    const z0 = 2.5, eye = 1.32;
    final f = math.min(1.02 * s.width * z0 / (2 * _rw), .92 * avail * z0 / _rh);
    final vy = top0 + avail * (small ? .44 : .47);
    _cam = _Cam(f, z0, eye, s.width / 2, vy);

    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF2A2018));
    _outside(c);
    _walls(c, s);
    if (has.contains('lights')) _lights(c, false);
    _curtains(c);
    _floorThings(c);
    _desk(c);
    _light(c, s);
    if (has.contains('lights')) _lights(c, true);
  }

  // ------------------------------------------------------------ the window

  Rect get _win =>
      Rect.fromPoints(_cam.p(-_winX, _winY1, 0), _cam.p(_winX, _winY0, 0));

  void _outside(Canvas c) {
    final w = _win;
    c.save();
    c.clipRect(w);
    final k = sky;
    final rainy = rain;
    final top = rainy
        ? Color.lerp(k.top, const Color(0xFF4A5566), .55)!
        : k.top;
    final mid = rainy ? Color.lerp(k.mid, const Color(0xFF6A7380), .6)! : k.mid;
    final low = rainy
        ? Color.lerp(k.low, const Color(0xFF7D8590), .55)!
        : k.low;
    c.drawRect(
      w,
      Paint()
        ..shader = ui.Gradient.linear(
          w.topCenter,
          w.bottomCenter,
          [top, mid, low],
          [0, .55, 1],
        ),
    );
    final h = hour % 24;
    if (!rainy) {
      if (night > .5) {
        // stars and the moon
        for (var i = 0; i < 40; i++) {
          final o = Offset(
            w.left + _h01(i, 1) * w.width,
            w.top + _h01(i, 2) * w.height * .6,
          );
          final tw = .5 + .5 * math.sin(time * (1 + _h01(i, 3) * 2) + i);
          c.drawCircle(
            o,
            .6 + _h01(i, 4) * .9,
            Paint()..color = Colors.white.withValues(alpha: night * .8 * tw),
          );
        }
        final m = Offset(w.left + w.width * .78, w.top + w.height * .2);
        c.drawCircle(
          m,
          w.width * .09,
          Paint()
            ..shader = ui.Gradient.radial(m, w.width * .09, [
              const Color(0x44FFF4D6),
              const Color(0x00FFF4D6),
            ]),
        );
        c.drawCircle(
          m,
          w.width * .035,
          Paint()..color = const Color(0xFFFFF4D6),
        );
      } else {
        // the sun across the sky
        final day = ((h - 5.5) / 13.5).clamp(0.0, 1.0);
        final o = Offset(
          w.left + w.width * (.9 - day * .8),
          w.top + w.height * (.62 - math.sin(day * math.pi) * .45),
        );
        c.drawCircle(
          o,
          w.width * .16,
          Paint()
            ..shader = ui.Gradient.radial(o, w.width * .16, [
              const Color(0x88FFE9B0),
              const Color(0x00FFE9B0),
            ]),
        );
        c.drawCircle(
          o,
          w.width * .045,
          Paint()..color = const Color(0xFFFFF3D0),
        );
      }
    } else {
      // low clouds drifting
      for (var i = 0; i < 7; i++) {
        final y = w.top + w.height * (.08 + _h01(i, 5) * .35);
        final x =
            w.left +
            ((_h01(i, 6) * w.width * 1.4 + time * (4 + i)) % (w.width * 1.4)) -
            w.width * .2;
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: w.width * (.35 + _h01(i, 7) * .3),
            height: w.height * .1,
          ),
          Paint()
            ..color = Color.lerp(
              const Color(0xFF8A929E),
              const Color(0xFF2A3040),
              night,
            )!.withValues(alpha: .55)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
      }
    }
    _city(c, w);
    if (rainy) _rainOn(c, w);
    c.restore();
  }

  /// Baghdad across the river: three rows of buildings, the tower, palms,
  /// and at night the windows lit.
  void _city(Canvas c, Rect w) {
    final base = w.bottom;
    for (var row = 0; row < 3; row++) {
      final far = 1 - row / 3; // 1 far .. near
      final col = Color.lerp(
        Color.lerp(const Color(0xFF6C7380), const Color(0xFF1A1E2C), night)!,
        sky.low,
        far * .45,
      )!;
      final rnd = math.Random(20 + row);
      var x = w.left - 10;
      while (x < w.right + 10) {
        final bw = w.width * (.05 + rnd.nextDouble() * .08);
        final bh = w.height * (.12 + rnd.nextDouble() * .2) * (.6 + row * .25);
        final r = Rect.fromLTWH(x, base - bh - (2 - row) * 0, bw, bh);
        c.drawRect(r, Paint()..color = col);
        // lit windows at night (and a few blink)
        if (night > .3) {
          final lit = math.Random(row * 100 + x.round());
          for (var wy = r.top + 4; wy < r.bottom - 3; wy += 5 + row) {
            for (var wx = r.left + 3; wx < r.right - 3; wx += 5 + row) {
              if (lit.nextDouble() < .32) {
                final on = math.sin(time * .3 + wx * .7 + wy) > -.95;
                if (!on) continue;
                c.drawRect(
                  Rect.fromLTWH(wx, wy, 1.6 + row * .5, 1.8 + row * .5),
                  Paint()
                    ..color = const Color(0xFFFFD58A)
                        .withValues(alpha: night * (.5 + row * .2)),
                );
              }
            }
          }
        }
        x += bw + rnd.nextDouble() * 4;
      }
      if (row == 1) {
        // برج بغداد: a tall shaft with its round top
        final tx = w.left + w.width * .3;
        final th = w.height * .62;
        c.drawRect(
          Rect.fromLTWH(tx - 2.5, base - th, 5, th),
          Paint()..color = col,
        );
        c.drawOval(
          Rect.fromCenter(center: Offset(tx, base - th), width: 22, height: 9),
          Paint()..color = col,
        );
        c.drawRect(
          Rect.fromLTWH(tx - .8, base - th - 16, 1.6, 12),
          Paint()..color = col,
        );
        if (night > .3) {
          final blink = (math.sin(time * 2.4) > .2) ? 1.0 : .2;
          c.drawCircle(
            Offset(tx, base - th - 16),
            2,
            Paint()..color = const Color(0xFFFF4A3A).withValues(alpha: blink),
          );
        }
      }
      if (row == 2) {
        // palms in front
        for (var i = 0; i < 3; i++) {
          final px = w.left + w.width * (.12 + i * .37 + _h01(i, 9) * .08);
          final ph = w.height * (.2 + _h01(i, 8) * .08);
          final pc = Color.lerp(
            const Color(0xFF2E3A24),
            const Color(0xFF0C100C),
            night,
          )!;
          c.drawLine(
            Offset(px, base),
            Offset(px + 3, base - ph),
            Paint()
              ..color = pc
              ..strokeWidth = 2.4,
          );
          for (var l = 0; l < 7; l++) {
            final a = -math.pi / 2 + (l - 3) * .45 + math.sin(time * .8) * .04;
            final tip =
                Offset(px + 3, base - ph) +
                Offset(math.cos(a), math.sin(a) + .5) * ph * .3;
            c.drawLine(
              Offset(px + 3, base - ph),
              tip,
              Paint()
                ..color = pc
                ..strokeWidth = 2
                ..strokeCap = StrokeCap.round,
            );
          }
        }
      }
    }
  }

  /// Rain on the glass: the falling rain behind, drops that sit and drops
  /// that run down.
  void _rainOn(Canvas c, Rect w) {
    // the fog of the rain over the city
    c.drawRect(
      w,
      Paint()..color = const Color(0xFF9AA4B0).withValues(alpha: .16),
    );
    final fall = Paint()
      ..color = Colors.white.withValues(alpha: .22)
      ..strokeWidth = .8;
    for (var i = 0; i < 70; i++) {
      final sp = 160 + _h01(i, 11) * 120;
      final x = w.left + _h01(i, 12) * w.width;
      final y =
          w.top + ((time * sp + _h01(i, 13) * 900) % (w.height + 30)) - 20;
      c.drawLine(Offset(x, y), Offset(x - 2, y + 12), fall);
    }
    // drops on the glass
    for (var i = 0; i < 46; i++) {
      final r = .9 + _h01(i, 14) * 2.2;
      final runs = i % 6 == 0;
      final x = w.left + _h01(i, 15) * w.width;
      var y = w.top + _h01(i, 16) * w.height;
      if (runs) {
        final sp = 10 + _h01(i, 17) * 16;
        y = w.top + ((y - w.top + time * sp) % w.height);
        c.drawLine(
          Offset(x, y - 18),
          Offset(x, y),
          Paint()
            ..color = Colors.white.withValues(alpha: .12)
            ..strokeWidth = r * .8,
        );
      }
      final o = Offset(x, y);
      c.drawCircle(
        o,
        r,
        Paint()..color = const Color(0xFF203040).withValues(alpha: .28),
      );
      c.drawCircle(
        o + Offset(-r * .3, -r * .35),
        r * .4,
        Paint()..color = Colors.white.withValues(alpha: .55),
      );
    }
  }

  // ------------------------------------------------------------- the walls

  Color _lit(Color base, [double shade = 0]) =>
      Color.lerp(base, Colors.black, shade)!;

  void _walls(Canvas c, Size s) {
    final wallCol = const Color(0xFFE4D3B8);
    final wallPaint = Paint()
      ..shader = ImageShader(
        _wall(),
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.diagonal3Values(.5, .5, 1).storage,
      );

    // the back wall, with the window cut out
    c.save();
    c.transform(_cam.plane([-_rw, 0, 0], [1, 0, 0], [0, 1, 0]));
    final back = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(const Rect.fromLTWH(0, 0, _rw * 200, _rh * 100))
      ..addRect(
        Rect.fromLTRB(
          (_rw - _winX) * 100,
          _winY0 * 100,
          (_rw + _winX) * 100,
          _winY1 * 100,
        ),
      );
    c.drawPath(back, Paint()..color = wallCol);
    c.drawPath(
      back,
      wallPaint
        ..colorFilter = const ColorFilter.mode(
          Color(0xFFE4D3B8),
          BlendMode.modulate,
        ),
    );
    // the skirting
    c.drawRect(
      const Rect.fromLTWH(0, 0, _rw * 200, 10),
      Paint()..color = const Color(0xFF6B4A30),
    );
    // the window frame, its sill and the cross of its panes
    final frame = Paint()..color = const Color(0xFF5A3A22);
    final wl = (_rw - _winX) * 100, wr = (_rw + _winX) * 100;
    const wb = _winY0 * 100, wt = _winY1 * 100;
    final f = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTRB(wl - 7, wb - 4, wr + 7, wt + 7))
      ..addRect(Rect.fromLTRB(wl, wb, wr, wt));
    c.drawPath(f, frame);
    c.drawRect(
      Rect.fromLTRB((wl + wr) / 2 - 2.5, wb, (wl + wr) / 2 + 2.5, wt),
      frame,
    );
    c.drawRect(
      Rect.fromLTRB(wl, wb + (wt - wb) * .62 - 2, wr, wb + (wt - wb) * .62 + 2),
      frame,
    );
    // the glass shines a little
    c.drawPath(
      Path()
        ..moveTo(wl + 10, wt - 4)
        ..lineTo(wl + 40, wt - 4)
        ..lineTo(wl + 4, wb + 40)
        ..lineTo(wl + 4, wb + 70)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: .05),
    );
    c.restore();

    // the sill, coming out of the wall
    c.save();
    c.transform(_cam.plane([-_winX - .1, _winY0, 0], [1, 0, 0], [0, 0, 1]));
    c.drawRect(
      Rect.fromLTWH(0, 0, (_winX + .1) * 200, 12),
      Paint()..color = const Color(0xFF7A5232),
    );
    c.restore();
    c.save();
    c.transform(_cam.plane([-_winX - .1, _winY0, .12], [1, 0, 0], [0, -1, 0]));
    c.drawRect(
      Rect.fromLTWH(0, 0, (_winX + .1) * 200, 4),
      Paint()..color = const Color(0xFF4A2E1A),
    );
    c.restore();

    // the side walls, in shade (the left one darker)
    for (final side in const [-1, 1]) {
      c.save();
      c.transform(_cam.plane([side * _rw, 0, 0], [0, 0, 1], [0, 1, 0]));
      const deep = 400.0; // 4 m toward me
      final r = const Rect.fromLTWH(0, 0, deep, _rh * 100);
      c.drawRect(r, Paint()..color = _lit(wallCol, side < 0 ? .16 : .1));
      c.drawRect(
        r,
        Paint()
          ..shader = ImageShader(
            _wall(),
            TileMode.repeated,
            TileMode.repeated,
            Matrix4.diagonal3Values(.5, .5, 1).storage,
          )
          ..colorFilter = ColorFilter.mode(
            _lit(wallCol, side < 0 ? .16 : .1),
            BlendMode.modulate,
          ),
      );
      c.drawRect(
        const Rect.fromLTWH(0, 0, deep, 10),
        Paint()..color = const Color(0xFF5A3C26),
      );
      c.restore();
    }

    // the ceiling
    c.save();
    c.transform(_cam.plane([-_rw, _rh, 0], [1, 0, 0], [0, 0, 1]));
    c.drawRect(
      const Rect.fromLTWH(0, 0, _rw * 200, 400),
      Paint()..color = const Color(0xFFEDE3D2),
    );
    c.drawRect(
      const Rect.fromLTWH(0, 0, _rw * 200, 6),
      Paint()..color = const Color(0xFFD9C8AC),
    );
    c.restore();

    // the floor
    c.save();
    c.transform(_cam.plane([-_rw, 0, 0], [1, 0, 0], [0, 0, 1]));
    c.drawRect(
      const Rect.fromLTWH(0, 0, _rw * 200, 400),
      Paint()
        ..shader = ImageShader(
          _floor(),
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.diagonal3Values(.5, .5, 1).storage,
        ),
    );
    // the floor is darker in the corners and under the desk
    c.drawRect(
      const Rect.fromLTWH(0, 0, _rw * 200, 120),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 120), [
          const Color(0x55000000),
          const Color(0x00000000),
        ]),
    );
    if (has.contains('rug')) _rug(c);
    c.restore();
  }

  /// An Iraqi rug: a deep red field, a dark blue border, a medallion and
  /// fringes; it lies on the floor (drawn in the floor's own plane).
  void _rug(Canvas c) {
    const x0 = (_rw - .95) * 100, z0 = 105.0, w = 190.0, d = 210.0;
    final r = Rect.fromLTWH(x0, z0, w, d);
    // fringes
    for (var i = 0; i < 30; i++) {
      final x = x0 + 4 + i * (w - 8) / 29;
      for (final (a, b) in [(z0, z0 - 6), (z0 + d, z0 + d + 6)]) {
        c.drawLine(
          Offset(x, a),
          Offset(x, b),
          Paint()
            ..color = const Color(0xFFE8DCC2)
            ..strokeWidth = 1,
        );
      }
    }
    c.drawRect(r, Paint()..color = const Color(0xFF1E2A4A));
    final field = r.deflate(12);
    c.drawRect(field, Paint()..color = const Color(0xFF8E1F22));
    // the border's little diamonds
    final b = Paint()..color = const Color(0xFFD9A24A);
    for (var i = 0; i < 14; i++) {
      for (final y in [z0 + 6, z0 + d - 6]) {
        final cx = x0 + 10 + i * (w - 20) / 13;
        c.drawPath(
          Path()
            ..moveTo(cx, y - 3.5)
            ..lineTo(cx + 3.5, y)
            ..lineTo(cx, y + 3.5)
            ..lineTo(cx - 3.5, y)
            ..close(),
          b,
        );
      }
    }
    // the medallion and the corners
    final m = field.center;
    for (final (rr, col) in [
      (52.0, const Color(0xFF1E2A4A)),
      (40.0, const Color(0xFFD9A24A)),
      (30.0, const Color(0xFF8E1F22)),
      (16.0, const Color(0xFFE8DCC2)),
      (8.0, const Color(0xFF1E2A4A)),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(m.dx, m.dy - rr * 1.3)
          ..lineTo(m.dx + rr, m.dy)
          ..lineTo(m.dx, m.dy + rr * 1.3)
          ..lineTo(m.dx - rr, m.dy)
          ..close(),
        Paint()..color = col,
      );
    }
    for (final cx in [field.left, field.right]) {
      for (final cy in [field.top, field.bottom]) {
        c.drawCircle(
          Offset(cx, cy),
          22,
          Paint()..color = const Color(0xFF1E2A4A),
        );
        c.drawCircle(
          Offset(cx, cy),
          12,
          Paint()..color = const Color(0xFFD9A24A),
        );
      }
    }
    c.drawRect(
      field,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFD9A24A),
    );
  }

  void _curtains(Canvas c) {
    for (final side in const [-1, 1]) {
      c.save();
      final x0 = side < 0 ? -_winX - .26 : _winX + .02;
      c.transform(_cam.plane([x0, .9, .06], [1, 0, 0], [0, 1, 0]));
      const w = 24.0, h = 150.0;
      // folds: light and shade across the cloth, swaying a little
      final sway = math.sin(time * .6 + side) * 1.2;
      final p = Path()
        ..moveTo(0, h)
        ..lineTo(w, h)
        ..quadraticBezierTo(w + sway, h * .5, w + sway * 2, 0)
        ..lineTo(sway * 2, 0)
        ..quadraticBezierTo(sway, h * .5, 0, h)
        ..close();
      c.drawPath(
        p,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(w, 0),
            [
              const Color(0xFF6E2A2A),
              const Color(0xFF9A4038),
              const Color(0xFF6E2A2A),
              const Color(0xFFA44A40),
              const Color(0xFF6E2A2A),
            ],
            [0, .25, .5, .75, 1],
          ),
      );
      c.drawRect(
        const Rect.fromLTWH(-4, h - 2, w + 8, 4),
        Paint()..color = const Color(0xFF3A2414),
      );
      c.restore();
    }
    // the rod
    final a = _cam.p(-_winX - .4, 2.44, .06), b = _cam.p(_winX + .4, 2.44, .06);
    c.drawLine(
      a,
      b,
      Paint()
        ..color = const Color(0xFF3A2414)
        ..strokeWidth = math.max(2, _cam.k(.06) * .025),
    );
  }

  // ----------------------------------------------------- things on the floor

  void _floorThings(Canvas c) {
    if (has.contains('shelf')) _shelf(c);
    if (has.contains('frame')) _frame(c);
    if (has.contains('tree')) _tree(c, 1.08, .5);
  }

  /// A box from ([x0], [y0], [z0]) to ([x1], [y1], [z1]): the faces the
  /// camera sees, lit from above and the front.
  void _box(
    Canvas c,
    double x0,
    double x1,
    double y0,
    double y1,
    double z0,
    double z1,
    Color col,
  ) {
    void face(
      List<double> o,
      List<double> u,
      List<double> v,
      double w,
      double h,
      double shade,
    ) {
      c.save();
      c.transform(_cam.plane(o, u, v));
      c.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = Color.lerp(col, Colors.black, shade)!,
      );
      c.restore();
    }

    final eye = _cam.eye;
    if (y1 < eye) {
      face(
        [x0, y1, z0],
        [1, 0, 0],
        [0, 0, 1],
        (x1 - x0) * 100,
        (z1 - z0) * 100,
        -.0,
      );
    } else if (y0 > eye) {
      face(
        [x0, y0, z0],
        [1, 0, 0],
        [0, 0, 1],
        (x1 - x0) * 100,
        (z1 - z0) * 100,
        .3,
      );
    }
    if (x1 < 0) {
      face(
        [x1, y0, z0],
        [0, 0, 1],
        [0, 1, 0],
        (z1 - z0) * 100,
        (y1 - y0) * 100,
        .22,
      );
    } else if (x0 > 0) {
      face(
        [x0, y0, z0],
        [0, 0, 1],
        [0, 1, 0],
        (z1 - z0) * 100,
        (y1 - y0) * 100,
        .22,
      );
    }
    face(
      [x0, y0, z1],
      [1, 0, 0],
      [0, 1, 0],
      (x1 - x0) * 100,
      (y1 - y0) * 100,
      .12,
    );
  }

  /// A shelf on the wall beside the window, its books' spines toward me.
  void _shelf(Canvas c) {
    const x0 = -1.38, x1 = -.9, d = .2;
    const wood = Color(0xFF7A5232);
    for (final y in const [1.22, 1.6, 1.98]) {
      _box(c, x0, x1, y - .025, y, 0, d, wood);
      if (y > 1.9) continue;
      // the books on it
      c.save();
      c.transform(_cam.plane([x0, y, d - .03], [1, 0, 0], [0, 1, 0]));
      final rnd = math.Random((y * 100).round());
      var x = 2.0;
      const cols = [
        Color(0xFF7A2E2A),
        Color(0xFF2E4A6A),
        Color(0xFF3E5A34),
        Color(0xFFB08A3A),
        Color(0xFF4A3A5A),
        Color(0xFF8A5A2A),
        Color(0xFF2A2A2A),
      ];
      while (x < (x1 - x0) * 100 - 5) {
        final bw = 2.5 + rnd.nextDouble() * 3;
        final bh = 20 + rnd.nextDouble() * 9;
        final col = cols[rnd.nextInt(cols.length)];
        if (rnd.nextDouble() < .1 && x > 10) {
          // one leaning on the others
          c.save();
          c.translate(x + bh * .26, 0);
          c.rotate(.26);
          c.drawRect(Rect.fromLTWH(-bw, 0, bw, bh), Paint()..color = col);
          c.restore();
          x += bh * .3 + 2;
          continue;
        }
        c.drawRect(Rect.fromLTWH(x, 0, bw, bh), Paint()..color = col);
        c.drawRect(
          Rect.fromLTWH(x, bh * .72, bw, 1.4),
          Paint()..color = const Color(0x99E8C878),
        );
        c.drawRect(
          Rect.fromLTWH(x + bw * .7, 0, bw * .3, bh),
          Paint()..color = const Color(0x33000000),
        );
        x += bw + .25;
      }
      c.restore();
    }
    if (has.contains('radio')) {
      _radio(c, _cam.p(-1.14, 1.98, .1), _cam.k(.1));
    }
  }

  /// An old wooden radio, its dial glowing.
  void _radio(Canvas c, Offset base, double k) {
    final w = .34 * k, h = .2 * k;
    final r = Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h);
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(h * .25)),
      Paint()
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
          const Color(0xFF8A5A30),
          const Color(0xFF5A3418),
        ]),
    );
    final grill = Rect.fromLTWH(
      r.left + w * .08,
      r.top + h * .2,
      w * .48,
      h * .62,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(grill, Radius.circular(h * .1)),
      Paint()..color = const Color(0xFFD8C49A),
    );
    for (var i = 1; i < 6; i++) {
      final y = grill.top + grill.height * i / 6;
      c.drawLine(
        Offset(grill.left + 2, y),
        Offset(grill.right - 2, y),
        Paint()
          ..color = const Color(0xFF8A6A40)
          ..strokeWidth = .8,
      );
    }
    final dial = Offset(r.left + w * .78, r.top + h * .45);
    c.drawCircle(dial, h * .22, Paint()..color = const Color(0xFFF2D38A));
    c.drawCircle(
      dial,
      h * .5,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(dial, h * .5, [
          const Color(0x55FFC060),
          const Color(0x00FFC060),
        ]),
    );
    c.drawLine(
      dial,
      dial + Offset.fromDirection(-2.2 + math.sin(time * .2) * .1, h * .18),
      Paint()
        ..color = const Color(0xFF7A2A1A)
        ..strokeWidth = 1,
    );
  }

  /// A framed painting of Baghdad on the right wall: the river at sunset,
  /// a dome and a minaret.
  void _frame(Canvas c) {
    c.save();
    c.transform(_cam.plane([.84, 1.9, .01], [1, 0, 0], [0, -1, 0]));
    c.scale(.62);
    const w = 80.0, h = 56.0;
    c.drawRect(
      const Rect.fromLTWH(-5, -5, w + 10, h + 10),
      Paint()..color = const Color(0xFF4A2E18),
    );
    c.drawRect(
      const Rect.fromLTWH(-2, -2, w + 4, h + 4),
      Paint()..color = const Color(0xFFC9A04A),
    );
    const r = Rect.fromLTWH(0, 0, w, h);
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topCenter,
          r.bottomCenter,
          [
            const Color(0xFF3B4C80),
            const Color(0xFFE88A5A),
            const Color(0xFFF6C47A),
          ],
          [0, .55, .7],
        ),
    );
    c.drawCircle(
      const Offset(54, 34),
      7,
      Paint()..color = const Color(0xFFFFE8B0),
    );
    // the river
    c.drawRect(
      const Rect.fromLTWH(0, 40, w, 16),
      Paint()..color = const Color(0xFF3A5A70),
    );
    c.drawLine(
      const Offset(46, 44),
      const Offset(62, 44),
      Paint()
        ..color = const Color(0xFFF6C47A)
        ..strokeWidth = 1.2,
    );
    // the dome and the minaret
    final dark = Paint()..color = const Color(0xFF2A1E2A);
    c.drawRect(const Rect.fromLTWH(10, 30, 30, 10), dark);
    c.drawArc(
      const Rect.fromLTWH(15, 20, 20, 20),
      math.pi,
      math.pi,
      true,
      dark,
    );
    c.drawRect(const Rect.fromLTWH(44, 12, 3, 28), dark);
    c.drawRect(const Rect.fromLTWH(42.5, 18, 6, 2), dark);
    c.drawLine(
      const Offset(66, 40),
      const Offset(68, 22),
      dark
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + (i - 2) * .5;
      c.drawLine(
        const Offset(68, 22),
        Offset(68 + math.cos(a) * 7, 22 + math.sin(a) * 4 + 3),
        dark,
      );
    }
    c.restore();
  }

  /// A tall plant in a pot, in the corner.
  void _tree(Canvas c, double x, double z) {
    final k = _cam.k(z);
    final base = _cam.p(x, 0, z);
    final pot = Rect.fromCenter(
      center: base + Offset(0, -.18 * k),
      width: .36 * k,
      height: .36 * k,
    );
    // leaves first, the pot over their stems
    final sway = math.sin(time * .5) * .02;
    for (var i = 0; i < 9; i++) {
      final a = -math.pi / 2 + (i - 4) * .3 + sway;
      final len = k * (.75 + _h01(i, 30) * .55);
      final from = base + Offset(0, -.32 * k);
      final tip = from + Offset(math.cos(a) * len * .6, math.sin(a) * len);
      c.drawLine(
        from,
        tip,
        Paint()
          ..color = const Color(0xFF3A5A28)
          ..strokeWidth = k * .012,
      );
      c.save();
      c.translate(tip.dx, tip.dy);
      c.rotate(a + math.pi / 2);
      final leaf = Rect.fromCenter(
        center: Offset(0, len * .12),
        width: len * .2,
        height: len * .36,
      );
      c.drawOval(
        leaf,
        Paint()
          ..shader = ui.Gradient.linear(
            leaf.centerLeft,
            leaf.centerRight,
            [
              const Color(0xFF2F5A26),
              const Color(0xFF5E8E3A),
              const Color(0xFF2F5A26),
            ],
            [0, .5, 1],
          ),
      );
      c.drawLine(
        leaf.topCenter,
        leaf.bottomCenter,
        Paint()
          ..color = const Color(0x553A2A10)
          ..strokeWidth = 1,
      );
      c.restore();
    }
    c.drawPath(
      Path()
        ..moveTo(pot.left, pot.top)
        ..lineTo(pot.right, pot.top)
        ..lineTo(pot.right - pot.width * .12, pot.bottom)
        ..lineTo(pot.left + pot.width * .12, pot.bottom)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          pot.centerLeft,
          pot.centerRight,
          [
            const Color(0xFF8A4A2A),
            const Color(0xFFC0703F),
            const Color(0xFF7A3E22),
          ],
          [0, .45, 1],
        ),
    );
    c.drawRect(
      Rect.fromLTWH(pot.left - 2, pot.top - 4, pot.width + 4, 6),
      Paint()..color = const Color(0xFFA0582F),
    );
  }

  /// A telescope on its three legs, looking out of the window.
  void _scope(Canvas c, double x, double z) {
    final k = _cam.k(z);
    final head = _cam.p(x, _winY0 + .26, z);
    final leg = Paint()
      ..color = const Color(0xFF3A3A3A)
      ..strokeWidth = k * .008
      ..strokeCap = StrokeCap.round;
    for (final dx in const [-.08, 0.0, .07]) {
      c.drawLine(head, _cam.p(x + dx, _winY0, z + (dx == 0 ? .05 : -.02)), leg);
    }
    c.save();
    c.translate(head.dx, head.dy);
    c.rotate(-.5);
    final tube = Rect.fromLTWH(-.1 * k, -.03 * k, .38 * k, .06 * k);
    c.drawRRect(
      RRect.fromRectAndRadius(tube, Radius.circular(.02 * k)),
      Paint()
        ..shader = ui.Gradient.linear(tube.topCenter, tube.bottomCenter, [
          const Color(0xFFE8E2D6),
          const Color(0xFF9A948A),
        ]),
    );
    c.drawRect(
      Rect.fromLTWH(
        tube.right - .08 * k,
        tube.top - .01 * k,
        .09 * k,
        tube.height + .02 * k,
      ),
      Paint()..color = const Color(0xFF2A2A2A),
    );
    c.drawRect(
      Rect.fromLTWH(tube.left + .05 * k, tube.top, .05 * k, tube.height),
      Paint()..color = const Color(0xFFC9A04A),
    );
    c.restore();
  }

  // -------------------------------------------------------------- the desk

  Offset get _lampAt => _cam.p(-.42, _deskY + .5, .38);

  void _desk(Canvas c) {
    final top = const Color(0xFF7A4E2C);
    // the legs (the far ones first)
    final legP = Paint()..color = const Color(0xFF4A2E18);
    for (final (x, z) in const [
      (-_deskX + .04, _deskZ0 + .04),
      (_deskX - .04, _deskZ0 + .04),
      (-_deskX + .04, _deskZ1 - .04),
      (_deskX - .04, _deskZ1 - .04),
    ]) {
      final a = _cam.p(x - .025, _deskY, z), b = _cam.p(x + .025, 0, z);
      c.drawRect(Rect.fromPoints(a, b), legP);
    }
    // a drawer box under the top, on the right
    c.save();
    c.transform(
      _cam.plane([.35, _deskY, _deskZ1 - .02], [1, 0, 0], [0, -1, 0]),
    );
    c.drawRect(
      Rect.fromLTWH(0, 0, (_deskX - .35) * 100, 18),
      Paint()..color = Color.lerp(top, Colors.black, .2)!,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((_deskX - .35) * 50 - 8, 7, 16, 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFC9A04A),
    );
    c.restore();
    // the top: its surface, then its front edge
    c.save();
    c.transform(_cam.plane([-_deskX, _deskY, _deskZ0], [1, 0, 0], [0, 0, 1]));
    final surf = Rect.fromLTWH(0, 0, _deskX * 200, (_deskZ1 - _deskZ0) * 100);
    c.drawRect(
      surf,
      Paint()
        ..shader = ImageShader(
          _floor(),
          TileMode.repeated,
          TileMode.repeated,
          (Matrix4.rotationZ(math.pi / 2)..scaleByDouble(.6, .6, 1, 1)).storage,
        )
        ..colorFilter = const ColorFilter.mode(
          Color(0xFFE8C8A0),
          BlendMode.modulate,
        ),
    );
    _openBook(c);
    c.restore();
    c.save();
    c.transform(_cam.plane([-_deskX, _deskY, _deskZ1], [1, 0, 0], [0, -1, 0]));
    c.drawRect(
      Rect.fromLTWH(0, 0, _deskX * 200, 4),
      Paint()..color = Color.lerp(top, Colors.black, .35)!,
    );
    c.restore();

    // on the desk, far to near
    _books(c, _cam.p(-.12, _deskY, .2), _cam.k(.2));
    _pencils(c, _cam.p(.16, _deskY, .16), _cam.k(.16));
    if (has.contains('scope')) _scope(c, .1, .08);
    if (has.contains('globe')) {
      _globe(c, _cam.p(.4, _winY0, .07), _cam.k(.07));
    }
    if (has.contains('plant')) _plant(c, _cam.p(-.7, _deskY, .22), _cam.k(.22));
    _lamp(c, _cam.p(-.47, _deskY, .36), _cam.k(.36));
    if (has.contains('tea')) _tea(c, _cam.p(.3, _deskY, .6), _cam.k(.6) * 1.15);
    if (has.contains('cat')) {
      _cat(c, _cam.p(.56, _deskY, .42), _cam.k(.42) * 1.2);
    }
  }

  /// An open notebook lying on the desk, its pages lined and half written.
  void _openBook(Canvas c) {
    // the desk's own plane: x across from its left edge, y toward me (cm)
    const x0 = 62.0, y0 = 36.0, w = 52.0, h = 30.0;
    c.save();
    c.translate(x0 + w / 2, y0 + h / 2);
    c.rotate(-.06);
    c.translate(-w / 2, -h / 2);
    c.drawRect(
      const Rect.fromLTWH(1, 2, w, h),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    for (final (l, shade) in [(0.0, .06), (w / 2, 0.0)]) {
      c.drawRect(
        Rect.fromLTWH(l, 0, w / 2, h),
        Paint()
          ..color = Color.lerp(const Color(0xFFF7F1E2), Colors.black, shade)!,
      );
      for (var i = 1; i < 9; i++) {
        final y = i * h / 9.5;
        c.drawLine(
          Offset(l + 2, y),
          Offset(l + w / 2 - 2, y),
          Paint()
            ..color = const Color(0x334A6AAA)
            ..strokeWidth = .25,
        );
        // the writing on the left page and half the right
        if (l == 0 || i < 5) {
          final len = (w / 2 - 6) * (.5 + _h01(i, l.round()) * .5);
          c.drawLine(
            Offset(l + w / 2 - 3, y - .6),
            Offset(l + w / 2 - 3 - len, y - .6),
            Paint()
              ..color = const Color(0xAA2A3A6A)
              ..strokeWidth = .45,
          );
        }
      }
    }
    c.drawLine(
      const Offset(w / 2, 0),
      const Offset(w / 2, h),
      Paint()
        ..color = const Color(0x33000000)
        ..strokeWidth = .8,
    );
    // a pen on it
    c.drawLine(
      const Offset(w * .7, h * .8),
      const Offset(w * .95, h * .45),
      Paint()
        ..color = const Color(0xFF1E3A6A)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
    c.restore();
  }

  /// A stack of three books.
  void _books(Canvas c, Offset base, double k) {
    var y = base.dy;
    const books = [
      (.30, .045, Color(0xFF2E4A6A)),
      (.26, .04, Color(0xFF8A2E2A)),
      (.24, .035, Color(0xFF3E5A34)),
    ];
    var i = 0;
    for (final (w, h, col) in books) {
      final dx = (i - 1) * .012 * k;
      final r = Rect.fromLTWH(
        base.dx - w * k / 2 + dx,
        y - h * k,
        w * k,
        h * k,
      );
      c.drawRect(r, Paint()..color = col);
      c.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, r.height * .25),
        Paint()..color = const Color(0xFFF2EAD8),
      );
      c.drawRect(
        Rect.fromLTWH(
          r.right - r.width * .2,
          r.top + r.height * .35,
          r.width * .12,
          r.height * .3,
        ),
        Paint()..color = const Color(0xFFD9B060),
      );
      y -= h * k;
      i++;
    }
  }

  void _pencils(Canvas c, Offset base, double k) {
    final r = Rect.fromLTWH(
      base.dx - .035 * k,
      base.dy - .1 * k,
      .07 * k,
      .1 * k,
    );
    for (var i = 0; i < 3; i++) {
      final a = -math.pi / 2 + (i - 1) * .22;
      final from = Offset(r.center.dx + (i - 1) * .015 * k, r.top + .02 * k);
      c.drawLine(
        from,
        from + Offset(math.cos(a), math.sin(a)) * .09 * k,
        Paint()
          ..color = [
            const Color(0xFFE0B030),
            const Color(0xFF2A5AA0),
            const Color(0xFFB03A2A),
          ][i]
          ..strokeWidth = math.max(1, .008 * k),
      );
    }
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(.01 * k)),
      Paint()..color = const Color(0xFF3A4A5A),
    );
  }

  /// The desk lamp: a round base, two arms, a cloth shade; its bulb glows
  /// when it is on.
  void _lamp(Canvas c, Offset base, double k) {
    final metal = Paint()
      ..color = const Color(0xFF2E3238)
      ..strokeWidth = math.max(1.5, .018 * k)
      ..strokeCap = StrokeCap.round;
    c.drawOval(
      Rect.fromCenter(center: base, width: .2 * k, height: .05 * k),
      Paint()..color = const Color(0xFF1E2226),
    );
    final elbow = base + Offset(-.06 * k, -.3 * k);
    final head = base + Offset(.12 * k, -.48 * k);
    c.drawLine(base + Offset(0, -.02 * k), elbow, metal);
    c.drawLine(elbow, head, metal);
    c.drawCircle(elbow, .015 * k, Paint()..color = const Color(0xFF555A60));
    // the shade, tipped toward the book
    c.save();
    c.translate(head.dx, head.dy);
    c.rotate(.5);
    final w0 = .08 * k, w1 = .22 * k, h = .14 * k;
    final shade = Path()
      ..moveTo(-w0 / 2, 0)
      ..lineTo(w0 / 2, 0)
      ..lineTo(w1 / 2, h)
      ..lineTo(-w1 / 2, h)
      ..close();
    c.drawPath(
      shade,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-w1 / 2, 0),
          Offset(w1 / 2, 0),
          lamp > 0
              ? [
                  const Color(0xFFD9B87A),
                  const Color(0xFFFFE6B0),
                  const Color(0xFFC8A060),
                ]
              : [
                  const Color(0xFF9A8A6A),
                  const Color(0xFFC8B898),
                  const Color(0xFF8A7A5A),
                ],
          [0, .45, 1],
        ),
    );
    c.drawOval(
      Rect.fromCenter(center: Offset(0, h), width: w1, height: .035 * k),
      Paint()
        ..color = lamp > 0
            ? Color.lerp(
                const Color(0xFF6A5A40),
                const Color(0xFFFFF4D0),
                lamp,
              )!
            : const Color(0xFF3A3226),
    );
    c.restore();
  }

  /// استكان چاي on its saucer: the narrow-waisted glass, red-amber tea and a
  /// thread of steam.
  void _tea(Canvas c, Offset base, double k) {
    final w = .075 * k, h = .1 * k;
    c.drawOval(
      Rect.fromCenter(center: base, width: .16 * k, height: .035 * k),
      Paint()..color = const Color(0xFFEDE6DA),
    );
    c.drawOval(
      Rect.fromCenter(center: base, width: .16 * k, height: .035 * k),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF3A6AA0),
    );
    final b = base + Offset(0, -.008 * k);
    Path glass(double inset) => Path()
      ..moveTo(b.dx - w * .38 + inset, b.dy)
      ..cubicTo(
        b.dx - w * .55 + inset,
        b.dy - h * .3,
        b.dx - w * .22 + inset,
        b.dy - h * .55,
        b.dx - w * .5 + inset,
        b.dy - h,
      )
      ..lineTo(b.dx + w * .5 - inset, b.dy - h)
      ..cubicTo(
        b.dx + w * .22 - inset,
        b.dy - h * .55,
        b.dx + w * .55 - inset,
        b.dy - h * .3,
        b.dx + w * .38 - inset,
        b.dy,
      )
      ..close();
    // the tea, up to near the rim
    c.save();
    c.clipPath(glass(1));
    c.drawRect(
      Rect.fromLTRB(b.dx - w, b.dy - h * .82, b.dx + w, b.dy),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(b.dx - w / 2, 0),
          Offset(b.dx + w / 2, 0),
          [
            const Color(0xFF6A1A0A),
            const Color(0xFFC0501E),
            const Color(0xFF7A220C),
          ],
          [0, .45, 1],
        ),
    );
    c.restore();
    c.drawPath(glass(0), Paint()..color = Colors.white.withValues(alpha: .18));
    c.drawPath(
      glass(0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = Colors.white.withValues(alpha: .6),
    );
    c.drawLine(
      Offset(b.dx - w * .5, b.dy - h),
      Offset(b.dx + w * .5, b.dy - h),
      Paint()
        ..color = const Color(0xFFD9B060)
        ..strokeWidth = 1.4,
    );
    // the spoon
    c.drawLine(
      Offset(b.dx + w * .62, b.dy + .006 * k),
      Offset(b.dx + w * 1.3, b.dy + .012 * k),
      Paint()
        ..color = const Color(0xFFB8B8B8)
        ..strokeWidth = 1.2,
    );
    // steam
    for (var i = 0; i < 3; i++) {
      final ph = (time * .35 + i / 3) % 1;
      final y0 = b.dy - h - ph * .16 * k;
      final p = Path()..moveTo(b.dx + (i - 1) * w * .2, b.dy - h - .01 * k);
      for (var s = 1; s <= 6; s++) {
        final y = b.dy - h - s * .03 * k;
        if (y < y0 - .05 * k) break;
        p.lineTo(
          b.dx +
              (i - 1) * w * .2 +
              math.sin(time * 1.4 + s * .9 + i) * .015 * k,
          y,
        );
      }
      c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, .006 * k)
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .28 * (1 - ph)),
      );
    }
  }

  /// A small plant in a clay pot, its heart-shaped leaves hanging over.
  void _plant(Canvas c, Offset base, double k) {
    final pot = Rect.fromLTWH(
      base.dx - .06 * k,
      base.dy - .1 * k,
      .12 * k,
      .1 * k,
    );
    final sway = math.sin(time * .7) * .03;
    for (var i = 0; i < 11; i++) {
      final a = -math.pi / 2 + (i - 5) * .32 + sway;
      final len = (.09 + _h01(i, 40) * .1) * k;
      final from = Offset(pot.center.dx, pot.top);
      final tip =
          from +
          Offset(
            math.cos(a) * len,
            math.sin(a) * len * .8 + (i % 3 == 0 ? len * .6 : 0),
          );
      c.drawLine(
        from,
        tip,
        Paint()
          ..color = const Color(0xFF4A6A2A)
          ..strokeWidth = 1,
      );
      final l = .035 * k * (.8 + _h01(i, 41) * .4);
      c.save();
      c.translate(tip.dx, tip.dy);
      c.rotate(a + math.pi / 2);
      c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(-l * .9, -l * .3, -l * .5, -l * 1.1, 0, -l * .7)
          ..cubicTo(l * .5, -l * 1.1, l * .9, -l * .3, 0, 0),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF3E7A2E),
            const Color(0xFF8AB04A),
            _h01(i, 42),
          )!,
      );
      c.restore();
    }
    c.drawPath(
      Path()
        ..moveTo(pot.left, pot.top)
        ..lineTo(pot.right, pot.top)
        ..lineTo(pot.right - pot.width * .14, pot.bottom)
        ..lineTo(pot.left + pot.width * .14, pot.bottom)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          pot.centerLeft,
          pot.centerRight,
          [
            const Color(0xFF8A4A2A),
            const Color(0xFFC8784A),
            const Color(0xFF7A3E22),
          ],
          [0, .45, 1],
        ),
    );
  }

  /// A globe on its stand, turning slowly.
  void _globe(Canvas c, Offset base, double k) {
    final r = .09 * k;
    final o = base + Offset(0, -.16 * k);
    c.drawLine(
      base,
      o,
      Paint()
        ..color = const Color(0xFF3A2A1A)
        ..strokeWidth = math.max(1.5, .012 * k),
    );
    c.drawOval(
      Rect.fromCenter(center: base, width: .12 * k, height: .025 * k),
      Paint()..color = const Color(0xFF3A2A1A),
    );
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: r)));
    c.drawCircle(o, r, Paint()..color = const Color(0xFF3A7AB0));
    // the lands sliding across as it turns
    final turn = (time * .05) % 1;
    for (var i = 0; i < 5; i++) {
      final x = o.dx - r + ((_h01(i, 50) + turn) % 1) * r * 3 - r * .5;
      final y = o.dy - r * .6 + _h01(i, 51) * r * 1.2;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: r * (.5 + _h01(i, 52) * .5),
          height: r * .45,
        ),
        Paint()..color = const Color(0xFF7AA04A),
      );
    }
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          o + Offset(-r * .4, -r * .4),
          r * 1.4,
          [
            const Color(0x33FFFFFF),
            const Color(0x00000000),
            const Color(0x66000000),
          ],
          [0, .5, 1],
        ),
    );
    c.restore();
    c.drawArc(
      Rect.fromCircle(center: o, radius: r * 1.15),
      -math.pi * .7,
      math.pi * 1.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, .008 * k)
        ..color = const Color(0xFFC9A04A),
    );
  }

  /// The cat: curled up asleep (it breathes) while you study; sitting up
  /// and looking at you (it blinks) when you stop.
  void _cat(Canvas c, Offset base, double k) {
    const fur = Color(0xFFD9883E),
        dark = Color(0xFFA8581E),
        pale = Color(0xFFF2C48A);
    final stripe = Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, .008 * k)
      ..strokeCap = StrokeCap.round;
    // its shadow
    c.drawOval(
      Rect.fromCenter(center: base, width: .34 * k, height: .05 * k),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    if (studying) {
      final br = 1 + math.sin(time * 1.7) * .035;
      final body = Rect.fromCenter(
        center: base + Offset(0, -.06 * k * br),
        width: .32 * k,
        height: .13 * k * br,
      );
      c.drawOval(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            body.topCenter,
            body.bottomCenter,
            [dark, fur, pale],
            [0, .45, 1],
          ),
      );
      for (var i = 0; i < 4; i++) {
        final x = body.left + body.width * (.3 + i * .14);
        c.drawArc(
          Rect.fromCenter(
            center: Offset(x, body.top + body.height * .4),
            width: body.width * .1,
            height: body.height * .7,
          ),
          math.pi * 1.1,
          math.pi * .6,
          false,
          stripe,
        );
      }
      // the tail around the front
      c.drawPath(
        Path()
          ..moveTo(body.right - body.width * .05, body.center.dy)
          ..quadraticBezierTo(
            body.right + .02 * k,
            body.bottom + .02 * k,
            body.center.dx,
            body.bottom - .005 * k,
          )
          ..quadraticBezierTo(
            body.left + body.width * .2,
            body.bottom,
            body.left + body.width * .12,
            body.bottom - .03 * k,
          ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .035 * k
          ..strokeCap = StrokeCap.round
          ..color = fur,
      );
      // the head tucked on the left, eyes shut
      final h = body.centerLeft + Offset(.05 * k, .01 * k);
      final hr = .055 * k;
      for (final dx in const [-.6, .45]) {
        c.drawPath(
          Path()
            ..moveTo(h.dx + dx * hr - hr * .35, h.dy - hr * .55)
            ..lineTo(h.dx + dx * hr, h.dy - hr * 1.25)
            ..lineTo(h.dx + dx * hr + hr * .35, h.dy - hr * .55)
            ..close(),
          Paint()..color = dark,
        );
      }
      c.drawOval(
        Rect.fromCenter(center: h, width: hr * 2.1, height: hr * 1.7),
        Paint()
          ..shader = ui.Gradient.radial(h + Offset(0, hr * .3), hr * 1.2, [
            pale,
            fur,
          ]),
      );
      for (final dx in const [-.38, .32]) {
        c.drawArc(
          Rect.fromCenter(
            center: h + Offset(dx * hr, 0),
            width: hr * .5,
            height: hr * .3,
          ),
          0,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(.8, .005 * k)
            ..color = const Color(0xFF3A2010),
        );
      }
      c.drawCircle(
        h + Offset(0, hr * .3),
        hr * .1,
        Paint()..color = const Color(0xFFC86A6A),
      );
      // a slow "z" rising
      final zp = (time * .25) % 1;
      final tp = TextPainter(
        text: TextSpan(
          text: 'z',
          style: TextStyle(
            fontSize: math.max(8, .05 * k) * (1 + zp * .5),
            color: Colors.white.withValues(alpha: .8 * (1 - zp)),
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, h + Offset(hr * .4 + zp * .05 * k, -hr * 1.8 - zp * .12 * k));
    } else {
      // sitting up, looking at you
      final body = Rect.fromCenter(
        center: base + Offset(0, -.09 * k),
        width: .17 * k,
        height: .19 * k,
      );
      c.drawPath(
        Path()
          ..moveTo(body.right - body.width * .1, base.dy - .01 * k)
          ..quadraticBezierTo(
            body.right + .12 * k,
            base.dy,
            body.right + .08 * k,
            base.dy - .12 * k + math.sin(time * 2) * .015 * k,
          ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .03 * k
          ..strokeCap = StrokeCap.round
          ..color = fur,
      );
      c.drawOval(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            body.centerLeft,
            body.centerRight,
            [dark, fur, dark],
            [0, .5, 1],
          ),
      );
      c.drawOval(
        Rect.fromCenter(
          center: body.center + Offset(0, body.height * .12),
          width: body.width * .45,
          height: body.height * .6,
        ),
        Paint()..color = pale,
      );
      final h = body.topCenter + Offset(0, -.03 * k);
      final hr = .065 * k;
      final tilt = math.sin(time * .7) * .08;
      c.save();
      c.translate(h.dx, h.dy);
      c.rotate(tilt);
      for (final dx in const [-.62, .62]) {
        c.drawPath(
          Path()
            ..moveTo(dx * hr - hr * .38, -hr * .5)
            ..lineTo(dx * hr * 1.05, -hr * 1.35)
            ..lineTo(dx * hr + hr * .38, -hr * .5)
            ..close(),
          Paint()..color = dark,
        );
        c.drawPath(
          Path()
            ..moveTo(dx * hr - hr * .2, -hr * .6)
            ..lineTo(dx * hr * 1.02, -hr * 1.1)
            ..lineTo(dx * hr + hr * .2, -hr * .6)
            ..close(),
          Paint()..color = const Color(0xFFE8A0A0),
        );
      }
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: hr * 2.2, height: hr * 1.9),
        Paint()
          ..shader = ui.Gradient.radial(Offset(0, hr * .3), hr * 1.3, [
            pale,
            fur,
          ]),
      );
      c.drawLine(
        Offset(-hr * .25, -hr * .85),
        Offset(-hr * .15, -hr * .45),
        stripe,
      );
      c.drawLine(
        Offset(hr * .25, -hr * .85),
        Offset(hr * .15, -hr * .45),
        stripe,
      );
      // the eyes: green, with a blink now and then
      final blink = (time % 4.2) < .14;
      for (final dx in const [-.42, .42]) {
        final e = Offset(dx * hr, -hr * .05);
        if (blink) {
          c.drawLine(
            e - Offset(hr * .2, 0),
            e + Offset(hr * .2, 0),
            Paint()
              ..color = const Color(0xFF3A2010)
              ..strokeWidth = math.max(1, .006 * k),
          );
        } else {
          c.drawOval(
            Rect.fromCenter(center: e, width: hr * .46, height: hr * .4),
            Paint()..color = const Color(0xFF9AC84A),
          );
          c.drawOval(
            Rect.fromCenter(center: e, width: hr * .12, height: hr * .34),
            Paint()..color = const Color(0xFF1A1A10),
          );
          c.drawCircle(
            e + Offset(-hr * .07, -hr * .08),
            hr * .05,
            Paint()..color = Colors.white,
          );
        }
      }
      c.drawPath(
        Path()
          ..moveTo(-hr * .1, hr * .25)
          ..lineTo(hr * .1, hr * .25)
          ..lineTo(0, hr * .37)
          ..close(),
        Paint()..color = const Color(0xFFD87A7A),
      );
      final wh = Paint()
        ..color = Colors.white.withValues(alpha: .8)
        ..strokeWidth = .7;
      for (final s in const [-1, 1]) {
        for (final a in const [-.12, .08]) {
          c.drawLine(
            Offset(s * hr * .25, hr * .35),
            Offset(s * hr * 1.25, hr * (.35 + a * 3)),
            wh,
          );
        }
      }
      c.restore();
    }
  }

  // ----------------------------------------------------------- the light

  /// The night and the lamp: the room darkens with the hour, except where
  /// the lamp shines; by day the window throws its light on the desk.
  void _light(Canvas c, Size s) {
    final r = Offset.zero & s;
    final dark = Color.lerp(
      const Color(0xFFFFFFFF),
      const Color(0xFF1A2038),
      night * .82 + (rain ? .12 : 0),
    )!;
    final l = _lampAt;
    final reach = _cam.k(.4) * 1.9;
    if (lamp > 0) {
      c.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.multiply
          ..shader = ui.Gradient.radial(
            l + Offset(0, reach * .25),
            reach * (1 + lamp * .4),
            [
              Color.lerp(dark, Colors.white, lamp)!,
              Color.lerp(dark, Colors.white, lamp * .55)!,
              dark,
            ],
            [0, .35, 1],
          ),
      );
      // the warm pool on the desk
      final pool = l + Offset(.06 * _cam.k(.38), .3 * _cam.k(.38));
      c.drawCircle(
        pool,
        reach * .55,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(pool, reach * .55, [
            const Color(0xFFFFB45A).withValues(alpha: .28 * lamp),
            const Color(0x00FFB45A),
          ]),
      );
    } else {
      c.drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.multiply
          ..color = dark,
      );
    }
    // daylight through the window onto the desk and floor
    final day = (1 - night) * (rain ? .45 : 1);
    if (day > .05) {
      final a = _cam.p(-_winX, _deskY, .1), b = _cam.p(_winX, _deskY, .1);
      final a2 = _cam.p(-_winX - .2, 0, 1.6), b2 = _cam.p(_winX - .4, 0, 1.6);
      c.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b2.dx, b2.dy)
          ..lineTo(a2.dx, a2.dy)
          ..close(),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(Offset(0, a.dy), Offset(0, a2.dy), [
            const Color(0xFFFFE8C0).withValues(alpha: .14 * day),
            const Color(0x00FFE8C0),
          ]),
      );
    }
    // the window glows a little into the dark room
    final w = _win;
    if (night > .3) {
      c.drawRect(
        w.inflate(_cam.k(0) * .3),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(w.center, w.width * .8, [
            sky.low.withValues(alpha: .08),
            sky.low.withValues(alpha: 0),
          ]),
      );
    }
  }

  /// Little lights along the top of the window: the string, then (after the
  /// dark falls over the room) their glow.
  void _lights(Canvas c, bool glow) {
    const n = 16;
    for (var i = 0; i < n; i++) {
      final f = i / (n - 1);
      final x = -_winX - .15 + f * (_winX + .15) * 2;
      final sag =
          math.sin(f * math.pi * 2 % math.pi) * .08 +
          math.sin(f * math.pi) * .06;
      final p = _cam.p(x, 2.34 - sag, .08);
      final k = _cam.k(.08);
      if (!glow) {
        if (i > 0) {
          final fp = (i - 1) / (n - 1);
          final xp = -_winX - .15 + fp * (_winX + .15) * 2;
          final sp =
              math.sin(fp * math.pi * 2 % math.pi) * .08 +
              math.sin(fp * math.pi) * .06;
          c.drawLine(
            _cam.p(xp, 2.34 - sp, .08),
            p,
            Paint()
              ..color = const Color(0xFF2A2A20)
              ..strokeWidth = 1,
          );
        }
        continue;
      }
      final tw = .7 + .3 * math.sin(time * 1.5 + i * 1.3);
      final col = [
        const Color(0xFFFFD27A),
        const Color(0xFFFFB0A0),
        const Color(0xFFB0E0FF),
      ][i % 3];
      c.drawCircle(p, .012 * k, Paint()..color = col);
      c.drawCircle(
        p,
        .07 * k,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(p, .07 * k, [
            col.withValues(alpha: (.15 + night * .35) * tw),
            col.withValues(alpha: 0),
          ]),
      );
    }
  }

  @override
  bool shouldRepaint(MyRoomPainter o) =>
      o.has.length != has.length ||
      o.studying != studying ||
      o.rain != rain ||
      o.hour != hour ||
      o.bottom != bottom ||
      o.top != top;
}
