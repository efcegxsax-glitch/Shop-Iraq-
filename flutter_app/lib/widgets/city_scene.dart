import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/city_study.dart';
import '../data/models.dart' show arabicDigits;
import 'common.dart';
import 'share_card.dart';

const _cream = Color(0xfffff4da), _gold = Color(0xffffd080);

class CityScene extends StatefulWidget {
  const CityScene({
    super.key,
    required this.playing,
    required this.live,
    required this.theme,
  });
  final bool playing;
  final int live, theme;
  @override
  State<CityScene> createState() => _CitySceneState();
}

class _CitySceneState extends State<CityScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waves = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );
  void _motion() {
    if (widget.playing && !MediaQuery.disableAnimationsOf(context)) {
      if (!_waves.isAnimating) _waves.repeat();
    } else {
      _waves.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion();
  }

  @override
  void didUpdateWidget(CityScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion();
  }

  @override
  void dispose() {
    _waves.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF02172C),
    child: FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: 940,
        height: 1672,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              cityImage,
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
            if (widget.theme != 0)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: widget.theme == 1
                        ? const [
                            Color(0x8851118a),
                            Color(0x372039b2),
                            Color(0x10067a9a),
                          ]
                        : const [
                            Color(0x7762558b),
                            Color(0x83d85a47),
                            Color(0x50ffb354),
                            Color(0x150d1f3c),
                          ],
                    stops: widget.theme == 1 ? null : const [0, .28, .45, 1],
                  ),
                ),
              ),
            if (widget.theme == 1)
              const Positioned(
                top: 437,
                left: 707,
                child: Icon(Icons.nightlight_round, size: 79, color: _cream),
              ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 850),
              opacity: widget.playing ? 0 : 1,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(.46, .38),
                    radius: .48,
                    colors: [
                      Color(0xf0001327),
                      Color(0xb4071932),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(
                painter: _Windows(_waves, widget.live, widget.playing),
              ),
            ),
            if (widget.playing)
              const Positioned(
                left: 352,
                top: 909,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _cream,
                    borderRadius: BorderRadius.all(Radius.circular(38)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24, vertical: 9),
                    child: Text(
                      'شبّاكك',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: Color(0xff38200c),
                        fontSize: 35,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Draw a fixed number of distant panes, independently of the population.
/// Only the shimmering reflection and the lit panes repaint each frame.
class _Windows extends CustomPainter {
  final Animation<double> waves;
  final int count;
  final bool on;
  _Windows(this.waves, this.count, this.on) : super(repaint: waves);
  @override
  void paint(Canvas c, Size s) {
    final t = waves.value * math.pi * 2;
    final p = Paint();
    if (on) {
      p
        ..color = _cream
        ..strokeWidth = 3;
      c.drawLine(const Offset(502, 963), const Offset(617, 1062), p);
      c.drawCircle(const Offset(617, 1062), 10, p);
    }
    for (int i = 0; i < math.min(count, 95); i++) {
      final x = 70.0 + (i * 143) % 799;
      final y = 631.0 + (i * 13) % 32;
      p.color = _gold.withValues(alpha: .65 + .28 * math.sin(t + i));
      c.drawRect(Rect.fromLTWH(x, y, 5, 7), p);
      p.color = _gold.withValues(alpha: .12);
      c.drawCircle(Offset(x + 2, y + 3), 10, p);
    }
    if (!on) return;
    p.strokeWidth = 2;
    for (int i = 0; i < 45; i++) {
      final x = 248.0 + (i * 131) % 640 + 5 * math.cos(i + 2 * t);
      final y = 741.0 + (i * 47) % 48;
      p.color = _gold.withValues(alpha: .17 + .14 * math.sin(i + t * 3));
      c.drawLine(Offset(x, y), Offset(x + 9 + 6 * math.sin(t + i), y), p);
    }
  }

  @override
  bool shouldRepaint(_Windows old) =>
      on != old.on || count != old.count || waves != old.waves;
}

Future<ui.Image> _asset(String name) async {
  final bytes = await rootBundle.load(name);
  final codec = await ui.instantiateImageCodec(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

/// The actual minutes are drawn on the device. No user ID or location is
/// embedded in the exported PNG or link.
Future<Uint8List?> cityStory(int minutes) async {
  if (minutes <= 0) return null;
  final scene = await _asset(cityImage);
  ui.Image? logo;
  try {
    final mark = logo = await _asset('assets/images/logo.png');
    return await paintPng(1080, 1920, (c, s) {
      c.drawImageRect(
        scene,
        Rect.fromLTWH(0, 0, scene.width.toDouble(), scene.height.toDouble()),
        Offset.zero & s,
        Paint()..filterQuality = FilterQuality.high,
      );
      final bottom = Rect.fromLTWH(0, 1420, s.width, 500);
      c.drawRect(
        bottom,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Color(0xee08101c)],
          ).createShader(bottom),
      );
      final r = Rect.fromCircle(center: const Offset(648, 142), radius: 49);
      c.save();
      c.clipPath(Path()..addOval(r));
      c.drawImageRect(
        mark,
        Rect.fromLTWH(0, 0, mark.width.toDouble(), mark.height.toDouble()),
        r,
        Paint()..filterQuality = FilterQuality.high,
      );
      c.restore();
      paintText(c, 'أكاديمي', 487, 162, size: 52, color: _cream);
      paintText(
        c,
        'نوّرت شبّاكي ببغداد',
        540,
        337,
        size: 93,
        color: _cream,
        maxWidth: 1000,
        weight: FontWeight.w800,
      );
      paintText(
        c,
        '${arabicDigits(minutes)} دقيقة دراسة',
        540,
        450,
        size: 61,
        color: _gold,
      );
      final p = Paint()
        ..color = _gold
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      c.drawPath(
        Path()
          ..moveTo(720, 1260)
          ..cubicTo(644, 1140, 515, 1280, 522, 1200)
          ..cubicTo(527, 1147, 651, 1210, 470, 1201)
          ..quadraticBezierTo(388, 1186, 327, 1263)
          ..moveTo(339, 1207)
          ..lineTo(327, 1263)
          ..lineTo(389, 1249),
        p,
      );
      paintText(
        c,
        'منو ينوّر الشبّاك اليمّي؟',
        540,
        1694,
        size: 72,
        color: _cream,
        maxWidth: 984,
      );
    });
  } finally {
    scene.dispose();
    logo?.dispose();
  }
}

Future<void> shareStudy(BuildContext context, int minutes) async {
  try {
    final png = await cityStory(minutes);
    if (png != null &&
        await sharePng(
          png,
          'akadmy-lights.png',
          text: 'نوّر شبّاكك وياي بأكاديمي\n$appSiteUrl',
        )) {
      return;
    }
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ما قدرنا نشارك الصورة، جرّب مرّة ثانية')),
    );
  }
}
