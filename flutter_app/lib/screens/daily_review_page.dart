// مراجعة اليوم: the round itself (data/daily_review.dart picks it). A
// notebook question is answered by picking (marked here, with the
// notebook's points) or, when it has no choices, by showing the answer and
// saying if it was known; a card is flipped and rated. The end shows the
// result, the streak and the subjects to work on.
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/cards_store.dart';
import '../data/daily_review.dart';
import '../data/mistakes.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'board_page.dart';
import 'tutor_page.dart';

const _gold = Color(0xFFE9C987);

num _n(Object? v) => v is num ? v : 0;

class DailyReviewPage extends StatefulWidget {
  const DailyReviewPage({super.key});
  @override
  State<DailyReviewPage> createState() => _DailyReviewPageState();
}

class _DailyReviewPageState extends State<DailyReviewPage>
    with SingleTickerProviderStateMixin {
  List<DrItem> items = [];
  List<Map<String, dynamic>> mk = [];
  KdData? kd;
  bool ready = false, finished = false, paid = false;
  int i = 0, right = 0, pts = 0, left = 0, streak = 0;
  final start = DateTime.now();
  // the current item's state
  int? pick;
  bool shown = false; // answer shown / card flipped
  ({bool right, bool done, int days, int pts})? res;
  late final flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    flip.dispose();
    _pay();
    super.dispose();
  }

  Future<void> _load() async {
    mk = await Mistakes.instance.list();
    kd = await KdStore.instance.load();
    items = drPick(
      mk,
      kd!.cardsOf(null),
      DateTime.now().millisecondsSinceEpoch,
    );
    if (mounted) setState(() => ready = true);
  }

  DrItem? get _it => i < items.length ? items[i] : null;
  Map<String, dynamic>? _mk(String id) =>
      mk.where((x) => '${x['id']}' == id).firstOrNull;
  Map? _kd(String id) => kd?.cards[id];

  // ------------- answering
  Future<void> _pick(int j) async {
    final it = _it;
    final x = it == null ? null : _mk(it.id);
    if (x == null || res != null) return;
    final ok = j == (x['a'] as int);
    final g = mkGrade(x, ok, pick: ok ? null : j);
    var p = 0;
    if (ok) {
      p = await Mistakes.instance.takePoints(
        mkPtsRight + (g.done ? mkPtsDone : 0),
      );
      right++;
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
    if (g.done) left++;
    pts += p;
    await Mistakes.instance.store(mk);
    if (mounted) {
      setState(() {
        pick = j;
        res = (right: ok, done: g.done, days: g.days, pts: p);
      });
    }
  }

  Future<void> _self(bool ok) async {
    final it = _it;
    final x = it == null ? null : _mk(it.id);
    if (x == null || res != null) return;
    final g = mkGrade(x, ok);
    if (ok) right++;
    if (g.done) left++;
    await Mistakes.instance.store(mk);
    if (mounted) {
      setState(() => res = (right: ok, done: g.done, days: g.days, pts: 0));
    }
  }

  void _flip() {
    if (shown) return;
    HapticFeedback.selectionClick();
    flip.forward();
    setState(() => shown = true);
  }

  Future<void> _rate(bool ok) async {
    final it = _it, d = kd;
    final c = it == null ? null : _kd(it.id);
    if (c == null || d == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    kdRate(c, ok ? 'ok' : 'bad', now);
    final today = dayKey(DateTime.now());
    d.days[today] = _n(d.days[today]) + 1;
    KdStore.instance.save({
      'cards/${it!.id}': c,
      'days/$today': d.days[today]!,
    });
    if (ok) right++;
    _next();
  }

  void _next() {
    setState(() {
      i++;
      pick = null;
      shown = false;
      res = null;
      flip.value = 0;
    });
    if (i >= items.length) _end();
  }

  Future<void> _end() async {
    streak = await DailyReview.instance.markDone();
    _pay();
    DailyReview.instance.refresh();
    if (mounted) setState(() => finished = true);
  }

  void _pay() {
    if (paid || i == 0 || !Auth.instance.signedIn) return;
    paid = true;
    final p = Points.instance;
    if (pts > 0) {
      p.add(pts).then((v) {
        if (v != null) {
          p.logActivity(points: pts, studySessions: i >= 3 ? 1 : 0);
        }
      });
    } else if (i >= 3) {
      p.logActivity(studySessions: 1);
    }
  }

  // ------------- building
  @override
  Widget build(BuildContext context) {
    if (finished) return _endPage();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: !ready || (items.isNotEmpty && _it == null)
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
            ? _nothing()
            : Column(
                children: [
                  _top(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                      child: _it!.kind == 'mk' ? _mkView() : _kdView(),
                    ),
                  ),
                  _bottom(),
                ],
              ),
      ),
    );
  }

  Widget _top() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 18, 10),
    child: Row(
      children: [
        IconButton(
          key: const Key('dr-close'),
          icon: const Icon(Icons.close_rounded),
          tooltip: 'سد',
          onPressed: () => Navigator.pop(context),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (i + 1) / items.length),
              duration: const Duration(milliseconds: 400),
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 10,
                backgroundColor: AppColors.border,
                color: AppColors.green,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '${i + 1}/${items.length}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.muted,
          ),
        ),
      ],
    ),
  );

  Widget _chip(String t, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      t,
      style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12.5),
    ),
  );

  BoxDecoration get _card => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: AppColors.border),
  );

  Widget _mkView() {
    final x = _mk(_it!.id);
    if (x == null) return const SizedBox.shrink();
    final s = '${x['s'] ?? ''}'.trim();
    final days =
        ((DateTime.now().millisecondsSinceEpoch - _n(x['at'])) / 86400000)
            .floor();
    final choice = mkIsChoice(x);
    final ch = choice ? [for (final c in x['ch'] as List) '$c'] : <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            _chip('من دفتر غلطاتك', AppColors.copperLight, AppColors.copper),
            _chip(s.isEmpty ? 'عام' : s, AppColors.greenLight, AppColors.green),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          days <= 0
              ? 'غلطت بيه اليوم'
              : days == 1
              ? 'غلطت بيه البارحة'
              : 'غلطت بيه قبل $days أيام',
          style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: _card,
          child: Text(
            '${x['q'] ?? ''}'.isEmpty ? 'سؤال بالصورة' : '${x['q']}',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              height: 1.6,
              color: AppColors.text,
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (choice)
          for (var j = 0; j < ch.length; j++) _opt(x, ch, j)
        else if (shown || res != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              '${x['ans'] ?? ''}'.isEmpty
                  ? 'تذكر الحل وكول لنفسك بصراحة: عرفته؟'
                  : '${x['ans']}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15.5,
                height: 1.6,
              ),
            ),
          ),
        if (res != null) ...[const SizedBox(height: 6), _result(x)],
      ],
    );
  }

  Widget _opt(Map x, List<String> ch, int j) {
    final a = x['a'] as int, r = res;
    final isA = r != null && j == a, isBad = r != null && j == pick && j != a;
    final c = isA
        ? AppColors.green
        : isBad
        ? AppColors.red
        : AppColors.border;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: isA
            ? const Color(0xFFF4FAF6)
            : isBad
            ? AppColors.alertBg
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: Key('dr-opt-$j'),
          borderRadius: BorderRadius.circular(16),
          onTap: r == null ? () => _pick(j) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c, width: isA || isBad ? 2.2 : 1.4),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: isA
                      ? AppColors.green
                      : isBad
                      ? AppColors.red
                      : AppColors.chip,
                  child: isA || isBad
                      ? Icon(
                          isA ? Icons.check_rounded : Icons.close_rounded,
                          size: 16,
                          color: Colors.white,
                        )
                      : Text(
                          j < mkLetters.length ? mkLetters[j] : '${j + 1}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.muted,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ch[j],
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _result(Map x) {
    final r = res!;
    final why = '${x['why'] ?? ''}';
    final when = r.done
        ? 'ثبت، وطلع من الدفتر.'
        : r.right
        ? 'يرجعلك بعد ${r.days} ${r.days == 1 ? 'يوم' : 'أيام'} للتثبيت.'
        : 'يرجعلك باجر.';
    return Container(
      key: const Key('dr-result'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: r.right ? AppColors.greenLight : AppColors.alertBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                r.right ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: r.right ? AppColors.green : AppColors.red,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                r.right ? (r.pts > 0 ? 'صح! +${r.pts} نقطة' : 'صح!') : 'مو هذا',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: r.right ? AppColors.green : AppColors.red,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [if (why.isNotEmpty) why, when].join(' '),
            style: const TextStyle(fontSize: 13.5, height: 1.5),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('dr-board'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.green,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              onPressed: () => boardForMistake(context, x),
              icon: const Icon(Icons.draw_outlined, size: 18),
              label: const Text(
                'اشرحه على السبورة',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kdView() {
    final c = _kd(_it!.id);
    if (c == null) return const SizedBox.shrink();
    final dk = kd!.deck('${c['d']}');
    final col = dk?.color ?? AppColors.green;
    Widget face(String label, String text, {bool back = false}) => Container(
      width: double.infinity,
      height: 360,
      padding: const EdgeInsets.all(24),
      decoration: _card.copyWith(
        color: back ? const Color(0xFFFBFAF7) : Colors.white,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: back ? 24 : 22,
                  height: 1.5,
                  color: back ? AppColors.green : AppColors.text,
                ),
              ),
            ),
          ),
          if (!back) ...[
            const SizedBox(height: 16),
            const Text(
              'اضغط حتى تقلبها',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 7,
          children: [
            _chip(
              'من بطاقاتك',
              const Color(0xFFEDE7FB),
              const Color(0xFF6D4BD8),
            ),
            if (dk != null) _chip(dk.name, col.withValues(alpha: .12), col),
          ],
        ),
        const SizedBox(height: 16),
        GestureDetector(
          key: const Key('dr-card'),
          onTap: _flip,
          child: AnimatedBuilder(
            animation: flip,
            builder: (_, _) {
              final v = Curves.easeInOut.transform(flip.value);
              final back = v > .5;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, .0012)
                  ..rotateY(math.pi * v + (back ? math.pi : 0)),
                child: back
                    ? face('الجواب', '${c['b'] ?? ''}', back: true)
                    : face('السؤال', '${c['f'] ?? ''}'),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _btn(
    String key,
    String t,
    Color bg,
    Color fg,
    VoidCallback on, {
    String? sub,
  }) => Expanded(
    child: Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: Key(key),
        borderRadius: BorderRadius.circular(16),
        onTap: on,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Column(
            children: [
              Text(
                t,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  style: TextStyle(
                    color: fg.withValues(alpha: .8),
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _bottom() {
    final it = _it!;
    final List<Widget> row;
    if (it.kind == 'kd') {
      if (!shown) {
        row = [
          _btn('dr-flip', 'اقلب البطاقة', AppColors.green, Colors.white, _flip),
        ];
      } else {
        final b = _n(_kd(it.id)?['box']).toInt();
        final nd = kdDays[math.min(kdMax, b + 1)];
        row = [
          _btn(
            'dr-bad',
            'ما عرفتها',
            AppColors.alertBg,
            AppColors.red,
            () => _rate(false),
            sub: 'ترجع اليوم',
          ),
          const SizedBox(width: 10),
          _btn(
            'dr-ok',
            'عرفتها',
            AppColors.green,
            Colors.white,
            () => _rate(true),
            sub: nd == 1 ? 'ترجع باجر' : 'ترجع بعد $nd أيام',
          ),
        ];
      }
    } else {
      final x = _mk(it.id);
      if (res != null) {
        row = [
          _btn(
            'dr-next',
            i + 1 >= items.length ? 'شوف النتيجة' : 'التالي',
            AppColors.green,
            Colors.white,
            _next,
          ),
        ];
      } else if (x != null && !mkIsChoice(x)) {
        row = !shown
            ? [
                _btn(
                  'dr-show',
                  'اعرض الجواب',
                  AppColors.green,
                  Colors.white,
                  () => setState(() => shown = true),
                ),
              ]
            : [
                _btn(
                  'dr-self-bad',
                  'ما عرفته',
                  AppColors.alertBg,
                  AppColors.red,
                  () => _self(false),
                ),
                const SizedBox(width: 10),
                _btn(
                  'dr-self-ok',
                  'عرفته',
                  AppColors.green,
                  Colors.white,
                  () => _self(true),
                ),
              ];
      } else {
        row = [];
      }
    }
    if (row.isEmpty) return const SizedBox(height: 12);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
      child: Row(children: row),
    );
  }

  Widget _nothing() => Column(
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      const Spacer(),
      const Icon(Icons.task_alt_rounded, size: 72, color: AppColors.green),
      const SizedBox(height: 14),
      const Text(
        'ماكو مراجعة اليوم، عفية عليك',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
      ),
      const SizedBox(height: 6),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 30),
        child: Text(
          'الأسئلة اللي تغلط بيها والبطاقات اللي تسويها ترجعلك هنا بوقتها.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, height: 1.5),
        ),
      ),
      const Spacer(flex: 2),
    ],
  );

  Widget _endPage() {
    final n = items.length;
    final mins = math.max(1, DateTime.now().difference(start).inMinutes);
    final weak = drWeak(mk);
    Widget stat(String v, String l) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(
              v,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: _gold,
                fontWeight: FontWeight.w800,
                fontSize: 26,
              ),
            ),
            Text(
              l,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .75),
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 34, 18, 20),
            children: [
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) =>
                      Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      color: _gold,
                      borderRadius: BorderRadius.circular(34),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 70,
                      color: Color(0xFF123F27),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'خلصت مراجعة اليوم',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 26,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$right من $n صح · $mins ${mins == 1 ? 'دقيقة' : 'دقايق'}',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: .75)),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  stat('+$pts', 'نقطة'),
                  const SizedBox(width: 10),
                  stat('$streak', streak == 1 ? 'يوم' : 'أيام ورا بعض'),
                  const SizedBox(width: 10),
                  stat('$left', 'طلعن من الدفتر'),
                ],
              ),
              if (weak.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'ركز عليها هالأسبوع',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      for (final w in weak)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.trending_down_rounded,
                                size: 18,
                                color: AppColors.red,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  w.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                'غلطت ${w.n} ${w.n <= 10 && w.n > 2 ? 'مرات' : 'مرة'}',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        key: const Key('dr-ask'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.greenLight,
                          foregroundColor: AppColors.green,
                        ),
                        icon: const Icon(Icons.school_outlined),
                        label: const Text('اسأل المعلم الذكي عنها'),
                        onPressed: () => Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TutorPage(
                              initialText:
                                  'عندي ضعف بـ ${weak.map((w) => w.name).join(' و')}. اشرحلي أهم النقاط باختصار، وسويلي 3 أسئلة تدريب.',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: DailyReview.instance,
                builder: (_, _) {
                  final nx = DailyReview.instance.items.length;
                  return Text(
                    nx > 0
                        ? 'باقيلك $nx للمراجعة هسه'
                        : 'الجاي يوصلك بوقته، ارجع باجر',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .8),
                      fontWeight: FontWeight.w700,
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('dr-home'),
                style: FilledButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: const Color(0xFF123F27),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('رجوع للرئيسية'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card on the home page.
class DailyReviewCard extends StatefulWidget {
  const DailyReviewCard({super.key});
  @override
  State<DailyReviewCard> createState() => _DailyReviewCardState();
}

class _DailyReviewCardState extends State<DailyReviewCard>
    with WidgetsBindingObserver {
  final d = DailyReview.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Auth.instance.addListener(d.refresh);
    d.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) d.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Auth.instance.removeListener(d.refresh);
    super.dispose();
  }

  Future<void> _open() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DailyReviewPage()),
    );
    d.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: d,
    builder: (context, _) {
      if (!d.any) return const SizedBox.shrink();
      final n = d.items.length;
      final chips = [
        if (d.mkDue > 0) '${d.mkDue} من غلطاتك',
        if (d.kdDue > 0) '${d.kdDue} ${d.kdDue == 1 ? 'بطاقة' : 'بطاقات'}',
      ];
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Material(
          key: const Key('dr-home-card'),
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: n > 0 ? _open : null,
            child: Ink(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [
                    Color(0xFF0F3523),
                    AppColors.greenDark,
                    AppColors.green,
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 70,
                        height: 70,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: n > 0 ? 1 : (d.doneToday ? 1 : 0),
                                strokeWidth: 7,
                                strokeCap: StrokeCap.round,
                                backgroundColor: Colors.white.withValues(
                                  alpha: .15,
                                ),
                                color: _gold,
                              ),
                            ),
                            n > 0
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '$n',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 21,
                                          height: 1,
                                        ),
                                      ),
                                      Text(
                                        n == 1 ? 'سؤال' : 'أسئلة',
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: .7,
                                          ),
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  )
                                : const Icon(
                                    Icons.check_rounded,
                                    color: _gold,
                                    size: 32,
                                  ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'مراجعة اليوم',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 20,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              n > 0
                                  ? '${drMinutes(n)} ${drMinutes(n) == 1 ? 'دقيقة' : 'دقايق'} تقريباً'
                                  : 'ماكو مراجعة اليوم، عفية عليك',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .75),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (d.streak > 0)
                        Row(
                          children: [
                            const Icon(
                              Icons.local_fire_department_rounded,
                              color: _gold,
                              size: 18,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${d.streak} ${d.streak == 1 ? 'يوم' : 'أيام'}',
                              style: const TextStyle(
                                color: _gold,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (n > 0) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final c in chips)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              c,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: _gold,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Text(
                        'ابدي المراجعة',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF123F27),
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
