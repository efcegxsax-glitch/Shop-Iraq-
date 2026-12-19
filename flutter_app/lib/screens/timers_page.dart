import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'daily_pages.dart';
import 'timer_page.dart';

// المؤقتات: every timer in one place, and ساعة الحصاد, a plain study timer:
// pick the minutes, and every 20 minutes studied gives one point.
// No checks: leave the page, put the phone down, pause for a rest and carry
// on. It lives in memory only, so closing the app from the recent apps
// starts it from zero.

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

/// Minutes for one point.
const harvestBlock = 20;

/// What ساعة الحصاد sends when a block or the session is done (tests swap it).
typedef HarvestSink = Future<void> Function({
  int points,
  int minutes,
  bool done,
});

Future<void> _sendToAccount({
  int points = 0,
  int minutes = 0,
  bool done = false,
}) async {
  if (!Auth.instance.signedIn) return;
  if (points > 0) await Points.instance.add(points);
  await Points.instance.logActivity(
    points: points,
    minutes: minutes,
    studySessions: done ? 1 : 0,
  );
}

/// The running session, shared by every page; nothing is saved to disk.
class HarvestClock extends ChangeNotifier {
  HarvestClock._();
  static final instance = HarvestClock._();

  @visibleForTesting
  HarvestSink sink = _sendToAccount;

  /// For tests: the clock in milliseconds.
  @visibleForTesting
  int Function() now = () => DateTime.now().millisecondsSinceEpoch;

  int goal = 0; // minutes; 0 = no session
  int _acc = 0; // ms counted before the last start
  int? _from; // when it was started or resumed
  int harvested = 0; // points given in this session
  int _loggedMin = 0; // minutes already sent
  bool finished = false;
  Timer? _tick;

  bool get active => goal > 0 && !finished;
  bool get running => _from != null;
  int get elapsedMs {
    final e = _acc + (_from == null ? 0 : now() - _from!);
    return math.min(e, goal * 60000);
  }

  int get leftMs => math.max(0, goal * 60000 - elapsedMs);
  double get progress => goal == 0 ? 0 : elapsedMs / (goal * 60000);

  /// Points the whole session gives.
  int get total => goal ~/ harvestBlock;

  /// Milliseconds until the next point, or null when no more points.
  int? get nextMs {
    final next = (harvested + 1) * harvestBlock * 60000;
    if (next > goal * 60000) return null;
    return math.max(0, next - elapsedMs);
  }

  void start(int minutes) {
    goal = minutes;
    _acc = 0;
    harvested = 0;
    _loggedMin = 0;
    finished = false;
    _from = now();
    _run();
    notifyListeners();
  }

  void pause() {
    if (_from == null) return;
    _acc += now() - _from!;
    _from = null;
    _tick?.cancel();
    check();
    notifyListeners();
  }

  void resume() {
    if (!active || _from != null) return;
    _from = now();
    _run();
    notifyListeners();
  }

  /// Ends the session: the minutes studied still count, the points too.
  Future<void> stop() async {
    if (_from != null) {
      _acc += now() - _from!;
      _from = null;
    }
    _tick?.cancel();
    await _settle(end: true);
    goal = 0;
    finished = false;
    notifyListeners();
  }

  /// Back to the start screen after a finished session.
  void clear() {
    goal = 0;
    finished = false;
    notifyListeners();
  }

  void _run() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => check());
  }

  /// Gives the points that are due and ends the session at its goal.
  @visibleForTesting
  void check() {
    if (goal == 0 || finished) return;
    final due = elapsedMs ~/ (harvestBlock * 60000);
    if (due > harvested || elapsedMs >= goal * 60000) {
      if (elapsedMs >= goal * 60000) {
        _acc = goal * 60000;
        _from = null;
        _tick?.cancel();
        finished = true;
      }
      _settle(end: finished);
    }
    notifyListeners();
  }

  Future<void> _settle({bool end = false}) async {
    final due = math.min(total, elapsedMs ~/ (harvestBlock * 60000));
    final pts = due - harvested;
    harvested = math.max(harvested, due);
    // whole blocks are sent as they come; the rest when the session ends
    final mins = end ? elapsedMs ~/ 60000 : due * harvestBlock;
    final m = mins - _loggedMin;
    _loggedMin = math.max(_loggedMin, mins);
    if (pts > 0 || m > 0) {
      try {
        await sink(
          points: math.max(0, pts),
          minutes: math.max(0, m),
          done: end && mins > 0,
        );
      } catch (_) {}
    }
  }

  @visibleForTesting
  void reset() {
    _tick?.cancel();
    goal = 0;
    _acc = 0;
    _from = null;
    harvested = 0;
    _loggedMin = 0;
    finished = false;
    sink = _sendToAccount;
    now = () => DateTime.now().millisecondsSinceEpoch;
  }
}

String _mmss(int ms) {
  final s = (ms / 1000).ceil();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

Widget _backRow(BuildContext context, String title, String sub) => Row(
  children: [
    IconButton(
      tooltip: 'رجوع',
      onPressed: () => Navigator.maybePop(context),
      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
    ),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
        ],
      ),
    ),
  ],
);

BoxDecoration _topDec() => const BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [_ink, AppColors.greenDark, AppColors.green],
  ),
  borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
);

// ============================ the hub ============================

class TimersPage extends StatelessWidget {
  const TimersPage({super.key});

  void _go(BuildContext c, Widget p) =>
      Navigator.of(c).push(MaterialPageRoute(builder: (_) => p));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
            6,
            MediaQuery.paddingOf(context).top + 6,
            12,
            22,
          ),
          decoration: _topDec(),
          child: Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _Clocks())),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: _backRow(
                    context,
                    'المؤقتات',
                    'كل مؤقتات الدراسة بمكان واحد',
                  ),
                ),
              ),
            ],
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
              child: ListenableBuilder(
                listenable: HarvestClock.instance,
                builder: (context, _) {
                  final h = HarvestClock.instance;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Card(
                        icon: Icons.grass_rounded,
                        title: 'ساعة الحصاد',
                        sub: h.active
                            ? '${h.running ? 'شغالة' : 'متوقفة'} · باقي ${_mmss(h.leftMs)} · حصدت ${h.harvested}'
                            : 'اختار شكد تدرس، وكل $harvestBlock دقيقة تحصد نقطة',
                        badge: 'جديد',
                        hero: true,
                        onTap: () => _go(context, const HarvestPage()),
                      ),
                      _Card(
                        icon: Icons.timer_rounded,
                        title: 'المؤقت',
                        sub: 'بومودورو، عد تنازلي، ساعة توقيت وإحصائيات',
                        onTap: () => _go(context, const TimerPage()),
                      ),
                      _Card(
                        icon: Icons.phonelink_erase_rounded,
                        title: 'وضع التركيز',
                        sub: 'لا تلمس الهاتف: كمّل الجلسة واكسب نقاطها',
                        onTap: () => _go(context, const FocusPage()),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final String? badge;
  final bool hero;
  final VoidCallback onTap;
  const _Card({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.badge,
    this.hero = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: hero ? _ink : AppColors.card,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: hero ? null : Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: hero ? 58 : 50,
                height: hero ? 58 : 50,
                decoration: BoxDecoration(
                  color: hero ? _gold : AppColors.greenLight,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  icon,
                  color: hero ? _ink : AppColors.green,
                  size: hero ? 32 : 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: hero ? 18 : 16,
                              color: hero ? Colors.white : _ink,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.copper,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              badge!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.5,
                        color: hero ? Colors.white70 : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left, color: hero ? _gold : AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

// ============================ ساعة الحصاد ============================

class HarvestPage extends StatefulWidget {
  const HarvestPage({super.key});
  @override
  State<HarvestPage> createState() => _HarvestPageState();
}

class _HarvestPageState extends State<HarvestPage> {
  int pick = 60;
  final h = HarvestClock.instance;
  static const _choices = [20, 40, 60, 90, 120, 180];

  Future<void> _stop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنهي الجلسة؟'),
        content: Text(
          h.harvested > 0
              ? 'نقاطك اللي حصدتها (${h.harvested}) تبقى إلك.'
              : 'باقي ${_mmss(h.nextMs ?? 0)} على أول نقطة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا، أكمل'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إنهاء'),
          ),
        ],
      ),
    );
    if (ok == true) await h.stop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: ListenableBuilder(
      listenable: h,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          _top(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: h.goal == 0 ? _setup() : _session(),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _top() => Container(
    padding: EdgeInsets.fromLTRB(
      6,
      MediaQuery.paddingOf(context).top + 6,
      12,
      22,
    ),
    decoration: _topDec(),
    child: Stack(
      children: [
        const Positioned.fill(child: CustomPaint(painter: _Wheat())),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _backRow(
                  context,
                  'ساعة الحصاد',
                  'كل $harvestBlock دقيقة دراسة = نقطة',
                ),
                if (h.goal > 0) ...[const SizedBox(height: 18), _ring()],
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _ring() => Center(
    child: SizedBox(
      width: 210,
      height: 210,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CustomPaint(painter: _Ring(h.progress, h.goal, h.harvested)),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                h.finished ? 'خلصت' : _mmss(h.leftMs),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                h.finished
                    ? 'جلسة ${h.goal} دقيقة'
                    : h.running
                    ? 'باقي من ${h.goal} دقيقة'
                    : 'متوقف، خذ راحتك',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _gold,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'حصدت ${h.harvested} من ${h.total}',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w900,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  List<Widget> _setup() => [
    const Text(
      'شكد تريد تدرس؟',
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: _ink),
    ),
    const SizedBox(height: 10),
    Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          IconButton.filled(
            tooltip: 'أقل',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.greenLight,
              foregroundColor: _ink,
            ),
            onPressed: pick <= 10
                ? null
                : () => setState(() => pick = math.max(10, pick - 5)),
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$pick',
                    style: const TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w900,
                      color: _ink,
                    ),
                  ),
                ),
                const Text('دقيقة', style: TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
          IconButton.filled(
            tooltip: 'أكثر',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.greenLight,
              foregroundColor: _ink,
            ),
            onPressed: pick >= 300
                ? null
                : () => setState(() => pick = math.min(300, pick + 5)),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final m in _choices)
          ChoiceChip(
            label: Text('$m د'),
            selected: pick == m,
            showCheckmark: false,
            selectedColor: _ink,
            backgroundColor: AppColors.card,
            labelStyle: TextStyle(
              color: pick == m ? _gold : AppColors.text,
              fontWeight: FontWeight.w800,
            ),
            side: BorderSide(color: pick == m ? _ink : AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            onSelected: (_) => setState(() => pick = m),
          ),
      ],
    ),
    const SizedBox(height: 14),
    Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFCF4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold, width: 1.3),
      ),
      child: Row(
        children: [
          const Text('🌾', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              pick < harvestBlock
                  ? 'أقل من $harvestBlock دقيقة ما تعطي نقطة، بس دقايقك تنحسب.'
                  : 'هالجلسة تحصدلك ${pick ~/ harvestBlock} ${pick ~/ harvestBlock == 1 ? 'نقطة' : 'نقاط'}، نقطة كل $harvestBlock دقيقة.',
              style: const TextStyle(height: 1.6, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 14),
    FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: _gold,
        foregroundColor: _ink,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: () => h.start(pick),
      icon: const Icon(Icons.play_arrow_rounded),
      label: const Text(
        'ابدأ الحصاد',
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
      ),
    ),
    if (!Auth.instance.signedIn)
      const Padding(
        padding: EdgeInsets.only(top: 10),
        child: Text(
          'سجّل دخولك حتى تنضاف النقاط لحسابك.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.copper, fontSize: 12.5),
        ),
      ),
    const SizedBox(height: 14),
    _rules(),
  ];

  List<Widget> _session() {
    final next = h.nextMs;
    return [
      if (h.finished) ...[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              const Text('🎉', style: TextStyle(fontSize: 34)),
              Text(
                'عاشت ايدك! كمّلت ${h.goal} دقيقة',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: _ink,
                ),
              ),
              Text(
                'حصدت ${h.harvested} ${h.harvested == 1 ? 'نقطة' : 'نقاط'}',
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _ink,
            foregroundColor: _gold,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          onPressed: h.clear,
          icon: const Icon(Icons.replay_rounded),
          label: const Text(
            'جلسة جديدة',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      ] else ...[
        _stalks(),
        const SizedBox(height: 12),
        Text(
          next == null
              ? 'ما بقت نقاط بهالجلسة، كمّل للآخر'
              : 'النقطة الجاية بعد ${_mmss(next)}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: h.running ? _ink : _gold,
                  foregroundColor: h.running ? _gold : _ink,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: h.running ? h.pause : h.resume,
                icon: Icon(
                  h.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(
                  h.running ? 'وقّف شوية' : 'كمّل',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.red,
                padding: const EdgeInsets.symmetric(
                  vertical: 15,
                  horizontal: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              onPressed: _stop,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('إنهاء'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _rules(),
      ],
    ];
  }

  /// One stalk for every point of the session; harvested ones are gold.
  Widget _stalks() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.border),
    ),
    child: h.total == 0
        ? const Text(
            'هالجلسة أقصر من $harvestBlock دقيقة، دقايقك تنحسب بس بلا نقاط.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          )
        : Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < h.total; i++)
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i < h.harvested ? _gold : AppColors.bg,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: i < h.harvested
                          ? AppColors.copper
                          : AppColors.border,
                    ),
                  ),
                  child: Opacity(
                    opacity: i < h.harvested ? 1 : .3,
                    child: const Text('🌾', style: TextStyle(fontSize: 20)),
                  ),
                ),
            ],
          ),
  );

  Widget _rules() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'شلون تشتغل؟',
          style: TextStyle(fontWeight: FontWeight.w900, color: _ink),
        ),
        SizedBox(height: 6),
        Text(
          '• تكدر تطلع من الصفحة أو تترك الهاتف، المؤقت يبقى يمشي.\n'
          '• تريد راحة؟ وقّفه شوية وكمّل وقت ما تريد.\n'
          '• إذا سدّيت التطبيق ومسحته من التطبيقات المفتوحة، المؤقت يرجع صفر.',
          style: TextStyle(height: 1.7, fontSize: 13),
        ),
      ],
    ),
  );
}

// ============================ drawings ============================

class _Ring extends CustomPainter {
  final double p;
  final int goal, done;
  const _Ring(this.p, this.goal, this.done);

  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2 - 10;
    final o = s.center(Offset.zero);
    c.drawCircle(
      o,
      r,
      Paint()
        ..color = Colors.white12
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12,
    );
    c.drawArc(
      Rect.fromCircle(center: o, radius: r),
      -math.pi / 2,
      2 * math.pi * p.clamp(0, 1),
      false,
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round,
    );
    // a dot where each point is harvested
    for (var i = 1; i * harvestBlock <= goal; i++) {
      final a = -math.pi / 2 + 2 * math.pi * (i * harvestBlock / goal);
      final pt = o + Offset.fromDirection(a, r);
      c.drawCircle(
        pt,
        5,
        Paint()..color = i <= done ? AppColors.copper : Colors.white38,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Ring o) =>
      o.p != p || o.done != done || o.goal != goal;
}

/// Wheat stalks and a sun.
class _Wheat extends CustomPainter {
  const _Wheat();
  @override
  void paint(Canvas c, Size s) {
    final g = Paint()
      ..color = _gold.withValues(alpha: .28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final f = Paint()..color = _gold.withValues(alpha: .22);
    for (var k = 0; k < 3; k++) {
      final x = s.width * .06 + k * 18, base = 74.0, top = 18.0 + k * 6;
      c.drawLine(Offset(x, base), Offset(x + 4, top), g);
      for (var i = 0; i < 4; i++) {
        final y = top + 6 + i * 9;
        c.save();
        c.translate(x + 4 - i * .6, y);
        c.drawOval(const Rect.fromLTWH(-9, -3, 9, 5), f);
        c.drawOval(const Rect.fromLTWH(0, -3, 9, 5), f);
        c.restore();
      }
    }
    c.drawCircle(
      Offset(s.width * .3, 22),
      12,
      Paint()..color = _gold.withValues(alpha: .25),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// Three faint clock faces for the hub.
class _Clocks extends CustomPainter {
  const _Clocks();
  @override
  void paint(Canvas c, Size s) {
    final st = Paint()
      ..color = _gold.withValues(alpha: .28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final (x, y, r, a) in [
      (.08, .5, 20.0, .8),
      (.2, .3, 12.0, 2.2),
      (.3, .62, 9.0, 4.0),
    ]) {
      final o = Offset(s.width * x, s.height * y);
      c.drawCircle(o, r, Paint()..color = Colors.white.withValues(alpha: .06));
      c.drawCircle(o, r, st);
      c.drawLine(o, o + Offset.fromDirection(a, r * .7), st);
      c.drawLine(o, o + Offset.fromDirection(-math.pi / 2, r * .5), st);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}
