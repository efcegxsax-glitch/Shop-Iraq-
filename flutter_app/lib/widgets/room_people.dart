import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The people of غرفتي's big room: boys and girls who sit at the long table
/// with their backs to us, looking out of the big window while they study.
/// Each student picks their look ([RoomLook]); [paintPersonBack] draws them
/// in the room, [RoomFace] draws their face for the picker and the chat.

const roomSkins = [
  Color(0xFFF3CFAE),
  Color(0xFFE0AE86),
  Color(0xFFB98059),
  Color(0xFF7E5236),
];
const roomHairs = [
  Color(0xFF1B1511),
  Color(0xFF3B2618),
  Color(0xFF6B4427),
  Color(0xFF8E4B26),
];
const roomHijabs = [
  Color(0xFF1F2C48),
  Color(0xFF1B1B1D),
  Color(0xFFD9C5A6),
  Color(0xFFC98C98),
  Color(0xFF5E6E45),
  Color(0xFFEDE8E0),
];
const roomTops = [
  Color(0xFF2E4A6A),
  Color(0xFF8A2E2A),
  Color(0xFF3E5A34),
  Color(0xFF6A5A8A),
  Color(0xFFD9A24A),
  Color(0xFF45474C),
  Color(0xFFE6DFD2),
];

/// The styles a boy or a girl can pick, by number.
const roomBoyStyles = ['قصير', 'كيرلي', 'كاب'];
const roomGirlStyles = ['حجاب', 'شعر طويل', 'ذيل حصان'];

/// A student's look: boy or girl, the style (hair, curls, a cap; a hijab,
/// long hair, a ponytail), the colour of the hair (or the hijab), of the top
/// and of the skin.
class RoomLook {
  final bool girl;
  final int style, hair, top, skin;
  const RoomLook({
    this.girl = false,
    this.style = 0,
    this.hair = 0,
    this.top = 0,
    this.skin = 1,
  });

  static final _re = RegExp(r'^([bg])([0-9])-([0-9])-([0-9])-([0-9])$');

  /// From its [code] ("g0-1-2-1"); a plain boy when it isn't one.
  static RoomLook parse(String? code) {
    final m = _re.firstMatch(code ?? '');
    if (m == null) return const RoomLook();
    return RoomLook(
      girl: m[1] == 'g',
      style: int.parse(m[2]!) % 3,
      hair: int.parse(m[3]!),
      top: int.parse(m[4]!) % roomTops.length,
      skin: int.parse(m[5]!) % roomSkins.length,
    );
  }

  String get code => '${girl ? 'g' : 'b'}$style-$hair-$top-$skin';
  bool get hijab => girl && style == 0;
  List<Color> get hairChoices => hijab ? roomHijabs : roomHairs;
  Color get hairColor => hairChoices[hair % hairChoices.length];
  Color get topColor => roomTops[top % roomTops.length];
  Color get skinColor => roomSkins[skin % roomSkins.length];
  String get styleName => (girl ? roomGirlStyles : roomBoyStyles)[style % 3];

  RoomLook copyWith({bool? girl, int? style, int? hair, int? top, int? skin}) =>
      RoomLook(
        girl: girl ?? this.girl,
        style: style ?? this.style,
        hair: hair ?? this.hair,
        top: top ?? this.top,
        skin: skin ?? this.skin,
      );

  @override
  bool operator ==(Object other) => other is RoomLook && other.code == code;
  @override
  int get hashCode => code.hashCode;
}

Color _shade(Color c, double v) =>
    v >= 0 ? Color.lerp(c, Colors.white, v)! : Color.lerp(c, Colors.black, -v)!;

Offset _p(double x, double y) => Offset(x, -y);

/// A student seen from behind, sitting on a wooden chair at the table.
/// The canvas is in metres: (0, 0) on the floor under the chair, y up is
/// negative (draw after `translate(base) + scale(pixels per metre)`).
/// [studying]: bent over the notebook, the writing hand moving; else
/// sitting back, now and then stretching. [phase] keeps people out of step.
void paintPersonBack(
  Canvas c,
  RoomLook look,
  double time, {
  required bool studying,
  double phase = 0,
}) {
  final t = time + phase * 7.3;
  final top = look.topColor, hairC = look.hairColor, skin = look.skinColor;
  final wood = const Color(0xFF6A4326), woodDark = const Color(0xFF4A2C16);
  // the chair's seat and its back legs
  final legP = Paint()
    ..color = woodDark
    ..strokeWidth = .035
    ..strokeCap = StrokeCap.round;
  for (final x in const [-.2, .2]) {
    c.drawLine(_p(x, .46), _p(x * 1.05, 0), legP);
  }
  // its shadow on the floor
  c.drawOval(
    Rect.fromCenter(center: _p(0, 0), width: .62, height: .07),
    Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .03),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromPoints(_p(-.24, .49), _p(.24, .44)),
      const Radius.circular(.015),
    ),
    Paint()..color = wood,
  );

  final stretch = !studying && (t % 15) < 2.6;
  final s = stretch ? math.sin(((t % 15) / 2.6) * math.pi) : 0.0;
  final nod = studying ? -.025 + math.sin(t * .8) * .006 : .01 + s * .02;
  final sway = studying ? 0.0 : math.sin(t * .35) * .012;
  final write = studying ? math.sin(t * 7.5) * .006 : 0.0;

  // the hips on the seat
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromPoints(_p(-.19, .58), _p(.19, .47)),
      const Radius.circular(.05),
    ),
    Paint()..color = const Color(0xFF2A2E38),
  );

  c.save();
  c.translate(sway, 0);
  // the back: from the waist to rounded shoulders
  const sh = 1.1, wy = .52;
  final back = Path()
    ..moveTo(-.17, -wy)
    ..lineTo(.17, -wy)
    ..cubicTo(.2, -.75, .22, -.95, .23, -(sh - .05))
    ..quadraticBezierTo(.225, -sh - .02, .14, -sh - .03)
    ..lineTo(-.14, -sh - .03)
    ..quadraticBezierTo(-.225, -sh - .02, -.23, -(sh - .05))
    ..cubicTo(-.22, -.95, -.2, -.75, -.17, -wy)
    ..close();
  final arm = Paint()
    ..color = _shade(top, -.12)
    ..strokeWidth = .085
    ..strokeCap = StrokeCap.round;
  // the arms going forward to the table (the elbows show at the sides)
  if (!stretch) {
    c.drawLine(_p(-.21, 1.03), _p(-.27, .8), arm);
    c.drawLine(_p(.21, 1.03), _p(.27 + write, .8 + write.abs()), arm);
  }
  c.drawPath(
    back,
    Paint()
      ..shader = ui.Gradient.linear(
        _p(-.24, 0),
        _p(.24, 0),
        [
          _shade(top, -.32),
          _shade(top, -.05),
          _shade(top, .08),
          _shade(top, -.05),
          _shade(top, -.32),
        ],
        [0, .28, .5, .72, 1],
      ),
  );
  // the spine's fold and a shade under the shoulder blades
  c.drawLine(
    _p(0, 1.02),
    _p(0, .6),
    Paint()
      ..color = _shade(top, -.25).withValues(alpha: .3)
      ..strokeWidth = .012,
  );
  for (final x in const [-1, 1]) {
    c.drawArc(
      Rect.fromCenter(center: _p(x * .09, .9), width: .14, height: .08),
      x < 0 ? .2 : math.pi - 1.2,
      1,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .01
        ..color = _shade(top, -.25).withValues(alpha: .5),
    );
  }
  // the collar
  c.drawArc(
    Rect.fromCenter(center: _p(0, sh + .02), width: .16, height: .07),
    0,
    math.pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .018
      ..color = _shade(top, -.3),
  );

  // the head, bent over the notebook while studying
  final h = _p(0, 1.27 + nod);
  c.save();
  c.translate(h.dx, h.dy);
  c.rotate(studying ? 0 : math.sin(t * .4) * .06);
  _headBack(c, look, hairC, skin, t, studying);
  c.restore();

  if (stretch) {
    // arms up, hands over the head
    final up = .25 + s * .35;
    for (final x in const [-1, 1]) {
      final e = _p(x * (.24 + s * .02), 1.1 + up * .55);
      final hand = _p(x * (.08 - s * .02), 1.12 + up);
      c.drawLine(_p(x * .2, 1.05), e, arm);
      c.drawLine(e, hand, arm..strokeWidth = .07);
      c.drawCircle(hand, .04, Paint()..color = skin);
      arm.strokeWidth = .085;
    }
  }
  c.restore();

  // the chair's back, in front of the student: two posts and two rails
  final post = Paint()..color = wood;
  for (final x in const [-.22, .2]) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromPoints(_p(x, .98), _p(x + .035, .46)),
        const Radius.circular(.01),
      ),
      post,
    );
  }
  for (final (y0, y1) in const [(.98, .86), (.7, .65)]) {
    final r = Rect.fromPoints(_p(-.23, y0), _p(.24, y1));
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(.015)),
      Paint()
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
          _shade(wood, .12),
          _shade(wood, -.2),
        ]),
    );
  }
}

/// The back of the head: the hair (or the hijab), the ears, the neck.
void _headBack(
  Canvas c,
  RoomLook look,
  Color hairC,
  Color skin,
  double t,
  bool studying,
) {
  const rx = .095, ry = .115;
  final head = Rect.fromCenter(
    center: Offset.zero,
    width: rx * 2,
    height: ry * 2,
  );
  Paint hairPaint(Rect r) => Paint()
    ..shader = ui.Gradient.radial(
      r.center + Offset(-r.width * .2, -r.height * .3),
      r.longestSide * .8,
      [_shade(hairC, .14), hairC, _shade(hairC, -.25)],
      [0, .55, 1],
    );

  if (look.hijab) {
    // the hijab: round over the head, falling over the shoulders
    final drape = Path()
      ..moveTo(-.105, -.02)
      ..cubicTo(-.13, .1, -.2, .14, -.25, .2)
      ..quadraticBezierTo(0, .27, .25, .2)
      ..cubicTo(.2, .14, .13, .1, .105, -.02)
      ..close();
    c.drawPath(
      drape,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-.25, 0),
          const Offset(.25, 0),
          [_shade(hairC, -.25), _shade(hairC, .06), _shade(hairC, -.25)],
          const [0, .5, 1],
        ),
    );
    final r = head.inflate(.014);
    c.drawOval(r, hairPaint(r));
    // its folds
    for (final x in const [-.06, .0, .06]) {
      c.drawLine(
        Offset(x, .1),
        Offset(x * 1.6, .2),
        Paint()
          ..color = _shade(hairC, -.3).withValues(alpha: .5)
          ..strokeWidth = .006,
      );
    }
    return;
  }

  // the neck and the ears
  c.drawRect(
    Rect.fromLTRB(-.05, .04, .05, .16),
    Paint()..color = _shade(skin, -.12),
  );
  for (final x in const [-1, 1]) {
    c.drawOval(
      Rect.fromCenter(center: Offset(x * rx, .01), width: .035, height: .06),
      Paint()..color = _shade(skin, -.05),
    );
  }

  final long = look.girl && look.style == 1;
  if (long) {
    // long hair down the back
    final sw = math.sin(t * .6) * .006;
    final p = Path()
      ..moveTo(-.1, -.02)
      ..cubicTo(-.13, .15, -.14 + sw, .3, -.12 + sw, .44)
      ..quadraticBezierTo(0, .48, .12 + sw, .44)
      ..cubicTo(.14 + sw, .3, .13, .15, .1, -.02)
      ..close();
    c.drawPath(p, hairPaint(p.getBounds()));
    for (var i = -3; i <= 3; i++) {
      c.drawLine(
        Offset(i * .025, .05),
        Offset(i * .03 + sw, .42),
        Paint()
          ..color = _shade(hairC, i.isEven ? -.25 : .12).withValues(alpha: .5)
          ..strokeWidth = .005,
      );
    }
  }

  final curly = !look.girl && look.style == 1;
  if (curly) {
    final p = Paint()..color = hairC;
    c.drawOval(head.deflate(.004), hairPaint(head));
    for (var i = 0; i < 16; i++) {
      final a = -math.pi * .95 + i / 15 * math.pi * 1.25;
      final o = Offset(math.cos(a) * rx * 1.02, math.sin(a) * ry * 1.0);
      if (o.dy > .07) continue;
      c.drawCircle(o, .03, p..color = _shade(hairC, i.isEven ? .1 : -.1));
    }
    for (var i = 0; i < 10; i++) {
      final o = Offset(
        math.sin(i * 2.1) * rx * .6,
        -ry * .6 + (i % 4) * ry * .35,
      );
      c.drawCircle(
        o,
        .022,
        Paint()..color = _shade(hairC, i.isEven ? .16 : -.12),
      );
    }
    return;
  }

  // short hair (and under the cap, the ponytail's head): the back of the
  // head, ending at the nape
  c.save();
  c.clipRect(Rect.fromLTRB(-.2, -.2, .2, long ? .2 : .075));
  c.drawOval(head.inflate(.006), hairPaint(head));
  c.restore();
  // a few strands
  for (var i = -2; i <= 2; i++) {
    c.drawArc(
      Rect.fromCenter(center: Offset(i * .03, -.02), width: .05, height: .16),
      math.pi * .6,
      math.pi * .8,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .004
        ..color = _shade(hairC, .18).withValues(alpha: .45),
    );
  }

  if (look.girl && look.style == 2) {
    // the ponytail
    final sw = math.sin(t * 1.1) * .012;
    final p = Path()
      ..moveTo(-.025, -.03)
      ..quadraticBezierTo(-.05 + sw, .12, -.005 + sw * 1.5, .26)
      ..quadraticBezierTo(.035 + sw, .12, .025, -.03)
      ..close();
    c.drawPath(p, hairPaint(p.getBounds()));
    c.drawOval(
      Rect.fromCenter(center: const Offset(0, -.03), width: .055, height: .03),
      Paint()..color = const Color(0xFFC0404A),
    );
  }
  if (!look.girl && look.style == 2) {
    // a cap, turned back to front: its dome, the strap's opening, the peak
    final cap = Color.lerp(look.topColor, Colors.black, .15)!;
    final dome = Rect.fromLTRB(-rx - .012, -ry - .012, rx + .012, ry * .7);
    c.save();
    c.clipRect(Rect.fromLTRB(-.2, -.2, .2, .0));
    c.drawOval(
      dome,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-.03, -.08),
          .16,
          [_shade(cap, .2), cap, _shade(cap, -.3)],
          [0, .5, 1],
        ),
    );
    c.restore();
    c.drawRect(
      Rect.fromLTRB(-rx - .014, -.012, rx + .014, .012),
      Paint()..color = _shade(cap, -.2),
    );
    c.drawArc(
      Rect.fromCenter(center: const Offset(0, -.005), width: .07, height: .06),
      math.pi,
      math.pi,
      true,
      Paint()..color = _shade(hairC, -.1),
    );
    c.drawCircle(
      Offset(0, -ry - .008),
      .012,
      Paint()..color = _shade(cap, -.25),
    );
  }
}

// ----------------------------------------------------------------- the face

/// A student's face, from the front: for the look picker and the chat.
class RoomFace extends StatelessWidget {
  final RoomLook look;
  final double size;
  const RoomFace(this.look, {super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _FacePainter(look)),
  );
}

class _FacePainter extends CustomPainter {
  final RoomLook look;
  _FacePainter(this.look);

  @override
  void paint(Canvas c, Size s) {
    final u = s.width;
    c.save();
    c.clipPath(Path()..addOval(Offset.zero & s));
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, s.height), [
          const Color(0xFFFBEBD3),
          const Color(0xFFE9CFA8),
        ]),
    );
    c.scale(u);
    final skin = look.skinColor, hairC = look.hairColor, top = look.topColor;
    Paint hairPaint(Rect r) => Paint()
      ..shader = ui.Gradient.radial(
        r.center + Offset(-r.width * .15, -r.height * .25),
        r.longestSide * .75,
        [_shade(hairC, .16), hairC, _shade(hairC, -.22)],
        [0, .55, 1],
      );
    final face = Rect.fromCenter(
      center: const Offset(.5, .47),
      width: .38,
      height: .44,
    );

    // behind the face: long hair, a ponytail, the hijab's back
    if (look.girl && look.style == 1) {
      final r = Rect.fromLTRB(.24, .2, .76, .95);
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(.2)),
        hairPaint(r),
      );
    }
    if (look.girl && look.style == 2) {
      final p = Path()
        ..moveTo(.66, .3)
        ..quadraticBezierTo(.9, .45, .8, .78)
        ..quadraticBezierTo(.74, .5, .62, .38)
        ..close();
      c.drawPath(p, hairPaint(p.getBounds()));
    }
    // the shoulders and the top
    final body = Path()
      ..moveTo(.12, 1.05)
      ..quadraticBezierTo(.14, .76, .5, .74)
      ..quadraticBezierTo(.86, .76, .88, 1.05)
      ..close();
    c.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(.12, 0),
          const Offset(.88, 0),
          [_shade(top, -.25), _shade(top, .05), _shade(top, -.25)],
          const [0, .5, 1],
        ),
    );
    if (look.hijab) {
      final p = Path()
        ..addOval(face.inflate(.075))
        ..addPath(
          Path()
            ..moveTo(.25, .55)
            ..quadraticBezierTo(.18, .8, .2, .92)
            ..quadraticBezierTo(.5, 1.0, .8, .92)
            ..quadraticBezierTo(.82, .8, .75, .55)
            ..close(),
          Offset.zero,
        );
      c.drawPath(p, hairPaint(Rect.fromLTRB(.2, .1, .8, .95)));
    } else {
      // the neck
      c.drawRect(
        const Rect.fromLTRB(.44, .6, .56, .78),
        Paint()..color = _shade(skin, -.12),
      );
      for (final x in const [.31, .69]) {
        c.drawOval(
          Rect.fromCenter(center: Offset(x, .49), width: .07, height: .1),
          Paint()..color = _shade(skin, -.06),
        );
      }
    }
    c.drawOval(
      face,
      Paint()
        ..shader = ui.Gradient.radial(
          face.center + Offset(-.04, -.06),
          .3,
          [_shade(skin, .1), skin, _shade(skin, -.12)],
          [0, .6, 1],
        ),
    );
    if (look.hijab) {
      // the hijab's edge around the face
      c.drawOval(
        face.inflate(.008),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .03
          ..color = _shade(hairC, .1),
      );
    }

    // the face: brows, eyes, nose, a smile, cheeks
    final ink = const Color(0xFF2A1A12);
    for (final x in const [-1, 1]) {
      final e = Offset(.5 + x * .085, .48);
      c.drawLine(
        e + const Offset(-.035, -.06),
        e + Offset(.035, x < 0 ? -.065 : -.065),
        Paint()
          ..color = look.hijab ? ink : _shade(hairC, -.1)
          ..strokeWidth = .018
          ..strokeCap = StrokeCap.round,
      );
      c.drawOval(
        Rect.fromCenter(center: e, width: .045, height: .055),
        Paint()..color = ink,
      );
      c.drawCircle(
        e + const Offset(-.008, -.01),
        .009,
        Paint()..color = Colors.white,
      );
      c.drawCircle(
        Offset(.5 + x * .12, .56),
        .035,
        Paint()..color = const Color(0x33E86A6A),
      );
    }
    c.drawLine(
      const Offset(.5, .5),
      const Offset(.49, .55),
      Paint()
        ..color = _shade(skin, -.3)
        ..strokeWidth = .012
        ..strokeCap = StrokeCap.round,
    );
    c.drawArc(
      Rect.fromCenter(center: const Offset(.5, .585), width: .1, height: .06),
      .2,
      math.pi - .4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .014
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF8A3A2A),
    );

    // the hair on top
    if (!look.hijab) {
      if (!look.girl && look.style == 1) {
        for (var i = 0; i < 13; i++) {
          final a = math.pi + i / 12 * math.pi;
          final o = face.center + Offset(math.cos(a) * .2, math.sin(a) * .2);
          c.drawCircle(
            o,
            .055,
            Paint()..color = _shade(hairC, i.isEven ? .08 : -.08),
          );
        }
      } else {
        final p = Path()
          ..moveTo(face.left - .01, face.center.dy + .02)
          ..quadraticBezierTo(
            face.left - .02,
            face.top - .06,
            .5,
            face.top - .05,
          )
          ..quadraticBezierTo(
            face.right + .02,
            face.top - .06,
            face.right + .01,
            face.center.dy + .02,
          )
          ..quadraticBezierTo(
            face.right - .03,
            face.top + .07,
            .5,
            face.top + .09,
          )
          ..quadraticBezierTo(
            face.left + .03,
            face.top + .07,
            face.left - .01,
            face.center.dy + .02,
          )
          ..close();
        c.drawPath(p, hairPaint(p.getBounds()));
      }
      if (!look.girl && look.style == 2) {
        // the cap, its peak to the front
        final cap = Color.lerp(top, Colors.black, .15)!;
        c.drawArc(
          Rect.fromCenter(
            center: Offset(.5, face.top + .1),
            width: .44,
            height: .3,
          ),
          math.pi,
          math.pi,
          true,
          Paint()..color = cap,
        );
        c.drawOval(
          Rect.fromCenter(
            center: Offset(.5, face.top + .1),
            width: .5,
            height: .08,
          ),
          Paint()..color = _shade(cap, -.25),
        );
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_FacePainter o) => o.look != look;
}
