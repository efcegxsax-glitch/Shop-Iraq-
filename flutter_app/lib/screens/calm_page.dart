import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'timer_page.dart';
import '../widgets/mascot.dart';

/// قبل الامتحان (website: renderCalm): the next exam, the mood of the day,
/// a dua carousel, a one-minute breathing exercise, a same-day checklist,
/// tips for the exam hall and a quote.

const calmDuas = [
  (
    'رَبِّ اشْرَحْ لِي صَدْرِي، وَيَسِّرْ لِي أَمْرِي، وَاحْلُلْ عُقْدَةً مِنْ لِسَانِي، يَفْقَهُوا قَوْلِي',
    'سورة طه',
  ),
  (
    'اللَّهُمَّ لا سَهْلَ إِلَّا مَا جَعَلْتَهُ سَهْلًا، وَأَنْتَ تَجْعَلُ الْحَزْنَ إِذَا شِئْتَ سَهْلًا',
    'دعاء',
  ),
  ('رَبِّ زِدْنِي عِلْمًا', 'سورة طه'),
  (
    'حَسْبِيَ اللَّهُ لا إِلَهَ إِلَّا هُوَ، عَلَيْهِ تَوَكَّلْتُ',
    'سورة التوبة',
  ),
  (
    'اللَّهُمَّ إِنِّي أَسْتَوْدِعُكَ مَا قَرَأْتُ وَمَا حَفِظْتُ، فَرُدَّهُ عَلَيَّ عِنْدَ حَاجَتِي إِلَيْهِ',
    'دعاء',
  ),
];
const calmChecks = [
  'نمت زين البارحة',
  'فطرت وشربت ماي',
  'القلم والهوية والآلة الحاسبة وياي',
  'راجعت الملخص مرة أخيرة بس',
  'أطلع من البيت بدري',
];
const calmTips = [
  ('اقرأ الأسئلة كلها أول', Color(0xFF0EA5E9)),
  ('ابدأ بالسؤال الأسهل', Color(0xFF16A34A)),
  ('راقب الوقت كل ربع ساعة', Color(0xFFF59E0B)),
  ('لا توكف على سؤال واحد', Color(0xFFE5484D)),
  ('اكتب بخط واضح ومرتب', Color(0xFF7C3AED)),
  ('راجع ورقتك قبل التسليم', AppColors.green),
];
const calmQuotes = [
  'تعبك طول السنة ما يروح، إنت أجهز مما تتصور',
  'التوتر طبيعي، يعني إنت مهتم، وهذا شي زين',
  'سؤال صعب ما يعني امتحان صعب، كمّل وارجعله',
  'نفس عميق، وتوكل على الله، وابدأ',
];

/// شهيق 4 ثواني، احبس 2، زفير 6، خمس جولات.
const calmPhases = [
  ('in', 'شهيق', 4000),
  ('hold', 'احبس', 2000),
  ('out', 'زفير', 6000),
];
const calmRounds = 5;

/// Where the exercise is after [ms]: (phase index, round from 1, seconds left
/// in the phase), or null once it is over.
(int, int, int)? breathAt(int ms) {
  final cycle = calmPhases.fold<int>(0, (a, p) => a + p.$3);
  if (ms >= cycle * calmRounds) return null;
  var inCycle = ms % cycle, i = 0;
  while (inCycle >= calmPhases[i].$3) {
    inCycle -= calmPhases[i].$3;
    i++;
  }
  return (i, ms ~/ cycle + 1, ((calmPhases[i].$3 - inCycle) / 1000).ceil());
}

/// The website's "when" for the next exam.
String calmWhen(Duration d) {
  final days = d.inMilliseconds ~/ 86400000, hrs = d.inMilliseconds ~/ 3600000;
  if (days >= 1) return days == 1 ? 'باچر' : 'بعد $days يوم';
  return hrs >= 1 ? 'بعد $hrs ساعة' : 'بعد شوية';
}

/// The checklist key: one per day, as the website names it (month not padded).
String calmChecksKey(DateTime d) =>
    'isp_calm_checks_${d.year}-${d.month}-${d.day}';

// ===== مزاجي اليوم =====

const moods = [
  ('happy', 'متحمس', Icons.bolt, Color(0xFFF59E0B)),
  ('ok', 'عادي', Icons.sentiment_satisfied_alt, Color(0xFF0EA5E9)),
  ('tired', 'تعبان', Icons.battery_2_bar, Color(0xFF64748B)),
  ('stress', 'متوتر', Icons.thunderstorm_outlined, Color(0xFFE5484D)),
];
const moodTips = {
  'happy': [
    'طاقتك عالية اليوم، استغلها بأصعب مادة عندك',
    'وكت ممتاز تحل أسئلة وزارية، الحماس يخلي الحفظ أسرع',
    'خلي هالحماس بجلسة تركيز طويلة وشوف شكد تنجز',
  ],
  'ok': [
    'يوم عادي يعني يوم مناسب للمراجعة الهادئة',
    'قسّم مذاكرتك لجلسات قصيرة وراح تمشي بسهولة',
    'ابدأ بمادة تحبها حتى تسخن وبعدين انتقل للأصعب',
  ],
  'tired': [
    'جسمك يحتاج راحة، نام شوية أو اشرب ماي وتمشى',
    'لا تضغط على نفسك، جلسة قصيرة 15 دقيقة تكفي اليوم',
    'راجع شي خفيف مثل ملخص أو قوانين بدل مادة ثقيلة',
  ],
  'stress': [
    'التوتر طبيعي، نفس عميق ودقيقة تمرين تفرق وياك',
    'اكتب الشي اللي مضايقك بورقة، يخف ثقله',
    'جزّء الشغل لخطوات صغيرة، خطوة وحدة هسه تكفي',
  ],
};
const moodActions = {
  'happy': ('ابدأ 45 دقيقة تركيز', Icons.timer_outlined, 45),
  'ok': ('ابدأ 25 دقيقة تركيز', Icons.timer_outlined, 25),
  'tired': ('جلسة خفيفة 15 دقيقة', Icons.timer_outlined, 15),
  'stress': ('تمرين تنفّس دقيقة وحدة', Icons.air, 0),
};

(String, String, IconData, Color)? moodOf(Object? k) =>
    moods.where((m) => m.$1 == k).firstOrNull;

bool _studied(Map act, String key) {
  final a = act[key];
  if (a is! Map) return false;
  num n(Object? v) => v is num ? v : 0;
  return n(a['studySessions']) > 0 ||
      n(a['points']) > 0 ||
      n(a['tasksDone']) > 0;
}

/// The mood seen most on study days of the last 30 days, when there are at
/// least 3 such days (website: renderMood's insight).
String? moodInsight(Map<String, String> m, Map act, DateTime now) {
  final counts = <String, int>{};
  var n = 0;
  for (var i = 0; i < 30; i++) {
    final k = dayKey(DateTime(now.year, now.month, now.day - i));
    if (m[k] != null && _studied(act, k)) {
      counts[m[k]!] = (counts[m[k]!] ?? 0) + 1;
      n++;
    }
  }
  if (n < 3) return null;
  String? top;
  for (final e in counts.entries) {
    if (top == null || e.value > counts[top]!) top = e.key;
  }
  return top;
}

class Moods {
  Moods._();
  static final instance = Moods._();
  static const _key = 'isp_moods';

  Future<Map<String, String>> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString(_key) ?? '{}');
      if (v is Map) {
        return {
          for (final e in v.entries)
            if (e.value is String) '${e.key}': e.value as String,
        };
      }
    } catch (_) {}
    return {};
  }

  /// Days the account has that this phone doesn't (website: _adoptServerGradesMoods).
  Future<Map<String, String>> adopt(Object? server) async {
    final local = await load();
    var changed = false;
    if (server is Map) {
      server.forEach((d, k) {
        if (local['$d'] == null && moodOf(k) != null) {
          local['$d'] = '$k';
          changed = true;
        }
      });
    }
    if (changed) {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(local));
    }
    return local;
  }

  /// Today's mood: on the phone (60 days kept), in the account, and on the
  /// students' map with the student's governorate.
  Future<Map<String, String>> set(String k, {String gov = ''}) async {
    final m = await load();
    final now = DateTime.now(), today = dayKey(now);
    m[today] = k;
    final cutoff = dayKey(now.subtract(const Duration(days: 60)));
    m.removeWhere((d, _) => d.compareTo(cutoff) < 0);
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(m));
    final a = Auth.instance;
    if (a.signedIn) {
      a.patchAs('users/${a.uid}/moods', {today: k});
      final g = normalizeGov(gov);
      if (iraqGovernorates.contains(g)) {
        a
            .patchAs('studentMap/${a.uid}', {
              'g': g,
              't': {'.sv': 'timestamp'},
              'm': k,
              'd': today,
            })
            .then((ok) {
              if (ok) p.setString('isp_sm_${a.uid}', '$today|$g');
            });
      }
    }
    return m;
  }
}

class MoodCard extends StatefulWidget {
  final VoidCallback? onBreathe;
  const MoodCard({super.key, this.onBreathe});
  @override
  State<MoodCard> createState() => _MoodCardState();
}

class _MoodCardState extends State<MoodCard> {
  Map<String, String> m = {};
  Map act = {};
  String gov = '';
  bool editing = false, ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    m = await Moods.instance.load();
    if (mounted) setState(() => ready = true);
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final r = await Future.wait([
        a.getAs('userActivity/${a.uid}'),
        a.getAs('users/${a.uid}'),
      ]);
      act = r[0] is Map ? r[0] as Map : {};
      final u = r[1] is Map ? r[1] as Map : {};
      gov = '${u['governorate'] ?? ''}';
      m = await Moods.instance.adopt(u['moods']);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _set(String k) async {
    final r = await Moods.instance.set(k, gov: gov);
    if (mounted) {
      setState(() {
        m = r;
        editing = false;
      });
    }
  }

  void _action(String k) {
    final a = moodActions[k]!;
    if (a.$3 == 0) {
      widget.onBreathe?.call();
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => TimerPage(focusMinutes: a.$3)));
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SizedBox(height: 80);
    final now = DateTime.now();
    final cur = moodOf(m[dayKey(now)]);
    final box = BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: (cur?.$4 ?? AppColors.green).withValues(alpha: .35),
      ),
    );
    if (cur == null || editing) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: box,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text.rich(
              TextSpan(
                text: 'شلونك اليوم؟  ',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                children: [
                  TextSpan(
                    text: 'اختار مزاجك',
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final x in moods)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _set(x.$1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            _ic(x.$3, x.$4, 44),
                            const SizedBox(height: 4),
                            Text(x.$2, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    final tips = moodTips[cur.$1]!;
    final act0 = moodActions[cur.$1]!;
    const names = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    final top = moodOf(moodInsight(m, act, now));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _ic(cur.$3, cur.$4, 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مزاجك اليوم: ${cur.$2}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      tips[now.day % tips.length],
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() => editing = true),
                child: const Text('غيّر'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cur.$4),
            onPressed: () => _action(cur.$1),
            icon: Icon(act0.$2),
            label: Text(act0.$1),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 6; i >= 0; i--)
                () {
                  final d = DateTime(now.year, now.month, now.day - i);
                  final k = dayKey(d);
                  final md = moodOf(m[k]);
                  return Expanded(
                    child: Column(
                      children: [
                        Text(
                          i == 0 ? 'اليوم' : names[d.weekday - 1],
                          style: TextStyle(
                            fontSize: 10,
                            color: i == 0 ? AppColors.text : AppColors.muted,
                            fontWeight: i == 0 ? FontWeight.w800 : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        md == null
                            ? Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.border),
                                ),
                              )
                            : Tooltip(
                                message: md.$2,
                                child: _ic(md.$3, md.$4, 26),
                              ),
                        const SizedBox(height: 4),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _studied(act, k)
                                ? AppColors.green
                                : AppColors.border,
                          ),
                        ),
                      ],
                    ),
                  );
                }(),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              for (final x in moods)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ic(x.$3, x.$4, 16),
                    const SizedBox(width: 3),
                    Text(x.$2, style: const TextStyle(fontSize: 11)),
                  ],
                ),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(radius: 3, backgroundColor: AppColors.green),
                  SizedBox(width: 3),
                  Text('ذاكرت', style: TextStyle(fontSize: 11)),
                ],
              ),
            ],
          ),
          if (top != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text.rich(
                TextSpan(
                  text: 'بالأيام اللي ذاكرت بيها كنت غالباً ',
                  children: [
                    TextSpan(
                      text: top.$2,
                      style: TextStyle(
                        color: top.$4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ic(IconData ic, Color c, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: c.withValues(alpha: .15),
      shape: BoxShape.circle,
    ),
    child: AkIcon(ic, color: c, size: size * .55),
  );
}

// ===== الصفحة =====

class CalmPage extends StatefulWidget {
  /// Starts the breathing exercise straight away (mood "متوتر").
  final bool breathe;
  const CalmPage({super.key, this.breathe = false});
  @override
  State<CalmPage> createState() => _CalmPageState();
}

class _CalmPageState extends State<CalmPage> with McHold<CalmPage> {
  @override
  String get mcHold => 'fun';

  final rnd = math.Random();
  late int dua = rnd.nextInt(calmDuas.length);
  late final String quote = calmQuotes[rnd.nextInt(calmQuotes.length)];
  List<int> checks = [];
  final breathKey = GlobalKey();

  // breathing
  Timer? _t;
  int? _start;
  int _phase = -1;
  String title = 'هدّي أعصابك بدقيقة';
  String text = 'اتبع الدائرة: شهيق لما تكبر، احبس لما توكف، وزفير لما تصغر.';
  double progress = 0;

  @override
  void initState() {
    super.initState();
    _loadChecks();
    if (widget.breathe) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _breathe());
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _loadChecks() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString(calmChecksKey(DateTime.now())) ?? '[]');
      if (v is List && mounted) {
        setState(
          () => checks = [
            for (final x in v)
              if (x is int) x,
          ],
        );
      }
    } catch (_) {}
  }

  Future<void> _toggle(int i) async {
    setState(() => checks.contains(i) ? checks.remove(i) : checks.add(i));
    final p = await SharedPreferences.getInstance();
    final key = calmChecksKey(DateTime.now());
    for (final k in p.getKeys()) {
      if (k.startsWith('isp_calm_checks_') && k != key) await p.remove(k);
    }
    await p.setString(key, jsonEncode(checks));
  }

  void _breathe() {
    final c = breathKey.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(
        c,
        alignment: .5,
        duration: const Duration(milliseconds: 400),
      );
    }
    if (_t == null) _toggleBreath();
  }

  void _toggleBreath() {
    if (_t != null) {
      _stop('وكفت التمرين', 'تكدر تبدي من جديد بأي وقت.');
      return;
    }
    _start = DateTime.now().millisecondsSinceEpoch;
    _phase = -1;
    title = 'تنفّس ويا الدائرة';
    _t = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    _tick();
  }

  void _tick() {
    final el = DateTime.now().millisecondsSinceEpoch - _start!;
    final cycle = calmPhases.fold<int>(0, (a, p) => a + p.$3);
    final at = breathAt(el);
    if (at == null) {
      _stop(
        'أحسنت، هسه إنت أهدأ',
        'خذ هالهدوء وياك للقاعة. تكدر تعيده قبل ما تدخل.',
      );
      setState(() => progress = 1);
      return;
    }
    if (at.$1 != _phase) {
      _phase = at.$1;
      HapticFeedback.lightImpact();
      text = 'الجولة ${at.$2} من $calmRounds';
    }
    setState(() => progress = math.min(1, el / (cycle * calmRounds)));
  }

  void _stop(String t, String x) {
    _t?.cancel();
    _t = null;
    _start = null;
    _phase = -1;
    setState(() {
      title = t;
      text = x;
    });
  }

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  Widget _sec(String t, [String? small]) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: AppColors.copper,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ),
        if (small != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              small,
              style: const TextStyle(
                color: AppColors.green,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: ListView(
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        _duaCard(),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MoodCard(onBreathe: _breathe),
                  _sec('تمرين تنفّس', 'دقيقة وحدة'),
                  _breathCard(),
                  _sec('جهّز نفسك', '${checks.length} من ${calmChecks.length}'),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: calmChecks.isEmpty
                          ? 0
                          : checks.length / calmChecks.length,
                      minHeight: 6,
                      color: AppColors.green,
                      backgroundColor: AppColors.chip,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < calmChecks.length; i++) _check(i),
                  _sec('داخل القاعة'),
                  for (var i = 0; i < calmTips.length; i++) _tip(i),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                    decoration: BoxDecoration(
                      color: AppColors.copperLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.format_quote_rounded,
                          color: AppColors.copper,
                          size: 30,
                        ),
                        Text(
                          quote,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.copper,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _check(int i) {
    final on = checks.contains(i);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _toggle(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: on ? AppColors.greenLight : AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: on
                  ? AppColors.green.withValues(alpha: .4)
                  : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: on ? AppColors.green : null,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: on ? AppColors.green : AppColors.muted,
                    width: 1.5,
                  ),
                ),
                child: on
                    ? const AkIcon(
                        Icons.check_rounded,
                        size: 17,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  calmChecks[i],
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration: on ? TextDecoration.lineThrough : null,
                    color: on ? AppColors.muted : AppColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // the tips inside the hall as steps on a line
  Widget _tip(int i) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 34,
          child: Column(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: calmTips[i].$2,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (i < calmTips.length - 1)
                Expanded(child: Container(width: 2, color: AppColors.border)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: calmTips[i].$2.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              calmTips[i].$1,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    ),
  );

  Widget? _nextExam() {
    final now = DateTime.now();
    final up = AppData.instance.exams.where((e) => e.date.isAfter(now)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    if (up.isEmpty) return null;
    final e = up.first;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: .2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const AkIcon(Icons.edit_note_rounded, color: _gold),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.subject.isEmpty ? 'امتحان' : e.subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'امتحانك الجاي — ${e.date.day}/${e.date.month}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _gold,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              calmWhen(e.date.difference(now)),
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  // the night sky: a moon, stars and the prayer before the exam
  Widget _duaCard() {
    final d = calmDuas[dua];
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: CustomPaint(painter: _Night())),
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'رجوع',
                        color: Colors.white,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'قبل الامتحان',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'اهدأ... إنت جاهز',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white60,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(
                          Icons.nightlight_round,
                          color: _gold,
                          size: 26,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                ?_nextExam(),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.auto_awesome_rounded, color: _gold, size: 15),
                    SizedBox(width: 5),
                    Text(
                      'دعاء قبل الامتحان',
                      style: TextStyle(
                        color: _gold,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Text(
                      d.$1,
                      key: ValueKey(dua),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        height: 1.9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Text(
                  d.$2,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'السابق',
                        color: Colors.white,
                        onPressed: () => setState(
                          () => dua =
                              (dua - 1 + calmDuas.length) % calmDuas.length,
                        ),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                      for (var i = 0; i < calmDuas.length; i++)
                        Container(
                          width: i == dua ? 18 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: i == dua ? _gold : Colors.white30,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      IconButton(
                        tooltip: 'التالي',
                        color: Colors.white,
                        onPressed: () =>
                            setState(() => dua = (dua + 1) % calmDuas.length),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _breathCard() {
    final running = _t != null;
    final at = running
        ? breathAt(DateTime.now().millisecondsSinceEpoch - _start!)
        : null;
    final ph = at == null ? null : calmPhases[at.$1];
    // the circle grows on شهيق, stays on احبس and shrinks on زفير
    final scale = ph == null || ph.$1 == 'out' ? .5 : 1.0;
    return Container(
      key: breathKey,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border),
        gradient: const RadialGradient(
          radius: .9,
          center: Alignment(0, -.35),
          colors: [AppColors.greenLight, AppColors.card],
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            width: 210,
            height: 210,
            child: Stack(
              alignment: Alignment.center,
              children: [
                for (final f in const [1.0, .82, .64])
                  FractionallySizedBox(
                    widthFactor: f,
                    heightFactor: f,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.green.withValues(alpha: .18),
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                AnimatedScale(
                  scale: scale,
                  duration: Duration(milliseconds: ph?.$3 ?? 1200),
                  curve: Curves.easeInOut,
                  child: Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF2F8F5B), AppColors.greenDark],
                      ),
                      boxShadow: [
                        if (ph != null && ph.$1 != 'out')
                          BoxShadow(
                            color: AppColors.green.withValues(alpha: .18),
                            spreadRadius: 22,
                          ),
                      ],
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ph?.$2 ?? 'جاهز؟',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (at != null)
                      Text(
                        '${at.$3}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: AppColors.chip,
              color: AppColors.green,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: running
                ? OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.red,
                      side: BorderSide(
                        color: AppColors.red.withValues(alpha: .5),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _toggleBreath,
                    icon: const AkIcon(Icons.stop),
                    label: const Text('إيقاف'),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () {
                      progress = 0;
                      _toggleBreath();
                    },
                    icon: const Icon(Icons.air),
                    label: const Text('ابدأ التمرين'),
                  ),
          ),
        ],
      ),
    );
  }
}

// a few soft stars over the prayer
class _Night extends CustomPainter {
  const _Night();
  @override
  void paint(Canvas canvas, Size size) {
    var seed = 5;
    double r() {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    }

    final p = Paint();
    for (var i = 0; i < 40; i++) {
      p.color = Colors.white.withValues(alpha: .08 + r() * .3);
      canvas.drawCircle(
        Offset(r() * size.width, r() * size.height * .8),
        .6 + r() * 1.4,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
