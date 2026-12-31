import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ak_icon.dart';
import '../data/mods.dart';
import 'gold_seal.dart';
import 'marks.dart';
import 'honor_art.dart';

/// A moderator's marks, the same as the website's (css "VIP", app.modBadge,
/// app.gname): the name in metal gold with a glint that crosses it every few
/// seconds, a gold VIP plate after it (a light slides over it, two sparkles
/// take turns, a soft glow breathes behind), and «مشرف» in a gold tag.

/// One slow clock for all the marks on a screen part.
mixin SlowClock<T extends StatefulWidget> on State<T>, TickerProvider {
  Duration get period;
  late final AnimationController clock = AnimationController(
    vsync: this,
    duration: period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.repeat();
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }
}

/// [text] painted in gold; a narrow glint crosses it from right to left
/// (the way it is read) every 5 seconds and rests in between.
class GoldName extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  const GoldName(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  @override
  State<GoldName> createState() => _GoldNameState();
}

class _GoldNameState extends State<GoldName>
    with SingleTickerProviderStateMixin, SlowClock {
  @override
  Duration get period => const Duration(seconds: 5);

  @override
  Widget build(BuildContext context) {
    final text = Text(
      widget.text,
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      style: (widget.style ?? const TextStyle()).copyWith(
        color: Colors.white,
        shadows: const [
          Shadow(
            color: Color(0x386E4600),
            offset: Offset(0, .6),
            blurRadius: .6,
          ),
        ],
      ),
    );
    final gold = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFFD9A93A),
          Color(0xFFB98411),
          Color(0xFF8A5A03),
          Color(0xFFA87414),
          Color(0xFFC99A35),
        ],
        stops: [0, .38, .58, .78, 1],
      ).createShader(r),
      child: text,
    );
    return RepaintBoundary(
      child: Stack(
        children: [
          gold,
          // the glint: the same letters, lit only under a narrow moving band
          Positioned.fill(
            child: AnimatedBuilder(
              animation: clock,
              builder: (context, child) {
                // it runs in the first 45% of the cycle, then rests
                final p = Curves.easeInOutCubic.transform(
                  (clock.value / .45).clamp(0.0, 1.0),
                );
                if (p <= 0 || p >= 1) return const SizedBox.shrink();
                return ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (r) {
                    // from right to left, tilted like the website's 105°
                    final c = 1.2 - 1.4 * p, w = .09;
                    return LinearGradient(
                      begin: const Alignment(-1, -.3),
                      end: const Alignment(1, .3),
                      colors: const [
                        Color(0x00FFF6D6),
                        Color(0x00FFF6D6),
                        Color(0xF2FFF6D6),
                        Color(0xFFFFFFFF),
                        Color(0xF2FFF6D6),
                        Color(0x00FFF6D6),
                        Color(0x00FFF6D6),
                      ],
                      stops: [
                        0,
                        (c - w).clamp(0.0, 1.0),
                        (c - w * .12).clamp(0.0, 1.0),
                        c.clamp(0.0, 1.0),
                        (c + w * .12).clamp(0.0, 1.0),
                        (c + w).clamp(0.0, 1.0),
                        1,
                      ],
                    ).createShader(r);
                  },
                  child: child,
                );
              },
              child: text,
            ),
          ),
        ],
      ),
    );
  }
}

/// The gold VIP plate. The plate and its glow are drawn once; only the light
/// that slides over it and two sparkles move, and the glow only fades in and
/// out, so it costs next to nothing per frame.
class VipBadge extends StatefulWidget {
  /// Height of the plate.
  final double height;
  const VipBadge({super.key, this.height = 20});

  @override
  State<VipBadge> createState() => _VipBadgeState();
}

class _VipBadgeState extends State<VipBadge>
    with SingleTickerProviderStateMixin, SlowClock {
  @override
  Duration get period => const Duration(seconds: 4);

  late final Animation<double> _glow = clock.drive(_Breath());

  @override
  Widget build(BuildContext context) {
    final h = widget.height, size = Size(h * 2.75, h);
    return Semantics(
      label: 'مشرف',
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: FadeTransition(
                opacity: _glow,
                child: RepaintBoundary(child: CustomPaint(painter: _VipGlow())),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(size: size, painter: _VipPlate()),
            ),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: VipLight(clock)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The glow breathes on a slow sine.
class _Breath extends Animatable<double> {
  @override
  double transform(double t) => .3 + .7 * (.5 + .5 * math.sin(t * 2 * math.pi));
}

RRect _plate(Size s) =>
    RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2));

class _VipGlow extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final h = s.height;
    canvas.drawRRect(
      _plate(s).inflate(h * .18),
      Paint()
        ..color = const Color(0x73FFCC4D)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * .35),
    );
  }

  @override
  bool shouldRepaint(_VipGlow old) => false;
}

class _VipPlate extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final h = s.height;
    final rr = _plate(s);
    canvas.drawRRect(
      rr.shift(Offset(0, h * .12)),
      Paint()
        ..color = const Color(0x66C88C14)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * .25),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF4C8),
            Color(0xFF9A6408),
            Color(0xFFFFE9A6),
            Color(0xFF7C4C00),
          ],
          stops: [0, .35, .55, 1],
        ).createShader(Offset.zero & s),
    );
    canvas.drawRRect(
      rr.deflate(h * .075),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFF7D6),
            Color(0xFFF7D57A),
            Color(0xFFE2AE35),
            Color(0xFFC38A17),
            Color(0xFFE5B445),
            Color(0xFFFBE6A2),
          ],
          stops: [0, .24, .49, .51, .76, 1],
        ).createShader(Offset.zero & s),
    );
    // crown + VIP, left to right
    const ink = Color(0xFF3D2600);
    final cx = h * .5, cw = h * .62, top = h * .26, bot = h * .7;
    final crown = Path()
      ..moveTo(cx, top + h * .1)
      ..lineTo(cx + cw * .25, top + h * .26)
      ..lineTo(cx + cw * .5, top)
      ..lineTo(cx + cw * .75, top + h * .26)
      ..lineTo(cx + cw, top + h * .1)
      ..lineTo(cx + cw * .9, bot)
      ..lineTo(cx + cw * .1, bot)
      ..close();
    canvas.drawPath(crown, Paint()..color = ink);
    canvas.drawLine(
      Offset(cx + cw * .1, bot + h * .1),
      Offset(cx + cw * .9, bot + h * .1),
      Paint()
        ..color = ink
        ..strokeWidth = h * .075
        ..strokeCap = StrokeCap.round,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: 'VIP',
        style: TextStyle(
          color: ink,
          fontSize: h * .5,
          fontWeight: FontWeight.w900,
          letterSpacing: h * .08,
          height: 1,
          shadows: const [
            Shadow(color: Color(0xD9FFF6D6), offset: Offset(0, 1)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx + cw + h * .2, (h - tp.height) / 2 + h * .02));
  }

  @override
  bool shouldRepaint(_VipPlate old) => false;
}

/// The light that slides across (first 45% of the cycle, then rest) and the
/// two sparkles that take turns. Nothing is drawn while it rests.
class VipLight extends CustomPainter {
  final Animation<double> clock;
  VipLight(this.clock) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size s) {
    final t = clock.value, h = s.height;
    final p = Curves.easeInOutCubic.transform((t / .45).clamp(0.0, 1.0));
    if (p > 0 && p < 1) {
      canvas.save();
      canvas.clipRRect(_plate(s).deflate(h * .075));
      final x = -s.width * .6 + s.width * 1.8 * p;
      final band = Path()
        ..moveTo(x + h * .35, -2)
        ..lineTo(x + h * .35 + s.width * .3, -2)
        ..lineTo(x - h * .35 + s.width * .3, h + 2)
        ..lineTo(x - h * .35, h + 2)
        ..close();
      canvas.drawPath(
        band,
        Paint()
          ..shader =
              LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: 0),
                  Colors.white.withValues(alpha: .9),
                  Colors.white.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromLTWH(x - h * .35, 0, s.width * .3 + h * .7, h),
              ),
      );
      canvas.restore();
    }
    void spark(Offset c, double r, double delay) {
      final q = ((t - delay) % 1 + 1) % 1;
      if (q > .26) return;
      final a = q < .12 ? q / .12 : 1 - (q - .12) / .14;
      final rr = r * (.2 + .8 * a);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(q / .26 * math.pi / 2);
      final star = Path()
        ..moveTo(0, -rr)
        ..lineTo(rr * .2, -rr * .2)
        ..lineTo(rr, 0)
        ..lineTo(rr * .2, rr * .2)
        ..lineTo(0, rr)
        ..lineTo(-rr * .2, rr * .2)
        ..lineTo(-rr, 0)
        ..lineTo(-rr * .2, -rr * .2)
        ..close();
      canvas.drawPath(
        star,
        Paint()..color = Colors.white.withValues(alpha: a.clamp(0.0, 1.0)),
      );
      canvas.restore();
    }

    spark(Offset(s.width - h * .45, h * .1), h * .32, .475);
    spark(Offset(h * 1.1, h * .95), h * .23, .625);
  }

  @override
  bool shouldRepaint(VipLight old) => old.clock != clock;
}

/// «مشرف» in a small gold-edged tag, with a shield and tick.
class ModTag extends StatelessWidget {
  /// On a coloured background the tag is light.
  final bool light;
  const ModTag({super.key, this.light = false});

  @override
  Widget build(BuildContext context) {
    final fg = light ? const Color(0xFFFFEDB5) : const Color(0xFF8A5B00);
    // a fixed height with the icon and the word both centred in it, so it
    // sits level with the grade chip beside it
    return Container(
      height: 20,
      padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 8, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: light
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x61FFECAA), Color(0x2EF0BE46)],
              ),
        color: light ? const Color(0x24FFEDB5) : null,
        border: Border.all(
          color: light ? const Color(0x80FFEDB5) : const Color(0x73CD9623),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AkIcon(
            Icons.verified_user_rounded,
            size: 13,
            color: light ? fg : const Color(0xFFC9911A),
          ),
          const SizedBox(width: 4),
          Text(
            'مشرف',
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
            ),
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              height: 1,
              leadingDistribution: TextLeadingDistribution.even,
            ),
          ),
        ],
      ),
    );
  }
}

/// «مشرف» (with a gap before it) when [uid] is a moderator, else nothing.
class ModTagIf extends StatelessWidget {
  final String? uid;
  const ModTagIf({super.key, required this.uid});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (context, _) => ModStore.instance.isMod(uid)
        ? const Padding(
            padding: EdgeInsetsDirectional.only(start: 4),
            child: ModTag(),
          )
        : const SizedBox.shrink(),
  );
}

/// A student's name: plain for most, gold with the VIP plate for a
/// moderator (who [ModStore] knows). [tag] adds «مشرف» on the line under it.
class ModName extends StatelessWidget {
  final String? uid;
  final String name;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final bool tag, center, showHonor;

  /// Shown after the name (the blue tick, «(أنت)»).
  final List<Widget> trailing;
  const ModName({
    super.key,
    required this.uid,
    required this.name,
    this.style,
    this.textAlign,
    this.maxLines,
    this.tag = false,
    this.showHonor = true,
    this.center = false,
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (context, _) {
      final mod = ModStore.instance.isMod(uid);
      final n = mod
          ? GoldName(
              name,
              style: style,
              textAlign: textAlign,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
            )
          : Text(
              name,
              style: style,
              textAlign: textAlign,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
            );
      final size = (style?.fontSize ?? 14) * 1.3;
      return Wrap(
        alignment: center ? WrapAlignment.center : WrapAlignment.start,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: [
          n,
          if (ModStore.instance.isPremium(uid))
            GoldSeal(size: size.clamp(15.0, 22.0)),
          if (mod) VipBadge(height: size.clamp(16.0, 22.0)),
          if (ModStore.instance.isCheat(uid))
            CheatBadge(height: size.clamp(17.0, 22.0)),
          if (ModStore.instance.isBanned(uid)) const BanTag(),
          ...trailing,
          if (showHonor) HonorMark(uid: uid),
          if (mod && tag)
            SizedBox(
              width: double.infinity,
              child: Align(
                alignment: center
                    ? Alignment.center
                    : AlignmentDirectional.centerStart,
                child: const ModTag(),
              ),
            ),
        ],
      );
    },
  );
}
