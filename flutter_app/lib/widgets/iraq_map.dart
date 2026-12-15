import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/moodmap_page.dart' show IraqGeo, mmH;

/// The satellite map of Iraq with its governorates, shared by the live map
/// pages (حرب المحافظات, غابة العراق). The page paints its own layer over
/// it every frame (t = seconds since the map opened) and can put a label
/// on every governorate. Drag to move, pinch or the buttons to zoom.

Future<IraqGeo>? _geo;
Future<IraqGeo> loadIraqGeo() => _geo ??= rootBundle
    .loadString('assets/geo/iraq_geo.json')
    .then(IraqGeo.parse);

/// Map pixels → (lat, lon).
(double, double) geoLatLon(IraqGeo g, Offset p) =>
    (g.b[3] - p.dy / mmH * g.sy, g.b[0] + p.dx / g.w * g.sx);

abstract class IraqLayer {
  void paint(Canvas c, IraqGeo g, Map<String, Path> paths, double t, double z);
}

class IraqMapController {
  _IraqMapState? _s;
  void flyTo(String gov, [double zoom = 2.6]) => _s?._flyTo(gov, zoom);
  void home() => _s?._home();
  void zoom(double k) => _s?._zoom(k);
}

class IraqMap extends StatefulWidget {
  final IraqLayer layer;
  final ValueChanged<String> onTap;
  final Widget? Function(String gov, double zoom)? label;
  final IraqMapController? controller;
  final bool buttons;
  final Color shade;

  /// How close the map opens (1 = all of Iraq).
  final double zoom;
  const IraqMap({
    super.key,
    required this.layer,
    required this.onTap,
    this.label,
    this.controller,
    this.buttons = true,
    this.shade = const Color(0x99080D19),
    this.zoom = 1,
  });
  @override
  State<IraqMap> createState() => _IraqMapState();
}

class _IraqMapState extends State<IraqMap> with TickerProviderStateMixin {
  IraqGeo? geo;
  Map<String, Path> paths = {};
  final tc = TransformationController();
  final t = ValueNotifier(0.0);
  late final Ticker _tick;
  Size? _view;
  AnimationController? _fly;

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
    loadIraqGeo().then((g) {
      if (!mounted) return;
      setState(() {
        geo = g;
        paths = {for (final k in g.g.keys) k: g.path(k)};
      });
    });
    _tick = createTicker((d) => t.value = d.inMicroseconds / 1e6)..start();
  }

  @override
  void didUpdateWidget(IraqMap o) {
    super.didUpdateWidget(o);
    widget.controller?._s = this;
  }

  @override
  void dispose() {
    _tick.dispose();
    _fly?.dispose();
    tc.dispose();
    t.dispose();
    super.dispose();
  }

  double get _fitScale {
    final v = _view!, g = geo!;
    return math.min(v.width / g.w, v.height / mmH) * .96;
  }

  Matrix4 _at(Offset c, double k) {
    final v = _view!;
    return Matrix4.identity()
      ..translateByDouble(v.width / 2 - c.dx * k, v.height / 2 - c.dy * k, 0, 1)
      ..scaleByDouble(k, k, 1, 1);
  }

  void _animate(Matrix4 to) {
    _fly?.dispose();
    final from = tc.value.clone();
    final c = _fly = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    final a = CurvedAnimation(parent: c, curve: Curves.easeInOutCubic);
    final tw = Matrix4Tween(begin: from, end: to);
    c.addListener(() => tc.value = tw.evaluate(a));
    c.forward();
  }

  void _home() {
    if (_view == null || geo == null) return;
    _animate(_at(Offset(geo!.w / 2, mmH / 2), _fitScale * widget.zoom));
  }

  void _flyTo(String gov, double zoom) {
    final g = geo, c = g?.g[gov]?.c;
    if (g == null || c == null || _view == null) return _home();
    _animate(_at(g.px(c[0], c[1]), _fitScale * zoom));
  }

  void _zoom(double k) {
    final v = _view;
    if (v == null) return;
    final m = tc.value.clone();
    final c = Offset(v.width / 2, v.height / 2);
    final s = (m.getMaxScaleOnAxis() * k).clamp(_fitScale * .7, _fitScale * 12);
    final inv = Matrix4.inverted(m);
    final p = MatrixUtils.transformPoint(inv, c);
    _animate(_at(p, s));
  }

  void _tap(Offset local) {
    var hit = '';
    for (final e in paths.entries) {
      if (e.value.contains(local)) {
        hit = e.key;
        break;
      }
    }
    if (hit.isEmpty) {
      // a tap near a small governorate's centre still picks it
      var bd = 22 / tc.value.getMaxScaleOnAxis();
      for (final e in geo!.g.entries) {
        final d = (geo!.px(e.value.c[0], e.value.c[1]) - local).distance;
        if (d < bd) {
          bd = d;
          hit = e.key;
        }
      }
    }
    widget.onTap(hit);
  }

  @override
  Widget build(BuildContext context) {
    final g = geo;
    if (g == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (_, c) {
        if (_view != c.biggest) {
          final first = _view == null;
          _view = c.biggest;
          if (first) {
            tc.value = _at(Offset(g.w / 2, mmH / 2), _fitScale * widget.zoom);
          }
        }
        return Stack(
          children: [
            InteractiveViewer(
              transformationController: tc,
              constrained: false,
              boundaryMargin: const EdgeInsets.all(500),
              minScale: .05,
              maxScale: 30,
              child: GestureDetector(
                onTapUp: (d) => _tap(d.localPosition),
                child: SizedBox(
                  width: g.w,
                  height: mmH,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/geo/iraq-sat-2k.jpg',
                          fit: BoxFit.fill,
                        ),
                      ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _Painter(this, Listenable.merge([t, tc])),
                          ),
                        ),
                      ),
                      if (widget.label != null)
                        for (final e in g.g.entries)
                          Positioned(
                            left: g.px(e.value.c[0], e.value.c[1]).dx,
                            top: g.px(e.value.c[0], e.value.c[1]).dy,
                            child: AnimatedBuilder(
                              animation: tc,
                              builder: (_, _) {
                                final z = tc.value.getMaxScaleOnAxis();
                                final w = widget.label!(e.key, z / _fitScale);
                                if (w == null) return const SizedBox();
                                return FractionalTranslation(
                                  translation: const Offset(-.5, -.5),
                                  child: Transform.scale(
                                    scale: 1 / z,
                                    child: GestureDetector(
                                      onTap: () => widget.onTap(e.key),
                                      child: w,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.buttons)
              Positioned(
                top: 10,
                left: 10,
                child: Column(
                  children: [
                    for (final (i, k, tip) in [
                      (Icons.add, 1.6, 'تكبير'),
                      (Icons.remove, 1 / 1.6, 'تصغير'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: IconButton.filledTonal(
                          tooltip: tip,
                          onPressed: () => _zoom(k),
                          icon: Icon(i),
                        ),
                      ),
                    IconButton.filledTonal(
                      tooltip: 'كل العراق',
                      onPressed: _home,
                      icon: const Icon(Icons.center_focus_strong),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  final _IraqMapState s;
  _Painter(this.s, Listenable rep) : super(repaint: rep);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()..fillType = PathFillType.evenOdd;
    outline.addRect(
      Rect.fromLTWH(-3000, -3000, size.width + 6000, size.height + 6000),
    );
    for (final p in s.paths.values) {
      outline.addPath(p, Offset.zero);
    }
    canvas.drawPath(outline, Paint()..color = s.widget.shade);
    final z = s.tc.value.getMaxScaleOnAxis();
    s.widget.layer.paint(canvas, s.geo!, s.paths, s.t.value, z <= 0 ? 1 : z);
  }

  @override
  bool shouldRepaint(_Painter o) => true;
}
