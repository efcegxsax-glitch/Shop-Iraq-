import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

enum Squall {
  sand('رملية', 'sand', Icons.air_rounded),
  rain('مطرية', 'rain', Icons.water_drop_outlined),
  thunder('رعدية', 'storm', Icons.thunderstorm_outlined);

  const Squall(this.label, this.audio, this.icon);
  final String label, audio;
  final IconData icon;
}

/// The room is still. The storm is drawn at three depths: gusts over the
/// wheat, airborne particles, and slow drops running down the near glass.
class StormWindow extends StatefulWidget {
  const StormWindow({
    super.key,
    required this.kind,
    required this.power,
    required this.moving,
    required this.strike,
    required this.wide,
  });
  final Squall kind;
  final double power;
  final bool moving, wide;
  final int strike;
  static const portrait = 'assets/images/storm_window.webp';
  static const landscape = 'assets/images/storm_window_wide.webp';
  @override
  State<StormWindow> createState() => _StormWindowState();
}

class _StormWindowState extends State<StormWindow>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);
  double _last = 0, _flash = -5;
  bool _animated = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      final now = d.inMicroseconds / 1000000;
      if (now - _last < .032) return;
      _time.value += math.min(.08, now - _last);
      _last = now;
    });
  }

  void _update() {
    _animated = widget.moving && !MediaQuery.disableAnimationsOf(context);
    if (_animated && !_ticker.isActive) {
      _last = 0;
      _ticker.start();
    } else if (!_animated) {
      _ticker.stop();
      _flash = -5;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(StormWindow old) {
    super.didUpdateWidget(old);
    _update();
    if (old.kind != widget.kind) _flash = -5;
    if (_animated &&
        widget.kind == Squall.thunder &&
        old.strike != widget.strike) {
      _flash = _time.value;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: Image.asset(
          widget.wide ? StormWindow.landscape : StormWindow.portrait,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      ),
      RepaintBoundary(
        child: CustomPaint(
          painter: _Sky(
            _time,
            widget.kind,
            widget.power,
            widget.wide,
            _flash,
            widget.strike,
          ),
          willChange: _animated,
        ),
      ),
    ],
  );
}

class _Sky extends CustomPainter {
  _Sky(this.time, this.kind, this.power, this.wide, this.flash, this.strike)
    : super(repaint: time);
  final ValueNotifier<double> time;
  final Squall kind;
  final double power, flash;
  final bool wide;
  final int strike;
  static final _seeds = List<double>.generate(
    2400,
    (i) => ((math.sin(i * 87.71 + 25) * 31337.01) % 1),
  );
  static Color _a(Color c, double value) =>
      c.withValues(alpha: value.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, t = time.value;
    final glass = wide
        ? Rect.fromLTRB(.021 * w, .055 * h, .645 * w, .77 * h)
        : Rect.fromLTRB(.042 * w, .044 * h, .957 * w, .664 * h);
    final age = t - flash;
    final light = kind == Squall.thunder && age >= 0 && age < 1.4
        ? (.34 + .66 * power) * math.exp(-age * 4.8)
        : 0.0;
    canvas.save();
    canvas.clipRect(glass);
    if (!wide) {
      // The reading lamp and its arm are in front of the pane.
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(glass)
          ..moveTo(0, h * .625)
          ..lineTo(.095 * w, .583 * h)
          ..quadraticBezierTo(.13 * w, .548 * h, .148 * w, .61 * h)
          ..quadraticBezierTo(.216 * w, .615 * h, .23 * w, .645 * h)
          ..lineTo(.065 * w, .666 * h)
          ..lineTo(0, .64 * h)
          ..close(),
      );
    }
    canvas.translate(glass.left, glass.top);
    final box = Offset.zero & glass.size;
    final gust = .5 + .3 * math.sin(t * 1.57) + .2 * math.sin(t * 3.92 + 2);
    final strong = power * (.7 + .3 * gust);
    _field(canvas, box, t, strong);
    if (kind == Squall.sand) {
      _dust(canvas, box, t, strong);
    } else {
      final storm = kind == Squall.thunder;
      canvas.drawRect(
        box,
        Paint()
          ..color = _a(
            storm ? const Color(0xff101938) : const Color(0xff28516d),
            storm ? .16 : .23,
          ),
      );
      if (light > 0) _bolt(canvas, box, light);
      _rain(canvas, box, t, strong, storm);
    }
    canvas.restore();
    if (light > .01) {
      canvas.drawRect(
        Offset.zero & s,
        Paint()..color = _a(const Color(0xffb8d9ff), .16 * light),
      );
    }
  }

  void _field(Canvas c, Rect b, double t, double strength) {
    final w = b.width, h = b.height;
    final brush = Paint()..strokeCap = StrokeCap.round;
    // Wind fronts travel across the field. The root of each stalk stays put.
    for (int i = 0; i < 185; i++) {
      final x = w * _seeds[3 * i], z = _seeds[3 * i + 1];
      final y = h * (1 - (wide ? .155 : .236) * z);
      final length = h * (.017 + .056 * (1 - z)) * _seeds[3 * i + 2];
      final bend =
          .75 + .2 * math.sin(t * 3.5 - x * .025 + z * 6) + .18 * strength;
      brush
        ..color = _a(
          i.isEven ? const Color(0xffffd28b) : const Color(0xff533112),
          .12 + .13 * strength,
        )
        ..strokeWidth = .45 + .7 * (1 - z)
        ..style = PaintingStyle.stroke;
      c.drawPath(
        Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(
            x + length * .4,
            y - length * .61,
            x + length * bend,
            y - length * (1.35 - bend),
          ),
        brush,
      );
    }
    for (int i = 0; i < 21; i++) {
      final k = i * 4;
      final x =
          w *
          ((_seeds[k] + t * (.17 + .4 * _seeds[k + 1]) * (.7 + strength)) % 1);
      final y = h * (.49 + _seeds[k + 2] * .45 + .036 * math.sin(t * 4 + i));
      brush
        ..color = _a(const Color(0xff392d1a), .22 + .45 * strength)
        ..strokeWidth = .55 + _seeds[k + 3] * 1.4;
      c.drawLine(
        Offset(x, y),
        Offset(x + 1 + 4 * _seeds[k + 1], y + 1.6 * math.sin(t * 7 + i)),
        brush,
      );
    }
  }

  void _dust(Canvas c, Rect b, double t, double strength) {
    final w = b.width, h = b.height;
    c.drawRect(
      b,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          [
            _a(const Color(0xffb45317), .21 + .27 * strength),
            _a(const Color(0xfff9b54f), .26 + .53 * strength),
            _a(const Color(0xffa25b1b), .16 + .2 * strength),
          ],
          [0, .65, 1],
        ),
    );
    // Overlapping soft eddies at different depths, moving with the gust.
    final brush = Paint();
    for (int i = 0; i < 20; i++) {
      final k = i * 3 + 91;
      final x =
          w *
          (((_seeds[k] + t * (.045 + .085 * _seeds[k + 1])) % 1) * 2.1 - .55);
      final y = h * (.58 + .28 * _seeds[k + 2] + .07 * math.sin(t * 1.2 + i));
      final r = h * (.14 + .33 * _seeds[k + 1]);
      final ochre = i % 3 == 0
          ? const Color(0xff9c4816)
          : const Color(0xffffc06a);
      brush.shader = ui.Gradient.radial(Offset(x, y), r, [
        _a(ochre, .16 + .27 * strength),
        _a(ochre, 0),
      ]);
      c.drawCircle(Offset(x, y), r, brush);
    }
    brush.shader = null;
    for (int i = 0; i < 180 + power * 300; i++) {
      final k = i * 4, z = _seeds[k + 1];
      final x = w * ((_seeds[k] + t * (.16 + .87 * z) * (.6 + power)) % 1);
      final y =
          h *
          (.2 + _seeds[k + 2] * .83 + .024 * math.sin(t * 2 + i + x * .018));
      brush
        ..strokeWidth = .35 + z * .88
        ..color = _a(
          i.isEven ? const Color(0xffffe1a0) : const Color(0xff6a340f),
          .09 + z * .32,
        );
      c.drawLine(
        Offset(x, y),
        Offset(x + 2 + z * 8, y + _seeds[k + 3] * 2 - 1),
        brush,
      );
    }
  }

  void _rain(Canvas c, Rect b, double t, double strength, bool storm) {
    final w = b.width, h = b.height;
    final wind = storm ? .48 : .19;
    final brush = Paint()..strokeCap = StrokeCap.round;
    for (int i = 0; i < 100 + power * (storm ? 390 : 260); i++) {
      final k = i * 4, z = _seeds[k + 1];
      final y = h * ((_seeds[k] + t * (.65 + z * .76) * (1 + .55 * power)) % 1);
      final x = (w * _seeds[k + 2] + y * wind) % w;
      final length = 3 + z * 14;
      brush
        ..strokeWidth = .32 + z * .62
        ..color = _a(const Color(0xffe6f3ff), .07 + .18 * z * strength);
      c.drawLine(Offset(x, y), Offset(x - length * wind, y - length), brush);
    }
    final glint = Paint()..color = const Color(0x91f2fbff);
    final rim = Paint()..color = const Color(0x690c1f25);
    final trace = Paint()
      ..color = const Color(0x39e7f9ff)
      ..strokeWidth = 1.25;
    for (int i = 0; i < 95 + power * 150; i++) {
      final k = 900 + i * 4;
      final phase = (_seeds[k] + t * (.037 + .113 * _seeds[k + 3])) % 1;
      final run = math.max(0.0, phase - .61);
      final x = w * _seeds[k + 1] + (run * 4) * math.sin(i + phase * 22);
      final y = h * (_seeds[k + 2] + run * run * 1.48);
      final r =
          (.55 + _seeds[k + 3] * 1.92) *
          math.min(1.0, math.min(phase * 10, (1 - phase) * 14));
      if (y > h || r < .22) continue;
      if (run > .03) {
        c.drawLine(
          Offset(x, y),
          Offset(x, y - math.min(27, h * run * run)),
          trace,
        );
      }
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: 1.75 * r,
          height: 2.15 * r,
        ),
        rim,
      );
      c.drawCircle(Offset(x - r * .23, y + r * .39), r * .48, glint);
      c.drawCircle(Offset(x + r * .25, y - r * .57), r * .22, glint);
    }
  }

  void _bolt(Canvas c, Rect b, double light) {
    final rng = math.Random(97 + strike);
    final w = b.width, h = b.height;
    final from = Offset(w * (.26 + rng.nextDouble() * .27), h * .29);
    final end = Offset(
      w * (.34 + rng.nextDouble() * .17),
      h * (wide ? .728 : .665),
    );
    c.drawRect(
      b,
      Paint()
        ..shader = ui.Gradient.radial(from, h * .51, [
          _a(const Color(0xffc0d5ff), .81 * light),
          const Color(0x00bbddff),
        ]),
    );
    final bolt = Path();
    final roots = <Offset>[];
    void line(Offset a, Offset z, int depth, double sigma) {
      if (depth == 0) {
        bolt.lineTo(z.dx, z.dy);
        roots.add(z);
        return;
      }
      final mid =
          Offset.lerp(a, z, .5)! + Offset((rng.nextDouble() - .5) * sigma, 0);
      line(a, mid, depth - 1, sigma * .59);
      line(mid, z, depth - 1, sigma * .59);
    }

    bolt.moveTo(from.dx, from.dy);
    line(from, end, 6, w * .19);
    for (int i = 1; i < 5; i++) {
      final root = roots[i * 11];
      bolt.moveTo(root.dx, root.dy);
      line(
        root,
        root + Offset((rng.nextDouble() - .5) * .23 * w, h * .115),
        4,
        w * .068,
      );
    }
    for (final width in [8.0, 3.5, 1.25]) {
      c.drawPath(
        bolt,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = _a(
            const Color(0xffe1edff),
            light * (width < 2 ? 1.7 : .44 / width),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_Sky old) =>
      old.kind != kind ||
      old.power != power ||
      old.wide != wide ||
      old.flash != flash ||
      old.strike != strike;
}
