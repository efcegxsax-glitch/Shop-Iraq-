import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/hijri.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';

// روحانيات, the website's js/dhikr.js: prayer beads, the daily istighfar
// goal, duas, deeds that ease the soul (with the guided breathing) and
// Ramadan (daily checklist and the 30-part Quran tracker). Kept on the phone
// under isp:dk:<uid> in the website's own format. The panel can switch the
// page off (siteConfig/features/dhikr = false).

const dhikrList = [
  ('istighfar', 'أستغفر الله وأتوب إليه', 100),
  ('subhan', 'سبحان الله', 33),
  ('hamd', 'الحمد لله', 33),
  ('akbar', 'الله أكبر', 34),
  ('tahlil', 'لا إله إلا الله', 100),
  ('hawqala', 'لا حول ولا قوة إلا بالله', 33),
  ('salawat', 'اللهم صل على محمد وآل محمد', 100),
  ('subhanbi', 'سبحان الله وبحمده سبحان الله العظيم', 100),
];
const _verses = [
  ('ألا بذكر الله تطمئن القلوب', 'الرعد 28'),
  ('فإن مع العسر يسرا، إن مع العسر يسرا', 'الشرح 5-6'),
  ('لا يكلف الله نفسا إلا وسعها', 'البقرة 286'),
  ('ومن يتوكل على الله فهو حسبه', 'الطلاق 3'),
  ('ولا تيأسوا من روح الله', 'يوسف 87'),
  ('وما توفيقي إلا بالله عليه توكلت وإليه أنيب', 'هود 88'),
  ('واصبر وما صبرك إلا بالله', 'النحل 127'),
  ('ادعوني أستجب لكم', 'غافر 60'),
];
const _duas = [
  (
    'study',
    'للدراسة والامتحان',
    Icons.school_outlined,
    [
      (
        'رب اشرح لي صدري، ويسر لي أمري، واحلل عقدة من لساني، يفقهوا قولي',
        'طه 25-28',
      ),
      ('رب زدني علما', 'طه 114'),
      (
        'اللهم لا سهل إلا ما جعلته سهلا، وأنت تجعل الحزن إذا شئت سهلا',
        'دعاء مأثور',
      ),
      ('وما توفيقي إلا بالله عليه توكلت وإليه أنيب', 'هود 88'),
    ],
  ),
  (
    'worry',
    'للهم والضيق',
    Icons.cloud_outlined,
    [
      ('لا إله إلا أنت سبحانك إني كنت من الظالمين', 'الأنبياء 87'),
      (
        'اللهم إني أعوذ بك من الهم والحزن، والعجز والكسل',
        'دعاء مأثور عن النبي (ص)',
      ),
      ('يا حي يا قيوم برحمتك أستغيث', 'دعاء مأثور عن النبي (ص)'),
      ('حسبنا الله ونعم الوكيل', 'آل عمران 173'),
      ('وأفوض أمري إلى الله إن الله بصير بالعباد', 'غافر 44'),
    ],
  ),
  (
    'peace',
    'للطمأنينة والثبات',
    Icons.favorite_border,
    [
      (
        'ربنا لا تزغ قلوبنا بعد إذ هديتنا وهب لنا من لدنك رحمة إنك أنت الوهاب',
        'آل عمران 8',
      ),
      ('حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم', 'التوبة 129'),
      ('ربنا أفرغ علينا صبرا وتوفنا مسلمين', 'الأعراف 126'),
      ('رب إني لما أنزلت إلي من خير فقير', 'القصص 24'),
    ],
  ),
  (
    'family',
    'للأهل والخير',
    Icons.people_outline,
    [
      ('رب ارحمهما كما ربياني صغيرا', 'الإسراء 24'),
      (
        'ربنا آتنا في الدنيا حسنة وفي الآخرة حسنة وقنا عذاب النار',
        'البقرة 201',
      ),
      ('رب أوزعني أن أشكر نعمتك التي أنعمت علي وعلى والدي', 'النمل 19'),
      ('ربنا تقبل منا إنك أنت السميع العليم', 'البقرة 127'),
    ],
  ),
];
const _calm = [
  (
    'breathe',
    'تنفّس وذكر',
    Icons.air,
    'دقيقتين: تاخذ نفس ويا "سبحان الله"، تثبت ويا "الحمد لله"، وتطلعه بهدوء ويا "الله أكبر". يهدي القلب قبل الدراسة أو الامتحان.',
    'breathe',
  ),
  (
    'istighfar',
    '100 استغفار',
    Icons.auto_awesome,
    'الاستغفار يريح القلب ويفتح الأبواب. خلّصها بالمسبحة.',
    'istighfar',
  ),
  (
    'wudu',
    'توضّا',
    Icons.water_drop_outlined,
    'الماي البارد والوضوء يجددون نشاطك ويهدون أعصابك.',
    '',
  ),
  (
    'pray',
    'صلّي ركعتين بهدوء',
    Icons.wb_twilight,
    'خذلك دقايق بعيد عن التلفون، وحجي ويا الله باللي بقلبك.',
    '',
  ),
  (
    'sharh',
    'اقرأ سورة الشرح',
    Icons.menu_book_outlined,
    'سورة قصيرة نزلت لتطمين القلب.',
    'sharh',
  ),
  (
    'sadaqa',
    'تصدّق ولو بالقليل',
    Icons.volunteer_activism_outlined,
    'الصدقة تريح النفس قبل ما تفيد غيرك.',
    '',
  ),
  (
    'parents',
    'اسأل على أهلك',
    Icons.phone_outlined,
    'كلمة حلوة لأمك أو أبوك تفرق ويا يومك ويومهم.',
    '',
  ),
  (
    'walk',
    'امشِ وتأمل',
    Icons.directions_walk,
    'عشر دقايق مشي وتفكر بخلق الله تصفّي الذهن.',
    '',
  ),
  (
    'kind',
    'كلمة طيبة وابتسامة',
    Icons.sentiment_satisfied_alt,
    'الكلمة الطيبة صدقة، وأول من يرتاح بيها انت.',
    '',
  ),
];
const _sharh = [
  'ألم نشرح لك صدرك', 'ووضعنا عنك وزرك', 'الذي أنقض ظهرك', 'ورفعنا لك ذكرك', //
  'فإن مع العسر يسرا', 'إن مع العسر يسرا', 'فإذا فرغت فانصب', 'وإلى ربك فارغب',
];
const _rmdDay = [
  ('fast', 'صمت اليوم', Icons.nightlight_outlined),
  ('quran', 'قريت جزء من القرآن', Icons.menu_book_outlined),
  ('prayer', 'صليت بوقتها', Icons.wb_twilight),
  ('dua', 'دعيت عند الإفطار', Icons.back_hand_outlined),
  ('give', 'تصدقت أو فطّرت صائم', Icons.volunteer_activism_outlined),
  ('family', 'ساعدت أهلي', Icons.home_outlined),
];
const _rmdDeeds = [
  (
    'الصيام بحفظ اللسان والعين',
    'مو بس عن الأكل، حتى عن الكلام الجارح والغيبة.',
  ),
  ('ختمة القرآن', 'جزء باليوم يخلصلك ختمة كاملة بالشهر. علّمها تحت.'),
  ('الصلاة وقيام الليل', 'ركعات بالليل ولو قليلة، والقلب حاضر.'),
  ('الدعاء', 'للصائم دعوة ما ترد، خصوصاً وقت الإفطار.'),
  ('الصدقة وإفطار الصائم', 'ولو بتمرة أو كوب ماي.'),
  ('صلة الرحم', 'زور أهلك وأقاربك، واتصل بالبعيدين.'),
  ('السحور', 'ولو بتمرة وماي، يقويك على الصيام والدراسة.'),
  ('العشر الأواخر وليلة القدر', 'اجتهد بيها بالدعاء والعبادة، خير من ألف شهر.'),
];
const _rmdDuas = [
  ('اللهم لك صمت وعلى رزقك أفطرت', 'دعاء الإفطار، مأثور'),
  ('اللهم إنك عفو تحب العفو فاعف عني', 'دعاء ليلة القدر، مأثور عن النبي (ص)'),
  ('ربنا تقبل منا إنك أنت السميع العليم', 'البقرة 127'),
];

int _int(Object? v) => v is num ? v.toInt() : 0;

/// The saved state, in the website's shape:
/// {mode, cur, rounds, total:{k:n}, days:{date:{k:n}}, deeds:{date:[k]}, rmd:{year:{days:{d:[k]}, juz:[bool]}}}
class DhikrData {
  String mode = 'istighfar';
  int cur = 0, rounds = 0;
  Map<String, int> total = {};
  Map<String, Map<String, int>> days = {};
  Map<String, List<String>> deeds = {};
  Map<String, dynamic> rmd = {};

  DhikrData();

  factory DhikrData.fromJson(Object? j) {
    final o = DhikrData();
    if (j is! Map) return o;
    if (dhikrList.any((x) => x.$1 == j['mode'])) o.mode = j['mode'];
    o.cur = _int(j['cur']);
    o.rounds = _int(j['rounds']);
    if (j['total'] is Map) {
      (j['total'] as Map).forEach((k, v) => o.total['$k'] = _int(v));
    }
    if (j['days'] is Map) {
      (j['days'] as Map).forEach((d, v) {
        if (v is Map) {
          o.days['$d'] = {for (final e in v.entries) '${e.key}': _int(e.value)};
        }
      });
    }
    if (j['deeds'] is Map) {
      (j['deeds'] as Map).forEach((d, v) {
        if (v is List) o.deeds['$d'] = [for (final x in v) '$x'];
      });
    }
    if (j['rmd'] is Map) o.rmd = Map<String, dynamic>.from(j['rmd']);
    return o;
  }

  Map<String, dynamic> toJson() {
    // the website keeps 30 days of counts and 7 days of deeds
    final keep = (days.keys.toList()..sort()).reversed.take(30).toSet();
    days.removeWhere((k, _) => !keep.contains(k));
    final keepD = (deeds.keys.toList()..sort()).reversed.take(7).toSet();
    deeds.removeWhere((k, _) => !keepD.contains(k));
    return {
      'mode': mode,
      'cur': cur,
      'rounds': rounds,
      'total': total,
      'days': days,
      'deeds': deeds,
      'rmd': rmd,
    };
  }

  int get target => dhikrList.firstWhere((x) => x.$1 == mode).$3;

  /// One tap. True when it closed a round.
  bool count(String day) {
    cur++;
    total[mode] = (total[mode] ?? 0) + 1;
    final d = days.putIfAbsent(day, () => {});
    d[mode] = (d[mode] ?? 0) + 1;
    final done = cur % target == 0;
    if (done) rounds++;
    return done;
  }

  void setMode(String k) {
    if (mode == k) return;
    mode = k;
    cur = 0;
    rounds = 0;
  }

  /// Days in a row with some dhikr, today counting only if done.
  int streak(DateTime now) {
    var n = 0;
    for (var i = 0; i < 30; i++) {
      final x = days[dayKey(now.subtract(Duration(days: i)))];
      if (x != null && x.values.any((v) => v > 0)) {
        n++;
      } else if (i > 0) {
        break;
      }
    }
    return n;
  }

  Map<String, dynamic> ramadanYear(String y) {
    final r = rmd[y] is Map
        ? Map<String, dynamic>.from(rmd[y])
        : <String, dynamic>{};
    r['days'] = r['days'] is Map
        ? Map<String, dynamic>.from(r['days'])
        : <String, dynamic>{};
    r['juz'] = r['juz'] is List ? List<dynamic>.from(r['juz']) : <dynamic>[];
    rmd[y] = r;
    return r;
  }
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

/// A dome with a crescent, two minarets and a few stars.
class _Dome extends CustomPainter {
  const _Dome();
  @override
  void paint(Canvas c, Size s) {
    final f = Paint()..color = Colors.white.withValues(alpha: .07);
    final cx = s.width / 2;
    // dome
    final top = 40.0;
    final dome = Path()
      ..moveTo(cx - 60, top + 62)
      ..quadraticBezierTo(cx - 62, top + 8, cx, top)
      ..quadraticBezierTo(cx + 62, top + 8, cx + 60, top + 62)
      ..close();
    c.drawPath(dome, f);
    c.drawRect(Rect.fromLTWH(cx - 72, top + 60, 144, 8), f);
    // minarets
    for (final x in [cx - 100, cx + 100]) {
      c.drawRect(Rect.fromLTWH(x - 6, top + 10, 12, 58), f);
      c.drawPath(
        Path()
          ..moveTo(x - 8, top + 12)
          ..lineTo(x, top - 6)
          ..lineTo(x + 8, top + 12)
          ..close(),
        f,
      );
    }
    // crescent on the dome
    final g = Paint()..color = _gold.withValues(alpha: .75);
    c.drawCircle(Offset(cx, top - 10), 7, g);
    c.drawCircle(
      Offset(cx + 3.5, top - 12),
      6,
      Paint()..color = const Color(0xFF123E28),
    );
    // stars
    final st = Paint()..color = _gold.withValues(alpha: .5);
    for (final p in const [
      (.08, .2),
      (.2, .45),
      (.86, .14),
      (.93, .5),
      (.72, .3),
      (.3, .12),
      (.6, .08),
    ]) {
      c.drawCircle(Offset(s.width * p.$1, s.height * p.$2), 1.6, st);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

class DhikrPage extends StatefulWidget {
  final DateTime? today; // for tests
  const DhikrPage({super.key, this.today});

  @override
  State<DhikrPage> createState() => _DhikrPageState();
}

class _DhikrPageState extends State<DhikrPage> {
  DhikrData o = DhikrData();
  bool ready = false, off = false;
  String tab = 'beads', dua = 'study';
  String? calmShow; // 'breathe' or 'sharh'
  bool doneFlash = false;
  Timer? _breath;
  int _bStep = 0, _bLeft = 10;

  DateTime get _now => widget.today ?? DateTime.now();
  String get _today => dayKey(_now);
  String get _key => 'isp:dk:${Auth.instance.uid ?? 'guest'}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _breath?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    try {
      o = DhikrData.fromJson(jsonDecode(p.getString(_key) ?? 'null'));
    } catch (_) {}
    if (mounted) setState(() => ready = true);
    try {
      final f = await Rtdb.instance.cached('siteConfig/features/dhikr');
      if (f == false && mounted) setState(() => off = true);
    } catch (_) {}
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(o.toJson()));
  }

  void _tab(String t) {
    _stopBreath();
    setState(() {
      tab = t;
      calmShow = null;
    });
  }

  void _count() {
    final done = o.count(_today);
    _save();
    if (done) {
      HapticFeedback.heavyImpact();
      setState(() => doneFlash = true);
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => doneFlash = false);
      });
    } else {
      HapticFeedback.selectionClick();
      setState(() {});
    }
  }

  Future<void> _reset() async {
    if (o.cur == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تصفّر العداد؟'),
        content: const Text('العدد الكلي ما يتأثر.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('صفّر'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      o.cur = 0;
      o.rounds = 0;
    });
    _save();
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  void _copy(String t) {
    Clipboard.setData(ClipboardData(text: t));
    _toast('انسخ الدعاء');
  }

  void _toggleDeed(String k) {
    final l = o.deeds.putIfAbsent(_today, () => []);
    setState(() => l.contains(k) ? l.remove(k) : l.add(k));
    _save();
  }

  // ---------- the breathing exercise: in 4 s, hold 2 s, out 6 s, ten times ----------
  static const _steps = [
    ('خذ نفس', 'سبحان الله', 4000),
    ('اثبت', 'الحمد لله', 2000),
    ('طلّعه بهدوء', 'الله أكبر', 6000),
  ];

  void _startBreath() {
    _stopBreath();
    setState(() {
      calmShow = 'breathe';
      _bStep = 0;
      _bLeft = 10;
    });
    _runBreath();
  }

  void _runBreath() {
    final ms = _steps[_bStep % 3].$3;
    _breath = Timer(Duration(milliseconds: ms), () {
      if (!mounted) return;
      if (_bStep % 3 == 2) _bLeft--;
      if (_bLeft <= 0) {
        _stopBreath();
        final l = o.deeds.putIfAbsent(_today, () => []);
        if (!l.contains('breathe')) l.add('breathe');
        _save();
        setState(() => calmShow = null);
        _toast('أحسنت، قلبك هدأ إن شاء الله');
        return;
      }
      setState(() => _bStep++);
      _runBreath();
    });
  }

  void _stopBreath() {
    _breath?.cancel();
    _breath = null;
  }

  @override
  Widget build(BuildContext context) {
    final v = _verses[int.parse(_today.replaceAll('-', '')) % _verses.length];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : off
          ? Column(
              children: [
                _top(v, tabs: false),
                const Expanded(
                  child: EmptyState(
                    icon: Icons.lock_outline,
                    text: 'هذا القسم مقفول هسه من الإدارة',
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                _top(v),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 14),
                          ...switch (tab) {
                            'duas' => _duasTab(),
                            'calm' => _calmTab(),
                            'ramadan' => _ramadanTab(),
                            _ => _beadsTab(),
                          },
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _top((String, String) v, {bool tabs = true}) => Container(
    padding: EdgeInsets.fromLTRB(
      8,
      MediaQuery.paddingOf(context).top + 6,
      8,
      tabs ? 14 : 22,
    ),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_ink, AppColors.greenDark, AppColors.green],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
    ),
    child: Stack(
      children: [
        const Positioned.fill(child: CustomPaint(painter: _Dome())),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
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
                        'روحانيات',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 50),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    children: [
                      Text(
                        v.$1,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _gold,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        v.$2,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (tabs) ...[
                  const SizedBox(height: 16),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        for (final t in const [
                          ('beads', 'المسبحة', Icons.radio_button_checked),
                          ('duas', 'أدعية', Icons.back_hand_outlined),
                          ('calm', 'تريح النفس', Icons.spa_outlined),
                          ('ramadan', 'رمضان', Icons.nightlight_outlined),
                        ])
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _tab(t.$1),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: tab == t.$1
                                      ? _gold
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      t.$3,
                                      size: 20,
                                      color: tab == t.$1
                                          ? _ink
                                          : Colors.white70,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      t.$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: tab == t.$1
                                            ? _ink
                                            : Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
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
      ],
    ),
  );

  Widget _chip(String label, bool on, VoidCallback tap, {IconData? icon}) =>
      Padding(
        padding: const EdgeInsets.only(left: 6, bottom: 6),
        child: ChoiceChip(
          selected: on,
          showCheckmark: false,
          avatar: icon == null
              ? null
              : AkIcon(icon, size: 17, color: on ? _gold : AppColors.green),
          label: Text(label),
          selectedColor: _ink,
          backgroundColor: AppColors.card,
          labelStyle: TextStyle(
            color: on ? _gold : AppColors.text,
            fontWeight: FontWeight.w700,
          ),
          side: BorderSide(color: on ? _ink : AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          onSelected: (_) => tap(),
        ),
      );

  Widget _bar(String title, String sub, double frac) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _ink,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome, color: _gold, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          sub,
          style: const TextStyle(fontSize: 12.5, color: Colors.white70),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: frac.clamp(0, 1),
            minHeight: 9,
            color: _gold,
            backgroundColor: Colors.white12,
          ),
        ),
      ],
    ),
  );

  Widget _h(String t, [String sub = '']) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Row(
      children: [
        Container(
          width: 5,
          height: 20,
          decoration: BoxDecoration(
            color: AppColors.copper,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: _ink,
            ),
          ),
        ),
        Text(
          sub,
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      ],
    ),
  );

  // ---------- beads ----------
  List<Widget> _beadsTab() {
    final d = dhikrList.firstWhere((x) => x.$1 == o.mode);
    final inRound = o.cur % d.$3;
    final today = o.days[_today] ?? {};
    final isg = today['istighfar'] ?? 0;
    final sumToday = today.values.fold(0, (a, b) => a + b);
    final all = o.total.values.fold(0, (a, b) => a + b);
    return [
      Wrap(
        children: [
          for (final x in dhikrList)
            _chip(x.$2, o.mode == x.$1, () {
              setState(() => o.setMode(x.$1));
              _save();
            }),
        ],
      ),
      const SizedBox(height: 8),
      Center(
        child: GestureDetector(
          onTapDown: (_) => _count(),
          child: SizedBox(
            width: 280,
            height: 280,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(280, 280),
                  painter: BeadsPainter(lit: (inRound / d.$3 * 33).round()),
                ),
                AnimatedOpacity(
                  opacity: doneFlash ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$inRound',
                        style: const TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.w800,
                          color: AppColors.green,
                        ),
                      ),
                      Text(
                        'من ${d.$3}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      SizedBox(
                        width: 170,
                        child: Text(
                          d.$2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedOpacity(
                  opacity: doneFlash ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Text(
                    'تقبّل الله',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.copper,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      Text(
        'اضغط بأي مكان على الدائرة${o.rounds > 0 ? ' · الدورات: ${o.rounds}' : ''}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
      ),
      Center(
        child: TextButton.icon(
          onPressed: _reset,
          icon: const Icon(Icons.refresh),
          label: const Text('صفّر'),
        ),
      ),
      _bar(
        'ورد الاستغفار اليومي',
        isg >= 100
            ? 'كمّلت وردك اليوم، تقبّل الله'
            : 'باقي ${100 - isg} من 100',
        isg / 100,
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          _stat('$sumToday', 'ذكر اليوم'),
          _stat('$all', 'من البداية'),
          _stat('${o.streak(_now)}', 'أيام متتالية'),
        ],
      ),
    ];
  }

  Widget _stat(String v, String l) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              v,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: AppColors.copper,
              ),
            ),
          ),
          Text(
            l,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    ),
  );

  Widget _duaCard(String t, String src) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      border: const BorderDirectional(
        start: BorderSide(color: _gold, width: 4),
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0F0E3522),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            height: 1.7,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                src,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
            IconButton(
              tooltip: 'نسخ',
              onPressed: () => _copy(t),
              icon: const Icon(Icons.copy, size: 18),
            ),
          ],
        ),
      ],
    ),
  );

  // ---------- duas ----------
  List<Widget> _duasTab() {
    final cur = _duas.firstWhere((x) => x.$1 == dua, orElse: () => _duas.first);
    return [
      Wrap(
        children: [
          for (final x in _duas)
            _chip(
              x.$2,
              cur.$1 == x.$1,
              () => setState(() => dua = x.$1),
              icon: x.$3,
            ),
        ],
      ),
      const SizedBox(height: 6),
      for (final x in cur.$4) _duaCard(x.$1, x.$2),
    ];
  }

  // ---------- deeds ----------
  List<Widget> _calmTab() {
    final done = o.deeds[_today] ?? [];
    return [
      _bar(
        'اليوم',
        'سويت ${done.length} من ${_calm.length}',
        done.length / _calm.length,
      ),
      if (calmShow == 'breathe') _breathBox(),
      if (calmShow == 'sharh') _sharhBox(),
      const SizedBox(height: 10),
      for (final c in _calm)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: done.contains(c.$1) ? AppColors.greenLight : AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: AppColors.green.withValues(alpha: .12),
                child: Icon(c.$3, color: AppColors.green),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.$2,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      c.$4,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.5,
                      ),
                    ),
                    if (c.$5.isNotEmpty)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () {
                          if (c.$5 == 'istighfar') {
                            setState(() => o.setMode('istighfar'));
                            _save();
                            _tab('beads');
                          } else if (c.$5 == 'sharh') {
                            _stopBreath();
                            setState(() => calmShow = 'sharh');
                          } else {
                            _startBreath();
                          }
                        },
                        child: Text(
                          c.$5 == 'breathe'
                              ? 'ابدأ'
                              : c.$5 == 'sharh'
                              ? 'اقرأها'
                              : 'افتح المسبحة',
                        ),
                      ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'سويتها',
                isSelected: done.contains(c.$1),
                onPressed: () => _toggleDeed(c.$1),
                icon: const AkIcon(Icons.check),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _breathBox() {
    final s = _steps[_bStep % 3];
    final big = _bStep % 3 != 2;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          AnimatedContainer(
            duration: Duration(milliseconds: s.$3),
            curve: Curves.easeInOut,
            width: big ? 170 : 100,
            height: big ? 170 : 100,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Color(0xFF7FB069), Color(0xFF1C5B3A)],
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              s.$2,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            s.$1,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          Text(
            'باقي $_bLeft مرات',
            style: const TextStyle(color: AppColors.muted),
          ),
          TextButton(
            onPressed: () {
              _stopBreath();
              setState(() => calmShow = null);
            },
            child: const Text('وكّف'),
          ),
        ],
      ),
    );
  }

  Widget _sharhBox() => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        const Text(
          'سورة الشرح',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < _sharh.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '${_sharh[i]} ﴿${i + 1}﴾',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, height: 1.6),
            ),
          ),
        TextButton(
          onPressed: () => setState(() => calmShow = null),
          child: const Text('سد'),
        ),
      ],
    ),
  );

  // ---------- Ramadan ----------
  int? _daysToRamadan() {
    for (var i = 1; i < 400; i++) {
      final x = hijri(_now.add(Duration(days: i)));
      if (x != null && x.m == 9 && x.d == 1) return i;
    }
    return null;
  }

  List<Widget> _ramadanTab() {
    final h = hijri(_now);
    final inR = h != null && h.m == 9;
    final yr = h == null ? 'x' : '${h.y}';
    final r = o.ramadanYear(yr);
    final days = r['days'] as Map<String, dynamic>;
    final juz = r['juz'] as List;
    final ticks = inR
        ? [for (final x in (days['${h.d}'] as List? ?? const [])) '$x']
        : <String>[];
    final left = inR ? null : _daysToRamadan();
    final juzDone = juz.where((x) => x == true).length;
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1E1B4B), Color(0xFF3730A3)],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.nightlight_round,
              color: Color(0xFFFDE68A),
              size: 34,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    inR
                        ? 'رمضان كريم'
                        : (left != null
                              ? 'باقي تقريباً $left يوم على رمضان'
                              : 'شهر رمضان'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    inR
                        ? 'اليوم ${h.d} من رمضان ${h.y} حسب التقويم'
                        : 'حسب التقويم، والبداية تتحدد بالرؤية',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (inR) ...[
        _h('يومي برمضان', '${ticks.length} من ${_rmdDay.length}'),
        Wrap(
          children: [
            for (final x in _rmdDay)
              _chip(x.$2, ticks.contains(x.$1), () {
                final l = [...ticks];
                l.contains(x.$1) ? l.remove(x.$1) : l.add(x.$1);
                setState(() => days['${h.d}'] = l);
                _save();
              }, icon: x.$3),
          ],
        ),
      ],
      _h('ختمتي', '$juzDone من 30 جزء'),
      GridView.count(
        crossAxisCount: 6,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        children: [
          for (var i = 0; i < 30; i++)
            Builder(
              builder: (_) {
                final on = i < juz.length && juz[i] == true;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    while (juz.length <= i) {
                      juz.add(null);
                    }
                    setState(() => juz[i] = !on);
                    _save();
                    if (juz.where((x) => x == true).length == 30) {
                      _toast('ختمت القرآن، تقبّل الله منك');
                    }
                  },
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: on ? AppColors.green : AppColors.chip,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: on ? Colors.white : AppColors.text,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      _h('أعمال الشهر'),
      for (final x in _rmdDeeds)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.star_outline, color: AppColors.copper),
          title: Text(
            x.$1,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(x.$2),
        ),
      _h('أدعية رمضان'),
      for (final x in _rmdDuas) _duaCard(x.$1, x.$2),
    ];
  }
}

/// 33 beads on a ring; the first [lit] are filled, the next one ringed.
class BeadsPainter extends CustomPainter {
  final int lit;
  BeadsPainter({required this.lit});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero),
        r = size.width * 0.42,
        br = size.width * 0.033;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.border,
    );
    for (var i = 0; i < 33; i++) {
      final a = i / 33 * 2 * pi - pi / 2;
      final p = c + Offset(cos(a), sin(a)) * r;
      final on = i < lit;
      canvas.drawCircle(
        p,
        br,
        Paint()..color = on ? AppColors.green : const Color(0xFFE7DDD0),
      );
      if (i == lit % 33) {
        canvas.drawCircle(
          p,
          br + 3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = AppColors.copper,
        );
      }
    }
  }

  @override
  bool shouldRepaint(BeadsPainter old) => old.lit != lit;
}
