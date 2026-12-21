import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'room_people.dart';
import 'shan_scene.dart' show shanSky, ShanSky;

/// غرفتي's room, drawn through a real camera: the back wall with its window
/// (the city outside; rain, or a thunderstorm), the side walls, the wooden
/// floor, the desk with its lamp, books and tea, and the things the student
/// has earned. The big room has one huge window and a long table where
/// friends sit and study together.
///
/// So it stays smooth, everything that doesn't move is drawn once into two
/// pictures (the room, lit; the view outside) and kept; each frame then
/// draws only what moves: the rain, the clouds, the lightning, the cat, the
/// steam, the people.

/// How the room is lit: the desk lamp ('auto': on while studying), the
/// ceiling light, the little lights, how strong, and warm or white.
class RoomLights {
  final String lamp;
  final bool ceiling, fairy, warm;
  final double glow;
  const RoomLights({
    this.lamp = 'auto',
    this.ceiling = false,
    this.fairy = true,
    this.warm = true,
    this.glow = 1,
  });

  String get key =>
      '$lamp${ceiling ? 1 : 0}${fairy ? 1 : 0}${warm ? 1 : 0}'
      '${glow.toStringAsFixed(2)}';
}

/// A seat at the big room's table: who sits there, their look, whether they
/// study now, and what they just said in the chat (a bubble over them).
class RoomSeat {
  final String name, look;
  final bool studying, me;
  final String? say;
  const RoomSeat({
    required this.name,
    required this.look,
    required this.studying,
    this.me = false,
    this.say,
  });
}

class MyRoomScene extends StatefulWidget {
  /// The things in the room (roomItems ids).
  final Set<String> has;

  /// Studying now: the lamp is on and the cat sleeps; else it sits up and
  /// looks at you.
  final bool studying;

  /// 'clear', 'rain' or 'storm'.
  final String weather;

  /// The hour of the sky (null: the real hour).
  final double? hour;
  final RoomLights lights;

  /// The big room with the huge window and the long table of [seats].
  final bool big;
  final List<RoomSeat> seats;

  /// Room the panel takes at the bottom, and the bar at the top.
  final double bottom, top;

  /// A lightning strike now; [near] 0..1 (the thunder comes later when
  /// it is far, and softer).
  final void Function(double near)? onBolt;

  const MyRoomScene({
    super.key,
    required this.has,
    required this.studying,
    this.weather = 'rain',
    this.hour,
    this.lights = const RoomLights(),
    this.big = false,
    this.seats = const [],
    this.bottom = 0,
    this.top = 70,
    this.onBolt,
  });

  /// For tests and pictures: the hour when [hour] is null.
  static double? debugHour;

  /// For tests and pictures: a lightning strike this long ago (seconds).
  static double? debugBolt;

  bool get rain => weather != 'clear';

  @override
  State<MyRoomScene> createState() => _MyRoomSceneState();
}

class _MyRoomSceneState extends State<MyRoomScene>
    with SingleTickerProviderStateMixin {
  final t = ValueNotifier(0.0);
  late final Ticker _tick;
  final _cache = _RoomCache();
  final _storm = _Storm();
  double _pan = .5;

  @override
  void initState() {
    super.initState();
    _tick = createTicker((d) {
      final s = d.inMicroseconds / 1e6;
      if (widget.weather == 'storm') {
        _storm.step(s, widget.onBolt);
      } else {
        _storm.next = s + 3;
      }
      t.value = s;
    })..start();
  }

  @override
  void dispose() {
    _tick.dispose();
    t.dispose();
    _cache.dispose();
    super.dispose();
  }

  double get _hour {
    final h = widget.hour ?? MyRoomScene.debugHour;
    if (h != null) return h;
    final n = DateTime.now();
    // in steps of three minutes, so the room is drawn again only then
    return ((n.hour * 60 + n.minute) ~/ 3) * 3 / 60;
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    final cfg = _Cfg(
      has: widget.has,
      studying: widget.studying,
      weather: widget.weather,
      hour: _hour,
      lights: widget.lights,
      big: widget.big,
      seats: widget.seats,
      bottom: widget.bottom,
      top: widget.top,
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // the big room is wider than the phone: slide to look around
      onHorizontalDragUpdate: widget.big
          ? (d) {
              final r = _cache.panRange;
              if (r <= 0) return;
              setState(() => _pan = (_pan - d.delta.dx / r).clamp(0.0, 1.0));
            }
          : null,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _RoomPainter(
            t: t,
            cfg: cfg,
            cache: _cache,
            storm: _storm,
            pan: _pan,
            dpr: dpr,
          ),
        ),
      ),
    );
  }
}

/// The lightning: when the next strike comes, and the last one.
class _Storm {
  final _rnd = math.Random();
  double next = 2.5, at = -100, x = .5, near = .5;
  int seed = 0;

  void step(double s, void Function(double near)? onBolt) {
    if (s < next) return;
    at = s;
    seed++;
    x = .1 + _rnd.nextDouble() * .8;
    near = _rnd.nextDouble();
    // now and then a second strike close after
    next = s + (_rnd.nextDouble() < .25 ? 1.2 : 6 + _rnd.nextDouble() * 12);
    onBolt?.call(near);
  }

  /// The flash's strength [d] seconds after the strike: a bright flicker,
  /// then a fade.
  static double flash(double d) {
    if (d < 0 || d > 1.4) return 0;
    if (d < .07) return 1;
    if (d < .13) return .3;
    if (d < .22) return .9;
    if (d < .27) return .45;
    return math.max(0, .55 * (1 - (d - .27) / 1.1));
  }
}

class _RoomCache {
  String key = '';
  ui.Image? sky, city, room;
  Rect win = Rect.zero;
  double panRange = 0, worldW = 0;
  Offset? tower;
  final tags = <String, TextPainter>{};

  void dispose() {
    sky?.dispose();
    city?.dispose();
    room?.dispose();
    sky = city = room = null;
  }
}

class _Cfg {
  final Set<String> has;
  final bool studying, big;
  final String weather;
  final double hour, bottom, top;
  final RoomLights lights;
  final List<RoomSeat> seats;
  const _Cfg({
    required this.has,
    required this.studying,
    required this.weather,
    required this.hour,
    required this.lights,
    required this.big,
    required this.seats,
    required this.bottom,
    required this.top,
  });

  String get key =>
      '${(has.toList()..sort()).join(',')}|$studying|$weather|'
      '${hour.toStringAsFixed(2)}|${lights.key}|$big|'
      '${big ? seats.map((s) => s.studying ? 1 : 0).join() : ''}|$bottom|$top';
}

// ------------------------------------------------------------------ camera

/// A pinhole camera looking at the back wall (z = 0) from z = [z0], at
/// [eye] metres up; the room's vanishing point at ([vx], [vy]).
class _Cam {
  final double f, z0, eye, vx, vy;
  const _Cam(this.f, this.z0, this.eye, this.vx, this.vy);

  Offset p(double x, double y, double z) =>
      Offset(vx + f * x / (z0 - z), vy + f * (eye - y) / (z0 - z));

  /// Pixels per metre at depth [z].
  double k(double z) => f / (z0 - z);

  /// The canvas matrix that draws a flat thing whose local (0, 0) is at
  /// [o] and whose local unit (a centimetre) runs along [u] and [v].
  Float64List plane(List<double> o, List<double> u, List<double> v) {
    final p = Matrix4.zero()
      ..setEntry(0, 0, f)
      ..setEntry(0, 2, -vx)
      ..setEntry(0, 3, vx * z0)
      ..setEntry(1, 1, -f)
      ..setEntry(1, 2, -vy)
      ..setEntry(1, 3, f * eye + vy * z0)
      ..setEntry(2, 2, 1)
      ..setEntry(3, 2, -1)
      ..setEntry(3, 3, z0);
    final m = Matrix4.zero()
      ..setEntry(0, 0, u[0] / 100)
      ..setEntry(1, 0, u[1] / 100)
      ..setEntry(2, 0, u[2] / 100)
      ..setEntry(0, 1, v[0] / 100)
      ..setEntry(1, 1, v[1] / 100)
      ..setEntry(2, 1, v[2] / 100)
      ..setEntry(2, 2, 1)
      ..setEntry(0, 3, o[0])
      ..setEntry(1, 3, o[1])
      ..setEntry(2, 3, o[2])
      ..setEntry(3, 3, 1);
    return (p * m as Matrix4).storage;
  }
}

/// The room's measures, in metres: the small room, or the big one.
class _Lay {
  final bool big;
  final double rw, rh, winX, winY0, winY1, deskY, deskZ0, deskZ1, deskX;
  final double z0, eye, deep;
  const _Lay.small()
    : big = false,
      rw = 1.45,
      rh = 2.7,
      winX = .56,
      winY0 = 1.04,
      winY1 = 2.2,
      deskY = .76,
      deskZ0 = .05,
      deskZ1 = .8,
      deskX = .82,
      z0 = 2.5,
      eye = 1.32,
      deep = 4;
  const _Lay.big()
    : big = true,
      rw = 2.7,
      rh = 3.1,
      winX = 2.2,
      winY0 = .92,
      winY1 = 2.85,
      deskY = .76,
      deskZ0 = .22,
      deskZ1 = .95,
      deskX = 2.05,
      z0 = 4.6,
      eye = 1.55,
      deep = 6;
}

/// The big table's seats, the middle ones first (the first is mine).
const roomSeatX = [-.3, .3, -.9, .9, -1.5, 1.5];
const _seatZ = 1.3;

class _Lamp {
  final Offset at;
  final double reach, i;
  final Color col;
  const _Lamp(this.at, this.reach, this.i, this.col);
}

// ---------------------------------------------------------------- textures

ui.Image? _floorTile, _wallTile, _cloudImg;

/// Wooden planks, 128 cm square (one pixel a half centimetre).
ui.Image _floor() => _floorTile ??= () {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final rnd = math.Random(3);
  const plank = 32.0; // 16 cm
  for (var i = 0; i < 8; i++) {
    final x = i * plank;
    final base = Color.lerp(
      const Color(0xFF8A5A34),
      const Color(0xFF6E4426),
      rnd.nextDouble(),
    )!;
    // two lengths in each row, their joints at different places
    final cut = 40 + rnd.nextDouble() * 170;
    for (final (y0, y1) in [(0.0, cut), (cut, 256.0)]) {
      final r = Rect.fromLTRB(x, y0, x + plank, y1);
      c.drawRect(
        r,
        Paint()
          ..color = Color.lerp(
            base,
            const Color(0xFF9C6A40),
            rnd.nextDouble() * .35,
          )!,
      );
      // the grain, and a knot now and then
      for (var g = 0; g < 7; g++) {
        final gx = x + 3 + rnd.nextDouble() * (plank - 6);
        c.drawLine(
          Offset(gx, y0),
          Offset(gx + rnd.nextDouble() * 3 - 1.5, y1),
          Paint()
            ..color = const Color(0xFF4A2C16).withValues(alpha: .12)
            ..strokeWidth = .6 + rnd.nextDouble(),
        );
      }
      if (rnd.nextDouble() < .3) {
        c.drawOval(
          Rect.fromCenter(
            center: Offset(x + plank / 2, y0 + (y1 - y0) * rnd.nextDouble()),
            width: 5,
            height: 9,
          ),
          Paint()..color = const Color(0x334A2C16),
        );
      }
      c.drawLine(
        Offset(x, y0),
        Offset(x + plank, y0),
        Paint()
          ..color = const Color(0x66301A0A)
          ..strokeWidth = 1,
      );
    }
    c.drawLine(
      Offset(x, 0),
      Offset(x, 256),
      Paint()
        ..color = const Color(0x88301A0A)
        ..strokeWidth = 1.2,
    );
  }
  return rec.endRecording().toImageSync(256, 256);
}();

/// Plaster, a metre square: soft blotches of a warm white.
ui.Image _wall() => _wallTile ??= () {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final rnd = math.Random(5);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 200, 200),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  for (var i = 0; i < 160; i++) {
    final o = Offset(rnd.nextDouble() * 200, rnd.nextDouble() * 200);
    final r = 4 + rnd.nextDouble() * 14;
    final p = Paint()
      ..color = (rnd.nextBool() ? Colors.black : Colors.white).withValues(
        alpha: .025 + rnd.nextDouble() * .03,
      )
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r / 2);
    // drawn again across the edges, so it tiles
    for (final d in const [Offset.zero, Offset(200, 0), Offset(-200, 0)]) {
      for (final e in const [Offset.zero, Offset(0, 200), Offset(0, -200)]) {
        c.drawCircle(o + d + e, r, p);
      }
    }
  }
  return rec.endRecording().toImageSync(200, 200);
}();

/// A soft white cloud, tinted when drawn.
ui.Image _cloud() => _cloudImg ??= () {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final rnd = math.Random(9);
  for (var i = 0; i < 18; i++) {
    final o = Offset(50 + rnd.nextDouble() * 156, 52 + rnd.nextDouble() * 34);
    final r = 16 + rnd.nextDouble() * 26;
    c.drawCircle(
      o,
      r,
      Paint()
        ..color = Colors.white.withValues(alpha: .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
  }
  return rec.endRecording().toImageSync(256, 128);
}();

// ----------------------------------------------------------------- painter

class _RoomPainter extends CustomPainter {
  final ValueNotifier<double> t;
  final _Cfg cfg;
  final _RoomCache cache;
  final _Storm storm;
  final double pan, dpr;
  _RoomPainter({
    required this.t,
    required this.cfg,
    required this.cache,
    required this.storm,
    this.pan = .5,
    this.dpr = 1,
  }) : super(repaint: t);

  static double _h01(int a, int b) {
    final x = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  late _Cam _cam;
  late _Lay L;
  late ShanSky sky;
  late double time, night, worldW, flash;
  late Color _ambient, _dark, _lampCol;
  final _lamps = <_Lamp>[];

  Set<String> get has => cfg.has;
  bool get studying => cfg.studying;
  bool get rain => cfg.weather != 'clear';
  bool get storming => cfg.weather == 'storm';
  RoomLights get lights => cfg.lights;

  // the room's measures (the small room or the big one)
  double get _rw => L.rw;
  double get _rh => L.rh;
  double get _winX => L.winX;
  double get _winY0 => L.winY0;
  double get _winY1 => L.winY1;
  double get _deskY => L.deskY;
  double get _deskZ0 => L.deskZ0;
  double get _deskZ1 => L.deskZ1;
  double get _deskX => L.deskX;

  /// My desk lamp's strength.
  double get lamp => switch (lights.lamp) {
    'on' => 1.0,
    'off' => 0.0,
    _ => studying ? 1.0 : (night > .45 ? .55 : 0.0),
  };

  /// The people at the big table, by seat.
  List<RoomSeat> get _seats => cfg.big ? cfg.seats.take(6).toList() : const [];

  void _setup(Size s) {
    sky = shanSky(cfg.hour);
    night = sky.night;
    L = cfg.big ? const _Lay.big() : const _Lay.small();
    final small = s.height < 300;
    final top0 = small ? 0.0 : cfg.top;
    final bot = small ? s.height : math.max(top0 + 220, s.height - cfg.bottom);
    final avail = bot - top0;
    if (!L.big) {
      // the back wall takes most of the width, and fits the height
      final f = math.min(
        1.02 * s.width * L.z0 / (2 * _rw),
        .92 * avail * L.z0 / _rh,
      );
      worldW = s.width;
      _cam = _Cam(
        f,
        L.z0,
        L.eye,
        s.width / 2,
        top0 + avail * (small ? .44 : .47),
      );
    } else {
      // the big room fits the height; slide sideways to see all of it
      final f = math.min(
        .86 * avail * L.z0 / _rh,
        1.3 * s.width * L.z0 / (2 * _rw),
      );
      final wall = 2 * _rw * f / L.z0;
      worldW = math.max(s.width, wall + 40);
      _cam = _Cam(f, L.z0, L.eye, worldW / 2, top0 + avail * .44);
    }
    _lights();
  }

  /// The light of the room: the dark of the hour and the weather, the
  /// ceiling light, and each lamp that is on.
  void _lights() {
    final dim =
        night * .82 + (storming ? .3 : (rain ? .14 : 0)) * (1 - night * .5);
    var amb = Color.lerp(
      const Color(0xFFFFFFFF),
      const Color(0xFF1A2038),
      dim.clamp(0.0, .92),
    )!;
    _dark = amb;
    final g = lights.glow.clamp(.3, 1.5);
    _lampCol = lights.warm ? const Color(0xFFFFC98A) : const Color(0xFFFFF3E2);
    final ceilCol = lights.warm
        ? const Color(0xFFFFE3BC)
        : const Color(0xFFF4F6FF);
    if (lights.ceiling) {
      amb = Color.lerp(amb, ceilCol, (.62 * g).clamp(0.0, .9))!;
    }
    _ambient = amb;
    _lamps.clear();
    if (lights.ceiling) {
      for (final x in _pendants) {
        _lamps.add(
          _Lamp(
            _cam.p(x, _rh - _pendDrop - .07, _pendZ),
            _cam.k(_pendZ) * (L.big ? 2.2 : 1.6),
            .32 * g,
            ceilCol,
          ),
        );
      }
    }
    if (!L.big) {
      final i = lamp;
      if (i > 0) {
        _lamps.add(
          _Lamp(
            _lampAt + Offset(0, _cam.k(.4) * .45),
            _cam.k(.4) * 1.9 * (.75 + .25 * g),
            .95 * i * g,
            _lampCol,
          ),
        );
      }
    } else {
      final ss = _seats;
      for (var n = 0; n < ss.length; n++) {
        final s = ss[n];
        final i = s.me ? lamp : (s.studying ? 1.0 : (night > .45 ? .35 : 0.0));
        if (i <= 0) continue;
        final x = roomSeatX[n] + .2;
        _lamps.add(
          _Lamp(
            _cam.p(x, _deskY + .25, .45),
            _cam.k(.45) * 1.25 * (.75 + .25 * g),
            .9 * i * g,
            _lampCol,
          ),
        );
      }
    }
    if (has.contains('lights') && lights.fairy) {
      _lamps.add(
        _Lamp(
          _cam.p(0, _winY1 + .1, .1),
          _cam.k(.1) * (_winX + .4),
          .16 + night * .1,
          const Color(0xFFFFD9A0),
        ),
      );
    }
  }

  List<double> get _pendants => L.big ? const [-1.4, 0, 1.4] : const [0];

  /// Where the ceiling lamps hang (their depth, how far they drop).
  double get _pendZ => L.big ? 1.1 : 1.55;
  double get _pendDrop => L.big ? .55 : .32;

  /// The light at [p] (the colour things there are multiplied by).
  Color _lumAt(Offset p) {
    var r = _ambient.r, g = _ambient.g, b = _ambient.b;
    for (final l in _lamps) {
      final d = (p - l.at).distance / l.reach;
      final a = d <= .35
          ? 1 - .45 * d / .35
          : d <= 1
          ? .55 * (1 - (d - .35) / .65)
          : 0.0;
      if (a <= 0) continue;
      r += l.col.r * a * l.i;
      g += l.col.g * a * l.i;
      b += l.col.b * a * l.i;
    }
    return Color.from(
      alpha: 1,
      red: r.clamp(0, 1),
      green: g.clamp(0, 1),
      blue: b.clamp(0, 1),
    );
  }

  @override
  void paint(Canvas c, Size s) {
    time = t.value;
    _setup(s);
    final key = '${cfg.key}|${s.width.round()}x${s.height.round()}|$dpr';
    if (cache.key != key || cache.room == null) _bake(s, key);
    final d = MyRoomScene.debugBolt;
    flash = !storming
        ? 0
        : d != null
        ? _Storm.flash(d)
        : _Storm.flash(time - storm.at);
    final off = -pan * cache.panRange;

    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF15110D));
    c.save();
    c.translate(off, 0);
    final w = cache.win;
    _image(c, cache.sky!, w);
    c.save();
    c.clipRect(w);
    _skyLive(c, w);
    _image(c, cache.city!, w);
    _rainLive(c, w);
    c.restore();
    _image(c, cache.room!, Rect.fromLTWH(0, 0, worldW, s.height));
    _roomLive(c, s);
    c.restore();
    // the edges of the picture a little darker, like a camera's
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = ui.Gradient.radial(
          s.center(Offset.zero),
          s.longestSide * .75,
          [const Color(0x00000000), const Color(0x55000000)],
          [.55, 1],
        ),
    );
  }

  void _image(Canvas c, ui.Image img, Rect dst) => c.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    dst,
    Paint()..filterQuality = FilterQuality.medium,
  );

  /// Draws the still parts once: the sky, the city, the room (lit).
  void _bake(Size s, String key) {
    cache.dispose();
    cache.key = key;
    cache.worldW = worldW;
    cache.panRange = math.max(0, worldW - s.width);
    final sc = math.min(dpr, 2.0);
    final w = _win;
    cache.win = w;
    final out = Color.lerp(Colors.white, _dark, .4)!;

    ui.Image bake(Size size, Offset origin, void Function(Canvas) draw) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.scale(sc);
      c.translate(-origin.dx, -origin.dy);
      draw(c);
      return rec.endRecording().toImageSync(
        math.max(1, (size.width * sc).ceil()),
        math.max(1, (size.height * sc).ceil()),
      );
    }

    /// [draw], then multiplied by the light only where it drew.
    void lit(
      Canvas c,
      Rect r,
      void Function(Canvas) draw,
      void Function(Canvas) light,
    ) {
      final rec = ui.PictureRecorder();
      draw(Canvas(rec));
      final pic = rec.endRecording();
      c.drawPicture(pic);
      c.saveLayer(r, Paint()..blendMode = BlendMode.srcATop);
      c.drawPicture(pic);
      light(c);
      c.restore();
      pic.dispose();
    }

    cache.sky = bake(w.size, w.topLeft, (c) {
      _sky(c, w);
      c.drawRect(
        w,
        Paint()
          ..blendMode = BlendMode.multiply
          ..color = out,
      );
    });
    cache.city = bake(w.size, w.topLeft, (c) {
      lit(c, w, (c) => _city(c, w), (c) {
        c.drawRect(
          w,
          Paint()
            ..blendMode = BlendMode.multiply
            ..color = out,
        );
      });
    });
    final world = Rect.fromLTWH(0, 0, worldW, s.height);
    cache.room = bake(world.size, Offset.zero, (c) {
      lit(c, world, _roomStill, (c) => _lightMap(c, world));
      _glows(c);
    });
  }

  // ------------------------------------------------------------ the window

  Rect get _win =>
      Rect.fromPoints(_cam.p(-_winX, _winY1, 0), _cam.p(_winX, _winY0, 0));

  /// The sky in the window: its colours by the hour and the weather, the
  /// sun or the moon.
  void _sky(Canvas c, Rect w) {
    final k = sky;
    final grey = storming ? .78 : (rain ? .55 : 0.0);
    final top = Color.lerp(
      k.top,
      storming ? const Color(0xFF262C36) : const Color(0xFF4A5566),
      grey,
    )!;
    final mid = Color.lerp(
      k.mid,
      storming ? const Color(0xFF3A414C) : const Color(0xFF6A7380),
      grey,
    )!;
    final low = Color.lerp(
      k.low,
      storming ? const Color(0xFF4A505A) : const Color(0xFF7D8590),
      grey,
    )!;
    c.drawRect(
      w,
      Paint()
        ..shader = ui.Gradient.linear(
          w.topCenter,
          w.bottomCenter,
          [top, mid, low],
          [0, .55, 1],
        ),
    );
    if (rain) return;
    final h = cfg.hour % 24;
    final u = math.min(w.width, w.height * 1.1);
    if (night > .5) {
      final m = Offset(w.left + w.width * .78, w.top + w.height * .2);
      c.drawCircle(
        m,
        u * .14,
        Paint()
          ..shader = ui.Gradient.radial(m, u * .14, [
            const Color(0x44FFF4D6),
            const Color(0x00FFF4D6),
          ]),
      );
      c.drawCircle(m, u * .035, Paint()..color = const Color(0xFFFFF4D6));
      // its seas
      for (final (dx, dy, r) in const [
        (-.01, -.008, .012),
        (.012, .006, .009),
        (-.004, .014, .006),
      ]) {
        c.drawCircle(
          m + Offset(dx * u, dy * u),
          r * u,
          Paint()..color = const Color(0x22A0906A),
        );
      }
    } else {
      // the sun across the sky
      final day = ((h - 5.5) / 13.5).clamp(0.0, 1.0);
      final o = Offset(
        w.left + w.width * (.9 - day * .8),
        w.top + w.height * (.62 - math.sin(day * math.pi) * .45),
      );
      c.drawCircle(
        o,
        u * .2,
        Paint()
          ..shader = ui.Gradient.radial(o, u * .2, [
            const Color(0x88FFE9B0),
            const Color(0x00FFE9B0),
          ]),
      );
      c.drawCircle(o, u * .045, Paint()..color = const Color(0xFFFFF3D0));
      // a few still clouds on a clear day
      final cl = _cloud();
      for (var i = 0; i < 3; i++) {
        final cw = w.width * (.3 + _h01(i, 60) * .2);
        c.drawImageRect(
          cl,
          const Rect.fromLTWH(0, 0, 256, 128),
          Rect.fromLTWH(
            w.left + w.width * _h01(i, 61) * .8 - cw * .2,
            w.top + w.height * (.1 + _h01(i, 62) * .25),
            cw,
            cw * .45,
          ),
          Paint()
            ..color = Colors.white.withValues(alpha: .5 * (1 - night))
            ..colorFilter = ColorFilter.mode(
              Color.lerp(Colors.white, sky.low, .3)!,
              BlendMode.modulate,
            ),
        );
      }
    }
  }

  /// What moves in the sky: the stars, the rain clouds, the lightning.
  void _skyLive(Canvas c, Rect w) {
    if (!rain && night > .5) {
      for (var i = 0; i < 60; i++) {
        final o = Offset(
          w.left + _h01(i, 1) * w.width,
          w.top + _h01(i, 2) * w.height * .6,
        );
        final tw = .5 + .5 * math.sin(time * (1 + _h01(i, 3) * 2) + i);
        c.drawCircle(
          o,
          .5 + _h01(i, 4) * .9,
          Paint()..color = Colors.white.withValues(alpha: night * .8 * tw),
        );
      }
    }
    if (rain) {
      // clouds drifting by, faster and darker in a storm
      final cl = _cloud();
      final n = storming ? 9 : 6;
      final tint = Color.lerp(
        storming ? const Color(0xFF6A7080) : const Color(0xFFA0A8B4),
        const Color(0xFF20242E),
        night,
      )!;
      for (var i = 0; i < n; i++) {
        final cw = w.width * (.45 + _h01(i, 7) * .35) + 60;
        final span = w.width + cw;
        final sp = (storming ? 9 : 4) + i * 1.3;
        final x = w.left - cw + ((_h01(i, 6) * span + time * sp) % span);
        final y = w.top + w.height * (.0 + _h01(i, 5) * .38) - cw * .12;
        c.drawImageRect(
          cl,
          const Rect.fromLTWH(0, 0, 256, 128),
          Rect.fromLTWH(x, y, cw, cw * .5),
          Paint()
            ..color = Colors.white.withValues(alpha: storming ? .9 : .75)
            ..colorFilter = ColorFilter.mode(tint, BlendMode.modulate),
        );
      }
    }
    if (flash > 0) {
      // the sky lights up behind the city
      c.drawRect(
        w,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFF8A9CC8).withValues(alpha: .75 * flash),
      );
      final d = MyRoomScene.debugBolt ?? (time - storm.at);
      if (d < .32) _bolt(c, w, flash);
    }
  }

  /// A lightning bolt: a jagged line down to the city, with branches.
  void _bolt(Canvas c, Rect w, double a) {
    final rnd = math.Random(storm.seed * 31 + 7);
    final pts = <Offset>[Offset(w.left + w.width * storm.x, w.top - 4)];
    final end = w.top + w.height * (.6 + rnd.nextDouble() * .2);
    const steps = 14;
    final branches = <List<Offset>>[];
    for (var i = 1; i <= steps; i++) {
      final last = pts.last;
      pts.add(
        Offset(
          last.dx + (rnd.nextDouble() - .5) * w.width * .07,
          w.top + (end - w.top) * i / steps,
        ),
      );
      if (i > 3 && i < 11 && rnd.nextDouble() < .22) {
        final b = <Offset>[pts.last];
        final dir = rnd.nextBool() ? 1 : -1;
        for (var j = 0; j < 4; j++) {
          b.add(
            b.last +
                Offset(
                  dir * w.width * (.015 + rnd.nextDouble() * .03),
                  w.height * (.03 + rnd.nextDouble() * .03),
                ),
          );
        }
        branches.add(b);
      }
    }
    void line(List<Offset> p, double width, Color col, [double blur = 0]) {
      final path = Path()..addPolygon(p, false);
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..color = col
          ..blendMode = BlendMode.plus
          ..maskFilter = blur > 0
              ? MaskFilter.blur(BlurStyle.normal, blur)
              : null,
      );
    }

    final u = math.max(1.0, w.width / 300);
    line(pts, 10 * u, const Color(0xFF7A8CFF).withValues(alpha: .5 * a), 8);
    for (final b in branches) {
      line(b, 1.2 * u, Colors.white.withValues(alpha: .7 * a));
    }
    line(pts, 2.2 * u, Colors.white.withValues(alpha: a));
  }

  /// Baghdad across the river: three rows of buildings, the tower, palms,
  /// and at night the windows lit.
  void _city(Canvas c, Rect w) {
    final base = w.bottom;
    final u = math.min(w.width, w.height * 1.15);
    for (var row = 0; row < 3; row++) {
      final far = 1 - row / 3; // 1 far .. near
      final col = Color.lerp(
        Color.lerp(const Color(0xFF6C7380), const Color(0xFF1A1E2C), night)!,
        rain ? const Color(0xFF8A929E) : sky.low,
        far * (rain ? .55 : .45),
      )!;
      final rnd = math.Random(20 + row);
      var x = w.left - 10;
      final win = 5.0 * u / 300;
      while (x < w.right + 10) {
        final bw = u * (.05 + rnd.nextDouble() * .08);
        final bh = u * (.12 + rnd.nextDouble() * .2) * (.6 + row * .25);
        final r = Rect.fromLTWH(x, base - bh, bw, bh);
        c.drawRect(r, Paint()..color = col);
        // a lighter edge where the light falls, and roof things
        c.drawRect(
          Rect.fromLTWH(r.left, r.top, bw * .18, bh),
          Paint()..color = Colors.white.withValues(alpha: .04),
        );
        if (rnd.nextDouble() < .4) {
          c.drawRect(
            Rect.fromLTWH(
              r.left + bw * .2,
              r.top - u * .012,
              bw * .2,
              u * .012,
            ),
            Paint()..color = col,
          );
        }
        // lit windows at night
        if (night > .3) {
          final lit = math.Random(row * 100 + x.round());
          for (
            var wy = r.top + win;
            wy < r.bottom - win * .6;
            wy += win + row
          ) {
            for (
              var wx = r.left + win * .6;
              wx < r.right - win * .6;
              wx += win + row
            ) {
              if (lit.nextDouble() < .3) {
                c.drawRect(
                  Rect.fromLTWH(
                    wx,
                    wy,
                    win * (.32 + row * .1),
                    win * (.36 + row * .1),
                  ),
                  Paint()
                    ..color =
                        (lit.nextDouble() < .2
                                ? const Color(0xFFDDE8FF)
                                : const Color(0xFFFFD58A))
                            .withValues(alpha: night * (.5 + row * .2)),
                );
              }
            }
          }
        }
        x += bw + rnd.nextDouble() * 4;
      }
      if (row == 1) {
        // برج بغداد: a tall shaft with its round top
        final tx = w.left + w.width * .3;
        final th = u * .62;
        final tw = u / 300;
        c.drawRect(
          Rect.fromLTWH(tx - 2.5 * tw, base - th, 5 * tw, th),
          Paint()..color = col,
        );
        c.drawOval(
          Rect.fromCenter(
            center: Offset(tx, base - th),
            width: 22 * tw,
            height: 9 * tw,
          ),
          Paint()..color = col,
        );
        c.drawRect(
          Rect.fromLTWH(tx - .8 * tw, base - th - 16 * tw, 1.6 * tw, 12 * tw),
          Paint()..color = col,
        );
        cache.tower = Offset(tx, base - th - 16 * tw);
      }
      if (row == 2) {
        // palms in front
        final palms = (w.width / u * 3).round();
        for (var i = 0; i < palms; i++) {
          final px = w.left + w.width * ((i + .3 + _h01(i, 9) * .3) / palms);
          final ph = u * (.2 + _h01(i, 8) * .08);
          final pc = Color.lerp(
            const Color(0xFF2E3A24),
            const Color(0xFF0C100C),
            math.max(night, rain ? .4 : 0),
          )!;
          c.drawLine(
            Offset(px, base),
            Offset(px + 3, base - ph),
            Paint()
              ..color = pc
              ..strokeWidth = 2.4 * u / 300,
          );
          for (var l = 0; l < 7; l++) {
            final a = -math.pi / 2 + (l - 3) * .45 + (storming ? .25 : 0);
            final tip =
                Offset(px + 3, base - ph) +
                Offset(math.cos(a), math.sin(a) + .5) * ph * .3;
            c.drawLine(
              Offset(px + 3, base - ph),
              tip,
              Paint()
                ..color = pc
                ..strokeWidth = 2 * u / 300
                ..strokeCap = StrokeCap.round,
            );
          }
        }
      }
    }
    if (rain) {
      // the rain's mist over the city
      c.drawRect(
        w,
        Paint()
          ..shader = ui.Gradient.linear(w.topCenter, w.bottomCenter, [
            const Color(0x00A0A8B4),
            const Color(0xFF9AA4B0).withValues(alpha: storming ? .32 : .2),
          ]),
      );
    }
  }

  /// The rain falling behind the glass (three depths, slanting in the
  /// storm's wind), the red light on the tower, and drops running down.
  void _rainLive(Canvas c, Rect w) {
    final tw = cache.tower;
    if (tw != null && night > .3) {
      final blink = (math.sin(time * 2.4) > .2) ? 1.0 : .2;
      c.drawCircle(
        tw,
        2,
        Paint()..color = const Color(0xFFFF4A3A).withValues(alpha: blink),
      );
    }
    if (!rain) return;
    final u = math.max(1.0, w.height / 300);
    final slant = storming ? .32 : .12;
    final bright = (.16 + (1 - night) * .14 + flash * .4);
    for (final (n, sp, len, alpha, width) in [
      (storming ? 150 : 90, 260.0, 10.0, .55, .6),
      (storming ? 110 : 60, 420.0, 16.0, .8, .9),
      (storming ? 50 : 24, 620.0, 26.0, 1.0, 1.2),
    ]) {
      final pts = Float32List(n * 4);
      final l = len * u, h = w.height + l * 2;
      for (var i = 0; i < n; i++) {
        final v = sp * u * (.8 + _h01(i, 11 + sp.round()) * .4);
        final y = ((time * v + _h01(i, 13) * 900) % h) - l;
        final x0 = w.left + _h01(i, 12 + sp.round()) * (w.width + h * slant);
        final x = x0 - (y + l) * slant;
        pts[i * 4] = x;
        pts[i * 4 + 1] = w.top + y;
        pts[i * 4 + 2] = x - l * slant;
        pts[i * 4 + 3] = w.top + y + l;
      }
      c.drawRawPoints(
        ui.PointMode.lines,
        pts,
        Paint()
          ..color = const Color(0xFFDDE6F0).withValues(alpha: bright * alpha)
          ..strokeWidth = width * u
          ..strokeCap = StrokeCap.round,
      );
    }
    // drops running down the glass, leaving a wet line
    final runs = storming ? 16 : 9;
    for (var i = 0; i < runs; i++) {
      final x = w.left + _h01(i, 15) * w.width;
      final sp = (12 + _h01(i, 17) * 22) * u;
      final y = w.top + ((_h01(i, 16) * w.height + time * sp) % w.height);
      final r = (1.4 + _h01(i, 14) * 1.6) * u;
      c.drawLine(
        Offset(x, math.max(w.top, y - 40 * u)),
        Offset(x + math.sin(y * .05) * 1.5, y),
        Paint()
          ..shader = ui.Gradient.linear(Offset(x, y - 40 * u), Offset(x, y), [
            const Color(0x00FFFFFF),
            const Color(0x26FFFFFF),
          ])
          ..strokeWidth = r * .7,
      );
      final o = Offset(x + math.sin(y * .05) * 1.5, y);
      c.drawCircle(o, r, Paint()..color = const Color(0x55203040));
      c.drawCircle(
        o + Offset(-r * .3, -r * .35),
        r * .42,
        Paint()..color = Colors.white.withValues(alpha: .6),
      );
    }
  }

  // --------------------------------------------------------- the still room

  void _roomStill(Canvas c) {
    _walls(c);
    if (has.contains('lights')) _lightString(c);
    if (!L.big) _curtains(c);
    _ceilingLamps(c);
    _floorThings(c);
    L.big ? _table(c) : _desk(c);
  }

  Color _lit(Color base, [double shade = 0]) =>
      Color.lerp(base, Colors.black, shade)!;

  Paint get _wallTex => Paint()
    ..shader = ImageShader(
      _wall(),
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(.5, .5, 1).storage,
    );

  void _walls(Canvas c) {
    const wallCol = Color(0xFFE4D3B8);
    final ww = _rw * 200, wh = _rh * 100, deep = L.deep * 100;
    final wl = (_rw - _winX) * 100, wr = (_rw + _winX) * 100;
    final wb = _winY0 * 100, wt = _winY1 * 100;

    // the back wall, with the window cut out
    c.save();
    c.transform(_cam.plane([-_rw, 0, 0], [1, 0, 0], [0, 1, 0]));
    final back = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(0, 0, ww, wh))
      ..addRect(Rect.fromLTRB(wl, wb, wr, wt));
    c.drawPath(back, Paint()..color = wallCol);
    c.drawPath(
      back,
      _wallTex
        ..colorFilter = const ColorFilter.mode(wallCol, BlendMode.modulate),
    );
    // the corners and the floor's edge a little darker (the light reaches
    // them less)
    for (final (r, a, b) in [
      (Rect.fromLTWH(0, 0, 30, wh), Offset.zero, const Offset(30, 0)),
      (Rect.fromLTWH(ww - 30, 0, 30, wh), Offset(ww, 0), Offset(ww - 30, 0)),
      (Rect.fromLTWH(0, 0, ww, 40), Offset.zero, const Offset(0, 40)),
      (Rect.fromLTWH(0, wh - 25, ww, 25), Offset(0, wh), Offset(0, wh - 25)),
    ]) {
      c.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(a, b, [
            const Color(0x30000000),
            const Color(0x00000000),
          ]),
      );
    }
    // the skirting
    c.drawRect(
      Rect.fromLTWH(0, 0, ww, 10),
      Paint()..color = const Color(0xFF6B4A30),
    );
    // the window frame and its panes: wood in the small room, thin black
    // steel in the big one
    final frame = Paint()
      ..color = L.big ? const Color(0xFF22252A) : const Color(0xFF5A3A22);
    final fw = L.big ? 5.0 : 7.0;
    c.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Rect.fromLTRB(wl - fw, wb - 4, wr + fw, wt + fw))
        ..addRect(Rect.fromLTRB(wl, wb, wr, wt)),
      frame,
    );
    final panes = L.big ? 5 : 2;
    for (var i = 1; i < panes; i++) {
      final x = wl + (wr - wl) * i / panes;
      c.drawRect(Rect.fromLTRB(x - 2, wb, x + 2, wt), frame);
    }
    final ty = wb + (wt - wb) * (L.big ? .74 : .62);
    c.drawRect(Rect.fromLTRB(wl, ty - 2, wr, ty + 2), frame);
    // the glass shines a little, and (in the rain) holds drops
    for (var i = 0; i < panes; i++) {
      final l = wl + (wr - wl) * i / panes;
      c.drawPath(
        Path()
          ..moveTo(l + 10, wt - 4)
          ..lineTo(l + 34, wt - 4)
          ..lineTo(l + 4, wb + 40)
          ..lineTo(l + 4, wb + 64)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: .045),
      );
    }
    if (rain) {
      final n = ((wr - wl) * (wt - wb) / 60 * (storming ? 1.6 : 1)).round();
      for (var i = 0; i < n; i++) {
        final x = wl + _h01(i, 70) * (wr - wl);
        final y = wb + _h01(i, 71) * (wt - wb);
        final r = .4 + _h01(i, 72) * 1.1;
        c.drawCircle(
          Offset(x, y),
          r,
          Paint()..color = const Color(0xFF203040).withValues(alpha: .22),
        );
        c.drawCircle(
          Offset(x - r * .3, y + r * .35),
          r * .42,
          Paint()..color = Colors.white.withValues(alpha: .4),
        );
      }
    }
    // the frame on the wall in the big room
    if (has.contains('frame') && L.big) _framePic(c, 496, 190, .5, up: true);
    c.restore();

    // the sill, coming out of the wall
    c.save();
    c.transform(_cam.plane([-_winX - .1, _winY0, 0], [1, 0, 0], [0, 0, 1]));
    c.drawRect(
      Rect.fromLTWH(0, 0, (_winX + .1) * 200, 12),
      Paint()..color = const Color(0xFF7A5232),
    );
    c.restore();
    c.save();
    c.transform(_cam.plane([-_winX - .1, _winY0, .12], [1, 0, 0], [0, -1, 0]));
    c.drawRect(
      Rect.fromLTWH(0, 0, (_winX + .1) * 200, 4),
      Paint()..color = const Color(0xFF4A2E1A),
    );
    c.restore();

    // the side walls, in shade (the left one darker)
    for (final side in const [-1, 1]) {
      c.save();
      c.transform(_cam.plane([side * _rw, 0, 0], [0, 0, 1], [0, 1, 0]));
      final r = Rect.fromLTWH(0, 0, deep, wh);
      final col = _lit(wallCol, side < 0 ? .16 : .1);
      c.drawRect(r, Paint()..color = col);
      c.drawRect(
        r,
        _wallTex..colorFilter = ColorFilter.mode(col, BlendMode.modulate),
      );
      c.drawRect(
        Rect.fromLTWH(0, 0, 40, wh),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(40, 0), [
            const Color(0x30000000),
            const Color(0x00000000),
          ]),
      );
      c.drawRect(
        Rect.fromLTWH(0, 0, deep, 10),
        Paint()..color = const Color(0xFF5A3C26),
      );
      c.restore();
    }

    // the ceiling
    c.save();
    c.transform(_cam.plane([-_rw, _rh, 0], [1, 0, 0], [0, 0, 1]));
    c.drawRect(
      Rect.fromLTWH(0, 0, ww, deep),
      Paint()..color = const Color(0xFFEDE3D2),
    );
    c.drawRect(
      Rect.fromLTWH(0, 0, ww, 6),
      Paint()..color = const Color(0xFFD9C8AC),
    );
    c.restore();

    // the floor
    c.save();
    c.transform(_cam.plane([-_rw, 0, 0], [1, 0, 0], [0, 0, 1]));
    c.drawRect(
      Rect.fromLTWH(0, 0, ww, deep),
      Paint()
        ..shader = ImageShader(
          _floor(),
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.diagonal3Values(.5, .5, 1).storage,
        ),
    );
    // the floor is darker by the walls
    c.drawRect(
      Rect.fromLTWH(0, 0, ww, 120),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 120), [
          const Color(0x55000000),
          const Color(0x00000000),
        ]),
    );
    for (final (a, b) in [
      (Offset.zero, const Offset(50, 0)),
      (Offset(ww, 0), Offset(ww - 50, 0)),
    ]) {
      c.drawRect(
        Rect.fromLTWH(math.min(a.dx, b.dx), 0, 50, deep),
        Paint()
          ..shader = ui.Gradient.linear(a, b, [
            const Color(0x44000000),
            const Color(0x00000000),
          ]),
      );
    }
    if (has.contains('rug')) {
      L.big
          ? _rug(c, (_rw - 1.75) * 100, 110, 350, 190)
          : _rug(c, (_rw - .95) * 100, 105, 190, 210);
    }
    c.restore();
  }

  /// An Iraqi rug: a deep red field, a dark blue border, a medallion and
  /// fringes; it lies on the floor (drawn in the floor's own plane).
  void _rug(Canvas c, double x0, double z0, double w, double d) {
    final r = Rect.fromLTWH(x0, z0, w, d);
    c.drawRect(
      r.shift(const Offset(2, 3)),
      Paint()
        ..color = const Color(0x44000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    // fringes
    final nf = (w / 6.5).round();
    for (var i = 0; i < nf; i++) {
      final x = x0 + 4 + i * (w - 8) / (nf - 1);
      for (final (a, b) in [(z0, z0 - 6), (z0 + d, z0 + d + 6)]) {
        c.drawLine(
          Offset(x, a),
          Offset(x, b),
          Paint()
            ..color = const Color(0xFFE8DCC2)
            ..strokeWidth = 1,
        );
      }
    }
    c.drawRect(r, Paint()..color = const Color(0xFF1E2A4A));
    final field = r.deflate(12);
    c.drawRect(field, Paint()..color = const Color(0xFF8E1F22));
    // the border's little diamonds
    final b = Paint()..color = const Color(0xFFD9A24A);
    final nd = (w / 14).round();
    for (var i = 0; i < nd; i++) {
      for (final y in [z0 + 6, z0 + d - 6]) {
        final cx = x0 + 10 + i * (w - 20) / (nd - 1);
        c.drawPath(
          Path()
            ..moveTo(cx, y - 3.5)
            ..lineTo(cx + 3.5, y)
            ..lineTo(cx, y + 3.5)
            ..lineTo(cx - 3.5, y)
            ..close(),
          b,
        );
      }
    }
    // the medallion and the corners
    final m = field.center;
    for (final (rr, col) in [
      (52.0, const Color(0xFF1E2A4A)),
      (40.0, const Color(0xFFD9A24A)),
      (30.0, const Color(0xFF8E1F22)),
      (16.0, const Color(0xFFE8DCC2)),
      (8.0, const Color(0xFF1E2A4A)),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(m.dx, m.dy - rr * 1.3)
          ..lineTo(m.dx + rr, m.dy)
          ..lineTo(m.dx, m.dy + rr * 1.3)
          ..lineTo(m.dx - rr, m.dy)
          ..close(),
        Paint()..color = col,
      );
    }
    for (final cx in [field.left, field.right]) {
      for (final cy in [field.top, field.bottom]) {
        c.drawCircle(
          Offset(cx, cy),
          22,
          Paint()..color = const Color(0xFF1E2A4A),
        );
        c.drawCircle(
          Offset(cx, cy),
          12,
          Paint()..color = const Color(0xFFD9A24A),
        );
      }
    }
    c.drawRect(
      field,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFD9A24A),
    );
  }

  void _curtains(Canvas c) {
    for (final side in const [-1, 1]) {
      c.save();
      final x0 = side < 0 ? -_winX - .26 : _winX + .02;
      c.transform(_cam.plane([x0, .9, .06], [1, 0, 0], [0, 1, 0]));
      const w = 24.0, h = 150.0;
      // folds: light and shade across the cloth
      final sway = side * .8;
      final p = Path()
        ..moveTo(0, h)
        ..lineTo(w, h)
        ..quadraticBezierTo(w + sway, h * .5, w + sway * 2, 0)
        ..lineTo(sway * 2, 0)
        ..quadraticBezierTo(sway, h * .5, 0, h)
        ..close();
      c.drawPath(
        p,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            const Offset(w, 0),
            [
              const Color(0xFF6E2A2A),
              const Color(0xFF9A4038),
              const Color(0xFF6E2A2A),
              const Color(0xFFA44A40),
              const Color(0xFF6E2A2A),
            ],
            [0, .25, .5, .75, 1],
          ),
      );
      c.drawRect(
        const Rect.fromLTWH(-4, h - 2, w + 8, 4),
        Paint()..color = const Color(0xFF3A2414),
      );
      c.restore();
    }
    // the rod
    final a = _cam.p(-_winX - .4, 2.44, .06), b = _cam.p(_winX + .4, 2.44, .06);
    c.drawLine(
      a,
      b,
      Paint()
        ..color = const Color(0xFF3A2414)
        ..strokeWidth = math.max(2, _cam.k(.06) * .025),
    );
  }

  /// The ceiling lamps: a cord and a cloth shade (lit when on).
  void _ceilingLamps(Canvas c) {
    for (final x in _pendants) {
      final z = _pendZ;
      final k = _cam.k(z);
      final top = _cam.p(x, _rh, z), at = _cam.p(x, _rh - _pendDrop, z);
      c.drawLine(
        top,
        at,
        Paint()
          ..color = const Color(0xFF2A2420)
          ..strokeWidth = math.max(1, .008 * k),
      );
      final w0 = .12 * k, w1 = .36 * k, h = .18 * k;
      final shade = Path()
        ..moveTo(at.dx - w0 / 2, at.dy)
        ..lineTo(at.dx + w0 / 2, at.dy)
        ..lineTo(at.dx + w1 / 2, at.dy + h)
        ..lineTo(at.dx - w1 / 2, at.dy + h)
        ..close();
      final on = lights.ceiling;
      c.drawPath(
        shade,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(at.dx - w1 / 2, 0),
            Offset(at.dx + w1 / 2, 0),
            on
                ? [
                    const Color(0xFFE8C894),
                    const Color(0xFFFFF0D0),
                    const Color(0xFFD8B47E),
                  ]
                : [
                    const Color(0xFFB8A888),
                    const Color(0xFFD8CCB0),
                    const Color(0xFFA89878),
                  ],
            [0, .5, 1],
          ),
      );
      c.drawOval(
        Rect.fromCenter(center: at + Offset(0, h), width: w1, height: .05 * k),
        Paint()..color = on ? const Color(0xFFFFF6DE) : const Color(0xFF6A604E),
      );
    }
  }

  // ----------------------------------------------------- things on the floor

  void _floorThings(Canvas c) {
    if (has.contains('shelf')) _shelf(c);
    if (has.contains('frame') && !L.big) {
      c.save();
      c.transform(_cam.plane([.84, 1.9, .01], [1, 0, 0], [0, -1, 0]));
      _framePic(c, 0, 0, .62);
      c.restore();
    }
    if (has.contains('tree')) {
      L.big ? _tree(c, 2.38, .8) : _tree(c, 1.08, .5);
    }
  }

  /// A box from ([x0], [y0], [z0]) to ([x1], [y1], [z1]): the faces the
  /// camera sees, lit from above and the front.
  void _box(
    Canvas c,
    double x0,
    double x1,
    double y0,
    double y1,
    double z0,
    double z1,
    Color col,
  ) {
    void face(
      List<double> o,
      List<double> u,
      List<double> v,
      double w,
      double h,
      double shade,
    ) {
      c.save();
      c.transform(_cam.plane(o, u, v));
      c.drawRect(
        Rect.fromLTWH(0, 0, w, h),
        Paint()..color = Color.lerp(col, Colors.black, shade)!,
      );
      c.restore();
    }

    final eye = _cam.eye;
    if (y1 < eye) {
      face(
        [x0, y1, z0],
        [1, 0, 0],
        [0, 0, 1],
        (x1 - x0) * 100,
        (z1 - z0) * 100,
        0,
      );
    } else if (y0 > eye) {
      face(
        [x0, y0, z0],
        [1, 0, 0],
        [0, 0, 1],
        (x1 - x0) * 100,
        (z1 - z0) * 100,
        .3,
      );
    }
    if (x1 < 0) {
      face(
        [x1, y0, z0],
        [0, 0, 1],
        [0, 1, 0],
        (z1 - z0) * 100,
        (y1 - y0) * 100,
        .22,
      );
    } else if (x0 > 0) {
      face(
        [x0, y0, z0],
        [0, 0, 1],
        [0, 1, 0],
        (z1 - z0) * 100,
        (y1 - y0) * 100,
        .22,
      );
    }
    face(
      [x0, y0, z1],
      [1, 0, 0],
      [0, 1, 0],
      (x1 - x0) * 100,
      (y1 - y0) * 100,
      .12,
    );
  }

  /// A shelf on the wall beside the window, its books' spines toward me.
  void _shelf(Canvas c) {
    final x0 = L.big ? -2.66 : -1.38, x1 = L.big ? -2.26 : -.9;
    const d = .2;
    const wood = Color(0xFF7A5232);
    for (final y in const [1.22, 1.6, 1.98]) {
      // its shadow on the wall
      c.save();
      c.transform(_cam.plane([x0, y - .1, .0], [1, 0, 0], [0, 1, 0]));
      c.drawRect(
        Rect.fromLTWH(1, 0, (x1 - x0) * 100, 8),
        Paint()
          ..color = const Color(0x33000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      c.restore();
      _box(c, x0, x1, y - .025, y, 0, d, wood);
      if (y > 1.9) continue;
      // the books on it
      c.save();
      c.transform(_cam.plane([x0, y, d - .03], [1, 0, 0], [0, 1, 0]));
      final rnd = math.Random((y * 100).round());
      var x = 2.0;
      const cols = [
        Color(0xFF7A2E2A),
        Color(0xFF2E4A6A),
        Color(0xFF3E5A34),
        Color(0xFFB08A3A),
        Color(0xFF4A3A5A),
        Color(0xFF8A5A2A),
        Color(0xFF2A2A2A),
      ];
      while (x < (x1 - x0) * 100 - 5) {
        final bw = 2.5 + rnd.nextDouble() * 3;
        final bh = 20 + rnd.nextDouble() * 9;
        final col = cols[rnd.nextInt(cols.length)];
        if (rnd.nextDouble() < .1 && x > 10) {
          // one leaning on the others
          c.save();
          c.translate(x + bh * .26, 0);
          c.rotate(.26);
          c.drawRect(Rect.fromLTWH(-bw, 0, bw, bh), Paint()..color = col);
          c.restore();
          x += bh * .3 + 2;
          continue;
        }
        c.drawRect(Rect.fromLTWH(x, 0, bw, bh), Paint()..color = col);
        c.drawRect(
          Rect.fromLTWH(x, bh * .72, bw, 1.4),
          Paint()..color = const Color(0x99E8C878),
        );
        c.drawRect(
          Rect.fromLTWH(x + bw * .7, 0, bw * .3, bh),
          Paint()..color = const Color(0x33000000),
        );
        x += bw + .25;
      }
      c.restore();
    }
    if (has.contains('radio')) {
      final rx = (x0 + x1) / 2;
      _radio(c, _cam.p(rx, 1.98, .1), _cam.k(.1));
    }
  }

  /// An old wooden radio, its dial glowing.
  void _radio(Canvas c, Offset base, double k) {
    final w = .34 * k, h = .2 * k;
    final r = Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h);
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(h * .25)),
      Paint()
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
          const Color(0xFF8A5A30),
          const Color(0xFF5A3418),
        ]),
    );
    final grill = Rect.fromLTWH(
      r.left + w * .08,
      r.top + h * .2,
      w * .48,
      h * .62,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(grill, Radius.circular(h * .1)),
      Paint()..color = const Color(0xFFD8C49A),
    );
    for (var i = 1; i < 6; i++) {
      final y = grill.top + grill.height * i / 6;
      c.drawLine(
        Offset(grill.left + 2, y),
        Offset(grill.right - 2, y),
        Paint()
          ..color = const Color(0xFF8A6A40)
          ..strokeWidth = .8,
      );
    }
    final dial = Offset(r.left + w * .78, r.top + h * .45);
    c.drawCircle(dial, h * .22, Paint()..color = const Color(0xFFF2D38A));
    c.drawLine(
      dial,
      dial + Offset.fromDirection(-2.2, h * .18),
      Paint()
        ..color = const Color(0xFF7A2A1A)
        ..strokeWidth = 1,
    );
  }

  /// A framed painting of Baghdad: the river at sunset, a dome and a
  /// minaret (in the plane of the wall it hangs on, at ([x], [y]) cm; [up]
  /// when that plane's y runs up).
  void _framePic(
    Canvas c,
    double x,
    double y,
    double scale, {
    bool up = false,
  }) {
    c.save();
    c.translate(x, y);
    c.scale(scale);
    // on the back wall's own plane its y runs up: turn it the right way
    if (up) c.scale(1, -1);
    const w = 80.0, h = 56.0;
    c.drawRect(
      const Rect.fromLTWH(-3, -1, w + 12, h + 12),
      Paint()
        ..color = const Color(0x44000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    c.drawRect(
      const Rect.fromLTWH(-5, -5, w + 10, h + 10),
      Paint()..color = const Color(0xFF4A2E18),
    );
    c.drawRect(
      const Rect.fromLTWH(-2, -2, w + 4, h + 4),
      Paint()..color = const Color(0xFFC9A04A),
    );
    const r = Rect.fromLTWH(0, 0, w, h);
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topCenter,
          r.bottomCenter,
          [
            const Color(0xFF3B4C80),
            const Color(0xFFE88A5A),
            const Color(0xFFF6C47A),
          ],
          [0, .55, .7],
        ),
    );
    c.drawCircle(
      const Offset(54, 34),
      7,
      Paint()..color = const Color(0xFFFFE8B0),
    );
    c.drawRect(
      const Rect.fromLTWH(0, 40, w, 16),
      Paint()..color = const Color(0xFF3A5A70),
    );
    c.drawLine(
      const Offset(46, 44),
      const Offset(62, 44),
      Paint()
        ..color = const Color(0xFFF6C47A)
        ..strokeWidth = 1.2,
    );
    final dark = Paint()..color = const Color(0xFF2A1E2A);
    c.drawRect(const Rect.fromLTWH(10, 30, 30, 10), dark);
    c.drawArc(
      const Rect.fromLTWH(15, 20, 20, 20),
      math.pi,
      math.pi,
      true,
      dark,
    );
    c.drawRect(const Rect.fromLTWH(44, 12, 3, 28), dark);
    c.drawRect(const Rect.fromLTWH(42.5, 18, 6, 2), dark);
    c.drawLine(
      const Offset(66, 40),
      const Offset(68, 22),
      dark
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
    for (var i = 0; i < 5; i++) {
      final a = -math.pi / 2 + (i - 2) * .5;
      c.drawLine(
        const Offset(68, 22),
        Offset(68 + math.cos(a) * 7, 22 + math.sin(a) * 4 + 3),
        dark,
      );
    }
    c.restore();
  }

  /// A tall plant in a pot, in the corner.
  void _tree(Canvas c, double x, double z) {
    final k = _cam.k(z);
    final base = _cam.p(x, 0, z);
    final pot = Rect.fromCenter(
      center: base + Offset(0, -.18 * k),
      width: .36 * k,
      height: .36 * k,
    );
    c.drawOval(
      Rect.fromCenter(center: base, width: .5 * k, height: .08 * k),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    // leaves first, the pot over their stems
    for (var i = 0; i < 9; i++) {
      final a = -math.pi / 2 + (i - 4) * .3;
      final len = k * (.75 + _h01(i, 30) * .55);
      final from = base + Offset(0, -.32 * k);
      final tip = from + Offset(math.cos(a) * len * .6, math.sin(a) * len);
      c.drawLine(
        from,
        tip,
        Paint()
          ..color = const Color(0xFF3A5A28)
          ..strokeWidth = k * .012,
      );
      c.save();
      c.translate(tip.dx, tip.dy);
      c.rotate(a + math.pi / 2);
      final leaf = Rect.fromCenter(
        center: Offset(0, len * .12),
        width: len * .2,
        height: len * .36,
      );
      c.drawOval(
        leaf,
        Paint()
          ..shader = ui.Gradient.linear(
            leaf.centerLeft,
            leaf.centerRight,
            [
              const Color(0xFF2F5A26),
              const Color(0xFF5E8E3A),
              const Color(0xFF2F5A26),
            ],
            [0, .5, 1],
          ),
      );
      c.drawLine(
        leaf.topCenter,
        leaf.bottomCenter,
        Paint()
          ..color = const Color(0x553A2A10)
          ..strokeWidth = 1,
      );
      c.restore();
    }
    c.drawPath(
      Path()
        ..moveTo(pot.left, pot.top)
        ..lineTo(pot.right, pot.top)
        ..lineTo(pot.right - pot.width * .12, pot.bottom)
        ..lineTo(pot.left + pot.width * .12, pot.bottom)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          pot.centerLeft,
          pot.centerRight,
          [
            const Color(0xFF8A4A2A),
            const Color(0xFFC0703F),
            const Color(0xFF7A3E22),
          ],
          [0, .45, 1],
        ),
    );
    c.drawRect(
      Rect.fromLTWH(pot.left - 2, pot.top - 4, pot.width + 4, 6),
      Paint()..color = const Color(0xFFA0582F),
    );
  }

  /// A telescope on its three legs, looking out of the window.
  void _scope(Canvas c, double x, double z) {
    final k = _cam.k(z);
    final head = _cam.p(x, _winY0 + .26, z);
    final leg = Paint()
      ..color = const Color(0xFF3A3A3A)
      ..strokeWidth = k * .008
      ..strokeCap = StrokeCap.round;
    for (final dx in const [-.08, 0.0, .07]) {
      c.drawLine(head, _cam.p(x + dx, _winY0, z + (dx == 0 ? .05 : -.02)), leg);
    }
    c.save();
    c.translate(head.dx, head.dy);
    c.rotate(-.5);
    final tube = Rect.fromLTWH(-.1 * k, -.03 * k, .38 * k, .06 * k);
    c.drawRRect(
      RRect.fromRectAndRadius(tube, Radius.circular(.02 * k)),
      Paint()
        ..shader = ui.Gradient.linear(tube.topCenter, tube.bottomCenter, [
          const Color(0xFFE8E2D6),
          const Color(0xFF9A948A),
        ]),
    );
    c.drawRect(
      Rect.fromLTWH(
        tube.right - .08 * k,
        tube.top - .01 * k,
        .09 * k,
        tube.height + .02 * k,
      ),
      Paint()..color = const Color(0xFF2A2A2A),
    );
    c.drawRect(
      Rect.fromLTWH(tube.left + .05 * k, tube.top, .05 * k, tube.height),
      Paint()..color = const Color(0xFFC9A04A),
    );
    c.restore();
  }

  // -------------------------------------------------------------- the desk

  Offset get _lampAt => _cam.p(-.42, _deskY + .5, .38);

  /// A soft shadow under a thing standing on the desk.
  void _contact(Canvas c, Offset base, double w, double k) => c.drawOval(
    Rect.fromCenter(center: base, width: w * k, height: w * .22 * k),
    Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(1, .01 * k)),
  );

  void _deskTop(Canvas c, double x0, double x1, double z0, double z1) {
    const top = Color(0xFF7A4E2C);
    c.save();
    c.transform(_cam.plane([x0, _deskY, z0], [1, 0, 0], [0, 0, 1]));
    final surf = Rect.fromLTWH(0, 0, (x1 - x0) * 100, (z1 - z0) * 100);
    c.drawRect(
      surf,
      Paint()
        ..shader = ImageShader(
          _floor(),
          TileMode.repeated,
          TileMode.repeated,
          (Matrix4.rotationZ(math.pi / 2)..scaleByDouble(.6, .6, 1, 1)).storage,
        )
        ..colorFilter = const ColorFilter.mode(
          Color(0xFFE8C8A0),
          BlendMode.modulate,
        ),
    );
    // the varnish shines toward the window
    c.drawRect(
      surf,
      Paint()
        ..shader = ui.Gradient.linear(surf.topCenter, surf.bottomCenter, [
          Colors.white.withValues(alpha: .1 * (1 - night)),
          Colors.white.withValues(alpha: 0),
        ]),
    );
    if (!L.big) {
      _openBook(c, 62, 36);
    } else {
      for (var n = 0; n < _seats.length; n++) {
        final sx = (roomSeatX[n] - x0) * 100;
        _openBook(c, sx - 26, 34, closed: !_seats[n].studying);
      }
    }
    c.restore();
    c.save();
    c.transform(_cam.plane([x0, _deskY, z1], [1, 0, 0], [0, -1, 0]));
    c.drawRect(
      Rect.fromLTWH(0, 0, (x1 - x0) * 100, 4),
      Paint()..color = Color.lerp(top, Colors.black, .35)!,
    );
    c.restore();
  }

  void _desk(Canvas c) {
    const top = Color(0xFF7A4E2C);
    // the legs (the far ones first)
    final legP = Paint()..color = const Color(0xFF4A2E18);
    for (final (x, z) in [
      (-_deskX + .04, _deskZ0 + .04),
      (_deskX - .04, _deskZ0 + .04),
      (-_deskX + .04, _deskZ1 - .04),
      (_deskX - .04, _deskZ1 - .04),
    ]) {
      final a = _cam.p(x - .025, _deskY, z), b = _cam.p(x + .025, 0, z);
      c.drawRect(Rect.fromPoints(a, b), legP);
    }
    // a drawer box under the top, on the right
    c.save();
    c.transform(
      _cam.plane([.35, _deskY, _deskZ1 - .02], [1, 0, 0], [0, -1, 0]),
    );
    c.drawRect(
      Rect.fromLTWH(0, 0, (_deskX - .35) * 100, 18),
      Paint()..color = Color.lerp(top, Colors.black, .2)!,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((_deskX - .35) * 50 - 8, 7, 16, 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFC9A04A),
    );
    c.restore();
    _deskTop(c, -_deskX, _deskX, _deskZ0, _deskZ1);

    // on the desk, far to near
    _books(c, _cam.p(-.12, _deskY, .2), _cam.k(.2));
    _pencils(c, _cam.p(.16, _deskY, .16), _cam.k(.16));
    if (has.contains('scope')) _scope(c, .1, .08);
    if (has.contains('globe')) {
      _globe(c, _cam.p(.4, _winY0, .07), _cam.k(.07));
    }
    if (has.contains('plant')) _plant(c, _cam.p(-.7, _deskY, .22), _cam.k(.22));
    _lamp(c, _cam.p(-.47, _deskY, .36), _cam.k(.36), lamp);
    if (has.contains('tea')) _tea(c, _teaAt, _teaK);
  }

  Offset get _teaAt =>
      L.big ? _cam.p(roomSeatX[0] + .32, _deskY, .72) : _cam.p(.3, _deskY, .6);
  double get _teaK => L.big ? _cam.k(.72) * 1.1 : _cam.k(.6) * 1.15;

  /// The big room's long table, a lamp and a notebook at each seat taken.
  void _table(Canvas c) {
    final legP = Paint()..color = const Color(0xFF4A2E18);
    for (final x in [-_deskX + .05, -.0, _deskX - .05]) {
      for (final z in [_deskZ0 + .05, _deskZ1 - .05]) {
        final a = _cam.p(x - .03, _deskY, z), b = _cam.p(x + .03, 0, z);
        c.drawRect(Rect.fromPoints(a, b), legP);
      }
    }
    _deskTop(c, -_deskX, _deskX, _deskZ0, _deskZ1);
    if (has.contains('scope')) _scope(c, 1.85, .08);
    if (has.contains('globe')) {
      _globe(c, _cam.p(-1.9, _winY0, .07), _cam.k(.07));
    }
    if (has.contains('plant')) {
      _plant(c, _cam.p(-1.88, _deskY, .4), _cam.k(.4));
    }
    final ss = _seats;
    for (var n = 0; n < ss.length; n++) {
      final s = ss[n];
      final x = roomSeatX[n];
      if (n.isEven) _books(c, _cam.p(x - .2, _deskY, .32), _cam.k(.32) * .8);
      final i = s.me ? lamp : (s.studying ? 1.0 : (night > .45 ? .35 : 0.0));
      _lamp(c, _cam.p(x + .2, _deskY, .4), _cam.k(.4) * .82, i);
    }
    if (has.contains('tea')) _tea(c, _teaAt, _teaK);
  }

  /// An open notebook lying on the desk (in the desk's own plane, at
  /// ([x0], [y0]) cm), its pages lined and half written; or shut.
  void _openBook(Canvas c, double x0, double y0, {bool closed = false}) {
    const w = 52.0, h = 30.0;
    c.save();
    c.translate(x0 + w / 2, y0 + h / 2);
    c.rotate(-.06);
    c.translate(-w / 2, -h / 2);
    c.drawRect(
      const Rect.fromLTWH(1, 2, w, h),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    if (closed) {
      c.drawRect(
        const Rect.fromLTWH(w / 2, 0, w / 2, h),
        Paint()..color = const Color(0xFF2E4A6A),
      );
      c.drawRect(
        const Rect.fromLTWH(w / 2, 0, 3, h),
        Paint()..color = const Color(0xFF1E3046),
      );
      c.restore();
      return;
    }
    for (final (l, shade) in [(0.0, .06), (w / 2, 0.0)]) {
      c.drawRect(
        Rect.fromLTWH(l, 0, w / 2, h),
        Paint()
          ..color = Color.lerp(const Color(0xFFF7F1E2), Colors.black, shade)!,
      );
      for (var i = 1; i < 9; i++) {
        final y = i * h / 9.5;
        c.drawLine(
          Offset(l + 2, y),
          Offset(l + w / 2 - 2, y),
          Paint()
            ..color = const Color(0x334A6AAA)
            ..strokeWidth = .25,
        );
        // the writing on the left page and half the right
        if (l == 0 || i < 5) {
          final len = (w / 2 - 6) * (.5 + _h01(i, l.round()) * .5);
          c.drawLine(
            Offset(l + w / 2 - 3, y - .6),
            Offset(l + w / 2 - 3 - len, y - .6),
            Paint()
              ..color = const Color(0xAA2A3A6A)
              ..strokeWidth = .45,
          );
        }
      }
    }
    c.drawLine(
      const Offset(w / 2, 0),
      const Offset(w / 2, h),
      Paint()
        ..color = const Color(0x33000000)
        ..strokeWidth = .8,
    );
    c.drawLine(
      const Offset(w * .7, h * .8),
      const Offset(w * .95, h * .45),
      Paint()
        ..color = const Color(0xFF1E3A6A)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
    c.restore();
  }

  /// A stack of three books.
  void _books(Canvas c, Offset base, double k) {
    _contact(c, base, .3, k);
    var y = base.dy;
    const books = [
      (.30, .045, Color(0xFF2E4A6A)),
      (.26, .04, Color(0xFF8A2E2A)),
      (.24, .035, Color(0xFF3E5A34)),
    ];
    var i = 0;
    for (final (w, h, col) in books) {
      final dx = (i - 1) * .012 * k;
      final r = Rect.fromLTWH(
        base.dx - w * k / 2 + dx,
        y - h * k,
        w * k,
        h * k,
      );
      c.drawRect(r, Paint()..color = col);
      c.drawRect(
        Rect.fromLTWH(r.left, r.top, r.width, r.height * .25),
        Paint()..color = const Color(0xFFF2EAD8),
      );
      c.drawRect(
        Rect.fromLTWH(
          r.right - r.width * .2,
          r.top + r.height * .35,
          r.width * .12,
          r.height * .3,
        ),
        Paint()..color = const Color(0xFFD9B060),
      );
      y -= h * k;
      i++;
    }
  }

  void _pencils(Canvas c, Offset base, double k) {
    final r = Rect.fromLTWH(
      base.dx - .035 * k,
      base.dy - .1 * k,
      .07 * k,
      .1 * k,
    );
    _contact(c, base, .08, k);
    for (var i = 0; i < 3; i++) {
      final a = -math.pi / 2 + (i - 1) * .22;
      final from = Offset(r.center.dx + (i - 1) * .015 * k, r.top + .02 * k);
      c.drawLine(
        from,
        from + Offset(math.cos(a), math.sin(a)) * .09 * k,
        Paint()
          ..color = [
            const Color(0xFFE0B030),
            const Color(0xFF2A5AA0),
            const Color(0xFFB03A2A),
          ][i]
          ..strokeWidth = math.max(1, .008 * k),
      );
    }
    c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(.01 * k)),
      Paint()..color = const Color(0xFF3A4A5A),
    );
  }

  /// A desk lamp: a round base, two arms, a cloth shade; its bulb glows
  /// when it is on ([on] its strength).
  void _lamp(Canvas c, Offset base, double k, double on) {
    final metal = Paint()
      ..color = const Color(0xFF2E3238)
      ..strokeWidth = math.max(1.5, .018 * k)
      ..strokeCap = StrokeCap.round;
    _contact(c, base, .24, k);
    c.drawOval(
      Rect.fromCenter(center: base, width: .2 * k, height: .05 * k),
      Paint()..color = const Color(0xFF1E2226),
    );
    final elbow = base + Offset(-.06 * k, -.3 * k);
    final head = base + Offset(.12 * k, -.48 * k);
    c.drawLine(base + Offset(0, -.02 * k), elbow, metal);
    c.drawLine(elbow, head, metal);
    c.drawCircle(elbow, .015 * k, Paint()..color = const Color(0xFF555A60));
    // the shade, tipped toward the book
    c.save();
    c.translate(head.dx, head.dy);
    c.rotate(.5);
    final w0 = .08 * k, w1 = .22 * k, h = .14 * k;
    final shade = Path()
      ..moveTo(-w0 / 2, 0)
      ..lineTo(w0 / 2, 0)
      ..lineTo(w1 / 2, h)
      ..lineTo(-w1 / 2, h)
      ..close();
    c.drawPath(
      shade,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-w1 / 2, 0),
          Offset(w1 / 2, 0),
          on > 0
              ? [
                  const Color(0xFFD9B87A),
                  const Color(0xFFFFE6B0),
                  const Color(0xFFC8A060),
                ]
              : [
                  const Color(0xFF9A8A6A),
                  const Color(0xFFC8B898),
                  const Color(0xFF8A7A5A),
                ],
          [0, .45, 1],
        ),
    );
    c.drawOval(
      Rect.fromCenter(center: Offset(0, h), width: w1, height: .035 * k),
      Paint()
        ..color = on > 0
            ? Color.lerp(const Color(0xFF6A5A40), const Color(0xFFFFF4D0), on)!
            : const Color(0xFF3A3226),
    );
    c.restore();
  }

  /// استكان چاي on its saucer: the narrow-waisted glass and red-amber tea.
  void _tea(Canvas c, Offset base, double k) {
    final w = .075 * k, h = .1 * k;
    _contact(c, base, .16, k);
    c.drawOval(
      Rect.fromCenter(center: base, width: .16 * k, height: .035 * k),
      Paint()..color = const Color(0xFFEDE6DA),
    );
    c.drawOval(
      Rect.fromCenter(center: base, width: .16 * k, height: .035 * k),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF3A6AA0),
    );
    final b = base + Offset(0, -.008 * k);
    Path glass(double inset) => Path()
      ..moveTo(b.dx - w * .38 + inset, b.dy)
      ..cubicTo(
        b.dx - w * .55 + inset,
        b.dy - h * .3,
        b.dx - w * .22 + inset,
        b.dy - h * .55,
        b.dx - w * .5 + inset,
        b.dy - h,
      )
      ..lineTo(b.dx + w * .5 - inset, b.dy - h)
      ..cubicTo(
        b.dx + w * .22 - inset,
        b.dy - h * .55,
        b.dx + w * .55 - inset,
        b.dy - h * .3,
        b.dx + w * .38 - inset,
        b.dy,
      )
      ..close();
    c.save();
    c.clipPath(glass(1));
    c.drawRect(
      Rect.fromLTRB(b.dx - w, b.dy - h * .82, b.dx + w, b.dy),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(b.dx - w / 2, 0),
          Offset(b.dx + w / 2, 0),
          [
            const Color(0xFF6A1A0A),
            const Color(0xFFC0501E),
            const Color(0xFF7A220C),
          ],
          [0, .45, 1],
        ),
    );
    c.restore();
    c.drawPath(glass(0), Paint()..color = Colors.white.withValues(alpha: .18));
    c.drawPath(
      glass(0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = Colors.white.withValues(alpha: .6),
    );
    c.drawLine(
      Offset(b.dx - w * .5, b.dy - h),
      Offset(b.dx + w * .5, b.dy - h),
      Paint()
        ..color = const Color(0xFFD9B060)
        ..strokeWidth = 1.4,
    );
    c.drawLine(
      Offset(b.dx + w * .62, b.dy + .006 * k),
      Offset(b.dx + w * 1.3, b.dy + .012 * k),
      Paint()
        ..color = const Color(0xFFB8B8B8)
        ..strokeWidth = 1.2,
    );
  }

  /// The tea's steam, rising and fading.
  void _steam(Canvas c, Offset base, double k) {
    final w = .075 * k, h = .1 * k;
    final b = base + Offset(0, -.008 * k);
    for (var i = 0; i < 3; i++) {
      final ph = (time * .35 + i / 3) % 1;
      final y0 = b.dy - h - ph * .16 * k;
      final p = Path()..moveTo(b.dx + (i - 1) * w * .2, b.dy - h - .01 * k);
      for (var s = 1; s <= 6; s++) {
        final y = b.dy - h - s * .03 * k;
        if (y < y0 - .05 * k) break;
        p.lineTo(
          b.dx +
              (i - 1) * w * .2 +
              math.sin(time * 1.4 + s * .9 + i) * .015 * k,
          y,
        );
      }
      c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, .006 * k)
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .28 * (1 - ph)),
      );
    }
  }

  /// A small plant in a clay pot, its heart-shaped leaves hanging over.
  void _plant(Canvas c, Offset base, double k) {
    final pot = Rect.fromLTWH(
      base.dx - .06 * k,
      base.dy - .1 * k,
      .12 * k,
      .1 * k,
    );
    _contact(c, base, .14, k);
    for (var i = 0; i < 11; i++) {
      final a = -math.pi / 2 + (i - 5) * .32;
      final len = (.09 + _h01(i, 40) * .1) * k;
      final from = Offset(pot.center.dx, pot.top);
      final tip =
          from +
          Offset(
            math.cos(a) * len,
            math.sin(a) * len * .8 + (i % 3 == 0 ? len * .6 : 0),
          );
      c.drawLine(
        from,
        tip,
        Paint()
          ..color = const Color(0xFF4A6A2A)
          ..strokeWidth = 1,
      );
      final l = .035 * k * (.8 + _h01(i, 41) * .4);
      c.save();
      c.translate(tip.dx, tip.dy);
      c.rotate(a + math.pi / 2);
      c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(-l * .9, -l * .3, -l * .5, -l * 1.1, 0, -l * .7)
          ..cubicTo(l * .5, -l * 1.1, l * .9, -l * .3, 0, 0),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF3E7A2E),
            const Color(0xFF8AB04A),
            _h01(i, 42),
          )!,
      );
      c.restore();
    }
    c.drawPath(
      Path()
        ..moveTo(pot.left, pot.top)
        ..lineTo(pot.right, pot.top)
        ..lineTo(pot.right - pot.width * .14, pot.bottom)
        ..lineTo(pot.left + pot.width * .14, pot.bottom)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          pot.centerLeft,
          pot.centerRight,
          [
            const Color(0xFF8A4A2A),
            const Color(0xFFC8784A),
            const Color(0xFF7A3E22),
          ],
          [0, .45, 1],
        ),
    );
  }

  /// A globe on its stand.
  void _globe(Canvas c, Offset base, double k) {
    final r = .09 * k;
    final o = base + Offset(0, -.16 * k);
    c.drawLine(
      base,
      o,
      Paint()
        ..color = const Color(0xFF3A2A1A)
        ..strokeWidth = math.max(1.5, .012 * k),
    );
    c.drawOval(
      Rect.fromCenter(center: base, width: .12 * k, height: .025 * k),
      Paint()..color = const Color(0xFF3A2A1A),
    );
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: r)));
    c.drawCircle(o, r, Paint()..color = const Color(0xFF3A7AB0));
    for (var i = 0; i < 5; i++) {
      final x = o.dx - r + _h01(i, 50) * r * 3 - r * .5;
      final y = o.dy - r * .6 + _h01(i, 51) * r * 1.2;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: r * (.5 + _h01(i, 52) * .5),
          height: r * .45,
        ),
        Paint()..color = const Color(0xFF7AA04A),
      );
    }
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          o + Offset(-r * .4, -r * .4),
          r * 1.4,
          [
            const Color(0x33FFFFFF),
            const Color(0x00000000),
            const Color(0x66000000),
          ],
          [0, .5, 1],
        ),
    );
    c.restore();
    c.drawArc(
      Rect.fromCircle(center: o, radius: r * 1.15),
      -math.pi * .7,
      math.pi * 1.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, .008 * k)
        ..color = const Color(0xFFC9A04A),
    );
  }

  // ------------------------------------------------------------ the light

  /// The light over the still room: the dark of the hour and the weather,
  /// lifted where each lamp (and the ceiling light) shines; warm pools on
  /// the desk; daylight from the window.
  void _lightMap(Canvas c, Rect r) {
    c.saveLayer(r, Paint()..blendMode = BlendMode.multiply);
    c.drawRect(r, Paint()..color = _ambient);
    for (final l in _lamps) {
      c.drawCircle(
        l.at,
        l.reach,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(
            l.at,
            l.reach,
            [
              l.col.withValues(alpha: l.i.clamp(0, 1)),
              l.col.withValues(alpha: (l.i * .55).clamp(0, 1)),
              l.col.withValues(alpha: 0),
            ],
            [0, .35, 1],
          ),
      );
    }
    c.restore();
    // daylight through the window onto the desk and floor
    final day = (1 - night) * (storming ? .2 : (rain ? .45 : 1));
    if (day > .05) {
      final a = _cam.p(-_winX, _deskY, .1), b = _cam.p(_winX, _deskY, .1);
      final a2 = _cam.p(-_winX - .2, 0, 1.6), b2 = _cam.p(_winX - .4, 0, 1.6);
      c.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b2.dx, b2.dy)
          ..lineTo(a2.dx, a2.dy)
          ..close(),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(Offset(0, a.dy), Offset(0, a2.dy), [
            const Color(0xFFFFE8C0).withValues(alpha: .14 * day),
            const Color(0x00FFE8C0),
          ]),
      );
    }
  }

  /// Light that shines out: the lamps' warm pools on the desk, the glow of
  /// the lamp shades, and at night the lamps' reflection in the glass.
  void _glows(Canvas c) {
    for (final l in _lamps) {
      if (l.col == const Color(0xFFFFD9A0)) continue; // the little lights
      final pool = l.at + Offset(0, l.reach * .12);
      c.drawCircle(
        pool,
        l.reach * .5,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(pool, l.reach * .5, [
            l.col.withValues(alpha: .22 * l.i.clamp(0, 1)),
            l.col.withValues(alpha: 0),
          ]),
      );
    }
    final w = _win;
    if (night > .3) {
      // the window glows a little into the dark room
      c.drawRect(
        w.inflate(_cam.k(0) * .3),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(w.center, w.width * .8, [
            sky.low.withValues(alpha: .06),
            sky.low.withValues(alpha: 0),
          ]),
      );
      // the lamps seen again in the dark glass
      c.save();
      c.clipRect(w);
      for (final l in _lamps) {
        final m = Offset(
          _cam.vx + (l.at.dx - _cam.vx) * .55,
          _cam.vy + (l.at.dy - _cam.vy) * .55,
        );
        c.drawCircle(
          m,
          l.reach * .25,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(m, l.reach * .25, [
              l.col.withValues(alpha: .1 * night * l.i.clamp(0, 1)),
              l.col.withValues(alpha: 0),
            ]),
        );
      }
      c.restore();
    }
  }

  // ------------------------------------------------------ what moves inside

  /// Draws [draw] lit by the light at [at].
  void _litLive(Canvas c, Offset at, Rect bounds, void Function() draw) {
    c.saveLayer(
      bounds,
      Paint()..colorFilter = ColorFilter.mode(_lumAt(at), BlendMode.modulate),
    );
    draw();
    c.restore();
  }

  void _roomLive(Canvas c, Size s) {
    final world = Rect.fromLTWH(0, 0, worldW, s.height);
    // the cat
    if (has.contains('cat')) {
      final at = L.big ? _cam.p(1.86, _deskY, .55) : _cam.p(.56, _deskY, .42);
      final k = L.big ? _cam.k(.55) * 1.1 : _cam.k(.42) * 1.2;
      _litLive(
        c,
        at,
        Rect.fromCenter(center: at, width: k, height: k * .8),
        () => _cat(c, at, k),
      );
    }
    // the people at the big table
    final ss = _seats;
    for (var n = 0; n < ss.length; n++) {
      final p = ss[n];
      final base = _cam.p(roomSeatX[n], 0, _seatZ);
      final k = _cam.k(_seatZ);
      final head = _cam.p(roomSeatX[n], 1.2, _seatZ);
      _litLive(
        c,
        head,
        Rect.fromCenter(center: head, width: k, height: k * 3),
        () {
          c.save();
          c.translate(base.dx, base.dy);
          c.scale(k);
          paintPersonBack(
            c,
            RoomLook.parse(p.look),
            time,
            studying: p.studying,
            phase: n.toDouble(),
          );
          c.restore();
        },
      );
    }
    if (has.contains('tea')) _steam(c, _teaAt, _teaK);
    if (has.contains('lights') && lights.fairy) _lightGlow(c);
    // the names over the people, and what they just said
    for (var n = 0; n < ss.length; n++) {
      _tag(c, ss[n], _cam.p(roomSeatX[n], 1.5, _seatZ));
    }
    if (flash > 0) {
      // the room lights up blue-white; the window throws it on the floor
      c.drawRect(
        world,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFFAEC0FF)
              .withValues(alpha: flash * (.04 + night * .1)),
      );
      final a = _cam.p(-_winX, 0, .2), b = _cam.p(_winX, 0, .2);
      final a2 = _cam.p(-_winX * 1.3, 0, 2.2), b2 = _cam.p(_winX * .9, 0, 2.2);
      c.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(b2.dx, b2.dy)
          ..lineTo(a2.dx, a2.dy)
          ..close(),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(Offset(0, a.dy), Offset(0, a2.dy), [
            const Color(0xFFC8D4FF).withValues(alpha: .14 * flash),
            const Color(0x00C8D4FF),
          ]),
      );
    }
  }

  TextPainter _text(String s, double size, Color col, {double? maxW}) {
    final key = '$s|$size|${col.toARGB32()}|$maxW';
    return cache.tags[key] ??= (TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: size,
          color: col,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 3,
      ellipsis: '…',
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxW ?? 400));
  }

  /// A name over a person (a green dot while they study) and their last
  /// words in a bubble.
  void _tag(Canvas c, RoomSeat p, Offset at) {
    if (cache.tags.length > 200) cache.tags.clear();
    final name = p.name.length > 14 ? '${p.name.substring(0, 14)}…' : p.name;
    final tp = _text(name, 11.5, Colors.white);
    final r = Rect.fromCenter(
      center: at,
      width: tp.width + 26,
      height: tp.height + 6,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(20)),
      Paint()..color = const Color(0xAA1A1410),
    );
    c.drawCircle(
      Offset(r.right - 9, r.center.dy),
      3.5,
      Paint()
        ..color = p.studying
            ? const Color(0xFF5ACB6A)
            : const Color(0xFFE8B04A),
    );
    tp.paint(c, Offset(r.left + 6, r.top + 3));
    final say = p.say;
    if (say == null || say.isEmpty) return;
    final sp = _text(say, 12.5, const Color(0xFF2A2018), maxW: 150);
    final b = Rect.fromCenter(
      center: Offset(at.dx, r.top - sp.height / 2 - 14),
      width: sp.width + 18,
      height: sp.height + 10,
    );
    final rr = RRect.fromRectAndRadius(b, const Radius.circular(12));
    c.drawRRect(
      rr.shift(const Offset(0, 2)),
      Paint()..color = const Color(0x55000000),
    );
    c.drawRRect(rr, Paint()..color = const Color(0xFFFBF6EE));
    c.drawPath(
      Path()
        ..moveTo(b.center.dx - 6, b.bottom - 1)
        ..lineTo(b.center.dx, b.bottom + 7)
        ..lineTo(b.center.dx + 6, b.bottom - 1)
        ..close(),
      Paint()..color = const Color(0xFFFBF6EE),
    );
    sp.paint(c, Offset(b.left + 9, b.top + 5));
  }

  /// The cat: curled up asleep (it breathes) while you study; sitting up
  /// and looking at you (it blinks) when you stop.
  void _cat(Canvas c, Offset base, double k) {
    const fur = Color(0xFFD9883E),
        dark = Color(0xFFA8581E),
        pale = Color(0xFFF2C48A);
    final stripe = Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, .008 * k)
      ..strokeCap = StrokeCap.round;
    c.drawOval(
      Rect.fromCenter(center: base, width: .34 * k, height: .05 * k),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    // in a storm the cat stays awake, its ears down
    final sleep = studying && flash < .2;
    if (sleep) {
      final br = 1 + math.sin(time * 1.7) * .035;
      final body = Rect.fromCenter(
        center: base + Offset(0, -.06 * k * br),
        width: .32 * k,
        height: .13 * k * br,
      );
      c.drawOval(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            body.topCenter,
            body.bottomCenter,
            [dark, fur, pale],
            [0, .45, 1],
          ),
      );
      for (var i = 0; i < 4; i++) {
        final x = body.left + body.width * (.3 + i * .14);
        c.drawArc(
          Rect.fromCenter(
            center: Offset(x, body.top + body.height * .4),
            width: body.width * .1,
            height: body.height * .7,
          ),
          math.pi * 1.1,
          math.pi * .6,
          false,
          stripe,
        );
      }
      c.drawPath(
        Path()
          ..moveTo(body.right - body.width * .05, body.center.dy)
          ..quadraticBezierTo(
            body.right + .02 * k,
            body.bottom + .02 * k,
            body.center.dx,
            body.bottom - .005 * k,
          )
          ..quadraticBezierTo(
            body.left + body.width * .2,
            body.bottom,
            body.left + body.width * .12,
            body.bottom - .03 * k,
          ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .035 * k
          ..strokeCap = StrokeCap.round
          ..color = fur,
      );
      final h = body.centerLeft + Offset(.05 * k, .01 * k);
      final hr = .055 * k;
      for (final dx in const [-.6, .45]) {
        c.drawPath(
          Path()
            ..moveTo(h.dx + dx * hr - hr * .35, h.dy - hr * .55)
            ..lineTo(h.dx + dx * hr, h.dy - hr * 1.25)
            ..lineTo(h.dx + dx * hr + hr * .35, h.dy - hr * .55)
            ..close(),
          Paint()..color = dark,
        );
      }
      c.drawOval(
        Rect.fromCenter(center: h, width: hr * 2.1, height: hr * 1.7),
        Paint()
          ..shader = ui.Gradient.radial(h + Offset(0, hr * .3), hr * 1.2, [
            pale,
            fur,
          ]),
      );
      for (final dx in const [-.38, .32]) {
        c.drawArc(
          Rect.fromCenter(
            center: h + Offset(dx * hr, 0),
            width: hr * .5,
            height: hr * .3,
          ),
          0,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(.8, .005 * k)
            ..color = const Color(0xFF3A2010),
        );
      }
      c.drawCircle(
        h + Offset(0, hr * .3),
        hr * .1,
        Paint()..color = const Color(0xFFC86A6A),
      );
      final zp = (time * .25) % 1;
      final tp = _text(
        'z',
        (math.max(8, .05 * k) * (1 + zp * .5)).roundToDouble(),
        Colors.white,
      );
      c.save();
      c.translate(
        h.dx + hr * .4 + zp * .05 * k,
        h.dy - hr * 1.8 - zp * .12 * k,
      );
      c.saveLayer(
        null,
        Paint()..color = Colors.white.withValues(alpha: .8 * (1 - zp)),
      );
      tp.paint(c, Offset.zero);
      c.restore();
      c.restore();
    } else {
      final body = Rect.fromCenter(
        center: base + Offset(0, -.09 * k),
        width: .17 * k,
        height: .19 * k,
      );
      c.drawPath(
        Path()
          ..moveTo(body.right - body.width * .1, base.dy - .01 * k)
          ..quadraticBezierTo(
            body.right + .12 * k,
            base.dy,
            body.right + .08 * k,
            base.dy - .12 * k + math.sin(time * 2) * .015 * k,
          ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .03 * k
          ..strokeCap = StrokeCap.round
          ..color = fur,
      );
      c.drawOval(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            body.centerLeft,
            body.centerRight,
            [dark, fur, dark],
            [0, .5, 1],
          ),
      );
      c.drawOval(
        Rect.fromCenter(
          center: body.center + Offset(0, body.height * .12),
          width: body.width * .45,
          height: body.height * .6,
        ),
        Paint()..color = pale,
      );
      final h = body.topCenter + Offset(0, -.03 * k);
      final hr = .065 * k;
      final tilt = math.sin(time * .7) * .08;
      final scared =
          storming && (MyRoomScene.debugBolt ?? (time - storm.at)) < 3;
      c.save();
      c.translate(h.dx, h.dy);
      c.rotate(tilt);
      for (final dx in const [-.62, .62]) {
        final drop = scared ? .35 : 0.0;
        c.drawPath(
          Path()
            ..moveTo(dx * hr - hr * .38, -hr * .5)
            ..lineTo(dx * hr * (1.05 + drop), -hr * (1.35 - drop))
            ..lineTo(dx * hr + hr * .38, -hr * .5)
            ..close(),
          Paint()..color = dark,
        );
        c.drawPath(
          Path()
            ..moveTo(dx * hr - hr * .2, -hr * .6)
            ..lineTo(dx * hr * (1.02 + drop * .8), -hr * (1.1 - drop * .8))
            ..lineTo(dx * hr + hr * .2, -hr * .6)
            ..close(),
          Paint()..color = const Color(0xFFE8A0A0),
        );
      }
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: hr * 2.2, height: hr * 1.9),
        Paint()
          ..shader = ui.Gradient.radial(Offset(0, hr * .3), hr * 1.3, [
            pale,
            fur,
          ]),
      );
      c.drawLine(
        Offset(-hr * .25, -hr * .85),
        Offset(-hr * .15, -hr * .45),
        stripe,
      );
      c.drawLine(
        Offset(hr * .25, -hr * .85),
        Offset(hr * .15, -hr * .45),
        stripe,
      );
      final blink = !scared && (time % 4.2) < .14;
      for (final dx in const [-.42, .42]) {
        final e = Offset(dx * hr, -hr * .05);
        if (blink) {
          c.drawLine(
            e - Offset(hr * .2, 0),
            e + Offset(hr * .2, 0),
            Paint()
              ..color = const Color(0xFF3A2010)
              ..strokeWidth = math.max(1, .006 * k),
          );
        } else {
          c.drawOval(
            Rect.fromCenter(center: e, width: hr * .46, height: hr * .4),
            Paint()..color = const Color(0xFF9AC84A),
          );
          c.drawOval(
            Rect.fromCenter(
              center: e,
              width: hr * (scared ? .3 : .12),
              height: hr * .34,
            ),
            Paint()..color = const Color(0xFF1A1A10),
          );
          c.drawCircle(
            e + Offset(-hr * .07, -hr * .08),
            hr * .05,
            Paint()..color = Colors.white,
          );
        }
      }
      c.drawPath(
        Path()
          ..moveTo(-hr * .1, hr * .25)
          ..lineTo(hr * .1, hr * .25)
          ..lineTo(0, hr * .37)
          ..close(),
        Paint()..color = const Color(0xFFD87A7A),
      );
      final wh = Paint()
        ..color = Colors.white.withValues(alpha: .8)
        ..strokeWidth = .7;
      for (final s in const [-1, 1]) {
        for (final a in const [-.12, .08]) {
          c.drawLine(
            Offset(s * hr * .25, hr * .35),
            Offset(s * hr * 1.25, hr * (.35 + a * 3)),
            wh,
          );
        }
      }
      c.restore();
    }
  }

  // ------------------------------------------------------- the little lights

  int get _bulbs => L.big ? 34 : 16;

  Offset _bulb(int i) {
    final n = _bulbs;
    final f = i / (n - 1);
    final x = -_winX - .15 + f * (_winX + .15) * 2;
    final loops = L.big ? 4 : 2;
    final sag =
        math.sin(f * math.pi * loops % math.pi).abs() * .08 +
        math.sin(f * math.pi) * .06;
    return _cam.p(x, _winY1 + .14 - sag, .08);
  }

  /// The string of little lights along the top of the window.
  void _lightString(Canvas c) {
    final k = _cam.k(.08);
    for (var i = 0; i < _bulbs; i++) {
      final p = _bulb(i);
      if (i > 0) {
        c.drawLine(
          _bulb(i - 1),
          p,
          Paint()
            ..color = const Color(0xFF2A2A20)
            ..strokeWidth = 1,
        );
      }
      c.drawCircle(p, .012 * k, Paint()..color = _bulbCol(i));
    }
  }

  Color _bulbCol(int i) => [
    const Color(0xFFFFD27A),
    const Color(0xFFFFB0A0),
    const Color(0xFFB0E0FF),
  ][i % 3];

  /// Their glow, twinkling.
  void _lightGlow(Canvas c) {
    final k = _cam.k(.08);
    for (var i = 0; i < _bulbs; i++) {
      final p = _bulb(i);
      final tw = .7 + .3 * math.sin(time * 1.5 + i * 1.3);
      final col = _bulbCol(i);
      c.drawCircle(
        p,
        .07 * k,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(p, .07 * k, [
            col.withValues(alpha: (.15 + night * .35) * tw),
            col.withValues(alpha: 0),
          ]),
      );
    }
  }

  @override
  bool shouldRepaint(_RoomPainter o) =>
      o.cfg.key != cfg.key ||
      o.pan != pan ||
      o.dpr != dpr ||
      !identical(o.cfg.seats, cfg.seats);
}
