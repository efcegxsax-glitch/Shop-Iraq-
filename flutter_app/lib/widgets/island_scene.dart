import 'dart:math' as m;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/study_island.dart';
part 'island_world.dart';

const _tau = m.pi * 2;
const _gold = Color(0xffffdb79);
Color _mix(Color a, Color b, double n) => Color.lerp(a, b, n.clamp(0.0, 1.0))!;
Paint _fill(Color c) => Paint()..color = c;
Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = w;
void _glow(Canvas c, Offset p, double r, Color color) {
  if (r <= 0) {
    return;
  }
  c.drawCircle(
    p,
    r,
    Paint()..shader = ui.Gradient.radial(p, r, [color, color.withAlpha(0)]),
  );
}

void _spark(Canvas c, Offset p, double r, Color color) {
  final x = p.dx, y = p.dy;
  c.drawPath(
    Path()
      ..moveTo(x, y - r)
      ..quadraticBezierTo(x, y, x + r * .68, y)
      ..quadraticBezierTo(x, y, x, y + r)
      ..quadraticBezierTo(x, y, x - r * .68, y)
      ..quadraticBezierTo(x, y, x, y - r),
    _fill(color),
  );
}

/// A full orbit, with bounded pitch and distance. Every model point is
/// projected from world space again when the camera moves.
class IslandScene extends StatefulWidget {
  final IslandView island;
  final IslandSky weather;
  final int change;
  final String highlight;
  const IslandScene({
    super.key,
    required this.island,
    required this.weather,
    this.change = 0,
    this.highlight = '',
  });
  @override
  State<IslandScene> createState() => _SceneState();
}

class _SceneState extends State<IslandScene> with TickerProviderStateMixin {
  late final wind = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );
  late final buildUp = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1760),
    value: 1,
  );
  late final dark = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
    value: widget.weather == IslandSky.night ? 1 : 0,
  );
  late final rain = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
    value: widget.weather == IslandSky.rain ? 1 : 0,
  );
  double angle = .49, pitch = .52, zoom = 1;
  double previousZoom = 1;
  bool quiet = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    quiet = MediaQuery.disableAnimationsOf(context);
    if (quiet) {
      wind.stop();
      buildUp.value = 1;
    } else if (!wind.isAnimating) {
      wind.repeat();
    }
  }

  @override
  void didUpdateWidget(IslandScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.change != widget.change && !quiet) {
      buildUp.forward(from: 0);
    }
    if (oldWidget.weather != widget.weather) {
      final d = widget.weather == IslandSky.night ? 1.0 : 0.0;
      final r = widget.weather == IslandSky.rain ? 1.0 : 0.0;
      if (quiet) {
        dark.value = d;
        rain.value = r;
      } else {
        dark.animateTo(d, curve: Curves.easeInOut);
        rain.animateTo(r, curve: Curves.easeInOut);
      }
    }
  }

  @override
  void dispose() {
    wind.dispose();
    dark.dispose();
    rain.dispose();
    buildUp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Semantics(
      label: 'جزيرة ثلاثية الأبعاد، اسحب لتدويرها واضغط مرتين لإعادة الكاميرا',
      child: GestureDetector(
        key: const Key('orbit'),
        behavior: HitTestBehavior.opaque,
        onScaleStart: (_) => previousZoom = zoom,
        onScaleUpdate: (d) => setState(() {
          angle = (angle + d.focalPointDelta.dx * .010) % _tau;
          pitch = (pitch - d.focalPointDelta.dy * .004).clamp(.35, .84);
          zoom = (previousZoom * d.scale).clamp(.79, 1.38);
        }),
        onDoubleTap: () => setState(() {
          angle = .49;
          pitch = .52;
          zoom = 1;
        }),
        child: CustomPaint(
          painter: _SeaPainter(
            widget.island,
            widget.highlight,
            angle,
            pitch,
            zoom,
            wind,
            dark,
            rain,
            buildUp,
          ),
          size: Size.infinite,
        ),
      ),
    ),
  );
}

class _SeaPainter extends CustomPainter {
  final IslandView island;
  final String highlight;
  final double focus;
  final double angle, pitch, zoom;
  final Animation<double> wind, dark, rain, buildUp;
  _SeaPainter(
    this.island,
    this.highlight,
    this.angle,
    this.pitch,
    this.zoom,
    this.wind,
    this.dark,
    this.rain,
    this.buildUp, [
    this.focus=0,
  ]) : super(repaint: Listenable.merge([wind, dark, rain, buildUp]));
  @override
  bool shouldRepaint(covariant _SeaPainter old) => true;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width,
        h = size.height,
        t = wind.value,
        night = dark.value,
        wet = rain.value,
        fx = buildUp.value;
    final skyStretch=1+focus*.192;
    final horizon = h * .216*skyStretch;
    final u = m.min(w / 10.95, h / 18.8);
    Color tint(int d, int n, int r) =>
        _mix(_mix(Color(d), Color(n), night), Color(r), wet);
    final sky = tint(0xff47b5ed, 0xff091639, 0xff485b75);
    final line = tint(0xffeaffef, 0xff6563a5, 0xffc4ced3);
    final deep = tint(0xff087bbb, 0xff061e42, 0xff185875);
    final shore = tint(0xff48daca, 0xff12406d, 0xff3d8d97);
    final sea = tint(0xff2daade, 0xff343e80, 0xff749aae);
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          [sky, line, sea, shore, deep],
          [0, .215*skyStretch, .217*skyStretch, .475, .992],
        ),
    );
    final r = m.Random(507);
    final phi = t * _tau;
    final sun = Offset(w * .212, horizon * .61);
    for (int i = 0; i < 64; i++) {
      final p = Offset(w * r.nextDouble(), horizon * r.nextDouble());
      if (night > .01) {
        _spark(
          c,
          p,
          1.2 + 1.35 * m.sin(i + phi * 7).abs(),
          Colors.white.withValues(alpha: night * .83),
        );
      }
    }
    c.save();
    c.clipRect(Rect.fromLTWH(0, 0, w, horizon));
    final halo = tint(0xffffed9c, 0xffa3c7ff, 0xffc6d3dd);
    _glow(c, sun, u * 2.7, halo.withValues(alpha: .63 * (1 - wet)));
    _glow(c, sun, u * 1.3, halo.withValues(alpha: .92 * (1 - wet)));
    final sunSize = u * (.47 - .10 * night);
    c.drawCircle(
      sun,
      sunSize,
      _fill(
        _mix(const Color(0xfffffaca), _white, night).withValues(alpha: 1 - wet),
      ),
    );
    if (night > .0) {
      c.drawCircle(
        sun + Offset(u * .15, -u * .11),
        sunSize * .93,
        _fill(const Color(0xff2c3765).withValues(alpha: night)),
      );
    }
    // Two layers of drifting cumulus above a distant shoreline.
    for (int i = 0; i < 10; i++) {
      final x = (((i * .329 + t * (i.isEven ? 1 : 2)) % 1) * 1.65 - .32) * w;
      final y = horizon * (.68 + .28 * r.nextDouble()) - wet * u * .77;
      final p = Offset(x, y),
          rad = u * (.55 + .5 * r.nextDouble()) * (1 + wet * .9);
      final shade = tint(0xffeffefb, 0xff8286be, 0xff8798ad);
      for (int j = 0; j < 4; j++) {
        c.drawOval(
          Rect.fromCenter(
            center:
                p + Offset((j - 1.5) * rad * .46, j == 1 ? -rad * .20 : 0.0),
            width: rad * 1.26,
            height: rad * (j == 1 ? 0.92 : .57),
          ),
          _fill(
            shade.withValues(
              alpha: (.54 - .30 * night + .22 * wet).clamp(0.0, 1.0),
            ),
          ),
        );
      }
    }
    for (int layer = 0; layer < 2; layer++) {
      final path = Path()..moveTo(0, horizon);
      for (int i = 0; i <= 100; i++) {
        final f = i / 100;
        final ridge =
            (m.sin(f * 16 + layer * 2) + m.cos(f * 22 + layer * 4) + 2) *
            u *
            (layer == 0 ? 0.15 : .07);
        path.lineTo(w * f, horizon - ridge - u * .044 * r.nextDouble());
      }
      path
        ..lineTo(w, horizon)
        ..close();
      c.drawPath(
        path,
        _fill(
          tint(
            0xff438e9d,
            0xff172952,
            0xff485c70,
          ).withValues(alpha: layer == 0 ? 0.32 : .66),
        ),
      );
    }
    c.restore();
    c.drawLine(
      Offset(0, horizon),
      Offset(w, horizon),
      _stroke(Colors.white.withValues(alpha: .32), 1),
    );
    for (int i = 0; i < 320; i++) {
      final x = r.nextDouble(), y = r.nextDouble(), z = y * y;
      final p = Offset(
        w * x + u * .34 * m.sin(phi * 3 + i),
        horizon + (h - horizon) * z + u * .052 * m.sin(phi * 6 + i),
      );
      final beam = (1 - (x - .212).abs() * 5.7).clamp(0.0, 1.0);
      final len = (.075 + z * .39) * u * (.7 + r.nextDouble());
      final a =
          (.09 + .085 * m.sin(i + phi * 7) + .22 * beam) * (1 - .4 * night);
      c.drawLine(
        p,
        p + Offset(len, -.4),
        _stroke(
          (beam > .5 ? halo : Colors.white).withValues(alpha: a),
          .56 + z * 1.7,
        ),
      );
      if (i % 19 == 0 && z > .06) {
        _spark(
          c,
          p,
          3.8 * m.sin(phi * 5 + i).abs(),
          Colors.white.withValues(alpha: .78),
        );
      }
    }
    // Seabirds have independent wing phases.
    for (int i = 0; i < 5; i++) {
      final p = Offset(
        (1.2 - ((t * 2 + i * .033) % 1) * 1.5) * w,
        horizon * (.6 + .08 * m.sin(phi * 2 + i)) + .19 * u * i,
      );
      final a = m.sin(phi * 17 + i * 3);
      final q = u * (.135 + .022 * i);
      c.drawPath(
        Path()
          ..moveTo(p.dx - q, p.dy - q * a * .55)
          ..quadraticBezierTo(p.dx - q * .25, p.dy - q * .58, p.dx, p.dy)
          ..quadraticBezierTo(
            p.dx + q * .31,
            p.dy - q * .58,
            p.dx + q,
            p.dy - q * a * .55,
          ),
        _stroke(
          _mix(const Color(0xff146382), _white, night).withValues(alpha: .78),
          1.46,
        ),
      );
    }
    final center = Offset(w*(.50+.387*focus),h*(.533-.181*focus));
    final skyWorld = _Land(
      c,
      center,
      u * zoom*(1-.637*focus),
      angle,
      pitch,
      night,
      wet,
      phi,
      island,
      highlight,
      fx,
    );
    final left = _Land(
      c,
      Offset(w * (.146-.031*focus), h * (.286+.059*focus)),
      u * .43,
      angle - .4,
      .43,
      night,
      wet,
      phi,
      island,
      highlight,
      fx,
    );
    final right = _Land(
      c,
      Offset(w * .838, h * .302),
      u * .44,
      angle + .24,
      .45,
      night,
      wet,
      phi,
      island,
      highlight,
      fx,
    );
    left.small(true);
    if(focus<.17){right.small(false);}
    skyWorld.mainIsland();
    // The boat bobs and rolls with the waves independently of the island.
    final boat = Offset(
      w * (.82-.70*focus + .041 * m.sin(phi)),
      h * (.666-.211*focus + .016 * m.cos(phi * 3)),
    );
    c.save();
    c.translate(boat.dx, boat.dy);
    c.rotate(.072 * m.sin(phi * 8));
    final b = _Land(
      c,
      Offset.zero,
      u * .80,
      -.37,
      .25,
      night,
      wet,
      phi,
      island,
      highlight,
      fx,
    );
    b.boat();
    c.restore();
    if(focus>.002){
      final meadow=_Land(c,Offset(w*.5,h*(.624+.397*(1-focus))),u*1.143,-.09,.417,night,wet,phi,island,highlight,fx);
      meadow.ground(5.02,.786);
      for(final sign in [-1.0,1.0]){
        for(int i=0;i<7;i++){
          final x=sign*(3.84-.078*i*i);
          final y=(i-1.76)*.719;
          final a=_V(x,y,.54);
          meadow.shadow(a,.356,.63);
          if(i==0||i==1||i==4){
            meadow.bush(a,i==0?1.31:.91,i==0?0xFF21814f:0xFF4caa42,flowers:i!=1);
          }else{
            for(int j=0;j<4;j++){
              final f=a.shift(j*.135-.28,.12*m.sin(j*22),0);
              final h=.104+.13*m.cos(j*13+i);
              meadow.bar(f,f.shift(.068*m.cos(4*phi+j),0,h.abs()),.043,0xff368c44);
              meadow.ball(f.shift(.068*m.cos(4*phi+j),0,h.abs()),.077,j%3==0?0xffff807b:0xffffe44a);
            }
          }
        }
        // A small butterfly hovers over each flower bed.
        final bx=w*(.5+sign*(.344+.061*m.sin(3*phi+sign))),by=h*(.413+.047*m.cos(5*phi+sign));
        c.save();c.translate(bx,by);c.rotate(.38*m.sin(phi*6));
        for(final d in [-1.0,1.0]){
          c.save();c.scale(d*(.64+.36*m.cos(phi*63)),1);
          c.drawOval(const Rect.fromLTWH(.1,-7,8,9),_fill(sign==1?const Color(0xffffb23a):const Color(0xffff859f)));
          c.drawOval(const Rect.fromLTWH(0,.4,6,5),_fill(const Color(0xffffed95)));
          c.restore();
        }
        c.drawLine(const Offset(0,-3),const Offset(0,4),_stroke(const Color(0xff442529),1.54));
        c.restore();
      }
    }
    if (wet > .001) {
      for (int i = 0; i < 120; i++) {
        final y = (t * (16 + i % 7) + r.nextDouble()) % 1;
        final x = ((r.nextDouble() - y * .25) % 1);
        final a = .1 + r.nextDouble() * .41;
        c.drawLine(
          Offset(w * x, h * y),
          Offset(w * x - 3, h * y + 10 + a * 9),
          _stroke(Colors.white.withValues(alpha: a * wet), a + .5),
        );
      }
      for (int i = 0; i < 44; i++) {
        final x = .015 + .97 * r.nextDouble(), f = (t * 22 + i * .47) % 1;
        final y = horizon + (h - horizon) * r.nextDouble();
        if ((x - .5).abs() < .36 && y > h * .35 && y < h * .65) {
          continue;
        }
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x * w, y),
            width: f * 14,
            height: f * 4.5,
          ),
          _stroke(Colors.white.withValues(alpha: .59 * wet * (1 - f)), .86),
        );
      }
    }
    if (fx > 0 && fx < 1) {
      final q = 1 - m.pow(1 - fx, 3).toDouble();
      for (int i = 0; i < 66; i++) {
        final p =
            center +
            Offset(
              (r.nextDouble() - .5) * w * 1.08 * q,
              h * ((.07 - .69 * r.nextDouble()) * q + .49 * fx * fx),
            );
        final color = const [
          _gold,
          Color(0xfff78f46),
          Color(0xfffaeb9e),
          Color(0xff75fcc7),
        ][i % 4].withValues(alpha: 1 - fx * fx);
        c.save();
        c.translate(p.dx, p.dy);
        c.rotate(fx * 12 + i);
        if (i % 3 == 0) {
          _spark(c, Offset.zero, u * .165, color);
        } else {
          c.drawRect(
            Rect.fromCenter(
              center: Offset.zero,
              width: 4 * m.sin(i + fx * 13).abs(),
              height: 7,
            ),
            _fill(color),
          );
        }
        c.restore();
      }
    }
  }
}

const _white = Colors.white;

class IslandMiniature extends StatelessWidget {
  final String item;
  final double size;
  const IslandMiniature(this.item, {super.key, this.size = 60});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Mini(item));
}

class _Mini extends CustomPainter {
  final String item;
  _Mini(this.item);
  @override
  bool shouldRepaint(_Mini old) => old.item != item;
  @override
  void paint(Canvas c, Size size) {
    final w = size.width;
    final level = int.tryParse(item) ?? 3;
    final factor = switch (item) {
      'palm' => .26,
      'cherry' => .302,
      'desk' || 'bench' => .512,
      'lights' => .52,
      'shade' => .398,
      '4' || '5' => .177,
      '0' => .264,
      _ => .181,
    };
    final m = _Land(
      c,
      Offset(w * .5, w * (item == '4' || item == '5' ? 0.72 : .795)),
      w * factor,
      .52,
      .48,
      0,
      0,
      0,
      IslandView(level: level),
      '',
      1,
    );
    const v = _V(0, 0, 0);
    if (item != '4' && item != '5') {
      m.shadow(
        v,
        item == 'lights'
            ? 0.46
            : item == 'bench' || item == 'desk'
            ? 0.63
            : 1.04,
        .61,
      );
    }
    switch (item) {
      case 'palm':
        m.palm(v, 1, -.10);
      case 'cherry':
        m.cherry(v);
      case 'desk' || 'bench':
        m.seat(v, item == 'desk');
      case 'shade':
        m.umbrella(v);
      case 'lights':
        m.lamp(v.shift(-.25, 0, 0));
        m.lamp(v.shift(.28, .14, 0));
      case '4' || '5':
        m.small(item == '4');
      case '0':
        m.tent(v);
      default:
        m.house(v);
    }
  }
}

class PetIslandBackdrop extends StatelessWidget{
  final Animation<double> wind;
  final double focus;
  const PetIslandBackdrop({super.key,required this.wind,required this.focus});
  @override Widget build(BuildContext context)=>RepaintBoundary(child:CustomPaint(size:Size.infinite,painter:_SeaPainter(
    const IslandView(level:5,placed:{'lights','palm','cherry','desk'}),'',.49,.52,1,wind,
    const AlwaysStoppedAnimation(0.0),const AlwaysStoppedAnimation(0.0),
    const AlwaysStoppedAnimation(1.0),focus)));
}
