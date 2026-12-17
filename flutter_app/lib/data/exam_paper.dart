import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';

// ورقة الأسئلة (website js/exams.js): an A4 question paper in the ministry's style with the
// app's logo, made from exams/{id} (k:'gen'), split into pages like the website, and saved as
// a picture or a PDF. The same painter draws the screen, the pictures and the PDF.

const paperW = 794.0, paperH = 1123.0, _padX = 56.0, _padT = 44.0, _foot = 46.0;
const _fs = 19.0, _lh = 1.75;

String arDigits(Object n) =>
    '$n'.replaceAllMapped(RegExp(r'\d'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)]);

int _int(Object? v, int d) => v is num && v > 0 ? v.round() : d;

/// One exam paper: exams/{id} = { id, k, sub, t, ch, dur, tot, secs: [{ n, head, marks, parts: [{ l, q, m }] }] }.
class ExamPaper {
  ExamPaper(this.j);
  final Map j;
  String get id => '${j['id'] ?? ''}';
  String get k => '${j['k'] ?? ''}';
  String get sub => '${j['sub'] ?? ''}';
  String get t => '${j['t'] ?? ''}';
  String get ch => '${j['ch'] ?? ''}';
  String get topic => ch.isNotEmpty ? ch : t;
  int get dur => _int(j['dur'], 180);
  int get tot => _int(j['tot'], 100);
  int get at => j['at'] is num ? (j['at'] as num).toInt() : 0;
  // past papers
  String get yr => '${j['yr'] ?? ''}';
  String get rd => '${j['rd'] ?? ''}';
  int get size => j['size'] is num ? (j['size'] as num).toInt() : 0;
  int get n => _int(j['n'], 1);

  List<Map> get secs => [
    if (j['secs'] is List)
      for (final s in j['secs'] as List)
        if (s is Map) s,
  ];

  static List<ExamPaper> parseAll(Object? v) {
    final out = <ExamPaper>[];
    final vals = v is Map ? v.values : (v is List ? v : const []);
    for (final x in vals) {
      if (x is Map &&
          '${x['id'] ?? ''}'.isNotEmpty &&
          (x['k'] == 'gen' || x['k'] == 'past')) {
        out.add(ExamPaper(x));
      }
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  /// The file name the website gives (`امتحان-<topic>`).
  String get fileName {
    var s = topic.isEmpty ? 'ورقة' : topic;
    s = s.replaceAll(RegExp(r'[^\u0600-\u06FFa-zA-Z0-9]+'), '-');
    if (s.length > 40) s = s.substring(0, 40);
    return 'امتحان-$s';
  }
}

// ---------------------------------------------------------------------------
// Layout: blocks measured with the paper's width, then pages filled like the website.
// ---------------------------------------------------------------------------

TextPainter _tp(
  String s, {
  double size = _fs,
  bool bold = false,
  double lh = _lh,
  double? width,
  TextAlign align = TextAlign.right,
  Color color = const Color(0xFF111111),
  bool underline = false,
}) =>
    TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: size,
          height: lh,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          decoration: underline ? TextDecoration.underline : null,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.rtl,
    )..layout(
      minWidth: align == TextAlign.center && width != null ? width : 0,
      maxWidth: width ?? double.infinity,
    );

const _inner = paperW - _padX * 2;

/// A piece of the paper: draws itself at [y] (when [c] is given) and says how tall it is.
typedef _Block = double Function(Canvas? c, double y, ui.Image? logo);

void _logo(Canvas c, ui.Image? logo, Rect r, double radius) {
  final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
  if (logo == null) {
    c.drawRRect(rr, Paint()..color = const Color(0xFF1C5B3A));
    return;
  }
  c.save();
  c.clipRRect(rr);
  c.drawImageRect(
    logo,
    Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    r,
    Paint()..filterQuality = FilterQuality.high,
  );
  c.restore();
}

/// Text on the right and a smaller note on the left of one row (section heads and parts).
double _row(
  Canvas? c,
  double y,
  String right,
  String left, {
  bool bold = false,
  double indent = 0,
  double size = _fs,
}) {
  final lp = _tp(left, size: size, bold: bold);
  final rp = _tp(
    right,
    size: size,
    bold: bold,
    width: _inner - indent - lp.width - 14,
  );
  if (c != null) {
    rp.paint(c, Offset(paperW - _padX - indent - rp.width, y));
    lp.paint(c, Offset(_padX, y));
  }
  return rp.height > lp.height ? rp.height : lp.height;
}

List<_Block> _blocks(ExamPaper x) {
  final out = <_Block>[];
  // the head of the first page
  out.add((c, y, logo) {
    var h = 0.0;
    final bsm = _tp(
      'بسم الله الرحمن الرحيم',
      size: 20,
      bold: true,
      width: _inner,
      align: TextAlign.center,
    );
    if (c != null) bsm.paint(c, Offset(_padX, y));
    h += bsm.height + 6;
    // brand on the right, the details on the left
    final b1 = _tp('أكاديمي السادس', size: 24, bold: true, lh: 1.2);
    final b2 = _tp(
      'تطبيق الطالب العراقي',
      size: 14,
      lh: 1.3,
      color: const Color(0xFF444444),
    );
    final meta = [
      'الدراسة: الإعدادية / السادس',
      'المادة: ${x.sub}',
      'الموضوع: ${x.topic}',
      'الوقت: ${arDigits(x.dur)} دقيقة',
      'الدرجة الكلية: ${arDigits(x.tot)}',
    ].map((s) => _tp(s, size: 17, lh: 1.55, width: 330)).toList();
    final metaH = meta.fold<double>(0, (a, p) => a + p.height);
    final rowH = metaH > 64 ? metaH : 64.0;
    if (c != null) {
      final right = paperW - _padX;
      _logo(c, logo, Rect.fromLTWH(right - 64, y + h, 64, 64), 14);
      b1.paint(c, Offset(right - 64 - 10 - b1.width, y + h + 6));
      b2.paint(c, Offset(right - 64 - 10 - b2.width, y + h + 6 + b1.height));
      var my = y + h;
      final mw = meta.fold<double>(250, (a, p) => p.width > a ? p.width : a);
      for (final p in meta) {
        p.paint(c, Offset(_padX + mw - p.width, my));
        my += p.height;
      }
    }
    h += rowH + 10;
    if (c != null) {
      c.drawLine(
        Offset(_padX, y + h),
        Offset(paperW - _padX, y + h),
        Paint()
          ..color = const Color(0xFF111111)
          ..strokeWidth = 2,
      );
    }
    h += 2 + 8 + 8;
    final title = _tp(
      x.t,
      size: 22,
      bold: true,
      width: _inner,
      align: TextAlign.center,
      underline: true,
    );
    if (c != null) title.paint(c, Offset(_padX, y + h));
    h += title.height + 10;
    return h;
  });
  for (final s in x.secs) {
    final parts = [
      for (final p in (s['parts'] is List ? s['parts'] as List : const []))
        if (p is Map) p,
    ];
    final head = '${s['n'] ?? ''}: ${s['head'] ?? ''}';
    final marks = '(${arDigits(s['marks'] ?? '')} درجة)';
    for (var i = 0; i < parts.length; i++) {
      final p = parts[i];
      final m = p['m'] is num
          ? (p['m'] as num)
          : num.tryParse('${p['m']}') ?? 0;
      final first = i == 0;
      out.add((c, y, _) {
        var h = 0.0;
        if (first) {
          h += 10;
          h += _row(c, y + h, head, marks, bold: true, size: 20);
        }
        h += 4;
        h += _row(
          c,
          y + h,
          '${p['l'] ?? ''}- ${p['q'] ?? ''}',
          '(${arDigits(p['m'] ?? '')} ${m >= 3 && m <= 10 ? 'درجات' : 'درجة'})',
          indent: 14,
        );
        return h + 4;
      });
    }
  }
  out.add((c, y, _) {
    final e = _tp(
      'انتهت الأسئلة، مع تمنياتنا لكم بالتوفيق',
      bold: true,
      width: _inner,
      align: TextAlign.center,
    );
    if (c != null) e.paint(c, Offset(_padX, y + 16));
    return e.height + 16;
  });
  return out;
}

/// The small head of the pages after the first.
double _mini(Canvas? c, double y, ExamPaper x, ui.Image? logo) {
  final r = _tp('أكاديمي السادس', size: 15, lh: 1.4);
  final l = _tp(
    '${x.sub} - ${x.topic}',
    size: 15,
    lh: 1.4,
    width: _inner - r.width - 60,
  );
  final h = (l.height > 28 ? l.height : 28.0) + 6;
  if (c != null) {
    final right = paperW - _padX;
    _logo(c, logo, Rect.fromLTWH(right - 28, y, 28, 28), 8);
    r.paint(c, Offset(right - 28 - 8 - r.width, y + (28 - r.height) / 2));
    l.paint(c, Offset(_padX, y + (28 - l.height) / 2));
    c.drawLine(
      Offset(_padX, y + h),
      Offset(paperW - _padX, y + h),
      Paint()
        ..color = const Color(0xFF111111)
        ..strokeWidth = 1.5,
    );
  }
  return h + 10;
}

/// The paper split into A4 pages (website paginate): each page is a list of blocks.
class PaperLayout {
  PaperLayout(this.x) {
    final room = paperH - _padT - _foot - 20;
    final pages = <List<_Block>>[[]];
    var used = 0.0;
    for (final b in _blocks(x)) {
      final h = b(null, 0, null) + 2;
      if (used + h > room && pages.last.isNotEmpty) {
        pages.add([]);
        used = _mini(null, 0, x, null) + 12;
      }
      pages.last.add(b);
      used += h;
    }
    _pages = pages;
  }
  final ExamPaper x;
  late final List<List<_Block>> _pages;
  int get count => _pages.length;

  void paint(Canvas c, int i, ui.Image? logo) {
    c.drawRect(
      const Rect.fromLTWH(0, 0, paperW, paperH),
      Paint()..color = Colors.white,
    );
    var y = _padT;
    if (i > 0) y += _mini(c, y, x, logo);
    for (final b in _pages[i]) {
      y += b(c, y, logo) + 2;
    }
    // the foot: "turn the page", the page number, the subject
    final n = count;
    final fy = paperH - 14 - 22;
    if (i < n - 1) {
      final t = _tp(
        'قلّب الصفحة',
        size: 15,
        lh: 1.4,
        color: const Color(0xFF333333),
      );
      t.paint(c, Offset(paperW - _padX - t.width, fy));
    }
    final num = TextPainter(
      text: TextSpan(
        text: '${arDigits(i + 1)} / ${arDigits(n)}',
        style: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: Color(0xFF333333),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    num.paint(c, Offset((paperW - num.width) / 2, fy));
    _tp(
      x.sub,
      size: 15,
      lh: 1.4,
      color: const Color(0xFF333333),
    ).paint(c, Offset(_padX, fy));
  }

  Future<ui.Image> image(int i, ui.Image? logo, {double scale = 2}) async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(scale);
    paint(c, i, logo);
    return rec.endRecording().toImage(
      (paperW * scale).round(),
      (paperH * scale).round(),
    );
  }

  Future<Uint8List> png(int i, ui.Image? logo) async {
    final img = await image(i, logo);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return bd!.buffer.asUint8List();
  }

  Future<Uint8List> pdf(ui.Image? logo) async {
    final jpgs = <(int, int, Uint8List)>[];
    for (var i = 0; i < count; i++) {
      final img = await image(i, logo);
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width, h = img.height;
      img.dispose();
      final rgba = im.Image.fromBytes(
        width: w,
        height: h,
        bytes: bd!.buffer,
        numChannels: 4,
      );
      jpgs.add((w, h, im.encodeJpg(rgba, quality: 92)));
    }
    return makePdf(jpgs);
  }
}

ui.Image? _logoCache;

/// The app's logo for the paper's head.
Future<ui.Image?> paperLogo() async {
  if (_logoCache != null) return _logoCache;
  try {
    final b = await rootBundle.load('assets/images/logo.png');
    final codec = await ui.instantiateImageCodec(
      b.buffer.asUint8List(),
      targetWidth: 192,
    );
    _logoCache = (await codec.getNextFrame()).image;
  } catch (_) {}
  return _logoCache;
}

/// A PDF of whole-page JPEGs on A4 (website makePdf, byte for byte the same layout).
Uint8List makePdf(List<(int, int, Uint8List)> jpgs) {
  final out = BytesBuilder();
  final off = <int, int>{};
  void txt(String s) => out.add(latin1.encode(s));
  out.add([...latin1.encode('%PDF-1.4\n%'), 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
  final n = jpgs.length;
  final kids = [for (var i = 0; i < n; i++) '${3 + i * 3} 0 R'].join(' ');
  off[1] = out.length;
  txt('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
  off[2] = out.length;
  txt('2 0 obj\n<< /Type /Pages /Kids [$kids] /Count $n >>\nendobj\n');
  for (var i = 0; i < n; i++) {
    final (w, h, b) = jpgs[i];
    final p = 3 + i * 3, c = p + 1, m = p + 2;
    const content = 'q 595.28 0 0 841.89 0 0 cm /Im0 Do Q';
    off[p] = out.length;
    txt(
      '$p 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /XObject << /Im0 $m 0 R >> >> /Contents $c 0 R >>\nendobj\n',
    );
    off[c] = out.length;
    txt(
      '$c 0 obj\n<< /Length ${content.length} >>\nstream\n$content\nendstream\nendobj\n',
    );
    off[m] = out.length;
    txt(
      '$m 0 obj\n<< /Type /XObject /Subtype /Image /Width $w /Height $h /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${b.length} >>\nstream\n',
    );
    out.add(b);
    txt('\nendstream\nendobj\n');
  }
  final total = 3 + n * 3, xr = out.length;
  final x = StringBuffer('xref\n0 $total\n0000000000 65535 f \n');
  for (var i = 1; i < total; i++) {
    x.write('${off[i].toString().padLeft(10, '0')} 00000 n \n');
  }
  txt('${x}trailer\n<< /Size $total /Root 1 0 R >>\nstartxref\n$xr\n%%EOF');
  return out.toBytes();
}
