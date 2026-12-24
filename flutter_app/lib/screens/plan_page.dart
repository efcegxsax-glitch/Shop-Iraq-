import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'premai_page.dart';
import 'tutor_page.dart';

// خطة الأسبوع, the website's js/plan.js: the tutor writes a 7-day study plan
// from the student's own report, through the tutor Worker (mode "plan").
// Kept on the phone (isp_plan_<uid>) with what has been ticked off, in the
// website's shape: {at, summary, hours, days:[{date, d, tasks:[{s, t, m}]}],
// done:{"i_j": 1}}.

const _names = [
  'الأحد',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
];

/// The next 7 days as the Worker wants them: {date, name}.
List<Map<String, String>> planDays(DateTime from) => [
  for (var i = 0; i < 7; i++)
    () {
      final d = DateTime(from.year, from.month, from.day + i, 12);
      return {'date': dayKey(d), 'name': _names[d.weekday % 7]};
    }(),
];

/// The Worker's answer, cleaned the way the website saves it. Null if bad.
Map<String, dynamic>? planFromReply(Object? r, int hours, int at) {
  if (r is! Map || r['days'] is! List) return null;
  return {
    'at': at,
    'summary': '${r['summary'] ?? ''}',
    'hours': hours,
    'days': [
      for (final d in r['days'] as List)
        if (d is Map)
          {
            'date': '${d['date']}',
            'd': '${d['d']}',
            'tasks': d['tasks'] is List ? d['tasks'] : [],
          },
    ],
    'done': <String, dynamic>{},
  };
}

/// Tasks of days that are over and not ticked off.
int planMissed(Map p, String today) {
  var n = 0;
  final days = p['days'] as List;
  final done = p['done'] is Map ? p['done'] as Map : const {};
  for (var i = 0; i < days.length; i++) {
    final d = days[i] as Map;
    if ('${d['date']}'.compareTo(today) < 0) {
      final tasks = d['tasks'] as List;
      for (var j = 0; j < tasks.length; j++) {
        if (done['${i}_$j'] == null) n++;
      }
    }
  }
  return n;
}

class PlanPage extends StatefulWidget {
  final Map<String, dynamic>? sample;
  const PlanPage({super.key, this.sample});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  Map<String, dynamic>? plan;
  bool ready = false, busy = false;
  int hours = 2;
  final note = TextEditingController();
  String err = '';

  String get _key => 'isp_plan_${Auth.instance.uid ?? 'guest'}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.sample != null) {
      plan = widget.sample;
    } else {
      final p = await SharedPreferences.getInstance();
      try {
        final v = jsonDecode(p.getString(_key) ?? 'null');
        if (v is Map && v['days'] is List) plan = Map<String, dynamic>.from(v);
      } catch (_) {}
      if (plan != null && plan!['hours'] is num) {
        hours = (plan!['hours'] as num).toInt().clamp(1, 6);
      }
    }
    if (mounted) setState(() => ready = true);
  }

  Future<void> _save() async {
    if (widget.sample != null || plan == null) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(plan));
  }

  Future<void> _make() async {
    if (busy) return;
    if (!Auth.instance.signedIn) {
      setState(() => err = 'سجّل دخولك حتى يسويلك المعلم خطة');
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final url = await Auth.instance.tutorUrl();
      if (url.isEmpty) throw 'off';
      final token = await Auth.instance.token();
      if (token == null) throw 'auth';
      final r = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'mode': 'plan',
          'days': planDays(DateTime.now()),
          'hours': hours,
          'note': note.text.trim().length > 200
              ? note.text.trim().substring(0, 200)
              : note.text.trim(),
          'context': await tutorContext().catchError((_) => ''),
        }),
      );
      Object? data;
      try {
        data = jsonDecode(utf8.decode(r.bodyBytes));
      } catch (_) {}
      if (r.statusCode != 200) {
        throw '${data is Map ? data['error'] ?? '' : ''}';
      }
      final p = planFromReply(
        data,
        hours,
        DateTime.now().millisecondsSinceEpoch,
      );
      if (p == null) throw 'bad';
      plan = p;
      await _save();
    } catch (e) {
      err = e == 'busy'
          ? 'المعلم مشغول هسه، جرّب بعد شوية'
          : e == 'off'
          ? 'المعلم مو متاح هسه'
          : 'ما كدرت أسوي الخطة، تأكد من النت وجرّب مرة ثانية';
    }
    if (mounted) setState(() => busy = false);
  }

  void _tick(int i, int j, bool on) {
    final p = plan;
    if (p == null) return;
    final done = p['done'] is Map
        ? Map<String, dynamic>.from(p['done'])
        : <String, dynamic>{};
    if (on) {
      done['${i}_$j'] = 1;
    } else {
      done.remove('${i}_$j');
    }
    setState(() => p['done'] = done);
    _save();
  }

  // ----- UI -----

  static const _gold = Color(0xFFE9C987);
  static const _subjectColors = [
    AppColors.green,
    AppColors.copper,
    Color(0xFF1C8FC7),
    Color(0xFF7C5CD6),
    Color(0xFFD9488F),
    Color(0xFFB8913F),
  ];

  int? _sel;
  bool _showMake = false;

  Color _subColor(String s) {
    var h = 0;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return _subjectColors[h % _subjectColors.length];
  }

  String _short(String n) {
    final t = n.trim();
    return t.startsWith('ال') && t.length > 3 ? t.substring(2) : t;
  }

  String _mins(int m) {
    if (m <= 0) return '';
    if (m < 60) return '$m د';
    final h = m ~/ 60, r = m % 60;
    return r == 0 ? '$h س' : '$h س $r د';
  }

  int _m(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final today = dayKey(DateTime.now());
    final days = p == null ? const [] : p['days'] as List;
    final done = p != null && p['done'] is Map ? p['done'] as Map : const {};
    if (_sel == null || _sel! >= days.length) {
      final t = days.indexWhere((d) => '${(d as Map)['date']}' == today);
      _sel = t < 0 ? 0 : t;
    }
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !ready
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                _top(days, done, today),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: p == null
                            ? [_controls(open: true)]
                            : [
                                ..._planView(),
                                const SizedBox(height: 6),
                                _controls(open: _showMake),
                              ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // Dark top: back, title, and the seven days to pick from.
  Widget _top(List days, Map done, String today) {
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
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _Grid())),
          SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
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
                                      Icons.auto_awesome,
                                      color: _gold,
                                      size: 13,
                                    ),
                                    SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'يرتبها معلمك الذكي',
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
                                  'خطة الأسبوع',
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
                      if (days.isEmpty)
                        _intro()
                      else
                        Row(
                          children: [
                            for (var i = 0; i < days.length; i++)
                              Expanded(
                                child: _dayPill(i, days[i] as Map, done, today),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _intro() {
    Widget step(IconData ic, String t) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .12)),
        ),
        child: Column(
          children: [
            AkIcon(ic, color: _gold, size: 22),
            const SizedBox(height: 5),
            FullText(
              t,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .88),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        step(Icons.menu_book_rounded, 'يقرأ دراستك\nوامتحاناتك'),
        step(Icons.calendar_view_week_rounded, 'يوزع المواد\nعلى 7 أيام'),
        step(Icons.task_alt_rounded, 'تأشّر اللي\nتخلصه'),
      ],
    );
  }

  Widget _dayPill(int i, Map d, Map done, String today) {
    final date = '${d['date']}';
    final isToday = date == today;
    final on = _sel == i;
    final tasks = d['tasks'] as List;
    final got = [
      for (var j = 0; j < tasks.length; j++)
        if (done['${i}_$j'] != null) j,
    ].length;
    final all = tasks.isNotEmpty && got == tasks.length;
    final dayNum = date.length >= 10
        ? '${int.tryParse(date.substring(8)) ?? ''}'
        : '';
    return Semantics(
      key: ValueKey('plan_day_$i'),
      button: true,
      selected: on,
      label: '${d['d']}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _sel = i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
          decoration: BoxDecoration(
            color: on ? _gold : Colors.white.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isToday && !on
                  ? _gold.withValues(alpha: .7)
                  : Colors.transparent,
              width: 1.4,
            ),
          ),
          child: Column(
            children: [
              FullText(
                _short('${d['d']}'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: on
                      ? AppColors.greenDark
                      : Colors.white.withValues(alpha: .75),
                ),
              ),
              const SizedBox(height: 2),
              FullText(
                dayNum,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                  color: on ? AppColors.greenDark : Colors.white,
                ),
              ),
              const SizedBox(height: 5),
              SizedBox(
                height: 12,
                child: all
                    ? Icon(
                        Icons.check_circle_rounded,
                        size: 12,
                        color: on ? AppColors.green : _gold,
                      )
                    : tasks.isEmpty
                    ? Icon(
                        Icons.coffee_rounded,
                        size: 11,
                        color: on
                            ? AppColors.greenDark.withValues(alpha: .6)
                            : Colors.white.withValues(alpha: .45),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var j = 0; j < tasks.length && j < 4; j++)
                            Container(
                              width: 4,
                              height: 4,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: done['${i}_$j'] != null
                                    ? (on ? AppColors.green : _gold)
                                    : (on
                                          ? AppColors.greenDark.withValues(
                                              alpha: .3,
                                            )
                                          : Colors.white.withValues(
                                              alpha: .35,
                                            )),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // "Make a plan": hours, a note, and the button. Folds away under a plan.
  Widget _controls({required bool open}) {
    final hasPlan = plan != null;
    return Container(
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
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasPlan)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _showMake = !_showMake),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.copperLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.auto_awesome,
                          color: AppColors.copper,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'خطة جديدة',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14.5,
                              ),
                            ),
                            Text(
                              'غيّر ساعاتك وخلي المعلم يرتبها من جديد',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: AppColors.green,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (open)
            Padding(
              padding: EdgeInsets.fromLTRB(14, hasPlan ? 0 : 16, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!hasPlan) ...[
                    const Text(
                      'ما عندك خطة لسه',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'المعلم يقرأ دراستك وامتحاناتك القريبة ويكتبلك شنو تدرس كل يوم.',
                      style: TextStyle(color: AppColors.muted, height: 1.6),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 18,
                        color: AppColors.copper,
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'كم ساعة تكدر تدرس باليوم؟',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '$hours ${hours == 1
                            ? 'ساعة'
                            : hours == 2
                            ? 'ساعتين'
                            : 'ساعات'}',
                        style: const TextStyle(
                          color: AppColors.copper,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.chip,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        for (var h = 1; h <= 6; h++)
                          Expanded(
                            child: Semantics(
                              button: true,
                              selected: hours == h,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: busy
                                    ? null
                                    : () => setState(() => hours = h),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: hours == h
                                        ? const LinearGradient(
                                            colors: [
                                              AppColors.green,
                                              AppColors.greenDark,
                                            ],
                                          )
                                        : null,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '$h',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                      color: hours == h
                                          ? _gold
                                          : AppColors.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: note,
                    maxLength: 200,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintMaxLines: 2,
                      hintText: 'ملاحظة للمعلم (اختياري): مثلاً ضعيف بالفيزياء',
                      counterText: '',
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.chip,
                      prefixIcon: const AkIcon(
                        Icons.edit_note_rounded,
                        color: AppColors.muted,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: busy ? null : _make,
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.auto_awesome, color: _gold),
                    label: Text(
                      busy
                          ? 'المعلم يرتب خطتك...'
                          : plan != null
                          ? 'سوّي خطة جديدة'
                          : 'سوّي خطتي',
                    ),
                  ),
                  if (err.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.alertBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.red,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              err,
                              style: const TextStyle(color: AppColors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _planView() {
    final p = plan!;
    final today = dayKey(DateTime.now());
    final days = p['days'] as List;
    final done = p['done'] is Map ? p['done'] as Map : const {};
    var total = 0, got = 0, mins = 0;
    for (var i = 0; i < days.length; i++) {
      final tasks = (days[i] as Map)['tasks'] as List;
      for (var j = 0; j < tasks.length; j++) {
        total++;
        final t = tasks[j] is Map ? tasks[j] as Map : const {};
        mins += _m(t['m']);
        if (done['${i}_$j'] != null) got++;
      }
    }
    final old =
        days.isNotEmpty && '${(days.last as Map)['date']}'.compareTo(today) < 0;
    final pct = total == 0 ? 0 : (got / total * 100).round();
    final missed = planMissed(p, today);
    final summary = '${p['summary'] ?? ''}';
    return [
      // Progress: a gold ring and the tutor's words.
      Container(
        padding: const EdgeInsets.all(14),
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
        child: Row(
          children: [
            SizedBox(
              width: 86,
              height: 86,
              child: CustomPaint(
                painter: _Ring(total == 0 ? 0 : got / total),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$pct%',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                          color: AppColors.green,
                          height: 1.1,
                        ),
                      ),
                      const Text(
                        'منجز',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.format_quote_rounded,
                        color: AppColors.copper,
                        size: 16,
                      ),
                      SizedBox(width: 3),
                      Text(
                        'كلمة المعلم',
                        style: TextStyle(
                          color: AppColors.copper,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    summary.isEmpty ? 'خطتك' : summary,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      height: 1.5,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _tag(
                        Icons.task_alt_rounded,
                        '$got من $total مهمة',
                        AppColors.green,
                      ),
                      if (mins > 0)
                        _tag(
                          Icons.schedule_rounded,
                          _mins(mins),
                          AppColors.copper,
                        ),
                    ],
                  ),
                  if (pct == 100 && total > 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'ممتاز، خلصت الخطة 🎉',
                        style: TextStyle(
                          color: AppColors.green,
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (old)
        _note(
          Icons.event_busy_rounded,
          'هاي الخطة انتهت، سوّي خطة جديدة للأسبوع الجاي.',
        ),
      if (!old && missed > 0)
        _note(Icons.history_rounded, 'فاتتك $missed مهمة من الأيام اللي راحت'),
      if (widget.sample == null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.copper,
              side: const BorderSide(color: AppColors.copper),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final ok = await pmReplan(context);
                    if (!mounted) return;
                    setState(() => busy = false);
                    if (ok) _load();
                  },
            icon: const Icon(Icons.event_repeat),
            label: Text(
              'أعد ترتيب الخطة${missed > 0 ? ' (فاتتك $missed مهمة)' : ''}',
            ),
          ),
        ),
      const SizedBox(height: 16),
      if (days.isNotEmpty)
        _day(
          _sel!.clamp(0, days.length - 1),
          days[_sel!.clamp(0, days.length - 1)] as Map,
          today,
          done,
        ),
    ];
  }

  Widget _tag(IconData ic, String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(ic, size: 13, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _note(IconData ic, String t) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.copperLight,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        AkIcon(ic, color: AppColors.copper, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: const TextStyle(
              color: AppColors.copper,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );

  // The picked day: a header and its tasks on a timeline.
  Widget _day(int i, Map d, String today, Map done) {
    final date = '${d['date']}',
        isToday = date == today,
        past = date.compareTo(today) < 0;
    final tasks = d['tasks'] as List;
    var mins = 0, got = 0;
    for (var j = 0; j < tasks.length; j++) {
      final t = tasks[j] is Map ? tasks[j] as Map : const {};
      mins += _m(t['m']);
      if (done['${i}_$j'] != null) got++;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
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
                '${d['d']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
            ),
            if (isToday) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.green,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'اليوم',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
            if (past) ...[
              const SizedBox(width: 6),
              const Text(
                'راح',
                style: TextStyle(color: AppColors.muted, fontSize: 11.5),
              ),
            ],
            const Spacer(),
            Text(
              date,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
        if (tasks.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 16, top: 2),
            child: Text(
              '$got من ${tasks.length} · ${_mins(mins)}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              children: [
                Icon(Icons.coffee_rounded, color: AppColors.copper, size: 36),
                SizedBox(height: 6),
                Text(
                  'يوم راحة',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                SizedBox(height: 2),
                Text(
                  'ارتاح زين حتى ترجع أقوى باجر',
                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          )
        else
          for (var j = 0; j < tasks.length; j++)
            _task(
              i,
              j,
              tasks[j] is Map ? tasks[j] as Map : const {},
              done,
              last: j == tasks.length - 1,
              faded: past,
            ),
      ],
    );
  }

  Widget _task(
    int i,
    int j,
    Map t,
    Map done, {
    required bool last,
    required bool faded,
  }) {
    final on = done['${i}_$j'] != null;
    final sub = '${t['s'] ?? ''}';
    final c = _subColor(sub);
    final m = _m(t['m']);
    return Opacity(
      opacity: faded && !on ? .7 : 1,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 34,
              child: Column(
                children: [
                  Semantics(
                    checked: on,
                    label: sub,
                    child: Tooltip(
                      message: on ? 'شيل العلامة' : 'خلصتها',
                      child: InkResponse(
                        onTap: () => _tick(i, j, !on),
                        radius: 22,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 30,
                          height: 30,
                          margin: const EdgeInsets.only(top: 12),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: on
                                ? const LinearGradient(
                                    colors: [
                                      AppColors.green,
                                      AppColors.greenDark,
                                    ],
                                  )
                                : null,
                            color: on ? null : AppColors.card,
                            border: Border.all(
                              color: on ? _gold : AppColors.border,
                              width: 2,
                            ),
                          ),
                          child: on
                              ? const AkIcon(
                                  Icons.check_rounded,
                                  color: _gold,
                                  size: 18,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        color: on
                            ? AppColors.green.withValues(alpha: .5)
                            : AppColors.border,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: on ? const Color(0xFFF3F7F2) : AppColors.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: on
                        ? AppColors.green.withValues(alpha: .25)
                        : AppColors.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _tick(i, j, !on),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.withValues(alpha: .12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    sub.isEmpty ? 'مادة' : sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (m > 0)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const AkIcon(
                                      Icons.timer_outlined,
                                      size: 13,
                                      color: AppColors.muted,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '$m د',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${t['t'] ?? ''}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              height: 1.5,
                              color: on ? AppColors.muted : AppColors.text,
                              decoration: on
                                  ? TextDecoration.lineThrough
                                  : null,
                              decorationColor: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The gold progress ring.
class _Ring extends CustomPainter {
  _Ring(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size s) {
    final r = s.shortestSide / 2 - 6;
    final c = s.center(Offset.zero);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = AppColors.chip,
    );
    if (v <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -1.5708,
      6.2832 * v.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: [Color(0xFFE9C987), AppColors.copper, Color(0xFFE9C987)],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_Ring old) => old.v != v;
}

/// A faint calendar grid on the dark top.
class _Grid extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .04);
    for (var x = 0.0; x < s.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
    for (var y = 0.0; y < s.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_Grid old) => false;
}
