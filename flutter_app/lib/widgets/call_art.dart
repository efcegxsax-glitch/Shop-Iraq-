part of 'call_layer.dart';

const _turn = math.pi * 2;

/// Waves and spectrum are behind a separate portrait repaint boundary.
/// All time frequencies are integer multiples of one cycle to avoid a seam.
class _Orbit extends CustomPainter {
  _Orbit(
    this.wave,
    this.voice, {
    required this.diameter,
    required this.ringing,
    required this.fold,
  }) : super(repaint: Listenable.merge([wave, voice]));
  final Animation<double> wave, voice;
  final double diameter, fold;
  final bool ringing;

  static final _starField = List.generate(84, (i) {
    final r = math.Random(297 + i);
    return (
      x: r.nextDouble(),
      y: r.nextDouble(),
      phase: r.nextDouble() * _turn,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final t = wave.value * _turn;
    final v = ringing ? .44 + .31 * math.sin(8 * t) : voice.value;
    final small = fold > .85;
    final half = diameter / 2;
    final paint = Paint();
    canvas.translate(center.dx, center.dy);
    canvas.scale(half / 88);
    final w = size.width * 88 / half;
    final field = Rect.fromCenter(center: Offset.zero, width: w, height: 330);
    if (!small) {
      canvas.drawRect(
        field,
        paint
          ..shader = const RadialGradient(
            colors: [Color(0x4402A588), Color(0x0002A588)],
          ).createShader(field),
      );
      final ribbon = const LinearGradient(
        colors: [
          Color(0x0007C6A2),
          Color(0x2654F8D2),
          Color(0x235EC6FF),
          Color(0x004E8CF8),
        ],
      ).createShader(field);
      paint
        ..shader = ribbon
        ..style = PaintingStyle.stroke
        ..strokeWidth = .62;
      final curve = Path();
      for (int j = 0; j < 15; j++) {
        final a = j / 14 - .5;
        curve.reset();
        for (int i = 0; i <= 66; i++) {
          final u = i / 66;
          final x = (u - .5) * w;
          final y =
              11 +
              (43 + 19 * v + 29 * a) *
                  math.sin((u + .17) * _turn * 1.47 - 2 * t + .9 * a) +
              24 * math.sin(u * _turn * 1.02 + 3 * t + 2.3 * a) +
              27 * a;
          if (i == 0) {
            curve.moveTo(x, y);
          } else {
            curve.lineTo(x, y);
          }
        }
        canvas.drawPath(curve, paint);
      }
      paint
        ..shader = null
        ..style = PaintingStyle.fill;
      for (final s in _starField) {
        final a = .5 + .5 * math.sin(t * 3 + s.phase);
        final color = s.x > .5 ? const Color(0xFF85CFFF) : _mint;
        paint.color = color.withValues(alpha: .12 + .48 * a);
        canvas.drawCircle(
          Offset(
            (s.x - .5) * w,
            (s.y - .5) * 284 + 7 * math.sin(2 * t + s.phase),
          ),
          .34 + .54 * a,
          paint,
        );
      }
    }
    final glow = RadialGradient(
      colors: [
        _mint.withValues(alpha: .25 + .22 * v),
        const Color(0x260FE7B6),
        const Color(0x000F94C1),
      ],
    ).createShader(const Rect.fromLTRB(-165, -165, 165, 165));
    canvas.drawCircle(Offset.zero, 165, paint..shader = glow);
    canvas.drawCircle(
      Offset.zero,
      94,
      paint
        ..shader = null
        ..color = const Color(0xFF06242E),
    );
    final spectrum = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFF27BBA9),
        Color(0xFF59FBD4),
        Color(0xFF49D6FF),
        Color(0xFF428DFF),
      ],
    ).createShader(const Rect.fromLTRB(-111, -111, 111, 111));
    paint
      ..style = PaintingStyle.stroke
      ..shader = spectrum
      ..strokeCap = StrokeCap.round;
    final layers = small ? 4 : 18;
    final n = small ? 54 : 98;
    final path = Path();
    for (int j = 0; j < layers; j++) {
      final k = j / (layers - 1), b = 1.22 * k - .52;
      path.reset();
      for (int i = 0; i < n; i++) {
        final a = _turn * i / n;
        final swell =
            math.sin(3 * a - 4 * t + b * 1.8) +
            .54 * math.sin(4 * a + 4 * t - 1.8 * b) +
            .3 * math.cos(7 * a - 2 * t + 1.2 * b) +
            .145 * math.cos(10 * a - 6 * t - 1.32 * b);
        final r =
            107 +
            14 * k +
            v * 3 +
            (6.8 + 5.9 * v) * swell +
            1.7 * math.sin(6 * a + 2 * b + 2 * t);
        final x = math.cos(a) * r, y = math.sin(a) * r;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      final edge = j == 0 || j == layers - 1;
      paint
        ..strokeWidth = small
            ? 2.4
            : edge
            ? 1.15
            : .72
        ..color = Colors.white.withValues(alpha: edge ? .76 : .17 + .12 * v);
      canvas.drawPath(path, paint);
    }
    if (!small) {
      paint
        ..strokeWidth = 1.42
        ..color = const Color(0xAAFFFFFF);
      final lines = Path();
      for (int i = 0; i < 128; i++) {
        final a = _turn * i / 128;
        final power =
            .5 +
            .5 *
                math.sin(10 * t + 4 * a + .85 * math.sin(17 * a + 6 * t)) *
                math.sin(4 * t - 5 * a);
        final r = 95.6 + (2.2 + 9 * v) * power * power;
        final x = math.cos(a), y = math.sin(a);
        lines.moveTo(94 * x, 94 * y);
        lines.lineTo(r * x, r * y);
      }
      canvas.drawPath(lines, paint);
    }
    canvas.drawCircle(
      Offset.zero,
      91,
      paint
        ..strokeWidth = small ? 3.4 : 1.55
        ..color = Colors.white,
    );
    paint
      ..shader = null
      ..style = PaintingStyle.fill;
    for (int i = 0; i < 2; i++) {
      final a = t * 2 + i * math.pi + .92;
      final p = Offset(91 * math.cos(a), 91 * math.sin(a));
      canvas.drawCircle(p, 8, paint..color = const Color(0x335CFFD8));
      canvas.drawCircle(p, small ? 3.2 : 1.85, paint..color = _ice);
    }
  }

  @override
  bool shouldRepaint(_Orbit old) =>
      old.diameter != diameter ||
      old.ringing != ringing ||
      old.wave != wave ||
      old.voice != voice ||
      old.fold != fold;
}

class _VoiceBars extends CustomPainter {
  _VoiceBars(this.wave, this.voice)
    : super(repaint: Listenable.merge([wave, voice]));
  final Animation<double> wave, voice;
  @override
  void paint(Canvas canvas, Size size) {
    final t = wave.value * _turn;
    final p = Paint()
      ..color = _mint
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * .11;
    for (int i = 0; i < 5; i++) {
      final x = size.width * (i + .5) / 5;
      final y = size.height / 2;
      final dy =
          y *
          (.14 +
              (.18 + .56 * voice.value) *
                  (.5 + .5 * math.sin(17 * t + 1.55 * i)));
      canvas.drawLine(Offset(x, y - dy), Offset(x, y + dy), p);
    }
  }

  @override
  bool shouldRepaint(_VoiceBars old) => old.wave != wave || old.voice != voice;
}

Path _star(double r) {
  final path = Path();
  for (int i = 0; i < 10; i++) {
    final a = math.pi * (i / 5 - .5);
    final radius = i.isEven ? r : r * .55;
    final x = math.cos(a) * radius, y = math.sin(a) * radius;
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  return path..close();
}

class _Coin extends CustomPainter {
  const _Coin(this.burst);
  final double burst;
  @override
  void paint(Canvas canvas, Size size) {
    final angle =
        .29 +
        _turn * Curves.easeInOutCubic.transform((burst * 2.9).clamp(0.0, 1.0));
    final edge = math.sin(angle) * 5;
    final p = Paint();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-.23);
    const rect = Rect.fromLTRB(-24, -24, 24, 24);
    const side = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFFFFDD73),
        Color(0xFFBC640F),
        Color(0xFFFCCA50),
        Color(0xFF7A3407),
      ],
    );
    final scale = math.max(.01, math.cos(angle).abs());
    p.shader = side.createShader(rect);
    for (int i = 0; i <= 6; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(edge * (i / 6 - .5), 0),
          width: 48 * scale,
          height: 48,
        ),
        p,
      );
    }
    canvas.translate(-edge * .5, 0);
    canvas.scale(scale, 1);
    void disk(double r, List<Color> stops) {
      p.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: stops,
      ).createShader(rect);
      canvas.drawCircle(Offset.zero, r, p);
    }

    disk(24, const [
      Color(0xFFFFF7B8),
      Color(0xFFFBC544),
      Color(0xFFFFF5B1),
      Color(0xFFFF9D18),
    ]);
    disk(20, const [Color(0xFFA34A08), Color(0xFFFFBF3B), Color(0xFFFFF9C8)]);
    disk(18.8, const [Color(0xFFD2760B), Color(0xFFFFCE43), Color(0xFFE58B13)]);
    final star = _star(16);
    p
      ..shader = null
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.6;
    for (final offset in [2.0, 0.0]) {
      final path = star.shift(Offset(0, offset));
      p.color = offset == 0 ? const Color(0xFFFFF4B6) : const Color(0xFFB96411);
      canvas.drawPath(path, p..style = PaintingStyle.stroke);
      canvas.drawPath(path, p..style = PaintingStyle.fill);
    }
    canvas.drawArc(
      rect.deflate(1.6),
      -2.6,
      1.48,
      false,
      p
        ..color = Colors.white
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_Coin old) => old.burst != burst;
}

class _Sparkles extends CustomPainter {
  const _Sparkles(this.burst);
  final double burst;
  @override
  void paint(Canvas canvas, Size size) {
    if (burst == 0 || burst > .65) return;
    final random = math.Random(43);
    final p = Paint();
    const palette = [_gold, _mint, Color(0xFFFFEDAC)];
    for (int i = 0; i < 46; i++) {
      final age = (burst * 2.6 - random.nextDouble() * .18).clamp(0.0, 1.0);
      final a = random.nextDouble();
      final x = (i.isEven ? 60 : 320) + (random.nextDouble() - .5) * 190 * age;
      final y = 32 - (152 + a * 225) * age + 205 * age * age;
      final opacity = math.sin(math.pi * age);
      p.color = palette[i % 3].withValues(alpha: opacity);
      if (i % 4 == 0) {
        canvas.drawPath(_star(2 + a * 3).shift(Offset(x, y)), p);
      } else {
        canvas.drawCircle(Offset(x, y), .68 + a * 1.39, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Sparkles old) => old.burst != burst;
}
