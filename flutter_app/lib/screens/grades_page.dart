import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/grades.dart';
import '../widgets/common.dart';
import '../widgets/share_card.dart';

/// تطور درجاتي: marks for each subject through the year, a chart, the
/// strongest and weakest subject, and a story picture.
class GradesPage extends StatefulWidget {
  const GradesPage({super.key});
  @override
  State<GradesPage> createState() => _GradesPageState();
}

class _GradesPageState extends State<GradesPage> {
  GradeBook? g;
  String? subj;
  bool adding = false;
  final addCtl = TextEditingController();
  final inputs = [for (final _ in gradePeriods) TextEditingController()];
  int? tip;

  @override
  void initState() {
    super.initState();
    Grades.instance.load().then((b) {
      if (!mounted) return;
      setState(() {
        g = b;
        _pick(
          b.subjects.where((s) => b.last(s) != null).firstOrNull ??
              b.subjects.firstOrNull,
        );
      });
    });
  }

  @override
  void dispose() {
    addCtl.dispose();
    for (final c in inputs) {
      c.dispose();
    }
    super.dispose();
  }

  void _pick(String? s) {
    subj = s;
    tip = null;
    final series = s == null ? null : g!.series(s);
    for (var i = 0; i < inputs.length; i++) {
      final v = series?[i];
      inputs[i].text = v == null ? '' : fmtMark(v);
    }
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  void _set(int i, String raw) {
    final s = subj;
    if (s == null) return;
    g!.set(s, i, raw);
    Grades.instance.save(g!);
    setState(() {});
  }

  void _add() {
    final err = g!.add(addCtl.text);
    if (err != null) {
      _toast(err);
      return;
    }
    Grades.instance.save(g!);
    setState(() {
      adding = false;
      _pick(g!.subjects.last);
      addCtl.clear();
    });
  }

  Future<void> _remove() async {
    final s = subj;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تحذف المادة؟'),
        content: Text('تنحذف مادة $s وكل درجاتها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    g!.remove(s);
    Grades.instance.save(g!);
    setState(() => _pick(g!.subjects.firstOrNull));
  }

  void _story() {
    final s = subj;
    if (s == null) return;
    final series = g!.series(s);
    final pts = series.whereType<num>().toList();
    if (pts.isEmpty) {
      _toast('سجّل درجاتك أول');
      return;
    }
    final last = pts.last;
    final avg = (pts.reduce((a, b) => a + b) / pts.length * 10).round() / 10;
    final d = pts.length > 1
        ? ((last - pts[pts.length - 2]) * 10).round() / 10
        : 0;
    showStorySheet(
      context,
      StoryOpts(
        badge: 'تطور درجاتي',
        badgeColor: const Color(0xFF16A34A),
        title: 'درجاتي في $s',
        series: series,
        labels: [for (final p in gradePeriods) p.$1],
        stats: [
          (fmtMark(last), 'آخر درجة'),
          (fmtMark(avg), 'المعدل'),
          ('${d > 0 ? '+' : ''}${fmtMark(d)}', 'التغيير'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.green,
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('تطور درجاتي', style: TextStyle(fontWeight: FontWeight.w800)),
          Text(
            'درجاتك محفوظة بحسابك',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    ),
    body: g == null
        ? const Center(child: CircularProgressIndicator())
        : _body(g!),
  );

  Widget _sec(String t, [String? small]) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
    child: Row(
      children: [
        Text(
          t,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.green,
            fontSize: 15,
          ),
        ),
        const Spacer(),
        if (small != null)
          Text(
            small,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
      ],
    ),
  );

  Widget _body(GradeBook g) {
    final lasts = [
      for (final s in g.subjects)
        if (g.last(s) != null) (s: s, v: g.last(s)!.v),
    ]..sort((a, b) => b.v.compareTo(a.v));
    final avg = lasts.isEmpty
        ? null
        : (lasts.fold<num>(0, (a, x) => a + x.v) / lasts.length * 10).round() /
              10;
    final best = lasts.firstOrNull;
    final weak = lasts.length > 1 ? lasts.last : null;
    final s = subj;
    final series = s == null ? null : g.series(s);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
      children: [
        Row(
          children: [
            _tile(
              Icons.speed,
              'المعدل',
              avg == null ? '-' : fmtMark(avg),
              '${lasts.length} مادة مسجّلة',
              AppColors.green,
            ),
            const SizedBox(width: 8),
            _tile(
              Icons.emoji_events_outlined,
              'الأقوى',
              best == null ? '-' : fmtMark(best.v),
              best?.s ?? 'ماكو بعد',
              const Color(0xFF16A34A),
            ),
            const SizedBox(width: 8),
            _tile(
              Icons.warning_amber,
              'تحتاج اهتمام',
              weak == null ? '-' : fmtMark(weak.v),
              weak?.s ?? 'ماكو بعد',
              const Color(0xFFDC2626),
            ),
          ],
        ),
        _sec('المواد', '${g.subjects.length} مادة'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final x in g.subjects)
              ChoiceChip(
                label: Text(x),
                selected: x == s,
                onSelected: (_) => setState(() => _pick(x)),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('مادة'),
              onPressed: () => setState(() => adding = !adding),
            ),
          ],
        ),
        if (adding)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: addCtl,
                    autofocus: true,
                    maxLength: 24,
                    onSubmitted: (_) => _add(),
                    decoration: const InputDecoration(
                      hintText: 'اسم المادة، مثلاً الحاسوب',
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _add, child: const Text('إضافة')),
              ],
            ),
          ),
        if (s == null || series == null)
          const EmptyState(
            icon: Icons.menu_book_outlined,
            text: 'ضيف مادة حتى تبدي تسجّل درجاتك',
          )
        else ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$s خلال السنة',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                _trend(series),
                const SizedBox(height: 8),
                AspectRatio(
                  aspectRatio: 340 / 192,
                  child: LayoutBuilder(
                    builder: (c, box) => GestureDetector(
                      onTapUp: (d) {
                        final k = box.maxWidth / 340;
                        int? hit;
                        for (var i = 0; i < series.length; i++) {
                          final v = series[i];
                          if (v == null) continue;
                          final o = gradeChartPoint(i, v) * k;
                          if ((o - d.localPosition).distance < 18 * k) hit = i;
                        }
                        setState(() => tip = hit);
                      },
                      child: CustomPaint(
                        size: Size(box.maxWidth, box.maxHeight),
                        painter: GradeChart(series, tip),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _sec('درجات $s', 'من 100'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 3.6,
            children: [
              for (var i = 0; i < gradePeriods.length; i++)
                Focus(
                  // when the student leaves the box it shows the mark kept
                  onFocusChange: (on) {
                    final v = series[i];
                    if (!on && v != null) inputs[i].text = fmtMark(v);
                  },
                  child: TextField(
                    controller: inputs[i],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) => _set(i, v),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                    decoration: InputDecoration(
                      labelText: gradePeriods[i].$2,
                      hintText: '-',
                      isDense: true,
                      filled: true,
                      fillColor: (series[i] ?? 100) < 50
                          ? const Color(0xFFFDECEC)
                          : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _story,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('شارك تطوري كصورة'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'حذف المادة',
                onPressed: _remove,
                color: AppColors.red,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
        _sec('آخر درجة بكل مادة'),
        if (lasts.isEmpty)
          const Text(
            'لحد هسه ما مسجّل ولا درجة',
            style: TextStyle(color: AppColors.muted),
          )
        else ...[
          for (final x in lasts)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _pick(x.s)),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                decoration: BoxDecoration(
                  color: x.s == s ? AppColors.greenLight : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(
                        x.s,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: math.max(2, x.v) / 100,
                          minHeight: 10,
                          backgroundColor: AppColors.chip,
                          color: x.v < 50 ? AppColors.red : AppColors.green,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        fmtMark(x.v),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (lasts.any((x) => x.v < 50))
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${lasts.where((x) => x.v < 50).map((x) => x.s).join('، ')} تحت درجة النجاح (50)، تحتاج اهتمام أكثر',
                style: const TextStyle(color: AppColors.red, fontSize: 13),
              ),
            ),
        ],
      ],
    );
  }

  Widget _trend(List<num?> series) {
    final pts = [
      for (var i = 0; i < series.length; i++)
        if (series[i] != null) (v: series[i]!, i: i),
    ];
    if (pts.length < 2) {
      return Text(
        pts.isNotEmpty
            ? 'سجّل درجة ثانية حتى يطلع اتجاهك'
            : 'سجّل درجاتك تحت حتى يطلع الرسم',
        style: const TextStyle(color: AppColors.muted, fontSize: 13),
      );
    }
    final a = pts[pts.length - 2], b = pts.last;
    final d = ((b.v - a.v) * 10).round() / 10;
    final period = gradePeriods[a.i].$2;
    final color = d > 0
        ? const Color(0xFF16A34A)
        : d < 0
        ? AppColors.red
        : AppColors.muted;
    return Row(
      children: [
        Icon(
          d > 0
              ? Icons.trending_up
              : d < 0
              ? Icons.trending_down
              : Icons.remove,
          color: color,
          size: 18,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            d == 0
                ? 'نفس درجة $period'
                : '${d > 0 ? 'ارتفعت' : 'نزلت'} ${d > 0 ? '+' : ''}${fmtMark(d)} عن $period',
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _tile(IconData ic, String label, String big, String small, Color c) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: cardDecoration(radius: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(ic, size: 14, color: c),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c, fontSize: 11),
                    ),
                  ),
                ],
              ),
              Text(
                big,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: c,
                ),
              ),
              Text(
                small,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      );
}

/// Where a mark sits on the website's 340×192 chart (time flows right to left).
Offset gradeChartPoint(int i, num v) {
  const top = 18.0, bot = 160.0, xR = 300.0, xL = 22.0;
  return Offset(
    xR - i * (xR - xL) / (gradePeriods.length - 1),
    bot - v / 100 * (bot - top),
  );
}

class GradeChart extends CustomPainter {
  final List<num?> series;
  final int? tip;
  GradeChart(this.series, this.tip);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 340);
    const bot = 160.0, xR = 300.0, xL = 22.0;
    double y(num v) => gradeChartPoint(0, v).dy;
    for (final v in [0, 50, 100]) {
      final p = Paint()
        ..strokeWidth = 1
        ..color = v == 50 ? const Color(0x99DC2626) : AppColors.border;
      if (v == 50) {
        for (var x = xL - 8; x < xR + 8; x += 8) {
          c.drawLine(Offset(x, y(v)), Offset(x + 4, y(v)), p);
        }
      } else {
        c.drawLine(Offset(xL - 8, y(v)), Offset(xR + 8, y(v)), p);
      }
      paintText(
        c,
        '$v',
        338,
        y(v) + 3,
        size: 9,
        weight: FontWeight.w500,
        color: AppColors.muted,
        align: TextAlign.right,
      );
    }
    paintText(
      c,
      'نجاح',
      xL - 8,
      y(50) - 4,
      size: 9,
      color: const Color(0xFFDC2626),
      align: TextAlign.left,
    );
    for (var i = 0; i < gradePeriods.length; i++) {
      paintText(
        c,
        gradePeriods[i].$1,
        gradeChartPoint(i, 0).dx,
        182,
        size: 9,
        weight: FontWeight.w500,
        color: AppColors.muted,
      );
    }
    final pts = [
      for (var i = 0; i < series.length; i++)
        if (series[i] != null)
          (v: series[i]!, i: i, o: gradeChartPoint(i, series[i]!)),
    ];
    if (pts.isEmpty) return;
    if (pts.length > 1) {
      final line = Path()..moveTo(pts.first.o.dx, pts.first.o.dy);
      for (final p in pts.skip(1)) {
        line.lineTo(p.o.dx, p.o.dy);
      }
      c.drawPath(
        Path.from(line)
          ..lineTo(pts.last.o.dx, bot)
          ..lineTo(pts.first.o.dx, bot)
          ..close(),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.green.withValues(alpha: .22),
              AppColors.green.withValues(alpha: 0),
            ],
          ).createShader(const Rect.fromLTRB(xL, 18, xR, bot)),
      );
      c.drawPath(
        line,
        Paint()
          ..color = AppColors.green
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final p in pts) {
      c.drawCircle(p.o, 5, Paint()..color = Colors.white);
      c.drawCircle(
        p.o,
        3.6,
        Paint()..color = p.v < 50 ? const Color(0xFFDC2626) : AppColors.green,
      );
    }
    final last = pts.last;
    paintText(
      c,
      fmtMark(last.v),
      last.o.dx,
      last.o.dy - 11,
      size: 11,
      weight: FontWeight.w800,
      color: AppColors.text,
    );
    final t = tip == null ? null : pts.where((p) => p.i == tip).firstOrNull;
    if (t != null) {
      final label = '${gradePeriods[t.i].$2}: ${fmtMark(t.v)}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 10,
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      final w = tp.width + 12, h = tp.height + 6;
      final left = (t.o.dx - w / 2).clamp(0.0, 340 - w);
      final top = math.max(0.0, t.o.dy - h - 10);
      c.drawRRect(
        RRect.fromLTRBR(left, top, left + w, top + h, const Radius.circular(6)),
        Paint()..color = AppColors.text,
      );
      tp.paint(c, Offset(left + 6, top + 3));
    }
  }

  @override
  bool shouldRepaint(GradeChart o) => true;
}
