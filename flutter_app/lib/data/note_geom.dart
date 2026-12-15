import 'dart:math' as math;

/// دفتر الملاحظات: the maths of the handwriting notes (js/notegeom.js), kept
/// apart from the screen so it can be tested. Points are [x, y] in the
/// page's own units. Everything here is pure.
typedef Pt = List<double>;

class NgBox {
  final double x1, y1, x2, y2;
  const NgBox(this.x1, this.y1, this.x2, this.y2);
  double get w => x2 - x1;
  double get h => y2 - y1;
}

/// A shape found by [ngRecognize], already as points: k is line, rect,
/// ellipse or poly.
typedef NgShape = ({String k, List<Pt> p, bool cl});

double ngDist(Pt a, Pt b) => _hyp(a[0] - b[0], a[1] - b[1]);
double _hyp(double x, double y) => math.sqrt(x * x + y * y);

double ngPathLen(List<Pt> p) {
  var l = 0.0;
  for (var i = 1; i < p.length; i++) {
    l += ngDist(p[i - 1], p[i]);
  }
  return l;
}

NgBox ngBBox(Iterable<List<num>> p) {
  var x1 = double.infinity, y1 = double.infinity;
  var x2 = double.negativeInfinity, y2 = double.negativeInfinity;
  for (final q in p) {
    final x = q[0].toDouble(), y = q[1].toDouble();
    if (x < x1) x1 = x;
    if (x > x2) x2 = x;
    if (y < y1) y1 = y;
    if (y > y2) y2 = y;
  }
  return NgBox(x1, y1, x2, y2);
}

/// Distance from point p to the segment a-b.
double ngDistToSeg(List<num> p, List<num> a, List<num> b) {
  final px = p[0].toDouble(), py = p[1].toDouble();
  final ax = a[0].toDouble(), ay = a[1].toDouble();
  final dx = b[0] - ax, dy = b[1] - ay, l2 = dx * dx + dy * dy;
  if (l2 == 0) return _hyp(px - ax, py - ay);
  final t = (((px - ax) * dx + (py - ay) * dy) / l2).clamp(0.0, 1.0);
  return _hyp(px - (ax + t * dx), py - (ay + t * dy));
}

/// Ramer-Douglas-Peucker: the fewest points that keep the path within eps.
List<Pt> ngRdp(List<Pt> p, double eps) {
  if (p.length < 3) return List.of(p);
  var m = 0.0, at = 0;
  for (var i = 1; i < p.length - 1; i++) {
    final d = ngDistToSeg(p[i], p[0], p[p.length - 1]);
    if (d > m) {
      m = d;
      at = i;
    }
  }
  if (m <= eps) return [p[0], p[p.length - 1]];
  final a = ngRdp(p.sublist(0, at + 1), eps), b = ngRdp(p.sublist(at), eps);
  return [...a.sublist(0, a.length - 1), ...b];
}

/// The same for a path that comes back to where it started: split at the
/// point farthest from the start.
List<Pt> ngRdpClosed(List<Pt> p, double eps) {
  var m = 0.0, at = 0;
  for (var i = 1; i < p.length; i++) {
    final d = ngDist(p[i], p[0]);
    if (d > m) {
      m = d;
      at = i;
    }
  }
  final a = ngRdp(p.sublist(0, at + 1), eps);
  final b = ngRdp([...p.sublist(at), p[0]], eps);
  return [...a.sublist(0, a.length - 1), ...b.sublist(0, b.length - 1)];
}

/// Keep a point only when it is at least [min] away from the last kept one
/// (the last point is always kept).
List<Pt> ngThin(List<Pt> p, double min) {
  if (p.length < 3) return List.of(p);
  final out = [p[0]];
  for (var i = 1; i < p.length - 1; i++) {
    if (ngDist(p[i], out.last) >= min) out.add(p[i]);
  }
  out.add(p.last);
  return out;
}

double ngAngleAt(Pt a, Pt b, Pt c) {
  final v1x = a[0] - b[0], v1y = a[1] - b[1], v2x = c[0] - b[0];
  final v2y = c[1] - b[1], l = _hyp(v1x, v1y) * _hyp(v2x, v2y);
  if (l == 0) return 0;
  return math.acos(((v1x * v2x + v1y * v2y) / l).clamp(-1.0, 1.0)) *
      180 /
      math.pi;
}

bool _axisAligned(Pt a, Pt b, double tol) {
  final ang =
      (math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / math.pi).abs() % 180;
  return [ang, (ang - 90).abs(), (ang - 180).abs()].reduce(math.min) <= tol;
}

double _sign(double v) => v < 0 ? -1 : 1;

/// A straight line from a to b, nudged to exactly horizontal or vertical
/// when it is within [tol] degrees of it.
List<Pt> ngSnapLine(Pt a, Pt b, [double tol = 7]) {
  final dx = b[0] - a[0], dy = b[1] - a[1];
  final ang = (math.atan2(dy, dx) * 180 / math.pi).abs() % 180;
  final mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
  final half = _hyp(dx, dy) / 2;
  if (math.min(ang, (ang - 180).abs()) <= tol) {
    final s = _sign(dx == 0 ? 1 : dx);
    return [
      [mx - half * s, my],
      [mx + half * s, my],
    ];
  }
  if ((ang - 90).abs() <= tol) {
    final s = _sign(dy == 0 ? 1 : dy);
    return [
      [mx, my - half * s],
      [mx, my + half * s],
    ];
  }
  return [
    [a[0], a[1]],
    [b[0], b[1]],
  ];
}

List<Pt> ngEllipse(double cx, double cy, double rx, double ry) => [
  for (var i = 0; i < 72; i++)
    [cx + rx * math.cos(i / 72 * 6.2832), cy + ry * math.sin(i / 72 * 6.2832)],
];

/// What did the hand try to draw? null leaves it as it is.
NgShape? ngRecognize(List<Pt> pts0) {
  if (pts0.length < 4) return null;
  final pts = ngThin(pts0, 1.5), len = ngPathLen(pts), bb = ngBBox(pts);
  final diag = _hyp(bb.w, bb.h);
  if (len < 24 || diag < 18) return null;
  final first = pts.first, last = pts.last, gap = ngDist(first, last);
  // a straight line: every point close to the chord
  if (gap > 0.7 * len) {
    var dev = 0.0;
    for (final q in pts) {
      dev = math.max(dev, ngDistToSeg(q, first, last));
    }
    if (dev / gap < 0.08) {
      return (k: 'line', p: ngSnapLine(first, last), cl: false);
    }
  }
  final closed = gap < 0.22 * len && len > 60;
  if (closed) {
    final cx = (bb.x1 + bb.x2) / 2, cy = (bb.y1 + bb.y2) / 2;
    final rx = bb.w / 2, ry = bb.h / 2;
    if (rx > 8 && ry > 8) {
      var s = 0.0;
      for (final q in pts) {
        s += (_hyp((q[0] - cx) / rx, (q[1] - cy) / ry) - 1).abs();
      }
      if (s / pts.length < 0.13) {
        final r = (rx - ry).abs() / math.max(rx, ry) < 0.16
            ? (rx + ry) / 2
            : 0.0;
        return (
          k: 'ellipse',
          p: r > 0 ? ngEllipse(cx, cy, r, r) : ngEllipse(cx, cy, rx, ry),
          cl: true,
        );
      }
    }
    final v = ngRdpClosed(pts, 0.075 * diag);
    if (v.length == 3) return (k: 'poly', p: v, cl: true);
    if (v.length == 4) {
      final right = [0, 1, 2, 3].every(
        (i) =>
            (ngAngleAt(v[(i + 3) % 4], v[i], v[(i + 1) % 4]) - 90).abs() < 24,
      );
      if (right) {
        if (_axisAligned(v[0], v[1], 16) && _axisAligned(v[1], v[2], 16)) {
          final b = ngBBox(v);
          return (
            k: 'rect',
            p: [
              [b.x1, b.y1],
              [b.x2, b.y1],
              [b.x2, b.y2],
              [b.x1, b.y2],
            ],
            cl: true,
          );
        }
        // a tilted rectangle: keep its direction, make the corners exact
        final ang = math.atan2(v[1][1] - v[0][1], v[1][0] - v[0][0]);
        final c = math.cos(-ang), s2 = math.sin(-ang);
        final mx = (v[0][0] + v[1][0] + v[2][0] + v[3][0]) / 4;
        final my = (v[0][1] + v[1][1] + v[2][1] + v[3][1]) / 4;
        final rb = ngBBox([
          for (final q in v)
            [
              (q[0] - mx) * c - (q[1] - my) * s2,
              (q[0] - mx) * s2 + (q[1] - my) * c,
            ],
        ]);
        Pt back(double x, double y) => [
          mx + x * math.cos(ang) - y * math.sin(ang),
          my + x * math.sin(ang) + y * math.cos(ang),
        ];
        return (
          k: 'poly',
          p: [
            back(rb.x1, rb.y1),
            back(rb.x2, rb.y1),
            back(rb.x2, rb.y2),
            back(rb.x1, rb.y2),
          ],
          cl: true,
        );
      }
      return (k: 'poly', p: v, cl: true);
    }
    if (v.length == 5 || v.length == 6) return (k: 'poly', p: v, cl: true);
    return null;
  }
  // an open path with a few straight pieces (a zig-zag, an L, a check mark)
  final v = ngRdp(pts, 0.06 * len);
  if (v.length >= 3 && v.length <= 5) {
    var ok = true;
    for (var i = 1; i < v.length; i++) {
      if (ngDist(v[i - 1], v[i]) < 0.14 * len) ok = false;
    }
    if (ok) return (k: 'poly', p: v, cl: false);
  }
  return null;
}

typedef NgNode = ({String id, String p, double w, double h});

/// Mind map: where do the nodes go? The root sits at (0, 0); its children
/// are split between the two sides, each subtree gets as much height as its
/// leaves need.
Map<String, Pt> ngMindLayout(
  List<NgNode> nodes,
  String rootId, {
  double gapX = 70,
  double gapY = 22,
}) {
  final by = {for (final n in nodes) n.id: n};
  final kids = {for (final n in nodes) n.id: <String>[]};
  for (final n in nodes) {
    if (n.p.isNotEmpty && kids[n.p] != null) kids[n.p]!.add(n.id);
  }
  final out = <String, Pt>{};
  final root = by[rootId];
  if (root == null) return out;
  final need = <String, double>{};
  double height(String id, [int depth = 0]) {
    final c = kids[id]!;
    if (c.isEmpty || depth > 60) return need[id] = by[id]!.h + gapY;
    var s = 0.0;
    for (final k in c) {
      s += height(k, depth + 1);
    }
    return need[id] = math.max(s, by[id]!.h + gapY);
  }

  height(rootId);
  out[rootId] = [0, 0];
  void place(String id, int side, double x, double yTop, [int depth = 0]) {
    final n = by[id]!;
    out[id] = [side > 0 ? x + n.w / 2 : x - n.w / 2, yTop + need[id]! / 2];
    if (depth > 60) return;
    var y = yTop;
    for (final k in kids[id]!) {
      place(k, side, side > 0 ? x + n.w + gapX : x - n.w - gapX, y, depth + 1);
      y += need[k] ?? 0;
    }
  }

  final rk = kids[rootId]!, right = <String>[], left = <String>[];
  for (var i = 0; i < rk.length; i++) {
    (i.isEven ? right : left).add(rk[i]);
  }
  double sum(List<String> a) => a.fold(0.0, (s, k) => s + need[k]!);
  var y = -sum(right) / 2;
  for (final k in right) {
    place(k, 1, root.w / 2 + gapX, y);
    y += need[k]!;
  }
  y = -sum(left) / 2;
  for (final k in left) {
    place(k, -1, -root.w / 2 - gapX, y);
    y += need[k]!;
  }
  return out;
}
