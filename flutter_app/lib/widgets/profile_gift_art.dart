import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/profile_gifts.dart';
import 'gift_stage.dart';

const _tau = math.pi * 2;
const _amber = Color(0xffffdf93);
const _white = Color(0xfffffff5);

extension GiftPalette on ProfileGift {
  Color get ink => const [
    Color(0xff914509),
    Color(0xff8c203c),
    Color(0xff01543c),
    Color(0xff4f2c86),
  ][index];
  Color get tint => const [
    Color(0xffffe3a2),
    Color(0xffffc6c7),
    Color(0xffa1ecd6),
    Color(0xffd2c1ff),
  ][index];
  Color get night => const [
    Color(0xff25100c),
    Color(0xff230c22),
    Color(0xff031921),
    Color(0xff0e0c2d),
  ][index];
  Color get haze => const [
    Color(0xff903a14),
    Color(0xff851443),
    Color(0xff07604d),
    Color(0xff4d2390),
  ][index];
  Color get accent => const [
    Color(0xffffdd81),
    Color(0xffffd073),
    Color(0xff99ffda),
    Color(0xffd8beff),
  ][index];
  BoxDecoration get sky => BoxDecoration(
    gradient: RadialGradient(
      center: const Alignment(0, -.24),
      radius: .86,
      colors: [haze, night, const Color(0xff060f1a)],
    ),
  );
}

/// A single clock drives the artwork and both particle layers. Repainting
/// stays local to the stage. No frame-by-frame rebuild of the profile.
class ProfileGiftArt extends StatefulWidget {
  const ProfileGiftArt(
    this.kind, {
    super.key,
    this.hero = false,
    this.reveal = false,
    this.animate = true,
  });
  final ProfileGift kind;
  final bool hero, reveal, animate;
  @override
  State<ProfileGiftArt> createState() => _ProfileGiftArtState();
}

class _ProfileGiftArtState extends State<ProfileGiftArt>
    with TickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1550),
  );
  late final _frames = Listenable.merge([_intro, _loop]);
  bool? _moving;

  void _sync() {
    final move = widget.animate && !MediaQuery.disableAnimationsOf(context);
    if (_moving == move) return;
    _moving = move;
    if (!move) {
      _loop.stop();
      _intro.value = 1;
    } else {
      _loop.repeat();
      if (widget.reveal) {
        _intro.forward(from: 0);
      } else {
        _intro.value = 1;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ProfileGiftArt old) {
    super.didUpdateWidget(old);
    if (old.reveal != widget.reveal) _moving = null;
    _sync();
  }

  @override
  void dispose() {
    _loop.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: LayoutBuilder(
      builder: (context, b) {
        final size = math.min(b.maxWidth, b.maxHeight);
        final side = size * (widget.hero ? .758 : .85);
        final kind = widget.kind;
        final art = Image.asset(
          kind.asset,
          width: side,
          height: side,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
        );
        return Center(
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _GiftPainter(
                kind,
                widget.hero,
                false,
                _loop,
                _intro,
                _frames,
              ),
              foregroundPainter: _GiftPainter(
                kind,
                widget.hero,
                true,
                _loop,
                _intro,
                _frames,
              ),
              child: AnimatedBuilder(
                animation: _frames,
                child: art,
                builder: (context, child) {
                  final show = _intro.value;
                  final f = Curves.easeOutBack.transform(
                    const Interval(.54, 1).transform(show),
                  );
                  final y =
                      side *
                      (.017 * math.sin(_loop.value * _tau * 4 + kind.index) -
                          (widget.hero ? .035 : 0));
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      if (show < .81)
                        Opacity(
                          opacity: 1 - const Interval(.53, .81).transform(show),
                          child: Transform.scale(
                            scale:
                                .7 +
                                .3 *
                                    Curves.easeOutBack.transform(
                                      const Interval(0, .32).transform(show),
                                    ),
                            child: GiftBoxFrame(
                              tile: size * .86,
                              frame:
                                  24 +
                                  (24 *
                                          const Interval(
                                            .21,
                                            .73,
                                          ).transform(show))
                                      .floor(),
                            ),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(0, y + (1 - f) * side * .24),
                        child: Transform.scale(scale: f, child: child),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _GiftPainter extends CustomPainter {
  _GiftPainter(
    this.kind,
    this.hero,
    this.front,
    this.loop,
    this.intro,
    Listenable ticks,
  ) : super(repaint: ticks);
  final ProfileGift kind;
  final bool hero, front;
  final Animation<double> loop, intro;
  final _brush = Paint();

  @override
  bool shouldRepaint(_GiftPainter old) =>
      old.kind != kind ||
      old.hero != hero ||
      old.front != front ||
      old.loop != loop;

  void _spark(Canvas c, Offset center, double r, Color color) {
    final x = center.dx, y = center.dy;
    final p = Path()
      ..moveTo(x, y - r)
      ..quadraticBezierTo(x + r * .12, y - r * .1, x + r, y)
      ..quadraticBezierTo(x + r * .1, y + r * .1, x, y + r)
      ..quadraticBezierTo(x - r * .1, y + r * .1, x - r, y)
      ..quadraticBezierTo(x - r * .1, y - r * .1, x, y - r)
      ..close();
    c.drawPath(p, _brush..color = color);
  }

  void _orb(Canvas c, Offset center, double r, Color color) {
    final rect = Rect.fromCircle(center: center, radius: r);
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(rect),
    );
  }

  void _oval(Canvas c, double w, double h, double y, Color color) {
    c.drawOval(
      Rect.fromCenter(center: Offset(0, y), width: w, height: h),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color,
    );
  }

  void _orbit(Canvas c, double a, double slope) {
    c.save();
    c.translate(0, 13);
    c.rotate(slope);
    final rect = Rect.fromCenter(center: Offset.zero, width: 348, height: 90);
    if (!front) {
      c.drawArc(
        rect,
        math.pi,
        math.pi,
        false,
        Paint()
          ..color = _amber.withValues(alpha: .38)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    for (int j = 0; j < 3; j++) {
      final h = a + j * _tau / 3;
      final depth = math.sin(h);
      if (front != (depth > 0)) continue;
      final x = 174 * math.cos(h);
      if (front && x.abs() < 89) continue;
      final offset = Offset(x, 45 * depth);
      final r = 6 + depth * 2;
      if (j == 0) {
        _orb(c, offset, 2 * r, const Color(0x9effb844));
        _spark(c, offset, r, _white);
      } else {
        c.drawCircle(
          offset,
          r * .72,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-.35, -.4),
              radius: .82,
              colors: [_white, _amber, Color(0xffb6610f)],
            ).createShader(Rect.fromCircle(center: offset, radius: r * .72)),
        );
      }
    }
    c.restore();
  }

  void _accent(Canvas c, double angle) {
    switch (kind) {
      case ProfileGift.rose:
        for (int j = 0; j < 14; j++) {
          final u = (angle * 4 / _tau + j * .317) % 1;
          c.save();
          c.translate(
            (j.isEven ? 1 : -1) * (118 + 39 * math.sin(j * 2.7)) +
                18 * math.sin(u * _tau),
            390 * (u - .5),
          );
          c.rotate(u * _tau + j);
          final radius = math.sin(u * math.pi) * (6 + j % 6);
          c.drawOval(
            Rect.fromCenter(
              center: Offset.zero,
              width: radius,
              height: radius * (.31 + math.cos(j + u * _tau).abs()),
            ),
            _brush..color = j % 3 == 1 ? _amber : const Color(0xffeeb450),
          );
          c.restore();
        }
      case ProfileGift.crown:
        _orb(
          c,
          const Offset(0, -10),
          36,
          Color.fromRGBO(255, 40, 74, .30 + .18 * math.sin(angle * 7)),
        );
        for (int j = -2; j <= 2; j++) {
          final x = j * .5;
          final s = math
              .pow(.5 + .5 * math.sin(angle * 7 - j * 1.2), 8)
              .toDouble();
          final p = Offset(x * 133, -124 + 84 * math.sqrt(x.abs()));
          _spark(c, p, 18 * s, _white);
        }
      case ProfileGift.dragon:
        for (int j = 0; j < 32; j++) {
          final t = (angle * 4 / _tau) % 1 * 2 - j / 40;
          if (t <= 0 || t >= 1) continue;
          final p = Offset(
            -72 - 109 * t,
            -48 +
                14 * math.sin(5.6 * t) -
                78 * t * t +
                22 * t * math.sin(j * 5),
          );
          final r = math.sin(t * math.pi);
          if (j % 4 == 0) {
            _spark(c, p, 8 * r, _amber);
          } else {
            _orb(c, p, 11 * r, const Color(0x7436ffdc));
            c.drawCircle(p, 2.25 * r, _brush..color = _white);
          }
        }
      case ProfileGift.galaxy:
        _orb(
          c,
          const Offset(0, -8),
          52,
          Color.fromRGBO(255, 228, 153, .41 + .31 * math.cos(angle * 7)),
        );
    }
  }

  @override
  void paint(Canvas c, Size size) {
    final angle = loop.value * _tau;
    final opening = intro.value;
    final u = const Interval(.54, 1).transform(opening);
    final pulse = math.sin(4 * angle + kind.index);
    c.save();
    c.translate(size.width * .5, size.height * .5);
    c.scale(size.width / 400);
    if (!front) {
      if (hero) {
        _orb(c, Offset.zero, 208, kind.accent.withValues(alpha: .19));
        c.save();
        c.rotate(angle);
        for (int j = 0; j < 15; j++) {
          c.rotate(_tau / 15);
          c.drawPath(
            Path()
              ..lineTo(-22, -204)
              ..lineTo(22, -204)
              ..close(),
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0x19ffffff), Color(0x00ffffff)],
              ).createShader(const Rect.fromLTWH(-25, -204, 50, 204)),
          );
        }
        c.restore();
        for (int k = 0; k < 3; k++) {
          _oval(
            c,
            222 + k * 37,
            31 + k * 8,
            158 + k * 3,
            kind.accent.withValues(alpha: .48 - .11 * k),
          );
        }
      } else {
        c.drawOval(
          const Rect.fromLTWH(-102, 157, 204, 26),
          _brush..color = kind.ink.withValues(alpha: .09),
        );
      }
      for (int j = 0; j < (hero ? 48 : 12); j++) {
        final p = Offset(
          382 * math.sin(j * 2.42) * .5,
          375 * math.cos(3.27 * j) * .5,
        );
        final starColor = (hero ? _amber : kind.ink).withValues(
          alpha: .5 + .31 * math.sin(angle * 4 + j),
        );
        if (j % 3 == 0) {
          _spark(
            c,
            p,
            (hero ? 4 : 9) * (1 + .55 * math.cos(angle * 5 + j)),
            starColor,
          );
        } else {
          c.drawCircle(p, hero ? 1.1 : 3, _brush..color = starColor);
        }
      }
    }
    if (front && u > 0 && u < 1) {
      _orb(c, Offset.zero, 175, kind.accent.withValues(alpha: 1 - u));
      for (int j = 0; j < 40; j++) {
        final r = (110 + j % 7 * 19) * Curves.easeOut.transform(u);
        _spark(
          c,
          Offset(r * math.cos(j * 2.39), r * math.sin(j * 2.39) + 36 * u * u),
          7 * (1 - u),
          j.isEven ? _amber : _white,
        );
      }
    }
    if (opening > .8) {
      c.translate(0, 5 * pulse - (hero ? 10 : 0));
      if (hero) {
        if (kind == ProfileGift.galaxy || kind == ProfileGift.dragon) {
          _orbit(c, angle * 2, -.31 + .08 * pulse);
        }
        if (kind == ProfileGift.galaxy) _orbit(c, -angle * 3, .39);
        if (front) _accent(c, angle);
      }
      if (front) {
        const spots = [
          [Offset(49, -92), Offset(-60, -92), Offset(6, 76), Offset(84, 51)],
          [Offset(1, -57), Offset(-91, -76), Offset(90, -78), Offset(6, 68)],
          [Offset(-58, 13), Offset(-14, -112), Offset(58, 78), Offset(63, -56)],
          [Offset(-80, -77), Offset(72, 30), Offset(0, -9), Offset(-105, 72)],
        ];
        for (final (j, p) in spots[kind.index].indexed) {
          final v = math
              .pow(.5 + .5 * math.cos(angle * 6 - 1.68 * j - kind.index), 9)
              .toDouble();
          if (v < .06) continue;
          final pos = p * (hero ? 1.0 : 1.12);
          final s = (hero ? 13.0 : 21.0) * v;
          _orb(c, pos, s * 1.67, const Color(0xbbffde78));
          _spark(c, pos, s, _white);
        }
      }
    }
    c.restore();
  }
}
