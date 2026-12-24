import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/ak_icon.dart';
import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/grades.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import '../widgets/share_card.dart';

/// ملخص الأسبوع للأهل (js/weekly.js): the student's own week, from what the
/// app recorded, as a message in the student's voice and a picture, to send
/// to the family. Nothing is sent by the app itself. Kept on the phone:
/// `isp:wk:<uid>` = {grades, exams, quiz, note}.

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
// DateTime.weekday: 1 Monday … 7 Sunday
const _days = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

String wkDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

String wkHm(num minutes) {
  final m = minutes.round(), h = m ~/ 60, r = m % 60;
  if (h == 0) return '$m دقيقة';
  final hs = h == 1
      ? 'ساعة'
      : h == 2
      ? 'ساعتين'
      : '$h ساعات';
  return r > 0 ? '$hs و$r دقيقة' : hs;
}

class WkDay {
  final DateTime d;
  final String name;
  final num min, ses, tasks, pts;
  const WkDay(this.d, this.name, this.min, this.ses, this.tasks, this.pts);
  bool get studied => ses > 0 || min > 0 || tasks > 0;
}

class WkTotals {
  final int days;
  final num min, ses, tasks;
  const WkTotals(this.days, this.min, this.ses, this.tasks);
  static WkTotals of(List<WkDay> l) => WkTotals(
    l.where((x) => x.studied).length,
    l.fold<num>(0, (a, x) => a + x.min),
    l.fold<num>(0, (a, x) => a + x.ses),
    l.fold<num>(0, (a, x) => a + x.tasks),
  );
}

class WkData {
  final List<WkDay> days;
  final WkTotals t, pt;
  final List<({String s, num v, num? diff})> marks;
  final List<({String s, int days})> exams;
  final List<Map> quizzes;
  final int streak;
  final String name;
  const WkData({
    required this.days,
    required this.t,
    required this.pt,
    required this.marks,
    required this.exams,
    required this.quizzes,
    required this.streak,
    required this.name,
  });
  DateTime get from => days.first.d;
  DateTime get to => days.last.d;
}

class WkPrefs {
  bool grades, exams, quiz;
  String note;
  WkPrefs({
    this.grades = true,
    this.exams = true,
    this.quiz = true,
    this.note = '',
  });
  Map<String, dynamic> toJson() => {
    'grades': grades,
    'exams': exams,
    'quiz': quiz,
    'note': note,
  };
  static WkPrefs from(Object? o) => o is Map
      ? WkPrefs(
          grades: o['grades'] != false,
          exams: o['exams'] != false,
          quiz: o['quiz'] != false,
          note: o['note'] is String ? o['note'] as String : '',
        )
      : WkPrefs();
}

num _n(Object? v) => v is num ? v : 0;

/// The week ending today, and the one before it (website: _wkData).
WkData weeklyData({
  required Map act,
  required Map user,
  required Map grades,
  required List<({String subject, DateTime date})> exams,
  required List quizLog,
  required DateTime now,
}) {
  List<WkDay> pick(int offset) => [
    for (var i = 6; i >= 0; i--)
      () {
        final dt = DateTime(now.year, now.month, now.day - offset - i);
        final a = act[dayKey(dt)];
        final m = a is Map ? a : const {};
        return WkDay(
          dt,
          _days[dt.weekday - 1],
          _n(m['minutes']),
          _n(m['studySessions']),
          math.max(0, _n(m['tasksDone'])),
          _n(m['points']),
        );
      }(),
  ];
  final days = pick(0), prev = pick(7);
  final marks = <({String s, num v, num? diff})>[];
  final book = GradeBook.fromJson(grades);
  for (final s in book?.subjects ?? const <String>[]) {
    final vals = book!.series(s).whereType<num>().toList();
    if (vals.isEmpty) continue;
    marks.add((
      s: s,
      v: vals.last,
      diff: vals.length > 1 ? vals.last - vals[vals.length - 2] : null,
    ));
  }
  marks.sort((a, b) => b.v.compareTo(a.v));
  const day = 86400000;
  final ex =
      [
          for (final e in exams)
            (
              s: e.subject,
              days:
                  ((e.date.millisecondsSinceEpoch -
                              now.millisecondsSinceEpoch) /
                          day)
                      .ceil(),
            ),
        ].where((x) => x.s.isNotEmpty && x.days >= 0 && x.days <= 21).toList()
        ..sort((a, b) => a.days.compareTo(b.days));
  final quizzes = [
    for (final q in quizLog)
      if (q is Map &&
          q['t'] is num &&
          now.millisecondsSinceEpoch - (q['t'] as num) < 7 * day)
        q,
  ];
  return WkData(
    days: days,
    t: WkTotals.of(days),
    pt: WkTotals.of(prev),
    marks: marks,
    exams: ex.take(3).toList(),
    quizzes: quizzes,
    streak: _n(user['loginStreak']).toInt(),
    name: '${user['fullName'] ?? ''}',
  );
}

String _plural(num n, String one, String many) => n > 2 && n <= 10 ? many : one;

/// The message, in the student's own voice (website: _wkText).
String weeklyText(WkData r, WkPrefs p) {
  final t = r.t, l = <String>[];
  l.add('السلام عليكم');
  l.add(
    'هذا ملخص دراستي بالأسبوع (من ${wkDate(r.from)} إلى ${wkDate(r.to)}) من تطبيق أكـادمي السادس:',
  );
  l.add('');
  l.add(
    '- درست ${t.days}${t.days == 1
        ? ' يوم'
        : t.days <= 10 && t.days > 2
        ? ' أيام'
        : ' يوم'} من 7',
  );
  if (t.min > 0) {
    l.add(
      '- وكت الدراسة: ${wkHm(t.min)}${t.ses > 0 ? ' (${t.ses}${_plural(t.ses, ' جلسة', ' جلسات')})' : ''}',
    );
  } else if (t.ses > 0) {
    l.add('- جلسات الدراسة: ${t.ses}');
  }
  if (t.tasks > 0) {
    l.add('- خلصت ${t.tasks}${_plural(t.tasks, ' مهمة', ' مهام')}');
  }
  if (r.streak > 1) l.add('- دخلت التطبيق ${r.streak} أيام ورا بعض');
  if (r.pt.min > 0 && t.min > 0) {
    final d = t.min - r.pt.min;
    if (d.abs() >= 10) {
      l.add(
        '- ${d > 0 ? 'أكثر' : 'أقل'} من الأسبوع اللي قبله بـ ${wkHm(d.abs())}',
      );
    }
  }
  if (p.quiz && r.quizzes.isNotEmpty) {
    final last = r.quizzes.length > 3
        ? r.quizzes.sublist(r.quizzes.length - 3)
        : r.quizzes;
    l.add(
      '- حليت ${r.quizzes.length}${r.quizzes.length > 2 ? ' اختبارات' : ' اختبار'} بالمعلم: ${last.map((q) => '${q['s']} ${q['r']}/${q['n']}').join('، ')}',
    );
  }
  if (p.grades && r.marks.isNotEmpty) {
    l.add(
      '- درجاتي: ${r.marks.take(5).map((m) => '${m.s} ${_num(m.v)}').join('، ')}',
    );
  }
  if (p.exams && r.exams.isNotEmpty) {
    l.add(
      '- امتحاناتي القريبة: ${r.exams.map((x) => x.s + (x.days == 0 ? ' اليوم' : ' بعد ${x.days} يوم')).join('، ')}',
    );
  }
  if (p.note.trim().isNotEmpty) {
    l.add('');
    l.add(p.note.trim());
  }
  return l.join('\n');
}

String _num(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

String _hours(num min, {bool card = false}) {
  final s = (min / 60).toStringAsFixed(!card && min >= 600 ? 0 : 1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

/// An open envelope with a letter sticking out, drawn faintly.
class _Envelope extends CustomPainter {
  const _Envelope();
  @override
  void paint(Canvas c, Size s) {
    final f = Paint()..color = Colors.white.withValues(alpha: .07);
    final st = Paint()
      ..color = _gold.withValues(alpha: .28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final x = s.width * .06, y = 14.0, w = 70.0, h = 44.0;
    // letter
    final paper = Rect.fromLTWH(x + 9, y - 12, w - 18, h);
    c.drawRect(paper, Paint()..color = _gold.withValues(alpha: .12));
    for (var i = 0; i < 3; i++) {
      c.drawLine(
        Offset(paper.left + 8, paper.top + 10 + i * 9),
        Offset(paper.right - 8 - i * 8, paper.top + 10 + i * 9),
        st,
      );
    }
    // envelope
    final r = Rect.fromLTWH(x, y + 10, w, h);
    c.drawRect(r, f);
    c.drawRect(r, st);
    c.drawPath(
      Path()
        ..moveTo(r.left, r.top)
        ..lineTo(r.center.dx, r.center.dy + 6)
        ..lineTo(r.right, r.top),
      st,
    );
    // a soft circle
    c.drawCircle(
      Offset(s.width * .93, s.height * .2),
      26,
      Paint()..color = Colors.white.withValues(alpha: .05),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

class WeeklyPage extends StatefulWidget {
  /// For tests: show this summary without loading anything.
  @visibleForTesting
  final WkData? seed;
  const WeeklyPage({super.key, this.seed});
  @override
  State<WeeklyPage> createState() => _WeeklyPageState();
}

class _WeeklyPageState extends State<WeeklyPage> {
  WkData? r;
  WkPrefs p = WkPrefs();
  String? error;
  final note = TextEditingController();

  String get _key => 'isp:wk:${Auth.instance.uid ?? 'guest'}';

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
    if (widget.seed != null) {
      r = widget.seed;
      return;
    }
    final sp = await SharedPreferences.getInstance();
    try {
      p = WkPrefs.from(jsonDecode(sp.getString(_key) ?? 'null'));
    } catch (_) {}
    note.text = p.note;
    Map grades = {};
    List quiz = [];
    grades = (await Grades.instance.load()).toJson();
    try {
      final q = jsonDecode(
        sp.getString('isp_tutor_quiz_${Auth.instance.uid}') ?? '[]',
      );
      if (q is List) quiz = q;
    } catch (_) {}
    try {
      final a = Auth.instance;
      final res = await Future.wait([
        a.getAs('userActivity/${a.uid}'),
        a.getAs('users/${a.uid}'),
      ]);
      final data = weeklyData(
        act: res[0] is Map ? res[0] as Map : {},
        user: res[1] is Map ? res[1] as Map : {},
        grades: grades,
        exams: [
          for (final e in AppData.instance.exams)
            (subject: e.subject, date: e.date),
        ],
        quizLog: quiz,
        now: DateTime.now(),
      );
      if (mounted) setState(() => r = data);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'ما كدرت أجيب بياناتك، تأكد من النت وحاول مرة ثانية.',
        );
      }
    }
  }

  Future<void> _save() async {
    if (widget.seed != null) return;
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_key, jsonEncode(p.toJson()));
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: r != null
        ? _body(r!)
        : Column(
            children: [
              _top(null),
              Expanded(
                child: !Auth.instance.signedIn
                    ? const EmptyState(
                        icon: Icons.lock_outline,
                        text: 'سجّل دخول حتى يطلعلك ملخصك.',
                      )
                    : error != null
                    ? EmptyState(icon: Icons.wifi_off, text: error!)
                    : const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
  );

  Widget _top(WkData? r) {
    final t = r?.t;
    final hasMin = (t?.min ?? 0) > 0;
    return Container(
      padding: EdgeInsets.fromLTRB(
        8,
        MediaQuery.paddingOf(context).top + 6,
        8,
        20,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Envelope())),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'رجوع',
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const Expanded(
                        child: Text(
                          'ملخص الأسبوع للأهل',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (r != null && t != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'ملخص أسبوعي',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _gold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${wkDate(r.from)} إلى ${wkDate(r.to)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          _tile('${t.days}', '/7', 'يوم دراسة'),
                          const SizedBox(width: 8),
                          _tile(
                            hasMin ? _hours(t.min) : '${t.ses}',
                            '',
                            hasMin ? 'ساعة' : 'جلسة',
                          ),
                          const SizedBox(width: 8),
                          _tile('${t.tasks}', '', 'مهمة'),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(WkData r) {
    final t = r.t, hasMin = t.min > 0;
    final mx = math.max<num>(
      1,
      r.days.map((x) => hasMin ? x.min : x.ses).reduce(math.max),
    );
    final delta = hasMin && r.pt.min > 0 ? t.min - r.pt.min : null;
    return ListView(
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        _top(r),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: _cardDec(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _hd(Icons.bar_chart_rounded, 'أيام الأسبوع'),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 110,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final x in r.days)
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Container(
                                        height:
                                            80 *
                                            math.max(
                                              .06,
                                              (hasMin ? x.min : x.ses) / mx,
                                            ),
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: (hasMin ? x.min : x.ses) > 0
                                              ? const LinearGradient(
                                                  begin: Alignment.bottomCenter,
                                                  end: Alignment.topCenter,
                                                  colors: [
                                                    _ink,
                                                    AppColors.green,
                                                  ],
                                                )
                                              : null,
                                          color: (hasMin ? x.min : x.ses) > 0
                                              ? null
                                              : AppColors.border,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      FittedBox(
                                        child: Text(
                                          x.name,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (delta != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              '${delta >= 0 ? 'أكثر' : 'أقل'} من الأسبوع اللي قبله بـ ${wkHm(delta.abs())}',
                              style: TextStyle(
                                color: delta >= 0
                                    ? AppColors.green
                                    : AppColors.red,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (!hasMin && t.ses > 0)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              'الدقائق تنحسب من هسه وطالع، وهالأسبوع نعرض الجلسات.',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        if (r.streak > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${r.streak} أيام دخول متتالية',
                              style: const TextStyle(
                                color: AppColors.copper,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _section(
                    'الدرجات',
                    p.grades,
                    (v) => p.grades = v,
                    r.marks.isEmpty
                        ? _empty('ما مسجل درجات بصفحة "تطور درجاتي".')
                        : Column(
                            children: [
                              for (final m in r.marks.take(6))
                                _row(m.s, _num(m.v), diff: m.diff),
                            ],
                          ),
                  ),
                  _section(
                    'الامتحانات القريبة',
                    p.exams,
                    (v) => p.exams = v,
                    r.exams.isEmpty
                        ? _empty('ماكو امتحان خلال 3 أسابيع.')
                        : Column(
                            children: [
                              for (final x in r.exams)
                                _row(
                                  x.s,
                                  x.days == 0 ? 'اليوم' : 'بعد ${x.days} يوم',
                                ),
                            ],
                          ),
                  ),
                  _section(
                    'اختبارات المعلم',
                    p.quiz,
                    (v) => p.quiz = v,
                    r.quizzes.isEmpty
                        ? _empty('ما حليت اختبار هالأسبوع.')
                        : Column(
                            children: [
                              for (final q
                                  in r.quizzes.length > 4
                                      ? r.quizzes.sublist(r.quizzes.length - 4)
                                      : r.quizzes)
                                _row('${q['s']}', '${q['r']}/${q['n']}'),
                            ],
                          ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDec(),
                    child: TextField(
                      controller: note,
                      maxLength: 200,
                      minLines: 2,
                      maxLines: 3,
                      onChanged: (v) {
                        setState(() => p.note = v);
                        _save();
                      },
                      decoration: const InputDecoration(
                        labelText: 'تريد تكتب شي لأهلك؟ (اختياري)',
                        hintText: 'مثلاً: الأسبوع الجاي راح أركز على الفيزياء',
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFCF4),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _gold, width: 1.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14B4622D),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.mail_outline_rounded,
                              color: AppColors.copper,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'الرسالة اللي راح تنرسل',
                                style: TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                          ],
                        ),
                        const Divider(color: Color(0x33B4622D)),
                        const SizedBox(height: 6),
                        SelectableText(
                          weeklyText(r, p),
                          style: const TextStyle(fontSize: 13, height: 1.6),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF25D366),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          onPressed: () => launchUrl(
                            Uri.parse(
                              'https://wa.me/?text=${Uri.encodeComponent(weeklyText(r, p))}',
                            ),
                            mode: LaunchMode.externalApplication,
                            webOnlyWindowName: '_blank',
                          ),
                          icon: const AkIcon(Icons.send),
                          label: const Text('أرسلها بالواتساب'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          padding: const EdgeInsets.symmetric(
                            vertical: 13,
                            horizontal: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => _image(r),
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('صورة'),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'انسخ',
                        onPressed: () async {
                          try {
                            await Clipboard.setData(
                              ClipboardData(text: weeklyText(r, p)),
                            );
                            _toast('انسخت الرسالة');
                          } catch (_) {
                            _toast('ما كدرت أنسخ');
                          }
                        },
                        icon: const Icon(Icons.copy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'ما يتدز شي من التطبيق وحده. انت تختار شنو يطلع وانت تدزه.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  BoxDecoration _cardDec() => BoxDecoration(
    color: AppColors.card,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: AppColors.border),
    boxShadow: const [
      BoxShadow(color: Color(0x0F0E3522), blurRadius: 14, offset: Offset(0, 5)),
    ],
  );

  Widget _hd(IconData i, String t) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: _ink,
          borderRadius: BorderRadius.circular(10),
        ),
        child: AkIcon(i, color: _gold, size: 17),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          t,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            color: _ink,
            fontSize: 15,
          ),
        ),
      ),
    ],
  );

  Future<void> _image(WkData r) async {
    _toast('جاي أسوي الصورة...');
    final h = weeklyCardHeight(r, p);
    final png = await paintPng(1080, h, (c, s) => paintWeeklyCard(c, s, r, p));
    if (png == null || !await sharePng(png, 'weekly-summary.png')) {
      _toast('ما كدرت أسوي الصورة');
    }
  }

  Widget _tile(String big, String small, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: big,
                children: [
                  TextSpan(
                    text: small,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: _gold,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  Widget _section(
    String title,
    bool on,
    void Function(bool) set,
    Widget body,
  ) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
    decoration: _cardDec(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: on ? AppColors.text : AppColors.muted,
              ),
            ),
            value: on,
            activeThumbColor: _gold,
            activeTrackColor: _ink,
            onChanged: (v) {
              setState(() => set(v));
              _save();
            },
          ),
        ),
        if (on) body,
      ],
    ),
  );

  Widget _empty(String s) =>
      Text(s, style: const TextStyle(color: AppColors.muted, fontSize: 13));

  Widget _row(String a, String b, {num? diff}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(a)),
        Text(b, style: const TextStyle(fontWeight: FontWeight.w800)),
        if (diff != null && diff != 0)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 6),
            child: Text(
              '${diff > 0 ? '+' : ''}${_num(diff)}',
              style: TextStyle(
                fontSize: 12,
                color: diff > 0 ? AppColors.green : AppColors.red,
              ),
            ),
          ),
      ],
    ),
  );
}

List<(String, List<(String, String)>)> _cardRows(WkData r, WkPrefs p) => [
  if (p.grades && r.marks.isNotEmpty)
    ('الدرجات', [for (final m in r.marks.take(5)) (m.s, _num(m.v))]),
  if (p.exams && r.exams.isNotEmpty)
    (
      'الامتحانات القريبة',
      [
        for (final x in r.exams)
          (x.s, x.days == 0 ? 'اليوم' : 'بعد ${x.days} يوم'),
      ],
    ),
  if (p.quiz && r.quizzes.isNotEmpty)
    (
      'اختبارات المعلم',
      [
        for (final q
            in r.quizzes.length > 3
                ? r.quizzes.sublist(r.quizzes.length - 3)
                : r.quizzes)
          ('${q['s']}', '${q['r']}/${q['n']}'),
      ],
    ),
];

int weeklyCardHeight(WkData r, WkPrefs p) {
  final rows = _cardRows(r, p).fold<int>(0, (a, x) => a + 1 + x.$2.length);
  return 1030 + rows * 64 + (p.note.trim().isNotEmpty ? 170 : 0) + 110;
}

/// The picture, as js/weekly.js draws it (1080 wide).
void paintWeeklyCard(Canvas x, Size s, WkData r, WkPrefs p) {
  const w = 1080.0, pad = 64.0;
  final h = s.height;
  const green = Color(0xFF0F766E), soft = Color(0xFF5B6E69);
  x.drawRect(
    Offset.zero & s,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF1F5F3), Color(0xFFE2EEE9)],
      ).createShader(Offset.zero & s),
  );
  x.drawRect(
    const Rect.fromLTWH(0, 0, w, 330),
    Paint()
      ..shader = const LinearGradient(colors: [green, Color(0xFF134E4A)])
          .createShader(const Rect.fromLTWH(0, 0, w, 330)),
  );
  paintText(
    x,
    'ملخص الأسبوع',
    w - pad,
    140,
    size: 62,
    weight: FontWeight.w800,
    align: TextAlign.right,
  );
  final faded = Colors.white.withValues(alpha: .9);
  paintText(
    x,
    '${wkDate(r.from)} إلى ${wkDate(r.to)}',
    w - pad,
    205,
    size: 34,
    weight: FontWeight.w500,
    color: faded,
    align: TextAlign.right,
  );
  if (r.name.isNotEmpty) {
    paintText(
      x,
      r.name,
      w - pad,
      262,
      size: 34,
      weight: FontWeight.w500,
      color: faded,
      align: TextAlign.right,
    );
  }
  final t = r.t, hasMin = t.min > 0;
  final tiles = [
    ('${t.days}/7', 'يوم دراسة'),
    (hasMin ? _hours(t.min, card: true) : '${t.ses}', hasMin ? 'ساعة' : 'جلسة'),
    ('${t.tasks}', 'مهمة'),
  ];
  final tw = (w - pad * 2 - 40) / 3;
  final white = Paint()..color = Colors.white;
  for (var i = 0; i < 3; i++) {
    final tx = w - pad - (i + 1) * tw - i * 20, ty = 380.0;
    x.drawRRect(
      RRect.fromLTRBR(tx, ty, tx + tw, ty + 190, const Radius.circular(30)),
      white,
    );
    paintText(
      x,
      tiles[i].$1,
      tx + tw / 2,
      ty + 100,
      size: 74,
      weight: FontWeight.w800,
      color: green,
    );
    paintText(
      x,
      tiles[i].$2,
      tx + tw / 2,
      ty + 152,
      size: 30,
      weight: FontWeight.w500,
      color: soft,
    );
  }
  const by = 620.0, bh = 230.0;
  final mx = math.max<num>(
    1,
    r.days.map((d) => hasMin ? d.min : d.ses).reduce(math.max),
  );
  x.drawRRect(
    RRect.fromLTRBR(
      pad,
      by - 30,
      w - pad,
      by + bh + 100,
      const Radius.circular(30),
    ),
    white,
  );
  final bw = (w - pad * 2 - 80) / 7;
  for (var i = 0; i < 7; i++) {
    final d = r.days[i];
    final v = hasMin ? d.min : d.ses;
    final bhh = math.max(10.0, v / mx * bh);
    final bx = w - pad - 40 - (i + 1) * bw + 14;
    x.drawRRect(
      RRect.fromLTRBR(
        bx,
        by + bh - bhh,
        bx + bw - 28,
        by + bh,
        const Radius.circular(12),
      ),
      Paint()
        ..color = v > 0 ? const Color(0xFF14B8A6) : const Color(0xFFE2E8F0),
    );
    paintText(
      x,
      d.name,
      bx + (bw - 28) / 2,
      by + bh + 48,
      size: 26,
      weight: FontWeight.w500,
      color: soft,
      maxWidth: bw + 10,
    );
  }
  var y = by + bh + 170;
  if (r.streak > 1) {
    paintText(
      x,
      '${r.streak} أيام دخول متتالية',
      w - pad,
      y,
      size: 34,
      color: const Color(0xFFB45309),
      align: TextAlign.right,
    );
    y += 70;
  }
  for (final (title, list) in _cardRows(r, p)) {
    paintText(
      x,
      title,
      w - pad,
      y,
      size: 36,
      weight: FontWeight.w800,
      color: green,
      align: TextAlign.right,
    );
    y += 64;
    for (final (a, b) in list) {
      paintText(
        x,
        a,
        w - pad,
        y,
        size: 34,
        weight: FontWeight.w600,
        color: const Color(0xFF0E1F1B),
        align: TextAlign.right,
        maxWidth: 700,
      );
      paintText(
        x,
        b,
        pad,
        y,
        size: 36,
        weight: FontWeight.w800,
        color: green,
        align: TextAlign.left,
      );
      y += 64;
    }
    y += 6;
  }
  final note = p.note.trim();
  if (note.isNotEmpty) {
    x.drawRRect(
      RRect.fromLTRBR(pad, y - 20, w - pad, y + 120, const Radius.circular(26)),
      white,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: note,
        style: const TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 32,
          fontWeight: FontWeight.w500,
          color: Color(0xFF0E1F1B),
          height: 1.5,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: w - pad * 2 - 60);
    tp.paint(x, Offset(w - pad - 30 - tp.width, y + 2));
    y += 150;
  }
  paintText(
    x,
    'أكـادمي السادس',
    w / 2,
    h - 50,
    size: 28,
    weight: FontWeight.w500,
    color: soft,
  );
}
