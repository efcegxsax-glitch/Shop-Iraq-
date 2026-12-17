import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.green,
      title: const Text(
        'خطة الأسبوع',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: !ready
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
            children: [_controls(), const SizedBox(height: 14), ..._planView()],
          ),
  );

  Widget _controls() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'كم ساعة تكدر تدرس باليوم؟',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var h = 1; h <= 6; h++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: ChoiceChip(
                    label: SizedBox(
                      width: double.infinity,
                      child: Text('$h', textAlign: TextAlign.center),
                    ),
                    selected: hours == h,
                    showCheckmark: false,
                    onSelected: busy ? null : (_) => setState(() => hours = h),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: note,
          maxLength: 200,
          decoration: InputDecoration(
            hintText: 'ملاحظة للمعلم (اختياري): مثلاً ضعيف بالفيزياء',
            counterText: '',
            isDense: true,
            filled: true,
            fillColor: AppColors.chip,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            padding: const EdgeInsets.symmetric(vertical: 12),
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
              : const Icon(Icons.auto_awesome),
          label: Text(
            busy
                ? 'المعلم يرتب خطتك...'
                : plan != null
                ? 'سوّي خطة جديدة'
                : 'سوّي خطتي',
          ),
        ),
        if (err.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(err, style: const TextStyle(color: AppColors.red)),
          ),
      ],
    ),
  );

  List<Widget> _planView() {
    final p = plan;
    if (p == null) {
      return const [
        SizedBox(height: 20),
        Icon(Icons.event_available, size: 56, color: AppColors.copper),
        Text(
          'ما عندك خطة لسه',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 6),
        Text(
          'المعلم يقرأ دراستك وامتحاناتك القريبة ويكتبلك شنو تدرس كل يوم.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.6),
        ),
      ];
    }
    final today = dayKey(DateTime.now());
    final days = p['days'] as List;
    final done = p['done'] is Map ? p['done'] as Map : const {};
    var total = 0, got = 0;
    for (var i = 0; i < days.length; i++) {
      final tasks = (days[i] as Map)['tasks'] as List;
      for (var j = 0; j < tasks.length; j++) {
        total++;
        if (done['${i}_$j'] != null) got++;
      }
    }
    final old =
        days.isNotEmpty && '${(days.last as Map)['date']}'.compareTo(today) < 0;
    final pct = total == 0 ? 0 : (got / total * 100).round();
    final missed = planMissed(p, today);
    final summary = '${p['summary'] ?? ''}';
    return [
      if (old)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'هاي الخطة انتهت، سوّي خطة جديدة للأسبوع الجاي.',
            style: TextStyle(
              color: AppColors.copper,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      if (!old && missed > 0)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'فاتتك $missed مهمة من الأيام اللي راحت',
            style: const TextStyle(color: AppColors.copper),
          ),
        ),
      if (widget.sample == null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton.icon(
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
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.greenLight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              summary.isEmpty ? 'خطتك' : summary,
              style: const TextStyle(fontWeight: FontWeight.w800, height: 1.5),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: pct / 100,
                minHeight: 8,
                color: AppColors.green,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$got من $total مهمة ${pct == 100 ? '- ممتاز، خلصت الخطة' : ''}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      for (var i = 0; i < days.length; i++)
        _day(i, days[i] as Map, today, done),
    ];
  }

  Widget _day(int i, Map d, String today, Map done) {
    final date = '${d['date']}',
        isToday = date == today,
        past = date.compareTo(today) < 0;
    final tasks = d['tasks'] as List;
    return Opacity(
      opacity: past ? .65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isToday ? AppColors.green : AppColors.border,
            width: isToday ? 2 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: Row(
                  children: [
                    Text(
                      '${d['d']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$date${isToday ? ' . اليوم' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (tasks.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Text(
                    'يوم راحة',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              for (var j = 0; j < tasks.length; j++)
                () {
                  final t = tasks[j] is Map ? tasks[j] as Map : const {};
                  final on = done['${i}_$j'] != null;
                  return CheckboxListTile(
                    dense: true,
                    value: on,
                    activeColor: AppColors.green,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: (v) => _tick(i, j, v == true),
                    title: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${t['s'] ?? ''}  ',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: '${t['t'] ?? ''}'),
                        ],
                      ),
                      style: TextStyle(
                        decoration: on ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    secondary: Text(
                      '${t['m'] ?? ''} د',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ),
      ),
    );
  }
}
