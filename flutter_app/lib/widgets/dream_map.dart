import 'dart:math' as m;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

const _sun = Color(0xffffd77a),
    _honey = Color(0xfff5a741),
    _white = Color(0xfffff5cf);
const _teal = Color(0xff103e39);
const dreamBackdrop = 'assets/images/dream_river.webp';
const _tau = m.pi * 2;

class RiverRoute {
  final Size size;
  final double start, finish;
  const RiverRoute(this.size, this.start, this.finish);
  Offset node(int n) {
    const x = [.425, .683, .314, .668, .369, .5];
    return Offset(size.width * x[n], start - (start - finish) * n / 5);
  }

  Path leg(int n) {
    final a = node(n), b = node(n + 1);
    final dx = (n.isEven ? -1 : 1) * size.width * (n == 0 ? 0.04 : .077);
    final h = (a.dy - b.dy) * .79;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(a.dx + dx, a.dy - h, b.dx - dx, b.dy + h, b.dx, b.dy);
  }
}

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = w
  ..color = c;
void _aura(Canvas c, Offset p, double radius, Color col) {
  if (radius <= 0) return;
  c.drawCircle(
    p,
    radius,
    Paint()..shader = ui.Gradient.radial(p, radius, [col, col.withAlpha(0)]),
  );
}

void _star(Canvas c, Offset p, double s, Color col) {
  final x = p.dx, y = p.dy, w = s * .69;
  c.drawPath(
    Path()
      ..moveTo(x, y - s)
      ..quadraticBezierTo(x, y, x + w, y)
      ..quadraticBezierTo(x, y, x, y + s)
      ..quadraticBezierTo(x, y, x - w, y)
      ..quadraticBezierTo(x, y, x, y - s),
    _fill(col),
  );
}

/// A single repaint boundary animates light, water and the paper glider.
/// The campus illustration stays still behind it.
class RiverPainter extends CustomPainter {
  final RiverRoute route;
  final int earned;
  final Animation<double> sky, flight, entry;
  final bool showRoute, quiet;
  RiverPainter({
    required this.route,
    required this.earned,
    required this.sky,
    required this.flight,
    required this.entry,
    required this.showRoute,
    required this.quiet,
  }) : super(repaint: Listenable.merge([sky, flight, entry]));

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height, t = sky.value;
    final spin = t * _tau;
    final rng = m.Random(70);
    // Night sky and pinpoints on the river banks.
    for (int i = 0; i < 66; i++) {
      final x = rng.nextDouble(), y = rng.nextDouble();
      final river = i > 31;
      final p = river
          ? Offset(
              w * (i.isEven ? x * .24 : 1 - x * .24) + 4 * m.sin(spin + i),
              h * (.89 - ((y + t) % 1) * .55),
            )
          : Offset(x * w, y * route.finish * .56);
      final a = .5 + .48 * m.sin(spin * (i % 3 + 1) + i);
      final col = Color.lerp(
        _sun,
        _white,
        x,
      )!.withValues(alpha: a * (river ? 0.92 : .72));
      if (i % 4 == 0) {
        _star(c, p, (river ? 4 : 3) * a + 1, col);
        _aura(c, p, 7, col.withValues(alpha: a * .28));
      } else {
        c.drawCircle(p, .45 + a * .67, _fill(col));
      }
    }
    for (int i = 0; i < 50; i++) {
      final k = rng.nextDouble();
      final p = Offset(
        (.5 + (rng.nextDouble() - .5) * (.49 + k * .73)) * w +
            2 * m.sin(spin * 2 + i),
        route.finish + (h * .76 - route.finish) * k + m.cos(i + spin * 3) * 2.7,
      );
      final a = .5 + .49 * m.sin(spin * 4 + i);
      c.drawLine(
        p,
        p + Offset(3 + a * 6, 0),
        _line(_sun.withValues(alpha: (1 - k) * a * .50), .9),
      );
    }
    if (!quiet) {
      final k = ((t + .01) % 1) * 5;
      if (k < 1) {
        final p = Offset(w * (.84 - k * .59), route.finish * (.02 + .36 * k));
        c.drawLine(
          p,
          p + Offset(w * .21, -route.finish * .128),
          Paint()
            ..strokeWidth = 1.1
            ..shader = ui.Gradient.linear(
              p,
              p + Offset(w * .21, -route.finish * .128),
              [_white.withValues(alpha: m.sin(k * m.pi)), _sun.withAlpha(0)],
            ),
        );
        _star(c, p, 4, _white.withValues(alpha: m.sin(k * m.pi)));
      }
    }
    if (!showRoute) return;
    final u = flight.value;
    final launch = u > 0 && earned < 5;
    final progress = Curves.easeInOutCubic.transform((u / .78).clamp(0.0, 1.0));
    final reveal = Curves.easeInOut.transform(entry.value) * 5;
    final done = earned + (launch ? progress : 0.0);
    Offset plane = route.node(earned);
    double tilt = earned.isEven ? 0.78 : -.78;
    if (earned == 5) tilt = 0;
    for (int i = 0; i < 5; i++) {
      final visible = (reveal - i).clamp(0.0, 1.0);
      if (visible == 0) continue;
      final metric = route.leg(i).computeMetrics().first;
      final d = metric.length;
      final open = d * (done - i).clamp(0.0, visible);
      if (open > 0) {
        final past = metric.extractPath(0, open);
        c.drawPath(past, _line(const Color(0x30ffb939), 12));
        c.drawPath(past, _line(const Color(0xffd37e21), 5.0));
        c.drawPath(past, _line(_sun, 3.6));
        c.drawPath(past, _line(_white, 1.6));
        for (int j = 0; j < 2; j++) {
          final dot = metric
              .getTangentForOffset((((t * 4 + j * .50) % 1) * open))!
              .position;
          _aura(c, dot, 9, const Color(0x9cffe67c));
          _star(c, dot, 4.3, _white);
        }
      }
      if (open < d * visible) {
        final on = i == earned;
        final col = on ? const Color(0xffffe293) : const Color(0xb8fff7d8);
        c.drawPath(
          metric.extractPath(open, d * visible),
          _line(const Color(0x42375046), 4),
        );
        for (double j = 0; j < d * visible; j += on ? 10 : 9) {
          if (j < open) continue;
          c.drawPath(
            metric.extractPath(j, m.min(d * visible, j + (on ? 4.6 : 3))),
            _line(col, on ? 2.7 : 2.1),
          );
        }
        if (on && !launch) {
          final dot = metric
              .getTangentForOffset((t * 4 % 1) * d * visible)!
              .position;
          _aura(c, dot, 10, const Color(0xa9ffc765));
          _star(c, dot, 5, _white);
        }
      }
      if (launch && i == earned) {
        final pose = metric.getTangentForOffset(open)!;
        plane = pose.position;
        tilt = ui.lerpDouble(
          tilt,
          pose.angle + m.pi / 2,
          Curves.easeInOut.transform((u / .125).clamp(0.0, 1.0)),
        )!;
        final delta = m.sin(progress * m.pi);
        for (int j = 1; j < 34; j++) {
          final pos = open - j * 1.85;
          if (pos < 0) break;
          final amp = (1 - j / 34) * delta;
          final p =
              metric.getTangentForOffset(pos)!.position +
              Offset(
                m.sin(j * 7 + u * 11) * j * .35,
                m.cos(j * 17 + u * 16) * j * .48,
              );
          c.drawCircle(p, amp * 1.9, _fill(_white.withValues(alpha: amp)));
          if (j % 4 == 0) _star(c, p, 5 * amp, _sun);
        }
      }
    }
    final base = route.node(0);
    if (earned > 0 || u > .08) {
      c.drawCircle(base, 6.5, _fill(_honey));
      c.drawCircle(base, 4, _fill(_white));
    }
    for (int i = 1; i <= 5; i++) {
      final a = (reveal - i + .6).clamp(0.0, 1.0);
      if (a <= 0) continue;
      final here = route.node(i);
      c.save();
      c.translate(here.dx, here.dy);
      c.scale(Curves.easeOutBack.transform(a));
      final active = i == earned + 1, passed = i <= earned;
      if (active || i == earned) {
        final phase = (t * 4) % 1;
        _aura(
          c,
          Offset.zero,
          41 + 5 * m.sin(spin * 4),
          const Color(0x91ffc532),
        );
        c.drawCircle(
          Offset.zero,
          19 + 13 * phase,
          _line(_sun.withValues(alpha: (1 - phase) * .83), 1.3),
        );
      }
      final r = active ? 19.5 : 16.5;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(0, r * .68),
          width: r * 2.35,
          height: r * .85,
        ),
        _fill(const Color(0x50001216)),
      );
      c.drawCircle(
        const Offset(0, 2.8),
        r,
        _fill(
          active || passed ? const Color(0xff975016) : const Color(0xff092521),
        ),
      );
      c.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, -r),
            Offset(0, r),
            active || passed
                ? const [
                    Color(0xfffff8df),
                    Color(0xffffcc59),
                    Color(0xffe69728),
                    Color(0xfffbe8a4),
                  ]
                : const [
                    Color(0xffb4dbd3),
                    Color(0xff6b9c93),
                    Color(0xff4e807c),
                  ],
            active || passed ? const [0, .29, .73, 1] : const [0, .5, 1],
          ),
      );
      c.drawCircle(
        Offset.zero,
        r - 2.3,
        _fill(
          active
              ? _sun
              : passed
              ? const Color(0xff087052)
              : const Color(0xff153f40),
        ),
      );
      c.drawCircle(
        Offset.zero,
        r - 3,
        _line(active ? const Color(0xffbc7129) : const Color(0x4481ddd7), .9),
      );
      if (passed) {
        c.drawPath(
          Path()
            ..moveTo(-6, 0)
            ..lineTo(-1.2, 4.8)
            ..lineTo(7, -4.7),
          _line(_white, 2.8),
        );
      } else if (!active) {
        const lock = Color(0xffd0e4db);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-5.4, -1.4, 10.8, 8.5),
            const Radius.circular(2),
          ),
          _fill(lock),
        );
        c.drawArc(
          const Rect.fromLTWH(-3.5, -7, 7, 10),
          m.pi,
          m.pi,
          false,
          _line(lock, 1.85),
        );
        c.drawCircle(const Offset(0, 2.4), 1, _fill(_teal));
      } else {
        _star(
          c,
          Offset(r * .64, -r * .72),
          6 + 2.5 * m.sin(spin * 5),
          Colors.white,
        );
      }
      c.restore();
    }
    final landing = ((u - .75) / .25).clamp(0.0, 1.0);
    if (launch && landing > 0) {
      c.drawCircle(
        plane,
        18 + 62 * Curves.easeOut.transform(landing),
        _line(_sun.withValues(alpha: 1 - landing), 2),
      );
      _burst(c, plane, landing, 58, 2);
    }
    if (earned == 5) {
      _burst(c, Offset(w * .24, route.finish * .64), t * 2 % 1, 52, 3);
      _burst(c, Offset(w * .76, route.finish * .71), (t * 2 + .45) % 1, 51, 4);
    }
    if (launch || earned != 5) {
      final k = launch ? m.sin(progress * m.pi) : 0.0;
      final drift = Offset(0, 3 * m.sin(spin * 3) * (1 - k));
      if (!launch && earned > 0) {
        // Rest over the last visited station.
        plane += const Offset(0, -3);
      }
      if (launch && u > .70) {
        tilt = ui.lerpDouble(
          tilt,
          earned.isEven ? -.78 : .78,
          ((u - .7) / .25).clamp(0.0, 1.0),
        )!;
      }
      _plane(
        c,
        plane + drift,
        tilt + .085 * m.sin(spin * 3),
        (.78 + .22 * entry.value) * (1 + .44 * k),
        k,
      );
    }
  }

  @override
  bool shouldRepaint(covariant RiverPainter old) =>
      old.earned != earned ||
      old.route != route ||
      old.showRoute != showRoute ||
      old.quiet != quiet;
}

void _plane(Canvas c, Offset where, double angle, double scale, double bank) {
  const zero = Offset.zero;
  _aura(c, where, 30 * scale, const Color(0xb6ffbf50));
  c.save();
  c.translate(where.dx, where.dy);
  c.rotate(angle);
  c.scale(scale);
  final wing = 16.7 * (1 - .23 * bank);
  final fold = bank * 5.5;
  Path tri(Offset a, Offset b, Offset d) => Path()
    ..moveTo(a.dx, a.dy)
    ..lineTo(b.dx, b.dy)
    ..lineTo(d.dx, d.dy)
    ..close();
  const tip = Offset(0, -23);
  final left = Offset(-wing, 14 + fold), right = Offset(wing, 14 - fold);
  final inner = Offset(-3 + fold, 8), keel = Offset(2 + fold, 18);
  final outline = Path()
    ..moveTo(0, -23)
    ..lineTo(left.dx, left.dy)
    ..lineTo(inner.dx, inner.dy)
    ..lineTo(keel.dx, keel.dy)
    ..lineTo(6 + fold * .6, 9)
    ..lineTo(right.dx, right.dy)
    ..close();
  c.drawPath(
    outline.shift(const Offset(0, 4)),
    _fill(const Color(0xa600120e))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
  );
  c.drawPath(
    outline,
    _line(const Color(0xffffb839), 3)..strokeJoin = StrokeJoin.round,
  );
  c.drawPath(tri(tip, left, inner), _fill(Colors.white));
  c.drawPath(tri(tip, inner, keel), _fill(const Color(0xffc57319)));
  c.drawPath(
    tri(tip, keel, Offset(8 + fold * .6, 7)),
    _fill(const Color(0xffffb939)),
  );
  c.drawPath(
    tri(tip, Offset(2 + fold, 6), right),
    Paint()
      ..shader = ui.Gradient.linear(
        tip,
        right,
        [Colors.white, _white, _sun],
        const [0, .48, 1],
      ),
  );
  c.drawLine(tip, inner, _line(_sun, 1.0));
  c.drawLine(tip, right, _line(_white, 1.0));
  _aura(c, zero + tip, 5, const Color(0x80fff3bc));
  c.restore();
}

void _burst(Canvas c, Offset center, double t, double radius, int seed) {
  final rnd = m.Random(seed);
  for (int i = 0; i < 33; i++) {
    final v = Offset.fromDirection(
      i * _tau / 33,
      radius * (.55 + rnd.nextDouble() * .55),
    );
    final phase = Curves.easeOutCubic.transform(t);
    final p = center + v * phase + Offset(0, t * t * radius * .42);
    final hue = [
      _white,
      _sun,
      const Color(0xff7ef1d3),
      const Color(0xffffac63),
    ][i % 4].withValues(alpha: 1 - t * t);
    c.drawLine(p, p - v * (.18 * (1 - t)), _line(hue, 1.7 * (1 - t) + .25));
    if (i % 3 == 0) _star(c, p, (1 - t) * 5, hue);
  }
}

/// Collectible die-cut medals. The same artwork is used in the journey,
/// the reward animation and the saved cabinet.
class DreamMedal extends StatelessWidget {
  final int index;
  final double size;
  final bool locked;
  const DreamMedal(
    this.index, {
    super.key,
    this.size = 58,
    this.locked = false,
  });
  static const colors = [
    Color(0xff138068),
    Color(0xff145f91),
    Color(0xffb34425),
    Color(0xff6346a8),
    Color(0xff116751),
  ];
  static const icons = [
    Icons.flight_takeoff_rounded,
    Icons.star_rounded,
    Icons.local_fire_department_rounded,
    Icons.workspace_premium_rounded,
    Icons.school_rounded,
  ];
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _MedalPainter(
        locked ? const Color(0xff808e8b) : colors[index],
        locked,
      ),
      child: Align(
        alignment: const Alignment(0, -.20),
        child: Icon(
          locked ? Icons.lock_rounded : icons[index],
          size: size * (locked ? 0.28 : .36),
          color: locked ? const Color(0xffe5e7e2) : _sun,
          shadows: [
            Shadow(
              offset: Offset(0, size * .018),
              blurRadius: size * .015,
              color: Colors.black38,
            ),
          ],
        ),
      ),
    ),
  );
}

class _MedalPainter extends CustomPainter {
  final Color color;
  final bool muted;
  _MedalPainter(this.color, this.muted);
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 100);
    c.translate(50, 44);
    final gold = muted ? const Color(0xffc5c8c5) : _sun;
    final brass = muted ? const Color(0xff79827d) : const Color(0xffae5b15);
    final base = Color.lerp(Colors.black, color, .49)!;
    for (final d in [-1.0, 1.0]) {
      c.save();
      c.scale(d, 1);
      c.rotate(-.37);
      final ribbon = Path()
        ..moveTo(-2, 23)
        ..lineTo(23, 23)
        ..lineTo(23, 57)
        ..lineTo(10, 49)
        ..lineTo(-2, 57)
        ..close();
      c.drawPath(ribbon, _fill(color));
      c.drawPath(ribbon, _line(brass, 1.6));
      c.drawLine(const Offset(18, 21), const Offset(18, 51), _line(gold, 1.5));
      c.restore();
    }
    final seal = Path();
    for (int i = 0; i <= 48; i++) {
      final tip = Offset.fromDirection(i * _tau / 48, i.isEven ? 43.5 : 39.8);
      if (i == 0) {
        seal.moveTo(tip.dx, tip.dy);
      } else {
        seal.lineTo(tip.dx, tip.dy);
      }
    }
    seal.close();
    c.drawCircle(
      const Offset(0, 4),
      41,
      _fill(Colors.black38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    final polish = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(-33, -35),
        const Offset(24, 36),
        [brass, gold, Colors.white, gold, brass, gold, Colors.white, gold],
        const [0, .16, .26, .44, .63, .79, .85, 1],
      );
    c.drawPath(seal, polish);
    c.drawCircle(Offset.zero, 37, _line(brass, 1.4));
    c.drawCircle(Offset.zero, 33.5, _fill(brass));
    c.drawCircle(
      Offset.zero,
      32,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-10, -18),
          49,
          [Color.lerp(color, Colors.white, .2)!, color, base],
          const [0, .52, 1],
        ),
    );
    c.drawCircle(Offset.zero, 30, _line(gold, 1.1));
    for (int k = -4; k <= 4; k++) {
      final p = Offset.fromDirection(-m.pi / 2 + k * .24, 25.6);
      if (k == 0) {
        _star(c, p, 3.3, gold);
      } else {
        c.drawCircle(p, .92, _fill(gold));
      }
    }
    for (final d in [-1.0, 1.0]) {
      c.save();
      c.scale(d, 1);
      for (int k = 0; k < 7; k++) {
        c.save();
        final p = Offset.fromDirection(1.43 - k * .202, 25);
        c.translate(p.dx, p.dy);
        c.rotate(-k * .202 - .65);
        c.drawOval(const Rect.fromLTWH(-3, -1.15, 7, 2.3), _fill(gold));
        c.restore();
      }
      c.restore();
    }
    if (!muted) _star(c, const Offset(-27, -28), 8, Colors.white);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _MedalPainter old) =>
      old.color != color || old.muted != muted;
}

class DreamFireworks extends CustomPainter {
  final Animation<double> animation;
  final bool quiet;
  DreamFireworks(this.animation, this.quiet) : super(repaint: animation);
  @override
  void paint(Canvas c, Size size) {
    final t = animation.value,
        center = Offset(size.width / 2, size.height * .424);
    final w = size.width;
    _aura(c, center, w * .53, const Color(0x6de9b548));
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(t * .76);
    for (int i = 0; i < 22; i++) {
      c.rotate(_tau / 22);
      final d = w * (i.isEven ? 0.78 : .54);
      c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-.042 * d, -d)
          ..lineTo(.042 * d, -d)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, -d), [
            const Color(0x79ffd986),
            const Color(0x00ffdd70),
          ]),
      );
    }
    c.restore();
    if (quiet) return;
    final rnd = m.Random(98);
    for (int i = 0; i < 84; i++) {
      final v = (t * 1.34 - rnd.nextDouble() * .19).clamp(0.0, 1.5);
      if (v == 0) continue;
      final side = i.isOdd ? -1 : 1;
      final x =
          side *
          w *
          (.16 + rnd.nextDouble() * .50) *
          Curves.easeOutCubic.transform(v.clamp(0.0, 1.0));
      final y =
          -v * (.33 + rnd.nextDouble() * .94) * size.height +
          v * v * size.height * 1.14;
      final color = const [
        _white,
        _sun,
        Color(0xff73d6ad),
        Color(0xfff98744),
      ][i % 4];
      c.save();
      c.translate(center.dx + x, center.dy + y);
      c.rotate(9 * v + i);
      if (i % 3 == 0) {
        _star(c, Offset.zero, 5, color);
      } else {
        c.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: 4.2 * m.cos(i + t * 17).abs(),
            height: 7,
          ),
          _fill(color),
        );
      }
      c.restore();
    }
    for (int i = 0; i < 3; i++) {
      final k = (t - i * .16) * 2.05;
      if (k > 0 && k < 1) {
        _burst(
          c,
          Offset(w * [.26, .77, .45][i], size.height * [.28, .31, .17][i]),
          k,
          59 + i * 8,
          4 + i,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant DreamFireworks old) => old.quiet != quiet;
}
