import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/mods.dart';
import 'vip.dart' show SlowClock;

/// The Premium mark: a gold seal with twelve soft bumps and a white tick,
/// painted (not a font or an emoji), so it is the same on every phone. A
/// light crosses it every few seconds.
class GoldSeal extends StatefulWidget {
  final double size;
  const GoldSeal({super.key, this.size = 18});

  @override
  State<GoldSeal> createState() => _GoldSealState();
}

class _GoldSealState extends State<GoldSeal>
    with SingleTickerProviderStateMixin, SlowClock {
  @override
  Duration get period => const Duration(seconds: 5);

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'حساب موثّق Premium',
    excludeSemantics: true,
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: clock,
        builder: (_, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: GoldSealPainter(clock.value),
        ),
      ),
    ),
  );
}

/// The seal's outline: [n] bumps between radius [r] and [rr].
Path sealPath(Offset c, double rr, double r, {int n = 12}) {
  final p = Path();
  const steps = 96;
  for (var i = 0; i <= steps; i++) {
    final a = i / steps * math.pi * 2 - math.pi / 2;
    final k = rr - (rr - r) * (.5 - .5 * math.cos(a * n));
    final o = c + Offset(k * math.cos(a), k * math.sin(a));
    i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
  }
  return p..close();
}

class GoldSealPainter extends CustomPainter {
  /// 0..1: where the passing light is (it shows in the first fifth).
  final double t;
  const GoldSealPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 100;
    canvas.save();
    canvas.scale(s);
    const c = Offset(50, 50);
    final outer = sealPath(c, 48, 42), inner = sealPath(c, 44.5, 39);
    // a soft shadow under it
    canvas.drawPath(
      outer.shift(const Offset(0, 2.5)),
      Paint()
        ..color = const Color(0x738A5A00)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawPath(
      outer,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFF9A5F08), Color(0xFFE6AE3A)],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );
    canvas.drawPath(
      inner,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF1BF),
            Color(0xFFF6C957),
            Color(0xFFDE9F2A),
            Color(0xFFB8770F),
          ],
          stops: [0, .35, .7, 1],
        ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );
    canvas.save();
    canvas.clipPath(inner);
    // the shine on top
    canvas.drawOval(
      const Rect.fromLTWH(10, 4, 68, 36),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: .75),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(const Rect.fromLTWH(10, 4, 68, 36)),
    );
    // the light that crosses it
    final k = t / .2;
    if (k < 1) {
      canvas.save();
      canvas.translate(50, 50);
      canvas.rotate(28 * math.pi / 180);
      final x = -70 + 140 * k;
      final r = Rect.fromLTWH(x - 8, -70, 16, 140);
      canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .7),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(r),
      );
      canvas.restore();
    }
    canvas.restore();
    canvas.drawCircle(
      c,
      30,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: .35),
    );
    final tick = Path()
      ..moveTo(33.5, 51.5)
      ..lineTo(45, 62.5)
      ..lineTo(67, 39);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      tick.shift(const Offset(0, 1.6)),
      pen
        ..strokeWidth = 10
        ..color = const Color(0x597A4A00),
    );
    canvas.drawPath(
      tick,
      pen
        ..strokeWidth = 9
        ..color = Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(GoldSealPainter o) => o.t != t && (o.t < .2 || t < .2);
}

/// The seal when [uid] has Premium now (and the panel shows the mark).
class PremiumMark extends StatelessWidget {
  final String? uid;
  final double size;
  const PremiumMark({super.key, required this.uid, this.size = 18});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (_, _) => ModStore.instance.isPremium(uid)
        ? GoldSeal(size: size)
        : const SizedBox.shrink(),
  );
}

/// Gold for the points of a Premium student: the points he earns come
/// doubled, so they are drawn in gold wherever he sees them. [uid] null is
/// the signed-in student (gold whether or not the panel shows the seal);
/// another student's points are gold only when the panel shows the seal.
class GoldPoints extends StatelessWidget {
  final Widget child;
  final String? uid;
  const GoldPoints({super.key, required this.child, this.uid});

  static const gold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE0B04A), Color(0xFFC48A22), Color(0xFF9C6B12)],
  );

  static bool on(String? uid) => uid == null
      ? ModStore.instance.isPremiumNow(Auth.instance.uid)
      : ModStore.instance.isPremium(uid);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (_, _) => on(uid)
        ? ShaderMask(
            key: const Key('gold-points'),
            blendMode: BlendMode.srcIn,
            shaderCallback: gold.createShader,
            child: child,
          )
        : child,
  );
}
