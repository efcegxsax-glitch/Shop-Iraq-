import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ak_icon.dart';

const _mint = Color(0xff86f4bf);
const _gold = Color(0xffffdf8b);
const _tau = math.pi * 2;
const _coin = 'assets/gift/coin.webp';
const _present = 'assets/gift/present.webp';

class GiftBanner extends StatelessWidget {
  const GiftBanner({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    clipBehavior: Clip.antiAlias,
    borderRadius: BorderRadius.circular(24),
    child: Ink(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xff073735), Color(0xff047355)],
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 15),
          child: Row(
            children: [
              Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [Color(0x6658ffc7), Colors.transparent],
                      ),
                    ),
                    child: SizedBox.square(dimension: 80),
                  ),
                  AkIcon.art(AkArt.giftQr, size: 80),
                  const Positioned(
                    top: 0,
                    left: 0,
                    child: Icon(Icons.auto_awesome, size: 15, color: _gold),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'باركود هدية',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 5),
                    Text(
                      'امسح الرمز واستلم نقاطك',
                      style: TextStyle(color: Color(0xffcefce5), fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  border: Border.all(color: Colors.white24),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.qr_code_scanner_rounded,
                  color: _mint,
                  size: 26,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class GiftCoin extends StatelessWidget {
  const GiftCoin({super.key, required this.size});
  final double size;
  @override
  Widget build(BuildContext context) =>
      Image.asset(_coin, width: size, height: size, excludeFromSemantics: true);
}

/// Shared opening animation for point codes and gifts between friends.
class GiftBoxFrame extends StatelessWidget {
  const GiftBoxFrame({super.key, required this.tile, required this.frame});
  final double tile;
  final int frame;
  @override
  Widget build(BuildContext context) => Image.asset(
    _present,
    scale: 288 / tile,
    fit: BoxFit.none,
    width: tile,
    height: tile,
    alignment: Alignment((frame % 7) / 3 - 1, (frame ~/ 7) / 3 - 1),
    excludeFromSemantics: true,
    filterQuality: FilterQuality.low,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => AkIcon.art(AkArt.giftQr, size: tile * .715),
  );
}

/// One texture for the 3D gift. Frames 0..23 loop, then 24..48 open the lid.
/// The playback clock is shared with the balance and respects reduced motion.
class GiftStage extends StatelessWidget {
  const GiftStage({
    super.key,
    required this.clock,
    required this.reward,
    required this.side,
  });
  final Animation<double> clock;
  final bool reward;
  final double side;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: side,
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, _) {
          final t = clock.value;
          final phase = t * _tau;
          final tile = side * .91;
          final frame = reward
              ? 24 + (24 * const Interval(0, .39).transform(t)).floor()
              : (t * 24 * 4).floor() % 24;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _StageLight(phase, reward)),
              ),
              Transform.translate(
                offset: Offset(
                  0,
                  side * (reward ? -.066 : -.092 + .014 * math.sin(phase * 4)),
                ),
                child: GiftBoxFrame(tile: tile, frame: frame),
              ),
              if (!reward)
                for (final (x, y, r, k) in const [
                  (-.36, -.02, .118, -.3),
                  (.33, -.25, .105, .4),
                  (.34, .24, .083, -.22),
                ])
                  Transform.translate(
                    offset: Offset(
                      side * (x + .017 * math.sin(phase * 2 + x)),
                      side * (y + .027 * math.cos(phase * 3 + y * 6)),
                    ),
                    child: Transform.rotate(
                      angle: k + math.cos(phase * 2 + x) * .2,
                      child: GiftCoin(size: r * side),
                    ),
                  )
              else ...[
                if (t > .1)
                  Positioned.fill(child: CustomPaint(painter: _Celebration(t))),
                for (var i = 0; i < 9; i++) _flyingCoin(t, i),
              ],
            ],
          );
        },
      ),
    ),
  );

  Widget _flyingCoin(double t, int i) {
    final v = (t - .12 - i * .034) / .51;
    if (v <= 0 || v >= 1) return const SizedBox.shrink();
    final u = Curves.easeOut.transform((v * 2).clamp(0, 1));
    final land = Curves.easeInOut.transform((v * 2 - 1).clamp(0, 1));
    final far = Offset(
      (i.isEven ? 1 : -1) * (.23 + .20 * math.sin(i * 7).abs()),
      -.44 + .13 * (i % 5),
    );
    final p = Offset.lerp(
      Offset.lerp(const Offset(0, -.04), far, u),
      const Offset(-.32, -.6),
      land,
    )!;
    final s = side * (.105 + .013 * (i % 4)) * u * (1 - .55 * land);
    return Transform.translate(
      offset: (p - Offset(0, .08 * math.sin(v * _tau).abs())) * side,
      child: Opacity(
        opacity: 1 - land * land,
        child: Transform.rotate(
          angle: v * 4 + i,
          child: Transform.scale(
            scaleX: .18 + .82 * math.cos(v * _tau + i).abs(),
            child: GiftCoin(size: s),
          ),
        ),
      ),
    );
  }
}

class _StageLight extends CustomPainter {
  const _StageLight(this.phase, this.reward);
  final double phase;
  final bool reward;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 360);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          reward ? const Color(0x99ffdf83) : const Color(0x802eed92),
          const Color(0x3017d988),
          const Color(0x0007b88e),
        ],
      ).createShader(const Rect.fromLTWH(-180, -180, 360, 360));
    canvas.drawCircle(Offset.zero, 180, glow);
    if (reward) {
      final ray = Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x88ffe484), Color(0x00ffdf8a)],
        ).createShader(const Rect.fromLTWH(-180, -180, 360, 360));
      canvas.save();
      canvas.rotate(phase * .27);
      for (var i = 0; i < 12; i++) {
        canvas.rotate(_tau / 12);
        canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..lineTo(-22, -180)
            ..lineTo(22, -180)
            ..close(),
          ray,
        );
      }
      canvas.restore();
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.rotate([0.0, .6, -.54][i]);
      final r = 144.0 + i * 11;
      final oval = Rect.fromCenter(
        center: Offset.zero,
        width: r * 2,
        height: i == 0 ? r * 2 : r * 1.61,
      );
      final angle = phase * (i == 1 ? -1 : 1) + i * 2.1;
      canvas.drawOval(oval, stroke..color = const Color(0x3672daa4));
      canvas.drawArc(
        oval,
        angle - .63,
        .63,
        false,
        stroke..color = const Color(0x8fe7ffd4),
      );
      final star = Offset(
        math.cos(angle) * r,
        math.sin(angle) * oval.height / 2,
      );
      _star(canvas, star, 7);
      canvas.restore();
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(0, 132),
          width: 175 + i * 42,
          height: 22 + i * 4,
        ),
        stroke..color = const Color(0x5579fcb8),
      );
    }
    for (var i = 0; i < 35; i++) {
      final a = i * 2.4, r = 124 + i % 7 * 9;
      final p = Offset(r * math.cos(a), r * math.sin(a) * .9);
      _star(
        canvas,
        p,
        (i % 4 == 0 ? 5 : 1.9) * (1 + .42 * math.sin(i + phase * 3)),
      );
    }
  }

  @override
  bool shouldRepaint(_StageLight old) =>
      old.phase != phase || old.reward != reward;
}

void _star(Canvas canvas, Offset p, double r) {
  final x = p.dx, y = p.dy;
  canvas.drawPath(
    Path()
      ..moveTo(x, y - r)
      ..quadraticBezierTo(x, y, x + r, y)
      ..quadraticBezierTo(x, y, x, y + r)
      ..quadraticBezierTo(x, y, x - r, y)
      ..quadraticBezierTo(x, y, x, y - r),
    Paint()..color = _gold,
  );
}

class _Celebration extends CustomPainter {
  const _Celebration(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 360);
    _star(canvas, Offset(0, -21 + math.sin(t * 14) * 4), 18);
    _star(canvas, const Offset(28, -24), 8);
    for (var i = 0; i < 44; i++) {
      final u = (t - .1 - (i % 7) * .023) / (.58 + .06 * (i % 4));
      if (u <= 0 || u >= 1) continue;
      final x =
          (i.isEven ? 1 : -1) *
          (65 + 142 * math.cos(i).abs()) *
          Curves.easeOut.transform(u);
      final y = 550 * u * u - (290 + 302 * math.sin(i * 7).abs()) * u - 15;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(i + u * 10);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-1.6, -4, 3.2, 8),
          const Radius.circular(1),
        ),
        Paint()
          ..color = [
            _gold,
            _mint,
            Colors.white,
          ][i % 3].withValues(alpha: math.sin(u * math.pi)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Celebration old) => old.t != t;
}
