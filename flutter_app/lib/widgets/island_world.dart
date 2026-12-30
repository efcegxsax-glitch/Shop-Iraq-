part of 'island_scene.dart';

/// Right-handed model coordinates. X runs along the front of the house,
/// Y points out to the beach, Z measures height above the water.
class _V {
  final double x, y, z;
  const _V(this.x, this.y, this.z);
  _V shift(double a, double b, double h) => _V(x + a, y + b, z + h);
}

class _Land {
  final Canvas c;
  final Offset origin;
  final double scale, yaw, pitch, night, wet, t;
  final IslandView state;
  final String highlight;
  final double effect;
  _Land(
    this.c,
    this.origin,
    this.scale,
    this.yaw,
    this.pitch,
    this.night,
    this.wet,
    this.t,
    this.state,
    this.highlight,
    this.effect,
  );
  late final co = m.cos(yaw),
      si = m.sin(yaw),
      sp = m.sin(pitch),
      cp = m.cos(pitch);
  late final rnd = m.Random(893);
  static const grass = .5;
  static const wood = 0xff95532e,
      pale = 0xffffdc96,
      trim = 0xff583225,
      ivory = 0xfffff2cd,
      leaf = 0xff448d38,
      orange = 0xfff26d2b,
      red = 0xffc63f21;
  double depth(_V v) => v.x * si + v.y * co;
  Offset p(_V v) =>
      origin +
      Offset((v.x * co - v.y * si) * scale, (depth(v) * sp - v.z * cp) * scale);
  Color col(int hex, [double light = 1]) {
    final a = Color(hex);
    final day = Color.fromARGB(
      255,
      (a.r * 255 * light).round().clamp(0, 255),
      (a.g * 255 * light).round().clamp(0, 255),
      (a.b * 255 * light).round().clamp(0, 255),
    );
    return _mix(
      _mix(
        day,
        Color.fromARGB(
          255,
          (day.r * 87 + 7).round(),
          (day.g * 116 + 7).round(),
          (day.b * 164 + 38).round(),
        ),
        night,
      ),
      _mix(day, const Color(0xff305677), .37),
      wet,
    );
  }

  Color get window =>
      _mix(col(0xff52afbd), const Color(0xffffce63), night + wet * .88);
  Path shape(List<_V> pts) {
    final path = Path();
    for (int i = 0; i < pts.length; i++) {
      final v = p(pts[i]);
      if (i == 0) {
        path.moveTo(v.dx, v.dy);
      } else {
        path.lineTo(v.dx, v.dy);
      }
    }
    return path..close();
  }

  void poly(List<_V> pts, Color color, {bool edge = false}) {
    final path = shape(pts);
    c.drawPath(path, _fill(color));
    if (edge) c.drawPath(path, _stroke(color, .52));
  }

  void bar(_V a, _V b, double d, int hex) {
    c.drawLine(p(a), p(b), _stroke(col(hex), scale * d));
  }

  void oval(_V a, double radius, double high, Color color) {
    c.drawOval(
      Rect.fromCenter(
        center: p(a),
        width: radius * scale * 2,
        height: high * scale * 2,
      ),
      _fill(color),
    );
  }

  void shadow(_V a, double width, [double ratio = 1]) {
    oval(
      a.shift(.05, .04, 0),
      width * 1.14,
      width * ratio * sp * 1.07,
      const Color(0x21113836),
    );
    oval(a, width, width * ratio * sp, const Color(0x310f3531));
  }

  void ball(_V v, double r, int color, {double height = 1}) {
    final at = p(v), q = r * scale;
    c.drawOval(
      Rect.fromCenter(center: at, width: q * 2, height: q * height * 2),
      Paint()
        ..shader = ui.Gradient.radial(
          at - Offset(q * .32, q * .42),
          q * 1.52,
          [col(color, 1.26), col(color), col(color, .61)],
          const [0, .47, 1],
        ),
    );
  }

  // Six faces are constructed relative to the model axes. The far faces
  // are hidden, never mirrored with the camera.
  void box(
    _V a,
    double w,
    double d,
    double h,
    int base, {
    int? top,
    int? front,
  }) {
    _V v(double x, double y, double z) => a.shift(w * x / 2, d * y / 2, h * z);
    final s = si >= 0 ? 1.0 : -1.0, f = co >= 0 ? 1.0 : -1.0;
    poly(
      [v(s, -1, 0), v(s, 1, 0), v(s, 1, 1), v(s, -1, 1)],
      col(base, s > 0 ? 0.77 : 1.01),
      edge: true,
    );
    poly(
      [v(-1, f, 0), v(1, f, 0), v(1, f, 1), v(-1, f, 1)],
      col(front ?? base, f > 0 ? 1.0 : .84),
      edge: true,
    );
    poly(
      [v(-1, -1, 1), v(1, -1, 1), v(1, 1, 1), v(-1, 1, 1)],
      col(top ?? base, 1.12),
      edge: true,
    );
  }

  void tube(
    _V base,
    double r1,
    double r2,
    double h,
    int color, {
    int count = 12,
  }) {
    final a = co == 0 ? 0.0 : m.atan2(co, si);
    _V v(int i, bool high) {
      final r = high ? r2 : r1, q = a - m.pi / 2 + m.pi * i / count;
      return base.shift(r * m.cos(q), r * m.sin(q), high ? h : 0);
    }

    for (int i = 0; i < count; i++) {
      poly(
        [v(i, false), v(i + 1, false), v(i + 1, true), v(i, true)],
        col(color, .7 + .38 * m.sin((i + 3) * m.pi / (count + 1))),
        edge: true,
      );
    }
    if (r2 > 0) oval(base.shift(0, 0, h), r2, r2 * sp, col(color, 1.14));
  }

  double growth(String id) {
    if (id.isEmpty || highlight != id || effect >= 1) {
      return 1;
    }
    return Curves.easeOutBack.transform((effect / .62).clamp(0.0, 1.0));
  }

  void scaled(_V pos, double x, double y, VoidCallback draw) {
    if (x < .001 || y < .001) {
      return;
    }
    final q = p(pos);
    c.save();
    c.translate(q.dx, q.dy);
    c.scale(x, y);
    c.translate(-q.dx, -q.dy);
    draw();
    c.restore();
  }

  void ground(double radius, double ratio, {bool small = false}) {
    const count = 84;
    _V v(int i, double extra, double z) {
      final a = i * _tau / count;
      final r =
          radius *
              (1 +
                  .037 * m.sin(5 * a + .4) +
                  .029 * m.cos(3 * a) +
                  .018 * m.cos(9 * a)) +
          extra;
      return _V(m.cos(a) * r, m.sin(a) * r * ratio, z);
    }

    Path ring(double e, double z) =>
        shape([for (int i = 0; i < count; i++) v(i, e, z)]);
    final water = _mix(
      const Color(0xff86ffe0),
      const Color(0xff43accc),
      night + wet * .7,
    );
    for (int i = 4; i > 0; i--) {
      final wave = (i + t * 2 / m.pi) % 4;
      c.drawPath(
        ring(.25 + wave * .20, 0),
        _fill(water.withValues(alpha: .12)),
      );
    }
    for (int i = 0; i < 2; i++) {
      final a = (i * .5 + t * 2 / m.pi) % 1;
      c.drawPath(
        ring(.10 + a * .49, 0),
        _stroke(Colors.white.withValues(alpha: .78 * (1 - a)), 2.4 - a),
      );
    }
    c.drawPath(ring(.035, 0), _fill(col(0xffdfab5c)));
    c.drawPath(ring(-.04, .105), _fill(col(0xfff4c476)));
    c.drawPath(ring(-.13, .185), _fill(col(0xffffe4a0)));
    final inset = small ? -.33 : -.63;
    c.drawPath(ring(inset, .20), _fill(col(0xff965b35)));
    c.drawPath(ring(inset - .045, .32), _fill(col(0xffaf8541)));
    c.drawPath(ring(inset - .07, .422), _fill(col(0xff568638)));
    c.drawPath(ring(inset - .06, .51), _fill(col(0xffb3d947)));
    final at = p(const _V(0, 0, .5));
    c.drawPath(
      ring(inset - .14, .519),
      Paint()
        ..shader = ui.Gradient.linear(
          at - Offset(scale * radius, 0),
          at + Offset(scale * radius, scale),
          [col(0xffaad547), col(0xff69bd3e), col(0xff8acd46)],
          const [0, .54, 1],
        ),
    );
    for (int i = 0; i < (small ? 24 : 125); i++) {
      final a = rnd.nextInt(count);
      final sandy = i % 3 == 0;
      final pt = v(
        a,
        sandy
            ? -.14 - rnd.nextDouble() * .23
            : inset - .24 - rnd.nextDouble() * (radius * .63),
        sandy ? 0.19 : .525,
      );
      oval(
        pt,
        .018 + rnd.nextDouble() * .046,
        .024,
        col(
          sandy
              ? 0xffd8ae6c
              : i.isEven
              ? 0xffbdde53
              : 0xff369943,
        ),
      );
    }
  }

  void palm(_V b, double k, double lean) {
    _V trunk(double f) =>
        b.shift(lean * k * (f * f - .19 * f), .13 * f * k, k * f * 2.46);
    for (int i = 0; i < 10; i++) {
      bar(
        trunk(i * .1),
        trunk((i + 1) * .1),
        k * (.226 - i * .007),
        i.isOdd ? 0xff915435 : 0xffb97942,
      );
      bar(
        trunk(i * .1),
        trunk(i * .1 + .025),
        k * (.225 - i * .007),
        0xffd59751,
      );
    }
    final crown = trunk(1);
    for (int i = 0; i < 4; i++) {
      ball(
        crown.shift(.13 * k * m.cos(i * 2), .15 * k * m.sin(i * 2), -.08 * k),
        .135 * k,
        0xff925232,
      );
    }
    final branches = <({double a, double z, double length})>[];
    for (int i = 0; i < 12; i++) {
      branches.add((
        a: i * 2.4 + .083 * m.sin(t * 4 + b.x) + b.y,
        z: i < 7 ? 0.43 : .85,
        length: i < 7 ? 1.12 : .78,
      ));
    }
    branches.sort(
      (a, b) => (m.sin(a.a + yaw) + a.z).compareTo(m.sin(b.a + yaw) + b.z),
    );
    for (final br in branches) {
      final a = br.a;
      _V fr(double f, double side) {
        final along = br.length * f * k;
        final lat = side * k * m.sin(f * m.pi) * .232;
        final up =
            k *
            (br.z * m.sin(f * 2.5) -
                .62 * f * f +
                (.062 * m.cos(t * 4 + f + a)) * f -
                .07 * side.abs());
        return crown.shift(
          m.cos(a) * along - m.sin(a) * lat,
          m.sin(a) * along + m.cos(a) * lat,
          up,
        );
      }

      for (int j = 0; j < 4; j++) {
        final f = j / 4, g = f + .25;
        for (final d in [-1.0, 1.0]) {
          final w = (j.isEven ? 1.0 : .9) * d;
          poly(
            [fr(f, 0), fr(g, 0), fr(g, w), fr(f, w)],
            col(
              br.z > .5 ? 0xff74c83c : 0xff269f4c,
              (d > 0 ? 1.10 : .74) + j * .025,
            ),
            edge: true,
          );
        }
      }
    }
  }

  void cherry(_V b) {
    bar(b, b.shift(.08, 0, 1.55), .19, 0xff664231);
    for (final d in [-1.0, 1.0]) {
      bar(b.shift(.05, 0, .6), b.shift(.55 * d, .16, 1.25), .12, 0xff664231);
    }
    for (int i = 0; i < 9; i++) {
      final a = i * 2.4;
      ball(
        b.shift(
          m.cos(a) * .5,
          m.sin(a) * .41,
          1.49 + .13 * m.cos(i) + .36 * i / 9,
        ),
        .52,
        i % 3 == 1 ? 0xffff81a2 : 0xffe6588a,
      );
    }
    ball(b.shift(0, 0, 2.18), .57, 0xffffadc2);
    for (int i = 0; i < 15; i++) {
      final k = (t * 4 / _tau + i * .17) % 1;
      oval(
        b.shift(.73 * m.sin(i * 19 + k * 2) + k * .6, .36, 1.9 * (1 - k)),
        .055,
        .037,
        col(0xffffb9d7),
      );
    }
  }

  void bush(_V a, double k, int color, {bool flowers = false}) {
    for (int j = 0; j < 3; j++) {
      final x = (j - 1) * .25 * k;
      ball(
        a.shift(x, .055 * m.cos(j * 2), j == 1 ? 0.245 * k : .155 * k),
        k * (j == 1 ? 0.32 : .24),
        color,
      );
    }
    if (flowers) {
      for (int j = 0; j < 5; j++) {
        final at = a.shift(
          (j - 2) * .156 * k,
          .15 * k,
          (.30 + .1 * (j % 2)) * k,
        );
        ball(at, .071 * k, j % 2 == 0 ? 0xffff6762 : 0xffffd640);
      }
    }
  }

  void pine(_V a, double k) {
    tube(a, .15, .11, .72 * k, wood);
    for (int i = 0; i < 3; i++) {
      tube(
        a.shift(0, 0, (.36 + i * .40) * k),
        (.64 - i * .115) * k,
        .025,
        k * .95,
        i == 0
            ? 0xff187145
            : i == 1
            ? 0xff278c40
            : 0xff5fb544,
      );
    }
  }

  void lamp(_V b) {
    bar(b, b.shift(0, 0, .87), .087, trim);
    box(b.shift(0, 0, .75), .29, .29, .08, trim);
    final head = b.shift(0, 0, .98);
    oval(
      head,
      .118,
      .17,
      _mix(const Color(0xffffe28b), const Color(0xfffff5aa), night),
    );
    tube(b.shift(0, 0, 1.10), .196, .036, .131, trim);
    _glow(
      c,
      p(head),
      scale * .66,
      _gold.withValues(alpha: .26 + night * .5 + wet * .27),
    );
  }

  void small(bool light) {
    final open = state.level >= (light ? 4 : 5);
    final key = light ? 'level4' : 'level5';
    scaled(const _V(0, 0, 0), 1, open ? 0.35 + .65 * growth(key) : 1, () {
      ground(2.2, .85, small: true);
      bush(const _V(-1.23, -.3, .5), 1.05, 0xff248446);
      if (open && light) {
        const b = _V(0, 0, grass);
        shadow(b, 1.08);
        for (int i = 0; i < 5; i++) {
          tube(
            b.shift(0, 0, .46 * i),
            .56 - .038 * i,
            .522 - .038 * i,
            .48,
            i.isEven ? ivory : 0xffe55033,
          );
        }
        tube(b.shift(0, 0, 2.3), .61, .61, .16, trim);
        tube(b.shift(0, 0, 2.46), .38, .38, .51, 0xffffb647);
        tube(b.shift(0, 0, 2.96), .56, .07, .48, red);
        if (night + wet > .1) {
          final f = m.cos(t * 4);
          final a = p(b.shift(0, 0, 2.7)),
              end = a + Offset(scale * 7 * f, scale * .73);
          final path = Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(end.dx, end.dy - scale)
            ..lineTo(end.dx, end.dy + scale)
            ..close();
          c.drawPath(path, _fill(_gold.withValues(alpha: (night + wet) * .19)));
          _glow(c, a, scale * 1.25, const Color(0xe1ffdd76));
        }
        bush(const _V(.96, .25, .5), 1.3, leaf, flowers: true);
      } else if (open) {
        pine(const _V(-.46, -.31, .5), 1.28);
        pine(const _V(.91, -.4, .5), .89);
        cherry(const _V(-.47, .64, .5));
        lamp(const _V(.84, .51, .5));
      } else {
        pine(const _V(.42, 0, .5), .96);
        pine(const _V(-.45, .15, .5), .68);
        final top = Offset(0, -scale * 2);
        c.drawCircle(top + origin, 13, _fill(const Color(0xb60b3544)));
        c.drawArc(
          Rect.fromCenter(
            center: top + origin + const Offset(0, -2),
            width: 7,
            height: 9,
          ),
          m.pi,
          m.pi,
          false,
          _stroke(_white, 2),
        );
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: top + origin + const Offset(0, 2),
              width: 10,
              height: 8,
            ),
            const Radius.circular(2),
          ),
          _fill(_white),
        );
      }
    });
  }

  void boat() {
    const b = _V(0, 0, 0);
    oval(b, .74, .14, const Color(0x4c133b55));
    poly([
      b.shift(-.62, 0, 0),
      b.shift(.55, 0, 0),
      b.shift(.78, 0, .26),
      b.shift(-.83, 0, .26),
    ], col(0xffbb522f));
    bar(b.shift(-.8, 0, .26), b.shift(.77, 0, .26), .08, ivory);
    bar(b, b.shift(0, 0, 1.62), .056, wood);
    poly([
      b.shift(-.58, 0, .4),
      b.shift(.0, 0, .4),
      b.shift(0, 0, 1.54),
    ], col(ivory));
    poly([
      b.shift(.08, 0, 1.31),
      b.shift(.08, 0, .4),
      b.shift(.64, 0, .4),
    ], col(0xffffad3d));
    bar(b.shift(0, 0, 1.58), b.shift(.32, 0, 1.53), .095, red);
  }

  void tent(_V b) {
    _V v(double x, double y, double z) => b.shift(x, y, z);
    final sy = co > 0 ? 1.0 : -1.0, sx = si > 0 ? 1.0 : -1.0;
    final front = v(0, sy, 1.82);
    poly([v(-1.22, sy, 0), v(1.22, sy, 0), front], col(pale));
    poly([v(-.65, sy, 0), v(.65, sy, 0), v(0, sy, 1.39)], col(trim));
    poly([
      v(1.22 * sx, -1, 0),
      v(1.22 * sx, 1, 0),
      v(0, 1, 1.82),
      v(0, -1, 1.82),
    ], col(orange));
    for (final k in [-1.0, 1.0]) {
      bar(front, v(1.22 * k, sy, 0), .095, wood);
      bar(v(0, k, 1.82), v(0, k * 1.6, 0), .027, ivory);
    }
    bar(v(0, -1, 1.82), v(0, 1, 1.82), .095, wood);
    bar(v(0, 0, 1.82), v(0, 0, 2.68), .05, trim);
    poly([
      v(0, 0, 2.27),
      v(0, 0, 2.68),
      v(.7, .12 * m.cos(t * 6), 2.45),
    ], col(red));
  }

  void house(_V b) {
    final big = state.level >= 2, deck = state.level >= 3;
    final w = big ? 1.52 : 1.28, d = big ? 1.22 : 1.04, h = big ? 2.03 : 1.65;
    final g = big ? 1.31 : 1.12,
        ey = co >= 0 ? 1.0 : -1.0,
        ex = si >= 0 ? 1.0 : -1.0;
    _V v(double x, double y, double z) => b.shift(x, y, z);
    box(b, 2 * w + .14, 2 * d + .14, .22, 0xff837269);
    box(v(0, 0, .19), w * 2, d * 2, h - .19, 0xffffe5a7);
    _V front(double x, double z) => v(x, d * ey, z);
    _V side(double y, double z) => v(w * ex, y, z);
    for (final s in [-1.0, 1.0]) {
      bar(front(w * s, .22), front(w * s, h), .115, wood);
      bar(side(d * s, .22), side(d * s, h), .105, wood);
    }
    bar(front(-w, .28), front(w, .28), .12, wood);
    bar(side(-d, .28), side(d, .28), .12, wood);
    void pane(
      _V Function(double, double) f,
      double x,
      double z,
      double width,
      double height,
    ) {
      _V q(double a, double s) => f(x + a * width / 2, z + s * height / 2);
      poly([q(-1, -1), q(-1, 1), q(1, 1), q(1, -1)], window);
      for (final e in [-1.0, 1.0]) {
        bar(q(e, -1), q(e, 1), .064, trim);
        bar(q(-1, e), q(1, e), .07, trim);
        bar(q(e * 1.33, -.95), q(e * 1.33, .95), .125, 0xff298574);
      }
      bar(q(0, -1), q(0, 1), .046, ivory);
      bar(q(-1, 0), q(1, 0), .046, ivory);
      bar(q(-1.3, -1.2), q(1.3, -1.2), .102, wood);
      if (night + wet > .1) {
        _glow(
          c,
          p(f(x, z)),
          scale * .88,
          _gold.withValues(alpha: (night + wet) * .5),
        );
      }
    }

    if (co >= 0) {
      const teal = 0xff167771;
      final x = big ? -.4 : 0.0;
      final hh = big ? 1.48 : 1.28;
      poly([
        front(x - .39, .2),
        front(x + .39, .2),
        front(x + .39, hh),
        front(x - .39, hh),
      ], col(teal));
      for (final s in [-1.0, 1.0]) {
        bar(front(x + s * .43, .2), front(x + s * .43, hh), .092, trim);
        bar(
          front(x + s * .23, .34),
          front(x + s * .23, hh - .24),
          .04,
          0xff49aa86,
        );
      }
      bar(front(x - .46, hh), front(x + .46, hh), .11, trim);
      oval(front(x, hh - .3), .15, .15 * cp, col(wood));
      oval(front(x, hh - .3), .107, .11 * cp, window);
      ball(front(x + .25, .71), .06, 0xffffbd36);
      if (big) pane(front, .72, 1.13, .62, .69);
    } else {
      pane(front, -.54, h * .51, .52, .61);
      pane(front, .54, h * .51, .52, .61);
    }
    pane(side, -.06, h * .53, .81, .77);
    poly([front(-w, h), front(w, h), front(0, h + g)], col(0xffffd67c));
    bar(front(-w, h), front(w, h), .10, wood);
    for (final k in [-1.0, 1.0]) {
      bar(front(k * .67, h), front(k * .67, h + g * .54), .062, wood);
    }
    oval(front(0, h + .44), .33 * co.abs(), .325 * cp, col(trim));
    oval(front(0, h + .44), .24 * co.abs(), .245 * cp, window);
    bar(front(0, h + .21), front(0, h + .67), .045, ivory);
    bar(front(-.23, h + .44), front(.23, h + .44), .045, ivory);
    final rw = w + .285, rd = d + .27;
    _V tile(double x, double y) =>
        v(rw * x, rd * y, h + g - (g + .14) * x.abs());
    final tiles = big
        ? [0xffe55026, 0xfffa6825, 0xffe35024, 0xfff47728, 0xfff16a25]
        : [0xffc8802d, 0xffdba543, 0xffd38c36, 0xfff4b843];
    void chimney() {
      final a = v(.77, -.57, h + g - .64);
      box(a, .47, .46, 1.08, 0xffb26746);
      for (int i = 0; i < 3; i++) {
        box(a.shift(0, 0, .43 + i * .18), .49, .48, .037, 0xffffd796);
      }
      box(a.shift(0, 0, 1.05), .59, .58, .155, trim, top: wood);
      for (int i = 0; i < 4; i++) {
        final f = (i * .25 + t * 4 / _tau) % 1;
        oval(
          a.shift(.47 * f * f + .07 * m.sin(t * 5 + i), 0, 1.29 + f * 1.32),
          .12 + .17 * f,
          .14 + .17 * f,
          _white.withValues(alpha: (1 - f) * .67),
        );
      }
    }

    if (big && si < 0) chimney();
    for (final sx in [-ex, ex]) {
      if (sx == ex || sp * rw > si.abs() * cp * (g + .14)) {
        for (int i = tiles.length; i > 0; i--) {
          final a = sx * i / tiles.length, bx = sx * (i - 1) / tiles.length;
          poly(
            [tile(a, -1), tile(a, 1), tile(bx, 1), tile(bx, -1)],
            col(tiles[i - 1], sx > 0 ? 0.95 : 1.1),
            edge: true,
          );
          bar(tile(a, -1), tile(a, 1), .05, big ? 0xffb53918 : 0xffa96b32);
          for (int j = 0; j < 8; j++) {
            final y = -1 + .235 * j + (i.isOdd ? 0.12 : 0);
            bar(tile(a, y), tile(bx, y), .019, big ? 0xffc5431f : wood);
          }
        }
      }
      bar(tile(sx, -1), tile(sx, 1), .132, trim);
      bar(tile(sx, ey), tile(0, ey), .176, trim);
      bar(
        tile(sx, ey).shift(0, .04 * ey, .045),
        tile(0, ey).shift(0, .04 * ey, .045),
        .101,
        big ? 0xffffb341 : pale,
      );
    }
    bar(tile(0, -1), tile(0, 1), .154, big ? 0xffff8537 : pale);
    if (big && si >= 0) chimney();
    if (co > 0) {
      final wd = deck ? 1.48 : .68, dist = deck ? 0.9 : .42;
      final porch = v(big && !deck ? -.4 : 0, d, 0);
      scaled(porch, 1, deck ? growth('level3') : 1, () {
        for (int j = 0; j < (deck ? 5 : 2); j++) {
          box(
            porch.shift(0, .1 + j * .18, 0),
            wd * 2,
            .168,
            .232,
            wood,
            top: 0xffdf9551,
          );
        }
        for (int j = 0; j < 2; j++) {
          box(
            porch.shift(deck ? -.32 : 0, dist + .05 + j * .16, 0),
            1.06,
            .17,
            .155 - j * .077,
            wood,
            top: 0xffdfa05e,
          );
        }
        if (deck) {
          for (final s in [-1.0, 1.0]) {
            final end = s < 0 ? -.98 : .4;
            final a = porch.shift(s * wd, dist, .23);
            final e = porch.shift(end, dist, .23);
            for (final u in [a, e, porch.shift(s * wd, .1, .23)]) {
              box(u, .1, .1, .55, ivory);
              ball(u.shift(0, 0, .57), .07, orange);
            }
            for (int i = 1; i <= 2; i++) {
              final top = a.shift(0, 0, .23 * i);
              bar(top, e.shift(0, 0, .23 * i), .06, ivory);
              bar(top, top.shift(0, -dist + .1, 0), .06, ivory);
            }
          }
        }
      });
    }
  }

  void seat(_V b, bool desk) {
    final h = desk ? 0.64 : .35;
    for (final s in [-1.0, 1.0]) {
      for (final a in [-.176, .176]) {
        bar(b.shift(.54 * s, a, 0), b.shift(.54 * s, a, h), .09, trim);
      }
      if (!desk) {
        bar(
          b.shift(.54 * s, -.176, 0),
          b.shift(.54 * s, -.23, .89),
          .081,
          trim,
        );
      }
    }
    if (!desk) {
      for (int i = 0; i < 2; i++) {
        box(b.shift(0, -.22, .54 + .18 * i), 1.44, .085, .15, 0xffcc743c);
      }
    }
    box(b.shift(0, 0, h), 1.44, .51, .09, wood, top: 0xffeda855);
    if (desk) {
      for (final s in [-1.0, 1.0]) {
        box(
          b.shift(.16 * s, 0, h + .09),
          .302,
          .39,
          .055,
          0xffa23e21,
          top: ivory,
        );
      }
      tube(b.shift(.5, 0, h + .09), .09, .095, .18, 0xff288a88);
    }
  }

  void umbrella(_V b) {
    bar(b, b.shift(0, 0, 1.63), .064, ivory);
    _V edge(double a) => b.shift(.85 * m.cos(a), .85 * m.sin(a), 1.25);
    final a = m.pi / 2 - yaw;
    for (int j = 0; j < 6; j++) {
      for (final d in [-1.0, 1.0]) {
        final end = a + d * (6 - j) * _tau / 12;
        poly([
          edge(end),
          edge(end - d * _tau / 12),
          b.shift(0, 0, 1.78),
        ], col(j.isEven == (d == 1) ? 0xffeb4e38 : ivory));
      }
    }
    ball(b.shift(0, 0, 1.79), .093, 0xffea482c);
  }

  void mainIsland() {
    ground(4.63, .87);
    const home = _V(-.24, -.75, grass);
    final objects = <({double z, VoidCallback draw})>[];
    void add(_V v, double r, VoidCallback draw, [String key = '']) {
      if (key.isNotEmpty && !state.placed.contains(key)) {
        return;
      }
      if (r > 0) shadow(v, r, .78);
      objects.add((z: depth(v), draw: () => scaled(v, 1, growth(key), draw)));
    }

    for (int i = 0; i < 6; i++) {
      final a = _V(-.62 + m.sin(i * .95) * .25, .93 + i * .41, .526);
      oval(a, .42, .33 * sp, col(0xffbe873a));
      oval(a.shift(0, 0, .05), .42, .33 * sp, col(0xffffdf91));
    }
    for (int i = 0; i < 15; i++) {
      final a = 2.84 + i * .263;
      final b = _V(m.cos(a) * 4.23, m.sin(a) * 3.69, .18);
      add(
        b,
        0,
        () => ball(
          b,
          .12 + .085 * (i % 3),
          i % 2 == 0 ? 0xffaca793 : 0xff738d8e,
          height: .77,
        ),
      );
    }
    for (int i = 0; i < 12; i++) {
      final a = 2.42 + i * .328;
      final b = _V(m.cos(a) * 3.41, m.sin(a) * 2.85, grass);
      add(
        b,
        .35,
        () => bush(
          b,
          i % 3 == 0 ? 1.5 : 1.0,
          i.isEven ? leaf : 0xff1b8651,
          flowers: i.isEven,
        ),
      );
    }
    for (final pos in [
      const _V(-1.57, 1.46, grass),
      const _V(.98, 1.72, grass),
      const _V(-1.83, 2.39, grass),
      const _V(2.5, 1.91, grass),
    ]) {
      add(pos, .3, () => bush(pos, .79, 0xff238455, flowers: true));
    }
    const west = _V(-2.87, -.96, grass),
        north = _V(.69, -2.37, grass),
        east = _V(2.55, -1.39, grass);
    add(west, .62, () => palm(west, 1.12, -.64));
    add(north, .6, () => pine(north, 1.21));
    add(east, .59, () => palm(east, 1.17, .52));
    add(home, 1.92, () {
      if (state.level == 0) {
        tent(home);
        return;
      }
      final value = state.level < 3 ? growth('level${state.level}') : 1.0;
      scaled(home, .84 + value * .16, .34 + .66 * value, () => house(home));
    });
    const palmTree = _V(-2.48, .87, grass), tree = _V(3.08, .33, grass);
    add(palmTree, .57, () => palm(palmTree, .83, -.29), 'palm');
    add(tree, .69, () => cherry(tree), 'cherry');
    const table = _V(2.13, 1.28, grass), bench = _V(.89, 2.43, grass);
    add(bench, .76, () => seat(bench, false), 'bench');
    add(table, .68, () => seat(table, true), 'desk');
    const shade = _V(2.48, 3.08, .21);
    add(shade, .64, () => umbrella(shade), 'shade');
    for (final pos in [
      const _V(-1.17, 2.66, grass),
      const _V(.12, 2.72, grass),
      const _V(1.63, -.12, grass),
      const _V(-2.08, -.16, grass),
    ]) {
      add(pos, .17, () => lamp(pos), 'lights');
    }
    objects.sort((a, b) => a.z.compareTo(b.z));
    for (final o in objects) {
      o.draw();
    }
  }
}
