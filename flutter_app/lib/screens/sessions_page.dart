import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/study_log.dart';
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../data/models.dart';
import 'account_pages.dart';
import '../widgets/gold_seal.dart';

// جلساتي: every study session from every timer, kept in the student's
// account (study_log.dart). Today, the week and the timer used most on top,
// then the sessions by day.

const _days = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];
const _months = [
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

String _mins(int m) {
  if (m < 60) return '${arabicDigits(m)} دقيقة';
  final h = m ~/ 60, r = m % 60;
  final hs = h == 1
      ? 'ساعة'
      : h == 2
      ? 'ساعتين'
      : '${arabicDigits(h)} ساعات';
  return r == 0 ? hs : '$hs و${arabicDigits(r)} د';
}

String _clock(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final mm = t.minute.toString().padLeft(2, '0');
  return '$h:$mm ${t.hour < 12 ? 'ص' : 'م'}';
}

DateTime _day(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  return DateTime(t.year, t.month, t.day);
}

class SessionsPage extends StatefulWidget {
  /// Test data instead of the account.
  final List<StudyLine>? sample;
  final DateTime? today;
  const SessionsPage({super.key, this.sample, this.today});

  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  List<StudyLine> _all = [];
  bool _loading = true, _failed = false;

  bool get _signedIn => widget.sample != null || Auth.instance.signedIn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.sample != null) {
      setState(() {
        _all = [...widget.sample!]..sort((a, b) => b.end.compareTo(a.end));
        _loading = false;
      });
      return;
    }
    if (!Auth.instance.signedIn) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final l = await StudyLog.instance.mine();
      if (mounted) setState(() => _all = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('جلساتي')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: !_signedIn
            ? _signIn(context)
            : _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.green),
              )
            : RefreshIndicator(
                color: AppColors.green,
                onRefresh: _load,
                child: ListView(
                  key: const Key('sessions-list'),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    _summary(),
                    if (!_failed && _all.isNotEmpty) _week(),
                    if (_failed)
                      _empty(
                        'ما كدرنا نجيب جلساتك، اسحب للأسفل وجرّب مرة ثانية',
                      )
                    else if (_all.isEmpty)
                      _empty(
                        'بعد ما عندك جلسات. شغّل أي مؤقت وادرس، وكل جلسة تخلصها تنحفظ هنا.',
                      )
                    else
                      ..._byDay(),
                  ],
                ),
              ),
      ),
    ),
  );

  Widget _signIn(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline, size: 48, color: AppColors.muted),
          const SizedBox(height: 10),
          const Text(
            'سجّل دخولك حتى تنحفظ جلساتك بحسابك',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const LoginPage())),
            child: const Text('سجّل دخول'),
          ),
        ],
      ),
    ),
  );

  Widget _empty(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
    child: Column(
      children: [
        AkIcon.art(AkArt.timer, size: 56),
        const SizedBox(height: 12),
        Text(
          t,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.5),
        ),
      ],
    ),
  );

  /// The last 7 days as bars, and this week against the one before.
  Widget _week() {
    final today = widget.today ?? DateTime.now();
    final d0 = DateTime(today.year, today.month, today.day);
    final days = [
      for (var i = 6; i >= 0; i--) DateTime(d0.year, d0.month, d0.day - i),
    ];
    final mins = <DateTime, int>{};
    for (final l in _all) {
      final d = _day(l.end);
      mins[d] = (mins[d] ?? 0) + l.minutes;
    }
    final now = days.fold(0, (a, d) => a + (mins[d] ?? 0));
    final before = [
      for (var i = 13; i >= 7; i--) DateTime(d0.year, d0.month, d0.day - i),
    ].fold(0, (a, d) => a + (mins[d] ?? 0));
    final top = days.map((d) => mins[d] ?? 0).fold(1, math.max);
    // this week by subject, most first
    final bySub = <String, int>{};
    for (final l in _all) {
      if (l.sub.isEmpty || _day(l.end).isBefore(days.first)) continue;
      bySub[l.sub] = (bySub[l.sub] ?? 0) + l.minutes;
    }
    final subs = bySub.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final subTop = subs.isEmpty ? 1 : subs.first.value;
    const short = {
      6: 'سبت',
      7: 'أحد',
      1: 'اثنين',
      2: 'ثلاثاء',
      3: 'أربعاء',
      4: 'خميس',
      5: 'جمعة',
    };
    final String cmp;
    if (before == 0) {
      cmp = now > 0 ? 'أول أسبوع إلك، كمّل هيج' : '';
    } else {
      final pct = ((now - before) * 100 / before).round();
      cmp = pct > 0
          ? '▲ أكثر من الأسبوع اللي فات بـ $pct٪'
          : pct < 0
          ? '▼ أقل من الأسبوع اللي فات بـ ${-pct}٪'
          : 'نفس الأسبوع اللي فات';
    }
    return Container(
      key: const Key('sessions-week-chart'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'تقرير الأسبوع',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AppColors.green,
            ),
          ),
          if (cmp.isNotEmpty)
            Text(
              cmp,
              key: const Key('sessions-week-cmp'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: cmp.startsWith('▼') ? AppColors.red : AppColors.muted,
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in days)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FittedBox(
                          child: Text(
                            (mins[d] ?? 0) == 0 ? '' : _hm(mins[d]!),
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          height: 4 + 86 * (mins[d] ?? 0) / top,
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: d == d0 ? AppColors.copper : AppColors.green,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          child: Text(
                            d == d0 ? 'اليوم' : short[d.weekday]!,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: d == d0
                                  ? FontWeight.w900
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (subs.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'حسب المادة',
              key: Key('sessions-by-subject'),
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            for (final e in subs.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 86,
                      child: Text(
                        e.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: e.value / subTop,
                          minHeight: 8,
                          backgroundColor: AppColors.chip,
                          color: AppColors.green,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_hm(e.value), style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// 95 -> "1:35", 40 -> "40د"
  static String _hm(int m) =>
      m < 60 ? '$mد' : '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';

  Widget _summary() {
    final today = widget.today ?? DateTime.now();
    final d0 = DateTime(today.year, today.month, today.day);
    final w0 = d0.subtract(const Duration(days: 6));
    var dm = 0, dn = 0, wm = 0;
    final byKind = <String, int>{};
    for (final l in _all) {
      final d = _day(l.end);
      if (d == d0) {
        dm += l.minutes;
        dn++;
      }
      if (!d.isBefore(w0)) {
        wm += l.minutes;
        byKind[l.kind] = (byKind[l.kind] ?? 0) + l.minutes;
      }
    }
    final top = byKind.entries.isEmpty
        ? null
        : (byKind.entries.toList()..sort((a, b) => b.value - a.value)).first;
    Widget tile(String label, String value, {Key? key}) => Expanded(
      child: Container(
        key: key,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            FullText(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.green, AppColors.greenDark],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              tile('اليوم', _mins(dm), key: const Key('sessions-today')),
              const SizedBox(width: 8),
              tile('جلسات اليوم', arabicDigits(dn)),
              const SizedBox(width: 8),
              tile('آخر 7 أيام', _mins(wm), key: const Key('sessions-week')),
            ],
          ),
          if (top != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                AkIcon.art(studyKinds[top.key]?.$2 ?? AkArt.timer, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'أكثر مؤقت هذا الأسبوع: ${studyKinds[top.key]?.$1 ?? 'جلسة دراسة'}',
                    key: const Key('sessions-top'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _byDay() {
    final today = widget.today ?? DateTime.now();
    final d0 = DateTime(today.year, today.month, today.day);
    final out = <Widget>[];
    DateTime? cur;
    var dayMins = 0;
    var head = -1;
    for (final l in _all) {
      final d = _day(l.end);
      if (d != cur) {
        if (head >= 0) out[head] = _dayHead(cur!, d0, dayMins);
        cur = d;
        dayMins = 0;
        head = out.length;
        out.add(const SizedBox.shrink());
      }
      dayMins += l.minutes;
      out.add(_row(l));
    }
    if (head >= 0) out[head] = _dayHead(cur!, d0, dayMins);
    return out;
  }

  Widget _dayHead(DateTime d, DateTime d0, int mins) {
    final diff = d0.difference(d).inDays;
    final name = diff == 0
        ? 'اليوم'
        : diff == 1
        ? 'البارحة'
        : '${_days[d.weekday - 1]} ${arabicDigits(d.day)} ${_months[d.month - 1]}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            _mins(mins),
            style: const TextStyle(
              color: AppColors.green,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(StudyLine l) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(13),
          ),
          alignment: Alignment.center,
          child: AkIcon.art(l.art, size: 28),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.sub.isEmpty ? l.name : '${l.name} · ${l.sub}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                '${_clock(l.start)} ← ${_clock(l.end)}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              _mins(l.minutes),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.green,
              ),
            ),
            if (l.points > 0)
              GoldPoints(
                child: Text(
                  '+${arabicDigits(l.points)} نقطة',
                  style: const TextStyle(fontSize: 12, color: AppColors.copper),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
