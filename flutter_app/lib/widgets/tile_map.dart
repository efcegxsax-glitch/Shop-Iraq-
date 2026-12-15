// A small slippy map (Web Mercator tiles, fractional zoom, drag, pinch,
// wheel and tap), the Flutter side of the Leaflet map the website's flights
// page uses. Street tiles from OpenStreetMap (Esri's street map when they stop
// answering), satellite photos from Esri World Imagery. Anything drawn over
// it uses project()/unproject() from flight_math.dart with [TileMapController.view].
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/flight_math.dart';

class TileMapController extends ChangeNotifier {
  TileMapController({this.lat = 32.5, this.lng = 44.5, this.z = 5.6});
  double lat, lng, z;
  double w = 1, h = 1;
  bool sat = false, night = false;
  static const minZ = 2.0, maxZ = 19.0;

  MapView get view => (lat: lat, lng: lng, z: z, w: w, h: h);

  void setView(double la, double lo, [double? zz]) {
    lat = fmClamp(la, -85, 85);
    lng = ((lo + 540) % 360) - 180;
    if (zz != null) z = fmClamp(zz, minZ, maxZ);
    notifyListeners();
  }

  /// Something moved (a new frame of the overlay): repaint.
  void tick() => notifyListeners();
}

class TileMap extends StatefulWidget {
  const TileMap({
    super.key,
    required this.controller,
    this.overlay,
    this.onTap,
    this.onDragStart,
  });
  final TileMapController controller;
  final CustomPainter? overlay;
  final void Function(Offset p)? onTap;
  final VoidCallback? onDragStart;
  @override
  State<TileMap> createState() => _TileMapState();
}

const _src = [
  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
];
const _sat =
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
const _ua = {'User-Agent': 'AkadmyStudentApp/1.0 (flutter; study flights)'};

/// CSS invert(1) hue-rotate(180deg) brightness(.82) contrast(.92) saturate(.5)
/// as one colour matrix (the website's night map).
final List<double> nightStreet = _chain([
  _invert(),
  _hue(180),
  _brightness(.82),
  _contrast(.92),
  _saturate(.5),
]);
final List<double> nightSat = _chain([
  _brightness(.6),
  _saturate(.85),
  _contrast(1.05),
]);

class _TileMapState extends State<TileMap> {
  int _srcI = 0, _errs = 0;
  // gesture state
  LatLng? _focusLL;
  double _z0 = 0;
  bool _dragged = false;

  TileMapController get c => widget.controller;

  bool _switching = false;
  void _tileError() {
    if (c.sat || _switching || _srcI + 1 >= _src.length) return;
    if (++_errs >= 6) {
      _switching = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _switching = false;
        if (!mounted || _srcI + 1 >= _src.length) return;
        setState(() {
          _srcI++;
          _errs = 0;
        });
      });
    }
  }

  /// Puts [ll] at the pixel [fp] at zoom [z].
  void _anchor(LatLng ll, Offset fp, double z) {
    final v = (lat: ll.$1, lng: ll.$2, z: z, w: c.w, h: c.h);
    final cc = unproject(v, c.w - fp.dx, c.h - fp.dy);
    c.setView(cc.$1, cc.$2, z);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        c.w = box.maxWidth;
        c.h = box.maxHeight;
        return Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              final ll = unproject(
                c.view,
                e.localPosition.dx,
                e.localPosition.dy,
              );
              _anchor(
                ll,
                e.localPosition,
                fmClamp(
                  c.z - e.scrollDelta.dy / 180,
                  TileMapController.minZ,
                  TileMapController.maxZ,
                ),
              );
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => widget.onTap?.call(d.localPosition),
            onDoubleTapDown: (d) {
              final ll = unproject(
                c.view,
                d.localPosition.dx,
                d.localPosition.dy,
              );
              _anchor(
                ll,
                d.localPosition,
                math.min(TileMapController.maxZ, c.z + 1),
              );
            },
            onDoubleTap: () {},
            onScaleStart: (d) {
              _focusLL = unproject(
                c.view,
                d.localFocalPoint.dx,
                d.localFocalPoint.dy,
              );
              _z0 = c.z;
              _dragged = false;
            },
            onScaleUpdate: (d) {
              final ll = _focusLL;
              if (ll == null) return;
              if (!_dragged && d.pointerCount == 1) {
                _dragged = true;
                widget.onDragStart?.call();
              }
              final z = fmClamp(
                _z0 + math.log(d.scale) / math.ln2,
                TileMapController.minZ,
                TileMapController.maxZ,
              );
              _anchor(ll, d.localFocalPoint, z);
            },
            onScaleEnd: (_) => _focusLL = null,
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xFF0B1220)),
                  ListenableBuilder(listenable: c, builder: (_, _) => _tiles()),
                  if (widget.overlay != null)
                    IgnorePointer(child: CustomPaint(painter: widget.overlay)),
                  PositionedDirectional(
                    end: 6,
                    bottom: 2,
                    child: IgnorePointer(
                      child: Text(
                        c.sat
                            ? 'Esri, Maxar, Earthstar Geographics'
                            : (_srcI == 0 ? '© OpenStreetMap' : 'Esri'),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 9,
                          color: c.night || c.sat
                              ? Colors.white60
                              : Colors.black54,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _tiles() {
    final maxNative = c.sat ? 18 : 19;
    final zi = c.z.round().clamp(0, maxNative);
    final n = 1 << zi, scale = math.pow(2, c.z - zi).toDouble();
    final cx = (c.lng / 360 + .5) * 256 * n;
    final sc0 = math.sin(fmClamp(c.lat, -85.05, 85.05) * math.pi / 180);
    final cy = (.5 - math.log((1 + sc0) / (1 - sc0)) / (4 * math.pi)) * 256 * n;
    final ts = 256 * scale;
    // the tile range that covers the box
    final x0 = ((cx - c.w / 2 / scale) / 256).floor(),
        x1 = ((cx + c.w / 2 / scale) / 256).floor();
    final y0 = math.max(0, ((cy - c.h / 2 / scale) / 256).floor()),
        y1 = math.min(n - 1, ((cy + c.h / 2 / scale) / 256).floor());
    final url = c.sat ? _sat : _src[_srcI];
    final tiles = <Widget>[];
    for (var ty = y0; ty <= y1; ty++) {
      for (var tx = x0; tx <= x1; tx++) {
        final wx = ((tx % n) + n) % n;
        final left = c.w / 2 + (tx * 256 - cx) * scale;
        final top = c.h / 2 + (ty * 256 - cy) * scale;
        final u = url
            .replaceFirst('{z}', '$zi')
            .replaceFirst('{x}', '$wx')
            .replaceFirst('{y}', '$ty');
        tiles.add(
          Positioned(
            key: ValueKey(u + (tx == wx ? '' : '@$tx')),
            left: left,
            top: top,
            width: ts + .5,
            height: ts + .5,
            child: Image.network(
              u,
              headers: kIsWeb ? null : _ua,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) {
                _tileError();
                return const SizedBox.shrink();
              },
            ),
          ),
        );
      }
    }
    Widget layer = Stack(children: tiles);
    if (c.night) {
      layer = ColorFiltered(
        colorFilter: ColorFilter.matrix(c.sat ? nightSat : nightStreet),
        child: layer,
      );
    }
    return layer;
  }
}

// ---------- colour matrices (5x4, row major) ----------

List<double> _mul(List<double> a, List<double> b) {
  // a after b: out = a * b with the 5th row (0,0,0,0,1) implied
  final out = List<double>.filled(20, 0);
  for (var r = 0; r < 4; r++) {
    for (var col = 0; col < 5; col++) {
      var s = 0.0;
      for (var k = 0; k < 4; k++) {
        s += a[r * 5 + k] * b[k * 5 + col];
      }
      if (col == 4) s += a[r * 5 + 4];
      out[r * 5 + col] = s;
    }
  }
  return out;
}

List<double> _chain(List<List<double>> ms) {
  var m = ms.first;
  for (final x in ms.skip(1)) {
    m = _mul(x, m);
  }
  return m;
}

List<double> _invert() => [
  -1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0, //
];
List<double> _brightness(double k) => [
  k, 0, 0, 0, 0, 0, k, 0, 0, 0, 0, 0, k, 0, 0, 0, 0, 0, 1, 0, //
];
List<double> _contrast(double k) {
  final t = (1 - k) * 127.5;
  return [k, 0, 0, 0, t, 0, k, 0, 0, t, 0, 0, k, 0, t, 0, 0, 0, 1, 0];
}

List<double> _saturate(double s) => [
  .213 + .787 * s, .715 - .715 * s, .072 - .072 * s, 0, 0, //
  .213 - .213 * s, .715 + .285 * s, .072 - .072 * s, 0, 0,
  .213 - .213 * s, .715 - .715 * s, .072 + .928 * s, 0, 0,
  0, 0, 0, 1, 0,
];
List<double> _hue(double deg) {
  final a = deg * math.pi / 180, co = math.cos(a), si = math.sin(a);
  return [
    .213 + co * .787 - si * .213, .715 - co * .715 - si * .715, //
    .072 - co * .072 + si * .928, 0, 0,
    .213 - co * .213 + si * .143, .715 + co * .285 + si * .140,
    .072 - co * .072 - si * .283, 0, 0,
    .213 - co * .213 - si * .787, .715 - co * .715 + si * .715,
    .072 + co * .928 + si * .072, 0, 0,
    0, 0, 0, 1, 0,
  ];
}
