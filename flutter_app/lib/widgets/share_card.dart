import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'ak_icon.dart';

/// Paints a picture of [w]×[h] pixels with [draw] and returns it as PNG bytes
/// (the website draws the same cards on a canvas).
Future<Uint8List?> paintPng(
  int w,
  int h,
  void Function(Canvas c, Size s) draw,
) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  draw(c, Size(w.toDouble(), h.toDouble()));
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data?.buffer.asUint8List();
}

/// Draws one line of text; [align] is where [x] sits: right edge, centre or left edge.
void paintText(
  Canvas c,
  String text,
  double x,
  double baseline, {
  double size = 40,
  FontWeight weight = FontWeight.w700,
  Color color = Colors.white,
  TextAlign align = TextAlign.center,
  TextDirection dir = TextDirection.rtl,
  double maxWidth = 2000,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Tajawal',
        fontSize: size,
        fontWeight: weight,
        color: color,
      ),
    ),
    textDirection: dir,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);
  final top =
      baseline - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  final left = switch (align) {
    TextAlign.right => x - tp.width,
    TextAlign.left => x,
    _ => x - tp.width / 2,
  };
  tp.paint(c, Offset(left, top));
}

/// Shares the picture with the phone's share sheet, or downloads it where
/// the browser cannot share files. Returns false when it could not.
Future<bool> sharePng(Uint8List png, String name, {String? text}) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(png, mimeType: 'image/png', name: name)],
        fileNameOverrides: [name],
        text: text,
        downloadFallbackEnabled: true,
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}

const _storyMonths = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

/// What goes on a story card (website: openStory / _drawStory).
class StoryOpts {
  final String badge, title;
  final Color badgeColor;
  final String? sub, foot;
  final List<num?>? series;
  final List<String> labels;
  final List<(String, String)> stats;
  const StoryOpts({
    required this.badge,
    required this.title,
    this.badgeColor = const Color(0xFF0F766E),
    this.sub,
    this.foot,
    this.series,
    this.labels = const [],
    this.stats = const [],
  });
}

TextPainter _tp(
  String t,
  double size,
  FontWeight w,
  Color c, {
  int? lines,
  double max = 2000,
  TextAlign align = TextAlign.right,
  double? height,
}) => TextPainter(
  text: TextSpan(
    text: t,
    style: TextStyle(
      fontFamily: 'Tajawal',
      fontSize: size,
      fontWeight: w,
      color: c,
      height: height,
    ),
  ),
  textDirection: TextDirection.rtl,
  textAlign: align,
  maxLines: lines,
  ellipsis: lines == null ? null : '...',
)..layout(maxWidth: max);

/// The story picture (1080×1920), as the website draws it.
void paintStory(Canvas ctx, StoryOpts o, {DateTime? date}) {
  const w = 1080.0, h = 1920.0;
  ctx.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment(-0.2, 1),
        colors: [Color(0xFF0F766E), Color(0xFF0B3B3A), Color(0xFF0F172A)],
        stops: [0, .55, 1],
      ).createShader(const Rect.fromLTWH(0, 0, w, h)),
  );
  void glow(double x, double y, double r, Color c) => ctx.drawRect(
    Rect.fromCircle(center: Offset(x, y), radius: r),
    Paint()
      ..shader = RadialGradient(colors: [c, c.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: Offset(x, y), radius: r)),
  );
  glow(930, 180, 460, const Color(0x525EEAD4));
  glow(120, 1760, 520, const Color(0x33F59E0B));
  // brand
  ctx.drawRRect(
    RRect.fromLTRBR(w - 200, 105, w - 90, 215, const Radius.circular(32)),
    Paint()..color = Colors.white.withValues(alpha: .14),
  );
  paintText(ctx, 'ط', w - 145, 180, size: 58, weight: FontWeight.w800);
  paintText(
    ctx,
    'أكـادمي السادس',
    w - 230,
    158,
    size: 50,
    weight: FontWeight.w800,
    align: TextAlign.right,
  );
  paintText(
    ctx,
    'أخبار وزارة التربية أولاً بأول',
    w - 230,
    206,
    size: 32,
    weight: FontWeight.w500,
    color: Colors.white.withValues(alpha: .7),
    align: TextAlign.right,
  );

  // the card is drawn on its own first, so the white card fits it
  const cw = w - 140, pad = 60.0, inner = cw - pad * 2, r = cw - pad;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  var y = pad;
  final badge = _tp(o.badge, 32, FontWeight.w800, Colors.white);
  final bw = badge.width + 56;
  c.drawRRect(
    RRect.fromLTRBR(r - bw, y, r, y + 64, const Radius.circular(32)),
    Paint()..color = o.badgeColor,
  );
  badge.paint(
    c,
    Offset(r - bw / 2 - badge.width / 2, y + 32 - badge.height / 2),
  );
  y += 64 + 44;
  final title = _tp(
    o.title,
    66,
    FontWeight.w800,
    const Color(0xFF0F172A),
    lines: 4,
    max: inner,
    height: 1.36,
  );
  title.paint(c, Offset(r - title.width, y));
  y += title.height + 20;
  if (o.sub != null && o.sub!.isNotEmpty) {
    final sub = _tp(
      o.sub!,
      38,
      FontWeight.w500,
      const Color(0xFF475569),
      lines: 5,
      max: inner,
      height: 1.6,
    );
    sub.paint(c, Offset(r - sub.width, y));
    y += sub.height + 20;
  }
  final series = o.series;
  if (series != null && series.length > 1) {
    final top = y + 60, bot = y + 480, xR = r - 60, xL = pad + 20;
    final n = series.length;
    double px(int i) => xR - i * (xR - xL) / (n - 1);
    double py(num v) => bot - v / 100 * (bot - top);
    for (final v in [0, 50, 100]) {
      final p = Paint()
        ..strokeWidth = 2
        ..color = v == 50 ? const Color(0x99DC2626) : const Color(0xFFE2E8F0);
      if (v == 50) {
        for (var x = xL - 10; x < xR + 10; x += 24) {
          c.drawLine(Offset(x, py(v)), Offset(x + 12, py(v)), p);
        }
      } else {
        c.drawLine(Offset(xL - 10, py(v)), Offset(xR + 10, py(v)), p);
      }
      paintText(
        c,
        '$v',
        r,
        py(v) + 9,
        size: 26,
        weight: FontWeight.w600,
        color: const Color(0xFF94A3B8),
        align: TextAlign.right,
      );
    }
    final pts = [
      for (var i = 0; i < n; i++)
        if (series[i] != null)
          (v: series[i]!, o: Offset(px(i), py(series[i]!))),
    ];
    if (pts.length > 1) {
      final line = Path()..moveTo(pts.first.o.dx, pts.first.o.dy);
      for (final p in pts.skip(1)) {
        line.lineTo(p.o.dx, p.o.dy);
      }
      final area = Path.from(line)
        ..lineTo(pts.last.o.dx, bot)
        ..lineTo(pts.first.o.dx, bot)
        ..close();
      c.drawPath(
        area,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x380F766E), Color(0x000F766E)],
          ).createShader(Rect.fromLTRB(xL, top, xR, bot)),
      );
      c.drawPath(
        line,
        Paint()
          ..color = const Color(0xFF0F766E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final p in pts) {
      c.drawCircle(p.o, 17, Paint()..color = Colors.white);
      c.drawCircle(
        p.o,
        12,
        Paint()
          ..color = p.v < 50
              ? const Color(0xFFDC2626)
              : const Color(0xFF0F766E),
      );
      paintText(
        c,
        _mark(p.v),
        p.o.dx,
        p.o.dy - 30,
        size: 30,
        weight: FontWeight.w800,
        color: const Color(0xFF0F172A),
      );
    }
    for (var i = 0; i < o.labels.length && i < n; i++) {
      paintText(
        c,
        o.labels[i],
        px(i),
        bot + 50,
        size: 26,
        weight: FontWeight.w600,
        color: const Color(0xFF64748B),
      );
    }
    y = bot + 90;
  }
  if (o.stats.isNotEmpty) {
    final n = o.stats.length;
    const gap = 20.0, sh = 200.0;
    final sw = (inner - gap * (n - 1)) / n, sy = y + 20;
    const colors = [Color(0xFF0F766E), Color(0xFFD97706), Color(0xFF7C3AED)];
    for (var i = 0; i < n; i++) {
      final sx = r - sw - i * (sw + gap);
      c.drawRRect(
        RRect.fromLTRBR(sx, sy, sx + sw, sy + sh, const Radius.circular(36)),
        Paint()..color = const Color(0xFFF1F5F9),
      );
      paintText(
        c,
        o.stats[i].$1,
        sx + sw / 2,
        sy + 108,
        size: 76,
        weight: FontWeight.w900,
        color: colors[i.clamp(0, 2)],
        dir: TextDirection.ltr,
        maxWidth: sw - 10,
      );
      paintText(
        c,
        o.stats[i].$2,
        sx + sw / 2,
        sy + 160,
        size: 30,
        weight: FontWeight.w600,
        color: const Color(0xFF64748B),
        maxWidth: sw - 10,
      );
    }
    y = sy + sh;
  }
  final pic = rec.endRecording();
  final ch = math.min(1400.0, (y + pad).ceilToDouble());
  const areaTop = 290.0, areaBot = 1680.0;
  final cy = math.max(
    areaTop,
    (areaTop + (areaBot - areaTop - ch) / 2).roundToDouble(),
  );
  final card = RRect.fromLTRBR(
    70,
    cy,
    70 + cw,
    cy + ch,
    const Radius.circular(56),
  );
  ctx.drawRRect(
    card.shift(const Offset(0, 24)),
    Paint()
      ..color = Colors.black.withValues(alpha: .35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30),
  );
  ctx.drawRRect(card, Paint()..color = Colors.white);
  ctx.save();
  ctx.clipRRect(card);
  ctx.translate(70, cy);
  ctx.drawPicture(pic);
  ctx.restore();
  paintText(
    ctx,
    o.foot ?? 'تابع دراستك وأخبارك أولاً بأول',
    w / 2,
    1768,
    size: 36,
    color: Colors.white.withValues(alpha: .85),
    maxWidth: w - 120,
  );
  final d = date ?? DateTime.now();
  paintText(
    ctx,
    '${d.day} ${_storyMonths[d.month - 1]} ${d.year}',
    w / 2,
    1822,
    size: 28,
    weight: FontWeight.w500,
    color: Colors.white.withValues(alpha: .55),
  );
}

String _mark(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

/// The website's story sheet: a preview with share and save buttons.
Future<void> showStorySheet(BuildContext context, StoryOpts o) async {
  final png = await paintPng(1080, 1920, (c, s) => paintStory(c, o));
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'بطاقة ستوري',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 10),
            if (png == null)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Text('تعذر تجهيز الصورة'),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  png,
                  height: math.min(420, MediaQuery.of(ctx).size.height * .55),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: png == null
                        ? null
                        : () => sharePng(png, 'iraqi-student-story.png'),
                    icon: const AkIcon(Icons.share),
                    label: const Text('مشاركة'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: png == null
                        ? null
                        : () => sharePng(png, 'iraqi-student-story.png'),
                    icon: const AkIcon(Icons.download),
                    label: const Text('حفظ الصورة'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'بقياس الستوري، جاهزة للإنستغرام والواتساب',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    ),
  );
}
