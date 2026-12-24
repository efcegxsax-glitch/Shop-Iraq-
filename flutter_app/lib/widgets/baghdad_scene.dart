import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

/// A projected view through the glass. The room, glass and city have
/// different depths. Coordinates are calibrated to the four bundled renders.
class BaghdadScene extends StatefulWidget {
  const BaghdadScene({
    super.key,
    required this.sunset,
    required this.storm,
    required this.rain,
    required this.moving,
    required this.flash,
    required this.strike,
  });

  final bool sunset, storm, moving;
  final double rain, flash;
  final int strike;

  static String image(bool sunset, bool wide) =>
      'assets/images/baghdad_${sunset ? "sunset" : "night"}${wide ? "-wide" : ""}.webp';

  @override
  State<BaghdadScene> createState() => _BaghdadSceneState();
}

class _BaghdadSceneState extends State<BaghdadScene>
    with SingleTickerProviderStateMixin {
  final _frame = ValueNotifier<double>(0);
  late final Ticker _ticker;
  double _last = 0;
  double _strikeAt = -10;
  ui.Image? _image;
  ImageStream? _stream;
  late final ImageStreamListener _listener;
  String? _path;
  bool _wide = false, _reduced = false;

  @override
  void initState() {
    super.initState();
    _listener = ImageStreamListener((info, synchronous) {
      final old = _image;
      _image = info.image;
      if (!synchronous && mounted) setState(() {});
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    });
    _ticker = createTicker((t) {
      final seconds = t.inMicroseconds / 1000000;
      if (seconds - _last < .032) return;
      _frame.value += math.min(.07, seconds - _last);
      _last = seconds;
    });
  }

  void _update() {
    final next = BaghdadScene.image(widget.sunset, _wide);
    if (_path != next) {
      _path = next;
      _stream?.removeListener(_listener);
      _stream = AssetImage(next)
          .resolve(createLocalImageConfiguration(context));
      _stream!.addListener(_listener);
    }
    if (widget.moving && !_reduced) {
      if (!_ticker.isActive) {
        _last = 0;
        _ticker.start();
      }
    } else {
      _ticker.stop();
      _strikeAt = -10;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wide = MediaQuery.sizeOf(context).aspectRatio >= 1;
    _reduced = MediaQuery.disableAnimationsOf(context);
    _update();
  }

  @override
  void didUpdateWidget(BaghdadScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.strike != oldWidget.strike) _strikeAt = _frame.value;
    if (!widget.storm) _strikeAt = -10;
    _update();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      willChange: _ticker.isActive,
      painter: _View(
        _image,
        _frame,
        widget.sunset,
        widget.storm,
        widget.rain,
        widget.flash,
        widget.strike,
        _strikeAt,
      ),
      child: const SizedBox.expand(),
    ),
  );
}

class _View extends CustomPainter {
  _View(
    this.image,
    this.time,
    this.sunset,
    this.storm,
    this.rain,
    this.flash,
    this.strike,
    this.strikeAt,
  ) : super(repaint: time);

  final ui.Image? image;
  final ValueNotifier<double> time;
  final bool sunset, storm;
  final double rain, flash, strikeAt;
  final int strike;

  static Path _pane(bool wide, bool sunset) {
    if (wide) {
      final p = Path()
        ..moveTo(305, 0)
        ..lineTo(1414, 0)
        ..quadraticBezierTo(1441, 55, 1478, 116)
        ..lineTo(1478, 597)
        ..lineTo(243, 597);
      if (sunset) {
        p
          ..lineTo(243, 548)
          ..lineTo(369, 542)
          ..quadraticBezierTo(371, 413, 240, 406);
      } else {
        p
          ..lineTo(242, 496)
          ..lineTo(402, 487)
          ..quadraticBezierTo(386, 397, 312, 403)
          ..lineTo(289, 371)
          ..lineTo(240, 387);
      }
      return p
        ..lineTo(240, 116)
        ..quadraticBezierTo(278, 98, 305, 0)
        ..close();
    }
    final p = Path()
      ..moveTo(sunset ? 120 : 88, 0)
      ..lineTo(877, 0)
      ..lineTo(885, 420)
      ..lineTo(878, 820);
    if (sunset) {
      p
        ..lineTo(862, 1032)
        ..quadraticBezierTo(780, 1028, 727, 1078)
        ..lineTo(671, 1090)
        ..lineTo(668, 1112)
        ..lineTo(174, 1130)
        ..lineTo(171, 1077)
        ..lineTo(299, 1067)
        ..quadraticBezierTo(302, 953, 180, 941);
    } else {
      p
        ..lineTo(874, 1063)
        ..lineTo(653, 1083)
        ..lineTo(628, 1109)
        ..lineTo(96, 1134)
        ..lineTo(150, 1049)
        ..lineTo(309, 1032)
        ..quadraticBezierTo(298, 938, 198, 948);
    }
    return p
      ..lineTo(162, 901)
      ..lineTo(101, 931)
      ..lineTo(111, 837)
      ..lineTo(57, 764)
      ..lineTo(84, 80)
      ..close();
  }

  static final _panes = [
    for (final wide in [false, true])
      for (final golden in [false, true]) _pane(wide, golden),
  ];

  static final _drops = () {
    final rng = math.Random(139);
    double u() => rng.nextDouble();
    return List.generate(520, (_) => (u(), u(), u(), u()));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final photo = image;
    if (photo == null || size.isEmpty) return;
    final w = photo.width.toDouble(), h = photo.height.toDouble();
    final wide = w > h;
    final t = time.value;
    final scale = math.max(size.width / w, size.height / h) * 1.012;
    final r = Rect.fromLTWH(0, 0, w, h);
    final light = Paint()..filterQuality = FilterQuality.low;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(
      (size.width - w * scale) * .5,
      (size.height - h * scale) * (wide ? .3 : .46),
    );
    canvas.scale(scale);
    canvas.drawImageRect(photo, r, r, light);
    final glass = _panes[(wide ? 2 : 0) + (sunset ? 1 : 0)];
    canvas.save();
    canvas.clipPath(glass);
    final sway = math.sin(t * .33) * 1.5;
    canvas.drawImageRect(photo, r, r.inflate(3).shift(Offset(sway, 0)), light);
    // Small highlights drift on the water, behind the wet glass.
    final glint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 48; i++) {
      final d = _drops[i];
      final x = wide ? 920 + d.$1 * 522 : 323 + d.$1 * 476;
      final y = wide ? 478 + d.$2 * 69 : 906 + d.$2 * 109;
      final a = .5 + .5 * math.sin(t * (1.25 + d.$3) + i);
      glint.color = const Color(0xFFFFDA94).withValues(alpha: a * .31);
      glint.strokeWidth = 1.2 + d.$4;
      canvas.drawLine(Offset(x - a * 4, y), Offset(x + 1 + a * 4, y), glint);
    }
    if (storm) {
      canvas.drawRect(r, Paint()..color = const Color(0x3610223B));
      final after = t - strikeAt;
      if (after >= 0 && after < 1.25 && flash > 0) {
        _lightning(canvas, w, h, wide, after);
      }
    }
    if (rain > 0) _rain(canvas, w, h, t, photo);
    canvas.restore();
    // Steam stays on the room side of the glass.
    final tea = wide ? const Offset(1081, 625) : const Offset(773, 1190);
    final steam = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    for (int i = 0; i < 36; i++) {
      final f = (t * .29 + _drops[i].$1) % 1;
      final x = 9 * math.sin(6 * f - 1.2 * t) + (_drops[i].$2 - .5) * 19;
      steam.color = Colors.white.withValues(
        alpha: .057 * math.sin(math.pi * f),
      );
      canvas.drawCircle(tea + Offset(x, -f * 109), 2.5 + 7 * f, steam);
    }
    canvas.restore();
  }

  void _rain(Canvas c, double w, double h, double t, ui.Image source) {
    final p = Paint()..strokeCap = StrokeCap.round;
    final wind = (storm ? -.19 : -.06) + .036 * math.sin(t * .65);
    final strength = rain * (storm ? 1.0 : .8);
    for (var i = 0; i < 430 * strength; i++) {
      final d = _drops[i];
      final depth = 2.0 + d.$3 * 9;
      final speed = (3.7 + 2 * d.$4) * (.68 + strength * .5);
      final y = ((d.$2 + t * speed / depth) % .8 - .07) * h;
      final x = d.$1 * w + wind * (y - h * .32);
      final length = h * speed * .014 / depth;
      p
        ..color = const Color(0xFFDAEFFF).withValues(alpha: .038 + .5 / depth)
        ..strokeWidth = .66 + 2 / depth;
      c.drawLine(Offset(x, y), Offset(x + length * wind, y + length), p);
    }
    final lens = Paint()..color = const Color(0xBBFFFFFF);
    for (int i = 0; i < 84 * strength; i++) {
      final d = _drops[i + 430];
      final phase = (d.$2 + t / (6 + d.$4 * 8)) % 1;
      final fall = math.max(0.0, (phase - .18) / .82);
      final y = (d.$3 * .43 + .40 * fall * fall) * h;
      final x = w * d.$1 + 1.8 * math.sin(y * .064 + i);
      final radius =
          (1.85 + 3.1 * d.$4) *
          math.min(1.0, phase * 12) *
          math.min(1.0, (1 - phase) * 8);
      if (radius < .5 || y < 16 || x < 16 || x > w - 16) continue;
      p
        ..strokeWidth = radius * .36
        ..color = const Color(0x45CDE2EF);
      c.drawLine(Offset(x, y - fall * 46), Offset(x, y), p);
      final drop = Rect.fromCenter(
        center: Offset(x, y),
        width: radius * 2,
        height: radius * (2 + fall),
      );
      c.save();
      c.clipPath(Path()..addOval(drop));
      c.drawImageRect(
        source,
        Rect.fromCenter(center: drop.center, width: 28, height: 28),
        drop,
        lens,
      );
      c.restore();
      c.drawOval(drop, Paint()..color = const Color(0x4010253D));
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = const Color(0xA9D8ECFF);
      c.drawArc(drop, .57, 1.74, false, p);
      c.drawCircle(
        Offset(x - radius * .3, y - radius * .47),
        radius * .22,
        p..style = PaintingStyle.fill,
      );
    }
  }

  void _lightning(Canvas c, double w, double h, bool wide, double after) {
    // One soft pulse per strike. No repeating strobes or full-screen flashes.
    final value = flash * math.min(1.0, after / .095) * math.exp(-after * 3.6);
    final random = math.Random(264 + strike);
    final origin = Offset(w * (strike.isOdd ? .27 : .72), h * .035);
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.radial(origin, h * .59, [
          const Color(0xFFE7EDFF).withValues(alpha: .67 * value),
          const Color(0x0094B7FF),
        ]),
    );
    final bolt = Path()..moveTo(origin.dx, origin.dy);
    var point = origin;
    for (int i = 0; i < 27; i++) {
      point += Offset(
        (random.nextDouble() - .5) * w * .039,
        h * (wide ? .012 : .014),
      );
      bolt.lineTo(point.dx, point.dy);
      if (i % 7 == 2) {
        var branch = point;
        for (int j = 0; j < 6; j++) {
          branch += Offset((random.nextDouble() - .2) * w * .021, h * .006);
          bolt.lineTo(branch.dx, branch.dy);
        }
        bolt.moveTo(point.dx, point.dy);
      }
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFCFE4FF).withValues(alpha: value * .7)
      ..strokeWidth = 9
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    c.drawPath(bolt, line);
    c.drawPath(
      bolt,
      line
        ..maskFilter = null
        ..strokeWidth = 1.9
        ..color = Colors.white.withValues(alpha: value),
    );
  }

  @override
  bool shouldRepaint(_View old) =>
      image != old.image ||
      sunset != old.sunset ||
      rain != old.rain ||
      storm != old.storm ||
      strike != old.strike ||
      flash != old.flash ||
      strikeAt != old.strikeAt;
}
