import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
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

  static const _gold = Color(0xFFE9C987);
  static const _ok = Color(0xFF16A34A);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: g == null
        ? const Center(child: CircularProgressIndicator(color: AppColors.green))
        : _body(g!),
  );

  Widget _sec(String t, [String? small]) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(
            color: AppColors.copper,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: AppColors.text,
              fontSize: 15,
            ),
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
      padding: EdgeInsets.zero,
      children: [
        _top(avg, lasts.length, best, weak),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sec('المواد', '${g.subjects.length} مادة'),
                  SizedBox(
                    height: 112,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      children: [
                        for (final x in g.subjects) _subjectCard(g, x, x == s),
                        _addCard(),
                      ],
                    ),
                  ),
                  if (adding) _addBox(),
                  if (s == null || series == null)
                    const EmptyState(
                      icon: Icons.menu_book_outlined,
                      text: 'ضيف مادة حتى تبدي تسجّل درجاتك',
                    )
                  else ...[
                    const SizedBox(height: 16),
                    _chartCard(s, series),
                    _sec('درجات $s', 'من 100'),
                    _marks(series),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _story,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.green,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              color: _gold,
                            ),
                            label: const Text('شارك تطوري كصورة'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'حذف المادة',
                          child: Material(
                            color: AppColors.alertBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _remove,
                              child: const SizedBox(
                                width: 50,
                                height: 50,
                                child: AkIcon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.red,
                                ),
                              ),
                            ),
                          ),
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
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          for (var r = 0; r < lasts.length; r++)
                            _rankRow(
                              r,
                              lasts[r].s,
                              lasts[r].v,
                              lasts[r].s == s,
                            ),
                        ],
                      ),
                    ),
                    if (lasts.any((x) => x.v < 50))
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDECEC),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: AppColors.red,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${lasts.where((x) => x.v < 50).map((x) => x.s).join('، ')} تحت درجة النجاح (50)، تحتاج اهتمام أكثر',
                                style: const TextStyle(
                                  color: AppColors.red,
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // Dark top: the average on a gold gauge, the strongest and the weakest.
  Widget _top(
    num? avg,
    int count,
    ({String s, num v})? best,
    ({String s, num v})? weak,
  ) {
    final canPop = Navigator.of(context).canPop();
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
              child: Column(
                children: [
                  Row(
                    children: [
                      if (canPop) ...[
                        Material(
                          color: Colors.white.withValues(alpha: .12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: IconButton(
                            tooltip: 'رجوع',
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.cloud_done_rounded,
                                  color: _gold,
                                  size: 13,
                                ),
                                SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'درجاتك محفوظة بحسابك',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _gold,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'تطور درجاتي',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      SizedBox(
                        width: 136,
                        height: 92,
                        child: CustomPaint(
                          painter: _Gauge(avg == null ? 0 : avg / 100),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  avg == null ? '-' : fmtMark(avg),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    height: 1.05,
                                  ),
                                ),
                                const Text(
                                  'المعدل',
                                  style: TextStyle(
                                    color: _gold,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            _peak(
                              Icons.emoji_events_rounded,
                              'الأقوى',
                              best,
                              _gold,
                            ),
                            const SizedBox(height: 8),
                            _peak(
                              Icons.trending_down_rounded,
                              'تحتاج اهتمام',
                              weak,
                              const Color(0xFFF2A08F),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '$count مادة مسجّلة',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .65),
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _peak(IconData ic, String label, ({String s, num v})? x, Color c) =>
      GestureDetector(
        onTap: x == null ? null : () => setState(() => _pick(x.s)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: .1)),
          ),
          child: Row(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: AkIcon(ic, color: c, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FullText(
                      label,
                      style: TextStyle(
                        color: c,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    FullText(
                      x?.s ?? 'ماكو بعد',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                x == null ? '-' : fmtMark(x.v),
                style: TextStyle(
                  color: c,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      );

  Widget _subjectCard(GradeBook g, String x, bool on) {
    final l = g.last(x);
    final low = l != null && l.v < 50;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: GestureDetector(
        onTap: () => setState(() => _pick(x)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 92,
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
          decoration: BoxDecoration(
            gradient: on
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.green, AppColors.greenDark],
                  )
                : null,
            color: on ? null : AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: on ? Colors.transparent : AppColors.border,
            ),
            boxShadow: on
                ? const [
                    BoxShadow(
                      color: Color(0x331C5B3A),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              SizedBox(
                width: 50,
                height: 50,
                child: CustomPaint(
                  painter: _MiniRing(
                    l == null ? 0 : l.v / 100,
                    low ? AppColors.red : (on ? _gold : AppColors.green),
                    on ? Colors.white.withValues(alpha: .15) : AppColors.chip,
                  ),
                  child: Center(
                    child: Text(
                      l == null ? '-' : fmtMark(l.v),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        color: on
                            ? Colors.white
                            : low
                            ? AppColors.red
                            : AppColors.text,
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              FullText(
                x,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: on ? Colors.white : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addCard() => GestureDetector(
    onTap: () => setState(() => adding = !adding),
    child: Container(
      width: 80,
      decoration: BoxDecoration(
        color: AppColors.copperLight.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.copper.withValues(alpha: .35)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AkIcon(
            adding ? Icons.close_rounded : Icons.add_rounded,
            color: AppColors.copper,
            size: 28,
          ),
          const SizedBox(height: 4),
          const Text(
            'مادة',
            style: TextStyle(
              color: AppColors.copper,
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _addBox() => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.copper.withValues(alpha: .4)),
    ),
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
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              prefixIcon: Icon(Icons.menu_book_rounded),
            ),
          ),
        ),
        FilledButton(
          onPressed: _add,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.copper,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          child: const Text('إضافة'),
        ),
      ],
    ),
  );

  Widget _chartCard(String s, List<num?> series) => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0A2A2622),
          blurRadius: 14,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.greenLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.show_chart_rounded,
                color: AppColors.green,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$s خلال السنة',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
  );

  // The year as a path of seven stops, each with its mark box.
  Widget _marks(List<num?> series) => Container(
    padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        for (var i = 0; i < gradePeriods.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 40,
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          width: 2,
                          color: i == 0 ? Colors.transparent : AppColors.border,
                        ),
                      ),
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: series[i] == null
                              ? AppColors.chip
                              : series[i]! < 50
                              ? const Color(0xFFFDECEC)
                              : AppColors.greenLight,
                          border: Border.all(
                            color: series[i] == null
                                ? AppColors.border
                                : series[i]! < 50
                                ? AppColors.red
                                : AppColors.green,
                            width: 1.5,
                          ),
                        ),
                        child: FullText(
                          gradePeriods[i].$1,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: series[i] == null
                                ? AppColors.muted
                                : series[i]! < 50
                                ? AppColors.red
                                : AppColors.green,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          width: 2,
                          color: i == gradePeriods.length - 1
                              ? Colors.transparent
                              : AppColors.border,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          gradePeriods[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (series[i] ?? 0) / 100,
                            minHeight: 6,
                            backgroundColor: AppColors.chip,
                            color: (series[i] ?? 100) < 50
                                ? AppColors.red
                                : AppColors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 72,
                  child: Center(
                    child: Focus(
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
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: (series[i] ?? 100) < 50
                              ? AppColors.red
                              : AppColors.text,
                        ),
                        decoration: InputDecoration(
                          hintText: '-',
                          isDense: true,
                          filled: true,
                          fillColor: (series[i] ?? 100) < 50
                              ? const Color(0xFFFDECEC)
                              : AppColors.bg,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.border,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.border,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.green,
                              width: 1.6,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _rankRow(int r, String x, num v, bool on) {
    final medal = switch (r) {
      0 => _gold,
      1 => const Color(0xFFC9CED6),
      2 => const Color(0xFFD9A27A),
      _ => null,
    };
    return Material(
      color: on
          ? AppColors.greenLight.withValues(alpha: .7)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _pick(x)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: medal ?? AppColors.chip,
                ),
                child: Text(
                  '${r + 1}',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    color: medal == null
                        ? AppColors.muted
                        : AppColors.greenDark,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 80,
                child: FullText(
                  x,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: AppColors.chip,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: math.max(2, v) / 100,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        gradient: LinearGradient(
                          colors: v < 50
                              ? [const Color(0xFFF08A5D), AppColors.red]
                              : [const Color(0xFF2E8A5A), AppColors.green],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  fmtMark(v),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: v < 50 ? AppColors.red : AppColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
        ? _ok
        : d < 0
        ? AppColors.red
        : AppColors.muted;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // the arrow must not flip right-to-left: up has to look up
            Directionality(
              textDirection: TextDirection.ltr,
              child: Icon(
                d > 0
                    ? Icons.trending_up_rounded
                    : d < 0
                    ? Icons.trending_down_rounded
                    : Icons.remove_rounded,
                color: color,
                size: 18,
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                d == 0
                    ? 'نفس درجة $period'
                    : '${d > 0 ? 'ارتفعت' : 'نزلت'} ${d > 0 ? '+' : ''}${fmtMark(d)} عن $period',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The average as a gold half circle.
class _Gauge extends CustomPainter {
  _Gauge(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size s) {
    final r = math.min(s.width / 2, s.height) - 8;
    final c = Offset(s.width / 2, s.height - 4);
    final rect = Rect.fromCircle(center: c, radius: r);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: .12);
    canvas.drawArc(rect, math.pi, math.pi, false, base);
    if (v > 0) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * v.clamp(0, 1),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 11
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            colors: [Color(0xFFB4622D), Color(0xFFE9C987)],
          ).createShader(rect),
      );
    }
    // the pass mark (50) as a small tick
    final t = Paint()
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: .5);
    canvas.drawLine(Offset(c.dx, c.dy - r - 9), Offset(c.dx, c.dy - r + 9), t);
  }

  @override
  bool shouldRepaint(_Gauge old) => old.v != v;
}

/// A subject's last mark as a small ring.
class _MiniRing extends CustomPainter {
  _MiniRing(this.v, this.color, this.track);
  final double v;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2 - 3;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = track,
    );
    if (v <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * v.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_MiniRing old) =>
      old.v != v || old.color != color || old.track != track;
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
