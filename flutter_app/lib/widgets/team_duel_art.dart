import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

String duelAsset(String name) => 'assets/images/duel_$name.webp';

Widget duelImage(String name) => Image.asset(
  duelAsset(name),
  fit: BoxFit.fill,
  excludeFromSemantics: true,
  gaplessPlayback: true,
  filterQuality: FilterQuality.medium,
);

class TeamDuelBanner extends StatelessWidget {
  const TeamDuelBanner({super.key, required this.onOpen});
  final void Function(BuildContext) onOpen;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: const Color(0xff061d14),
      borderRadius: BorderRadius.circular(21),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(context),
        child: Row(
          children: [
            Expanded(
              flex: 46,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'تحدّي الأصدقاء',
                        style: TextStyle(
                          fontSize: 22,
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const Text(
                      'فريق ضد فريق',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xffffe9a2), Color(0xffefb334)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 16,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'ادخل التحدّي',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: Color(0xff38210a),
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Expanded(
              flex: 54,
              child: DuelArt(progress: AlwaysStoppedAnimation(1), mini: true),
            ),
          ],
        ),
      ),
    ),
  );
}

double _interval(double t, double start, double end) =>
    ((t - start) / (end - start)).clamp(0.0, 1.0);

/// One timeline, no video or continuously running particle system. Positions
/// use the same 916-unit coordinates as the animation prototype.
class DuelArt extends StatelessWidget {
  const DuelArt({super.key, required this.progress, this.mini = false});
  final Animation<double> progress;
  final bool mini;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: AspectRatio(
        aspectRatio: 916 / (mini ? 518 : 624),
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: 916,
              height: 624,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  duelImage('river'),
                  AnimatedBuilder(
                    animation: progress,
                    builder: (_, _) => _layers(progress.value),
                  ),
                  if (mini)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.transparent, Color(0xff061d14)],
                          stops: [.85, 1],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Widget _layers(double value) {
    final t = value * 1.5;
    Widget shield(int h) {
      final a = _interval(t, h == 1 ? .06 : .10, .78);
      final v = Curves.easeOutBack.transform(a);
      final delta = 1 - v;
      return Positioned(
        left: 310 + h * (293 + delta * 336),
        top: 133 + 38 * delta,
        width: 296,
        height: 352,
        child: Opacity(
          opacity: _interval(a, 0, .34),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .001)
              ..rotateY(-h * .87 * delta)
              ..rotateZ(h * .10 * delta),
            child: duelImage(h == 1 ? 'falcon' : 'lion'),
          ),
        ),
      );
    }

    Widget blade(int h) {
      final a = _interval(t, h == 1 ? .35 : .32, .868);
      final v = Curves.easeInOutCubic.transform(a);
      final shift = 1 - v;
      return Positioned(
        left: 255,
        top: 108,
        width: 417,
        height: 459,
        child: Opacity(
          opacity: _interval(a, 0, .45),
          child: Transform(
            origin: const Offset(203, 219),
            transform: Matrix4.diagonal3Values(h.toDouble(), 1, 1),
            child: Transform.translate(
              offset: Offset(
                shift * 67,
                shift * 127 + math.sin(v * math.pi) * 56,
              ),
              child: Transform.rotate(
                angle: shift * .85,
                origin: const Offset(377, 413),
                alignment: Alignment.topLeft,
                child: duelImage('blade'),
              ),
            ),
          ),
        ),
      );
    }

    final punch = _interval(t, .79, 1.17);
    return Stack(
      clipBehavior: Clip.none,
      textDirection: TextDirection.ltr,
      children: [
        shield(-1),
        shield(1),
        blade(-1),
        blade(1),
        if (t > .7 && t < 1.5)
          Positioned.fill(child: CustomPaint(painter: _Sparks(t))),
        Positioned(
          left: 355,
          top: 257,
          width: 208,
          height: 148,
          child: Opacity(
            opacity: _interval(t, .79, .93),
            child: Transform.scale(
              scale: 1 + .44 * (1 - Curves.easeOutBack.transform(punch)),
              child: duelImage('vs'),
            ),
          ),
        ),
      ],
    );
  }
}

class _Sparks extends CustomPainter {
  final double t;
  _Sparks(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(458, 327);
    final elapsed = t - .81, flash = math.exp(-math.pow(elapsed / .09, 2));
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          Color.fromRGBO(255, 246, 199, flash),
          Color.fromRGBO(255, 167, 28, flash * .44),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: 196));
    canvas.drawCircle(center, 196, glow);
    canvas.drawLine(
      const Offset(130, 327),
      const Offset(786, 327),
      Paint()
        ..color = Color.fromRGBO(255, 238, 171, flash * .85)
        ..strokeWidth = 2.6,
    );
    if (elapsed <= 0) return;
    final brush = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 46; i++) {
      final f = _interval(elapsed, 0, .34 + .073 * (i % 6));
      if (f >= 1) continue;
      final dir = Offset.fromDirection(2.39996 * i);
      final p =
          center +
          dir * ((107 + (i * 17) % 156) * (1 - math.pow(1 - f, 3))).toDouble() +
          Offset(0, 72 * f * f);
      brush.color = Color.fromRGBO(255, 195, 82, 1 - f);
      brush.strokeWidth = 1.8 + i % 3 * .6;
      canvas.drawLine(p, p - dir * (13 * (1 - f)), brush);
    }
  }

  @override
  bool shouldRepaint(_Sparks oldDelegate) => t != oldDelegate.t;
}
