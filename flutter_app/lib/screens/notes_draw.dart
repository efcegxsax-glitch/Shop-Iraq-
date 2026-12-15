import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/note_geom.dart';

/// دفتر الملاحظات: drawing a page (js/notes.js paper, drawObj, renderPage).
/// The objects are the website's own maps:
///   stroke  {t:'s', k:'pen'|'pencil'|'hl', c, w, g?, cl?, p:[[x,y,pressure]]}
///   text    {t:'t', x, y, s, c, sz}
///   sticky  {t:'k', x, y, w, h, s, c}
///   mind    {t:'m', id, p (parent id or ''), x, y, w, h, s, c, r (1 = root)}

const ntFont = 'Tajawal';
const ntGrid = 36.0;
const ntCols = [
  '#111827',
  '#2563eb',
  '#dc2626',
  '#16a34a',
  '#f59e0b',
  '#7c3aed',
  '#0891b2',
  '#ffffff',
];
const ntHlc = ['#facc15', '#4ade80', '#f472b6', '#38bdf8'];
const ntStk = [
  '#fde68a',
  '#bbf7d0',
  '#fbcfe8',
  '#bae6fd',
  '#ddd6fe',
  '#fed7aa',
];
const ntBranch = [
  '#2563eb',
  '#dc2626',
  '#16a34a',
  '#f59e0b',
  '#7c3aed',
  '#0891b2',
  '#db2777',
];
const ntPapers = [
  ('blank', 'سادة'),
  ('ruled', 'مسطر'),
  ('grid', 'مربعات'),
  ('dots', 'نقاط'),
  ('axes', 'بياني'),
  ('cornell', 'كورنيل'),
];
const ntPcol = [
  '#ffffff',
  '#fbf6e9',
  '#fff7c2',
  '#e8f1ff',
  '#e9f9ee',
  '#1f2430',
];
const ntSizes = {
  'pen': [1.6, 2.8, 5.0],
  'pencil': [1.4, 2.2, 3.4],
  'hl': [10.0, 16.0, 28.0],
  'eraser': [10.0, 18.0, 32.0],
};
const ntTextSz = [18.0, 26.0, 40.0];

typedef NtView = ({double x, double y, double z});

Color ntColor(Object? hex) {
  final s = '$hex';
  final n = int.tryParse(s.startsWith('#') ? s.substring(1) : s, radix: 16);
  if (n == null) return const Color(0xFF111827);
  return Color(s.length > 7 ? n : 0xFF000000 | n);
}

double ntLum(Object? hex) {
  final c = ntColor(hex);
  return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b);
}

final _arabic = RegExp('[؀-ۿ]');
bool ntRtl(Object? s) => _arabic.hasMatch('${s ?? ''}');

double ntNum(Object? v, [double d = 0]) => (v as num?)?.toDouble() ?? d;

class NtDims {
  final List<String> ls;
  final double w, h;
  List<TextPainter>? tp;
  String tpKey = '';
  NtDims(this.ls, this.w, this.h);
}

final _dims = Expando<NtDims>();
final _boxes = Expando<NgBox>();

void ntInvalid(Map o) {
  _dims[o] = null;
  _boxes[o] = null;
}

TextStyle _style(double size, {bool bold = false, Color? color}) => TextStyle(
  fontFamily: ntFont,
  fontSize: size,
  height: 1.15,
  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
  color: color,
);

double ntMeasure(String s, double size, {bool bold = false}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: _style(size, bold: bold),
    ),
    textDirection: ntRtl(s) ? TextDirection.rtl : TextDirection.ltr,
  )..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

List<String> ntWrap(String s, double maxW, double size) {
  final out = <String>[];
  for (final para in s.split('\n')) {
    var line = '';
    for (final w in para.split(' ')) {
      final t = line.isEmpty ? w : '$line $w';
      if (line.isNotEmpty && ntMeasure(t, size) > maxW) {
        out.add(line);
        line = w;
      } else {
        line = t;
      }
    }
    out.add(line);
  }
  return out;
}

NtDims ntTdim(Map o) {
  final c = _dims[o];
  if (c != null) return c;
  final NtDims d;
  final s = '${o['s'] ?? ''}';
  if (o['t'] == 't') {
    final sz = ntNum(o['sz'], 26);
    final ls = s.split('\n');
    var w = 20.0;
    for (final l in ls) {
      w = math.max(w, ntMeasure(l, sz));
    }
    d = NtDims(ls, w + 4, ls.length * sz * 1.4);
  } else if (o['t'] == 'k') {
    d = NtDims(ntWrap(s, ntNum(o['w'], 190) - 24, 17), 0, 0);
  } else {
    final r = o['r'] == 1 || o['r'] == true;
    final ls = (s.isEmpty ? ' ' : s).split('\n');
    var w = 40.0;
    for (final l in ls) {
      w = math.max(w, ntMeasure(l, r ? 22 : 18, bold: r));
    }
    d = NtDims(
      ls,
      math.max(r ? 110 : 76, w + 30),
      ls.length * (r ? 28 : 23) + (r ? 24.0 : 16.0),
    );
  }
  return _dims[o] = d;
}

/// A mind node takes the size of its text.
void ntNodeSize(Map o) {
  ntInvalid(o);
  final d = ntTdim(o);
  o['w'] = d.w;
  o['h'] = d.h;
  _boxes[o] = null;
}

NgBox ntBB(Map o) {
  final c = _boxes[o];
  if (c != null) return c;
  final NgBox b;
  final x = ntNum(o['x']), y = ntNum(o['y']);
  switch (o['t']) {
    case 's':
      final q = ngBBox((o['p'] as List).cast<List<num>>());
      final r = ntNum(o['w'], 2) * 0.8 + 1;
      b = NgBox(q.x1 - r, q.y1 - r, q.x2 + r, q.y2 + r);
    case 't':
      final d = ntTdim(o);
      b = ntRtl(o['s'])
          ? NgBox(x - d.w, y, x, y + d.h)
          : NgBox(x, y, x + d.w, y + d.h);
    case 'k':
      b = NgBox(x, y, x + ntNum(o['w']), y + ntNum(o['h']));
    default:
      final w = ntNum(o['w'], 100), h = ntNum(o['h'], 40);
      b = NgBox(x - w / 2, y - h / 2, x + w / 2, y + h / 2);
  }
  return _boxes[o] = b;
}

NgBox? ntContentBox(Map pg) {
  var x1 = double.infinity, y1 = double.infinity;
  var x2 = double.negativeInfinity, y2 = double.negativeInfinity;
  for (final o in (pg['objs'] as List).cast<Map>()) {
    final b = ntBB(o);
    x1 = math.min(x1, b.x1);
    y1 = math.min(y1, b.y1);
    x2 = math.max(x2, b.x2);
    y2 = math.max(y2, b.y2);
  }
  return x1 == double.infinity ? null : NgBox(x1, y1, x2, y2);
}

// ---------- paper ----------

void _num(Canvas c, String s, double x, double y, Color col, TextAlign a) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontSize: 10, color: col, fontFamily: ntFont),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = a == TextAlign.center ? tp.width / 2 : tp.width;
  tp.paint(c, Offset(x - dx, y - 10));
  tp.dispose();
}

void ntPaper(Canvas c, Map pg, Size size, NtView v) {
  final w = size.width, h = size.height;
  c.drawRect(
    Offset.zero & size,
    Paint()..color = ntColor(pg['col'] ?? '#ffffff'),
  );
  final dark = ntLum(pg['col'] ?? '#ffffff') < 0.4;
  final bg = '${pg['bg'] ?? 'blank'}';
  if (bg == 'blank') return;
  final ln = dark ? const Color(0x21FFFFFF) : const Color(0x2E28508C);
  final ln2 = dark ? const Color(0x42FFFFFF) : const Color(0x5228508C);
  final s = ntGrid * v.z;
  if (s < 7) return;
  double mod(double a, double m) => ((a % m) + m) % m;
  final p = Paint();
  void hline(double y, Color col, [double lw = 1]) {
    p
      ..color = col
      ..strokeWidth = lw;
    final yy = y.roundToDouble() + .5;
    c.drawLine(Offset(0, yy), Offset(w, yy), p);
  }

  void vline(double x, Color col, [double lw = 1]) {
    p
      ..color = col
      ..strokeWidth = lw;
    final xx = x.roundToDouble() + .5;
    c.drawLine(Offset(xx, 0), Offset(xx, h), p);
  }

  if (bg == 'ruled' || bg == 'cornell') {
    for (var y = mod(v.y, s); y < h; y += s) {
      hline(y, ln);
    }
    vline(v.x, dark ? const Color(0x80FF7878) : const Color(0x73DC3C3C), 1.5);
    if (bg == 'cornell') {
      vline(v.x + 6 * ntGrid * v.z, ln2, 1.5);
      hline(v.y, ln2, 1.5);
    }
  } else if (bg == 'grid' || bg == 'axes') {
    var i = (-v.x / s).floor();
    for (var x = mod(v.x, s); x < w; x += s, i++) {
      vline(x, i % 5 == 0 ? ln2 : ln);
    }
    var j = (-v.y / s).floor();
    for (var y = mod(v.y, s); y < h; y += s, j++) {
      hline(y, j % 5 == 0 ? ln2 : ln);
    }
    if (bg == 'axes') {
      final ax = dark ? const Color(0xCCFFFFFF) : const Color(0xCC111827);
      vline(v.x, ax, 2);
      hline(v.y, ax, 2);
      var step = 1;
      for (final t in const [1, 5, 10, 50, 100]) {
        step = t;
        if (t * s >= 38) break;
      }
      for (
        var k = (-v.x / s / step).ceil() * step;
        k * s + v.x < w;
        k += step
      ) {
        if (k != 0) {
          _num(
            c,
            '$k',
            v.x + k * s,
            math.min(h - 4, math.max(12, v.y + 12)),
            ax,
            TextAlign.center,
          );
        }
      }
      for (
        var k = (-v.y / s / step).ceil() * step;
        k * s + v.y < h;
        k += step
      ) {
        if (k != 0) {
          _num(
            c,
            '${-k}',
            math.min(w - 4, math.max(18, v.x - 4)),
            v.y + k * s + 3,
            ax,
            TextAlign.right,
          );
        }
      }
    }
  } else if (bg == 'dots') {
    p.color = dark ? const Color(0x59FFFFFF) : const Color(0x6628508C);
    final r = math.max(1.0, 1.1 * v.z);
    for (var x = mod(v.x, s); x < w; x += s) {
      for (var y = mod(v.y, s); y < h; y += s) {
        c.drawCircle(Offset(x, y), r, p);
      }
    }
  }
}

// ---------- objects ----------

void ntDrawStroke(Canvas c, Map o, [List<Pt>? pred]) {
  var pts = (o['p'] as List).cast<List<double>>();
  if (pred != null && pred.isNotEmpty) pts = [...pts, ...pred];
  final n = pts.length;
  if (n == 0) return;
  final k = '${o['k']}', w = ntNum(o['w'], 2);
  final g = o['g'] == 1 || o['g'] == true;
  var col = ntColor(o['c']);
  if (k == 'hl') {
    col = col.withValues(alpha: .38);
  } else if (k == 'pencil') {
    col = col.withValues(alpha: .85);
  }
  final paint = Paint()
    ..color = col
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = w;
  double pr(int i) => pts[i].length > 2 ? pts[i][2] : 0.5;
  final dot =
      n == 1 || (n == 2 && pts[0][0] == pts[1][0] && pts[0][1] == pts[1][1]);
  if (dot) {
    final r = math.max(0.5, w * (k == 'pen' && !g ? 0.4 + 1.2 * pr(0) : 1) / 2);
    c.drawCircle(Offset(pts[0][0], pts[0][1]), r, Paint()..color = col);
    return;
  }
  if (g) {
    final path = Path()..moveTo(pts[0][0], pts[0][1]);
    for (var i = 1; i < n; i++) {
      path.lineTo(pts[i][0], pts[i][1]);
    }
    if (o['cl'] == 1 || o['cl'] == true) path.close();
    c.drawPath(path, paint);
    return;
  }
  List<double> pm(int i) => i <= 0
      ? pts[0]
      : i >= n
      ? pts[n - 1]
      : [(pts[i - 1][0] + pts[i][0]) / 2, (pts[i - 1][1] + pts[i][1]) / 2];
  if (k != 'pen') {
    final path = Path()..moveTo(pts[0][0], pts[0][1]);
    for (var i = 0; i < n; i++) {
      final e = pm(i + 1);
      path.quadraticBezierTo(pts[i][0], pts[i][1], e[0], e[1]);
    }
    c.drawPath(path, paint);
    return;
  }
  // the pen: width follows pressure, drawn in runs of equal width
  double wq(int i) =>
      math.max(0.3, (w * (0.4 + 1.2 * pr(i)) * 4).roundToDouble() / 4);
  var a = 0;
  while (a < n) {
    final ww = wq(a);
    var b = a;
    while (b + 1 < n && wq(b + 1) == ww) {
      b++;
    }
    final s0 = pm(a);
    final path = Path()..moveTo(s0[0], s0[1]);
    for (var i = a; i <= b; i++) {
      final e = pm(i + 1);
      path.quadraticBezierTo(pts[i][0], pts[i][1], e[0], e[1]);
    }
    c.drawPath(path, paint..strokeWidth = ww);
    a = b + 1;
  }
}

List<TextPainter> _painters(Map o, NtDims d, String key, TextStyle st) {
  if (d.tp != null && d.tpKey == key) return d.tp!;
  for (final t in d.tp ?? const <TextPainter>[]) {
    t.dispose();
  }
  final rtl = ntRtl(o['s']);
  d.tpKey = key;
  return d.tp = [
    for (final l in d.ls)
      TextPainter(
        text: TextSpan(text: l, style: st),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout(),
  ];
}

void _edge(Canvas c, Map p, Map ch) {
  final px = ntNum(p['x']), py = ntNum(p['y']), pw = ntNum(p['w'], 100);
  final cx = ntNum(ch['x']), cy = ntNum(ch['y']), cw = ntNum(ch['w'], 100);
  final right = cx >= px;
  final x1 = px + (right ? pw / 2 : -pw / 2),
      x2 = cx + (right ? -cw / 2 : cw / 2);
  final mx = (x1 + x2) / 2;
  c.drawPath(
    Path()
      ..moveTo(x1, py)
      ..cubicTo(mx, py, mx, cy, x2, cy),
    Paint()
      ..style = PaintingStyle.stroke
      ..color = ntColor(ch['c'])
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round,
  );
}

void ntDrawObj(Canvas c, Map o, bool dark) {
  final t = o['t'];
  if (t == 's') return ntDrawStroke(c, o);
  final x = ntNum(o['x']), y = ntNum(o['y']);
  final rtl = ntRtl(o['s']);
  if (t == 't') {
    final d = ntTdim(o), sz = ntNum(o['sz'], 26);
    final tp = _painters(o, d, '${o['c']}', _style(sz, color: ntColor(o['c'])));
    for (var i = 0; i < tp.length; i++) {
      tp[i].paint(
        c,
        Offset(rtl ? x - tp[i].width : x, y + i * sz * 1.4 + sz * 0.1),
      );
    }
    return;
  }
  if (t == 'k') {
    final w = ntNum(o['w'], 190), h = ntNum(o['h'], 160);
    final rr = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      const Radius.circular(6),
    );
    c.drawRRect(
      rr.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0x38000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    c.drawRRect(rr, Paint()..color = ntColor(o['c']));
    final d = ntTdim(o);
    final tp = _painters(o, d, 'k', _style(17, color: const Color(0xFF1F2937)));
    c.save();
    c.clipRRect(rr);
    for (var i = 0; i < tp.length; i++) {
      tp[i].paint(
        c,
        Offset(rtl ? x + w - 12 - tp[i].width : x + 12, y + 12 + i * 24),
      );
    }
    c.restore();
    return;
  }
  if (t == 'm') {
    final d = ntTdim(o), r = o['r'] == 1 || o['r'] == true;
    final w = ntNum(o['w'], 100), h = ntNum(o['h'], 40);
    final rect = Rect.fromLTWH(x - w / 2, y - h / 2, w, h);
    final col = ntColor(o['c']);
    if (r) {
      c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(h / 2)),
        Paint()..color = col,
      );
    } else {
      final rr = RRect.fromRectAndRadius(rect, const Radius.circular(12));
      c.drawRRect(
        rr,
        Paint()..color = dark ? const Color(0xFF2B3140) : Colors.white,
      );
      c.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = col,
      );
    }
    final tc = r
        ? Colors.white
        : dark
        ? const Color(0xFFF3F4F6)
        : const Color(0xFF111827);
    final tp = _painters(
      o,
      d,
      'm$dark$r',
      _style(r ? 22 : 18, bold: r, color: tc),
    );
    final lh = r ? 28.0 : 23.0;
    for (var i = 0; i < tp.length; i++) {
      tp[i].paint(
        c,
        Offset(
          x - tp[i].width / 2,
          y + (i - (tp.length - 1) / 2) * lh - tp[i].height / 2,
        ),
      );
    }
  }
}

/// Paper and every object, for the screen, the cover and the exported picture.
void ntRenderPage(Canvas c, Map pg, Size size, NtView v, {Set<Map>? gone}) {
  ntPaper(c, pg, size, v);
  c.save();
  c.translate(v.x, v.y);
  c.scale(v.z);
  final dark = ntLum(pg['col'] ?? '#ffffff') < 0.4;
  final x1 = -v.x / v.z, y1 = -v.y / v.z;
  final x2 = (size.width - v.x) / v.z, y2 = (size.height - v.y) / v.z;
  final objs = (pg['objs'] as List).cast<Map>();
  bool out(NgBox b) => b.x2 < x1 || b.x1 > x2 || b.y2 < y1 || b.y1 > y2;
  final byId = {
    for (final o in objs)
      if (o['t'] == 'm') '${o['id']}': o,
  };
  for (final o in objs) {
    if (o['t'] != 'm' || gone?.contains(o) == true) continue;
    final p = byId['${o['p'] ?? ''}'];
    if (p == null) continue;
    final a = ntBB(p), b = ntBB(o);
    if (!out(
      NgBox(
        math.min(a.x1, b.x1),
        math.min(a.y1, b.y1),
        math.max(a.x2, b.x2),
        math.max(a.y2, b.y2),
      ),
    )) {
      _edge(c, p, o);
    }
  }
  for (final o in objs) {
    if (gone?.contains(o) == true || out(ntBB(o))) continue;
    ntDrawObj(c, o, dark);
  }
  c.restore();
}

/// The page as a picture that fits [maxSide] (website: snapshot).
Future<ui.Image> ntSnapshot(Map pg, double maxSide, {double pad = 30}) {
  final b = ntContentBox(pg) ?? const NgBox(-200, -150, 200, 150);
  final bw = b.w + pad * 2, bh = b.h + pad * 2;
  final s = math.min(2.5, maxSide / math.max(bw, bh));
  final w = math.max(40, (bw * s).round()), h = math.max(40, (bh * s).round());
  final rec = ui.PictureRecorder();
  ntRenderPage(Canvas(rec), pg, Size(w.toDouble(), h.toDouble()), (
    x: (-b.x1 + pad) * s,
    y: (-b.y1 + pad) * s,
    z: s,
  ));
  return rec.endRecording().toImage(w, h);
}

/// A small cover of the first page for the list of notebooks.
class NtCover extends CustomPainter {
  final Map pg;
  NtCover(this.pg);
  @override
  void paint(Canvas c, Size size) {
    final b = ntContentBox(pg);
    if (b == null) {
      ntPaper(c, pg, size, (x: size.width / 2, y: size.height / 3, z: .5));
      return;
    }
    const pad = 20.0;
    final s = math.min(
      1.0,
      math.min(size.width / (b.w + pad * 2), size.height / (b.h + pad * 2)),
    );
    ntRenderPage(c, pg, size, (
      x: size.width / 2 - (b.x1 + b.x2) / 2 * s,
      y: size.height / 2 - (b.y1 + b.y2) / 2 * s,
      z: s,
    ));
  }

  @override
  bool shouldRepaint(NtCover old) => old.pg != pg;
}
