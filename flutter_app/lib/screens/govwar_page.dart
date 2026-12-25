import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/iraq_live.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../screens/moodmap_page.dart' show IraqGeo;
import '../widgets/common.dart';
import '../widgets/iraq_map.dart';
import 'account_pages.dart';
import 'live_session.dart';
import '../widgets/mascot.dart';

/// حرب المحافظات (js/app.js renderGovWar, js/maps.js GovWar3D): completed
/// study minutes go to govWar/{week}/{gov}; the governorate that studies the
/// most this week (Saturday to Friday) wins, and its students who took part
/// claim 50 points once the week is over. Attack from this page: a study
/// session that makes your governorate fire at the others on the map.

num _n(Object? v) => v is num ? v : 0;

const _gold = Color(0xFFFFC738),
    _orange = Color(0xFFFF8029),
    _teal = Color(0xFF33DBC7);
const _bg = Color(0xFF0B1220), _card = Color(0xFF111A2E);

const _months = [
  'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب',
  'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول', //
];

typedef GwRow = ({String g, int m, int s, int l});

/// The standings: real minutes plus the companions', most first.
List<GwRow> gwRows(Object? data, BotSim sim, Map<String, int> live) {
  final d = data is Map ? data : const {};
  final rows = [
    for (final g in iraqGovernorates)
      (
        g: g,
        m: (_n((d[g] as Map?)?['minutes']) + (sim.mins[g] ?? 0)).toInt(),
        s: (_n((d[g] as Map?)?['sessions']) + (sim.trees[g] ?? 0)).toInt(),
        l: (live[g] ?? 0) + (sim.live[g] ?? 0),
      ),
  ];
  rows.sort((a, b) {
    if (b.m != a.m) return b.m.compareTo(a.m);
    if (b.l != a.l) return b.l.compareTo(a.l);
    return a.g.compareTo(b.g);
  });
  return rows;
}

class GovWarPage extends StatefulWidget {
  const GovWarPage({super.key});
  @override
  State<GovWarPage> createState() => _GovWarPageState();
}

class _GovWarPageState extends State<GovWarPage>
    with
        KeepScreenOn<GovWarPage>,
        WidgetsBindingObserver,
        LiveSession<GovWarPage>,
        McHold<GovWarPage> {
  @override
  String get mcHold => 'busy';

  final layer = _WarLayer();
  final map = IraqMapController();
  String wk = '', lastKey = '';
  Object? data, lastData, liveRaw, bots;
  Map mine = {};
  bool claimed = false, all = false, loaded = false, claiming = false;
  String pick = '';
  Timer? _poll, _clock, _botT, _tickT;
  Map<String, int>? _prevReal;
  bool _justDone = false;
  int _seen = DateTime.now().millisecondsSinceEpoch;
  String ticker = '';

  @override
  String get sessionKey => 'isp_gwar_session';
  @override
  String get logKind => 'govwar';
  @override
  List<String> get words => warWords;
  @override
  String get awayText => 'طلعت من التطبيق أثناء الهجوم';
  @override
  String get brokenText =>
      'انقطع هجومك بحرب المحافظات لأن التطبيق انسد قبل ما يخلص';
  @override
  String get failToast => 'انقطع الهجوم';

  @override
  void initState() {
    super.initState();
    initSession().then((_) {
      layer.mine = myGov;
      _loadMine();
    });
    _attach();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (weekKey(DateTime.now()) != wk) _attach();
      if (run == null && mounted) setState(() {});
    });
    _botT = Timer.periodic(const Duration(seconds: 6), (_) => _botEvents());
  }

  @override
  void dispose() {
    disposeSession();
    _poll?.cancel();
    _clock?.cancel();
    _botT?.cancel();
    _tickT?.cancel();
    super.dispose();
  }

  Future<void> _attach() async {
    final now = DateTime.now();
    wk = weekKey(now);
    final ws = weekStart(now);
    lastKey = weekKey(ws.subtract(const Duration(days: 1)));
    _prevReal = null;
    try {
      bots = await Rtdb.instance.get('govWarConfig/bots');
    } catch (_) {}
    try {
      lastData = await Rtdb.instance.get('govWar/$lastKey');
    } catch (_) {}
    await _load();
    _loadMine();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        Rtdb.instance.get('govWar/$wk'),
        Rtdb.instance.get('focusLive'),
      ]);
      data = r[0];
      liveRaw = r[1];
      _seenReal();
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
  }

  Future<void> _loadMine() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final r = await Future.wait([
        a.getAs('users/${a.uid}/govWarMine'),
        a.getAs('users/${a.uid}/govWarClaimed/$lastKey'),
      ]);
      mine = r[0] is Map ? r[0] as Map : {};
      claimed = r[1] != null;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  BotSim _sim(int from, int to) {
    final c = bots;
    if (c is! Map || c['on'] != true || to <= from) return emptySim;
    return botSim({...c, 'since': math.max(_n(c['since']).toInt(), from)}, to);
  }

  int get _ws => weekStart(DateTime.now()).millisecondsSinceEpoch;
  BotSim get _simNow => _sim(_ws, DateTime.now().millisecondsSinceEpoch);

  ({int ws, BotSim sim})? _lastSim;
  BotSim get _simLast {
    final ws = _ws;
    if (_lastSim?.ws != ws) {
      final prev = weekStart(
        DateTime.fromMillisecondsSinceEpoch(ws - 86400000),
      );
      _lastSim = (ws: ws, sim: _sim(prev.millisecondsSinceEpoch, ws));
    }
    return _lastSim!.sim;
  }

  /// A real governorate's minutes going up = someone finished an attack.
  void _seenReal() {
    final d = data is Map ? data as Map : const {};
    final now = {
      for (final g in iraqGovernorates)
        g: _n((d[g] as Map?)?['minutes']).toInt(),
    };
    final prev = _prevReal;
    _prevReal = now;
    if (prev == null) return;
    for (final g in iraqGovernorates) {
      final x = now[g]! - (prev[g] ?? 0);
      if (x > 0 && !(_justDone && g == myGov)) _ticker(g, x, '');
    }
    _justDone = false;
  }

  void _botEvents() {
    final c = bots;
    if (c is! Map || c['on'] != true) return;
    final ev = _simNow.recent.where((e) => e.at > _seen).toList();
    if (ev.isEmpty) return;
    final e = ev.last;
    _seen = e.at;
    _ticker(e.g, e.m, e.n);
  }

  void _ticker(String g, int m, String who) {
    if (!mounted) return;
    setState(
      () => ticker =
          '${who.isNotEmpty ? '$who من ' : ''}$g نفّذ${who.isNotEmpty ? '' : 'ت'} هجوم بـ $m دقيقة دراسة',
    );
    for (var i = 0; i < 4; i++) {
      layer.salvo.add((g, layer.now + i * .2));
    }
    _tickT?.cancel();
    _tickT = Timer(const Duration(milliseconds: 5200), () {
      if (mounted) setState(() => ticker = '');
    });
  }

  // ---------- attack ----------

  @override
  void onTickRun(LiveRun r, double p) {
    layer.attacking = r.g;
    final now = Points.instance.now();
    if (now >= r.shot) {
      final n = 1 + (p * 3).floor();
      for (var i = 0; i < n; i++) {
        layer.salvo.add((r.g, layer.now + i * .22));
      }
      r.shot =
          now +
          ((7000 - p * 4000) * (.7 + math.Random().nextDouble() * .6)).round();
    }
  }

  Future<void> _start() async {
    await startRun();
    final r = run;
    if (r == null) return;
    layer.attacking = r.g;
    for (var i = 0; i < 6; i++) {
      layer.salvo.add((r.g, layer.now + i * .15));
    }
    map.flyTo(r.g, 1.8);
  }

  @override
  Future<void> onWin(LiveRun r, int cm) async {
    layer.attacking = '';
    for (var i = 0; i < 16; i++) {
      layer.salvo.add((r.g, layer.now + i * .12));
    }
    layer.victory = (r.g, layer.now);
    _justDone = true;
    await bumpStats({'warWins': 1, 'warMinutes': cm});
    Timer(const Duration(seconds: 3), () {
      _load();
      _loadMine();
    });
  }

  @override
  void onLose(LiveRun r) {
    layer.attacking = '';
    bumpStats({'warLost': 1});
  }

  Future<void> _quit() async {
    if (run == null) return;
    if (!await confirmLeave(
      'تنسحب من الهجوم؟',
      'إذا انسحبت هسه ما تنحسب دقائق هالهجوم ولا نقاطه.',
      'انسحب',
      'أكمل الهجوم',
    )) {
      return;
    }
    lose('انسحبت قبل ما يخلص الوقت');
  }

  Future<void> _claim() async {
    final a = Auth.instance;
    if (!a.signedIn || claiming) return;
    setState(() => claiming = true);
    final r = await a.transact(
      'users/${a.uid}/govWarClaimed/$lastKey',
      (cur) => cur != null ? null : DateTime.now().millisecondsSinceEpoch,
    );
    if (r == null) {
      final v = await a
          .getAs('users/${a.uid}/govWarClaimed/$lastKey')
          .catchError((_) => null);
      if (mounted) setState(() => claiming = false);
      if (v != null) {
        setState(() => claimed = true);
        toast('استلمت هاي الجائزة من قبل');
      } else {
        toast('تعذر استلام الجائزة');
      }
      return;
    }
    claimed = true;
    await Points.instance.add(warPrize, fixed: true);
    if (!mounted) return;
    setState(() => claiming = false);
    toast('مبروك! انضافت $warPrize نقطة لرصيدك');
  }

  void _pickGov(String g) {
    setState(() => pick = (g.isEmpty || pick == g) ? '' : g);
    layer.sel = pick;
    if (pick.isNotEmpty) layer.selAt = layer.now;
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final live = liveCounts(liveRaw, now.millisecondsSinceEpoch);
    final sim = _simNow;
    final rows = gwRows(data, sim, live);
    final max = rows.first.m;
    final leader = max > 0 ? rows.first : null;
    final gov = myGov;
    layer
      ..rows = {for (final r in rows) r.g: r}
      ..max = math.max(1, max)
      ..leader = leader?.g ?? ''
      ..mine = gov;
    GwRow? lastWin;
    if (lastData != null || (bots is Map)) {
      final lr = gwRows(lastData, _simLast, const {}).first;
      if (lr.m > 0) lastWin = lr;
    }
    final took = lastWin != null && _n(mine[lastKey]) > 0;
    final canClaim =
        lastWin != null &&
        Auth.instance.signedIn &&
        gov == lastWin.g &&
        took &&
        !claimed;
    final liveTotal = live.values.fold(0, (a, b) => a + b) + sim.liveTotal;
    final endMs = weekStart(now)
        .add(const Duration(days: 7))
        .millisecondsSinceEpoch;
    final r = run;
    return PopScope(
      canPop: r == null,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || run == null) return;
        if (!await confirmLeave(
          'تطلع من ساحة الحرب؟',
          'إذا طلعت هسه يوكف الهجوم وما ينحسب.',
          'اطلع',
          'أكمل الهجوم',
        )) {
          return;
        }
        lose('طلعت من صفحة الحرب', away: true);
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          title: const Text('حرب المحافظات'),
        ),
        body: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 30),
              children: [
                _hero(leader, liveTotal, endMs - now.millisecondsSinceEpoch),
                if (lastWin != null) _lastWin(lastWin, canClaim, gov),
                _sec('ساحة المعركة', 'العمود يطول ويا دقائق التركيز'),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: math.min(
                      460,
                      MediaQuery.of(context).size.height * .55,
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: IraqMap(
                            layer: layer,
                            controller: map,
                            onTap: _pickGov,
                            label: (g, z) =>
                                _label(g, z, rows, leader?.g ?? '', gov),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: _chip(
                            Icons.circle,
                            'بث مباشر',
                            const Color(0xFFEF4444),
                          ),
                        ),
                        if (r != null)
                          Positioned(
                            bottom: 10,
                            right: 10,
                            child: _chip(
                              Icons.gps_fixed,
                              '${r.g} تقصف هسه',
                              _orange,
                            ),
                          ),
                        if (ticker.isNotEmpty)
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom: r != null ? 48 : 10,
                            child: _ticker2(ticker),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _battle(gov),
                _legend(),
                if (pick.isNotEmpty) _pickCard(rows, leader?.g ?? '', gov),
                _me(rows, gov),
                _sec('الترتيب', () {
                  final ws = weekStart(now),
                      we = ws.add(const Duration(days: 6));
                  return '${ws.day} ${_months[ws.month - 1]} - ${we.day} ${_months[we.month - 1]}';
                }()),
                _ranking(rows, gov, max),
                _rules(),
              ],
            ),
            if (r?.check != null)
              Positioned.fill(
                child: LiveCheck(
                  r: r!,
                  what: 'حتى يستمر الهجوم',
                  onPick: answer,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData i, String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: c.withValues(alpha: .6)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(i, size: 10, color: c),
        const SizedBox(width: 6),
        Text(
          t,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _ticker2(String t) => TweenAnimationBuilder<double>(
    key: ValueKey(t),
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 350),
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child),
    ),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xE6431407),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _orange),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_fire_department, color: _orange, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              t,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget? _label(
    String g,
    double z,
    List<GwRow> rows,
    String leader,
    String gov,
  ) {
    final i = rows.indexWhere((x) => x.g == g);
    final r = rows[i];
    final big = z > 1.6 || g == leader || g == gov || g == pick || i < 3;
    final c = g == leader
        ? _gold
        : g == gov
        ? _orange
        : _teal;
    return IgnorePointer(
      ignoring: false,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: big ? 7 : 5, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: g == pick ? .85 : .6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: c.withValues(alpha: g == pick ? 1 : .5),
            width: g == pick ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (g == leader) ...[
              const AkIcon(Icons.workspace_premium, size: 12, color: _gold),
              const SizedBox(width: 2),
            ],
            Text(
              g,
              style: TextStyle(
                color: Colors.white,
                fontSize: big ? 11 : 9,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (big && r.m > 0) ...[
              const SizedBox(width: 4),
              Text(
                hrs(r.m),
                style: TextStyle(
                  color: c,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sec(String t, String s) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Row(
      children: [
        Text(
          t,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            s,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ),
      ],
    ),
  );

  BoxDecoration get _box => BoxDecoration(
    color: _card,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: Colors.white10),
  );

  Widget _hero(GwRow? leader, int liveTotal, int left) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF7C2D12), Color(0xFF1E1B4B)],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.circle, size: 9, color: Color(0xFF4ADE80)),
            const SizedBox(width: 6),
            Text(
              '$liveTotal طالب يحارب هسه',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'تنتهي الجولة بعد ${fmtLeft(left)}',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                color: Color(0x33FFC738),
                shape: BoxShape.circle,
              ),
              child: const AkIcon(
                Icons.workspace_premium,
                color: _gold,
                size: 30,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: leader != null
                    ? [
                        const Text(
                          'المتصدرة هالأسبوع',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        Text(
                          leader.g,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${hrs(leader.m)} تركيز · ${leader.s} جلسة',
                          style: const TextStyle(
                            color: _gold,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ]
                    : const [
                        Text(
                          'الجولة بدت',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        Text(
                          'ولا محافظة سجلت بعد',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'أول جلسة تكمّلها تحط محافظتك بالصدارة',
                          style: TextStyle(color: _gold, fontSize: 12.5),
                        ),
                      ],
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _lastWin(GwRow w, bool canClaim, String gov) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: _box.copyWith(
      border: Border.all(
        color: canClaim ? _gold : Colors.white10,
        width: canClaim ? 1.6 : 1,
      ),
    ),
    child: Row(
      children: [
        const AkIcon(Icons.emoji_events, color: _gold),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'بطلة الأسبوع الماضي: ${w.g}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                canClaim
                    ? 'محافظتك فازت وإنت شاركت بيها'
                    : '${hrs(w.m)} تركيز${gov == w.g && claimed ? ' · استلمت جائزتك' : ''}',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
        if (canClaim)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
            ),
            onPressed: claiming ? null : _claim,
            child: Text('استلم $warPrize نقطة'),
          ),
      ],
    ),
  );

  Widget _battle(String gov) {
    if (!Auth.instance.signedIn || gov.isEmpty) return const SizedBox();
    final r = run, res = result;
    final gold = goldenNow(Points.instance.now());
    if (r != null) {
      final p = progress;
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: _box.copyWith(
          border: Border.all(color: _orange.withValues(alpha: .7)),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: LiveRing(
                    p: p,
                    clock: mmss(leftMs),
                    stage: warStage(p),
                    color: _orange,
                    gold: gold,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${r.g} تهاجم',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'ابقَ بهاي الصفحة. بالنهاية تنضاف ${r.minutes} دقيقة لمحافظتك و+${r.minutes} نقطة إلك',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: math.max(.04, p),
                          minHeight: 7,
                          color: _orange,
                          backgroundColor: Colors.white12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Row(
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 14,
                            color: Color(0xFFFCA5A5),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'الطلعة من الصفحة توقف الهجوم',
                            style: TextStyle(
                              color: Color(0xFFFCA5A5),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                ),
                onPressed: _quit,
                child: const Text('انسحاب'),
              ),
            ),
          ],
        ),
      );
    }
    if (res != null) {
      final w = res.r;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: _box.copyWith(
          border: Border.all(color: res.ok ? _gold : AppColors.red),
        ),
        child: Column(
          children: [
            AkIcon(
              res.ok ? Icons.emoji_events : Icons.flag,
              size: 40,
              color: res.ok ? _gold : AppColors.red,
            ),
            const SizedBox(height: 6),
            Text(
              res.ok ? 'نجح الهجوم!' : 'انقطع الهجوم',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              res.ok
                  ? 'انضافت ${w.minutes} دقيقة ${toGov(w.g)} وكسبت +${res.pts} نقطة${w.golden > 0 ? ' (منها ${w.golden} ذهبية)' : ''}.'
                  : '${res.reason}. ما انحسبت دقائق هالهجوم.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, height: 1.6),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _orange),
              onPressed: () => setState(() => result = null),
              icon: AkIcon(res.ok ? Icons.gps_fixed : Icons.replay),
              label: Text(res.ok ? 'هجوم جديد' : 'حاول مرة ثانية'),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _orange.withValues(alpha: .2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.gps_fixed, color: _orange),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'هاجم ${toGov(gov)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Text(
                      'ادرس بهاي الصفحة، ومحافظتك تقصف المحافظات طول ما إنت تدرس',
                      style: TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (gold)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0x33FBBF24),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'الساعة الذهبية شغالة: كل دقيقة بنقطتين',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Theme(
            data: Theme.of(context).copyWith(brightness: Brightness.dark),
            child: LiveDurs(
              value: minutes,
              color: _orange,
              onPick: (m) => setState(() => minutes = m),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _orange,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: starting ? null : _start,
            icon: const Icon(Icons.gps_fixed),
            label: const Text('ابدأ الهجوم'),
          ),
          const SizedBox(height: 10),
          for (final (i, t) in [
            (Icons.logout, 'تطلع من الصفحة أو التطبيق؟ يوكف الهجوم وما ينحسب'),
            (
              Icons.back_hand_outlined,
              'كل شوية يسألك "لسه تدرس؟" وعندك دقيقة ترد',
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  AkIcon(i, size: 14, color: Colors.white54),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      t,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _legend() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
    child: Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final (c, t) in [
          (_gold, 'المتصدرة'),
          (_orange, 'محافظتك'),
          (_teal, 'باقي المحافظات'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
              Text(
                t,
                style: const TextStyle(color: Colors.white60, fontSize: 11.5),
              ),
            ],
          ),
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.radio_button_unchecked,
              size: 12,
              color: Color(0xFF4ADE80),
            ),
            SizedBox(width: 4),
            Text(
              'يركزون هسه',
              style: TextStyle(color: Colors.white60, fontSize: 11.5),
            ),
          ],
        ),
        const Text(
          'هجمات: المحافظة اللي تركز أكثر تهاجم أكثر',
          style: TextStyle(color: Colors.white60, fontSize: 11.5),
        ),
      ],
    ),
  );

  Widget _rankBadge(int n, String g, String leader, String gov) => Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      gradient: LinearGradient(
        colors: g == leader
            ? const [Color(0xFFF59E0B), Color(0xFFB45309)]
            : g == gov
            ? const [Color(0xFFFB923C), Color(0xFFEA580C)]
            : const [Color(0xFF2DD4BF), Color(0xFF0F766E)],
      ),
    ),
    child: Text(
      '$n',
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w900,
        fontSize: 16,
      ),
    ),
  );

  Widget _pickCard(List<GwRow> rows, String leader, String gov) {
    final i = rows.indexWhere((x) => x.g == pick);
    if (i < 0) return const SizedBox();
    final p = rows[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: _box.copyWith(
        border: Border.all(color: const Color(0xFF4ADE80)),
      ),
      child: Row(
        children: [
          _rankBadge(i + 1, p.g, leader, gov),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p.g}${p.g == gov ? ' · محافظتك' : ''}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  '${p.m > 0 ? '${hrs(p.m)} تركيز · ${p.s} جلسة' : 'ما سجلت دقائق هالأسبوع'}${p.l > 0 ? ' · ${p.l} يركزون هسه' : ''}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _pickGov(''),
            icon: const AkIcon(Icons.close, color: Colors.white60),
          ),
        ],
      ),
    );
  }

  Widget _me(List<GwRow> rows, String gov) {
    final a = Auth.instance;
    Widget body;
    if (!a.signedIn) {
      body = Column(
        children: [
          const Text(
            'سجّل دخولك حتى تحارب لمحافظتك',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoginPage()),
            ),
            icon: const Icon(Icons.login),
            label: const Text('تسجيل الدخول'),
          ),
        ],
      );
    } else if (gov.isEmpty) {
      body = const Text(
        'حدد محافظتك بالملف الشخصي حتى تنحسب دقائقك إلها',
        style: TextStyle(color: Colors.white70),
        textAlign: TextAlign.center,
      );
    } else {
      final i = rows.indexWhere((x) => x.g == gov) + 1;
      body = Row(
        children: [
          _rankBadge(i, gov, '', gov),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'محافظتك: $gov',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'المركز $i من ${rows.length} · مساهمتك هالأسبوع ${_n(mine[wk]).toInt()} دقيقة',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(14),
      decoration: _box,
      child: body,
    );
  }

  Widget _ranking(List<GwRow> rows, String gov, int max) {
    return Column(
      children: [
        for (final (i, r) in rows.indexed)
          if (all || i < 5 || r.g == gov)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                _pickGov(r.g);
                if (pick.isNotEmpty) map.flyTo(r.g);
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: _box.copyWith(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: r.g == gov
                        ? _orange.withValues(alpha: .7)
                        : Colors.white10,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: i < 3 && r.m > 0
                              ? const [
                                  _gold,
                                  Color(0xFFCBD5E1),
                                  Color(0xFFD97706),
                                ][i]
                              : Colors.white54,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Text(
                                r.g,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (r.l > 0) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.circle,
                                  size: 7,
                                  color: Color(0xFF4ADE80),
                                ),
                                Text(
                                  ' ${r.l} هسه',
                                  style: const TextStyle(
                                    color: Color(0xFF4ADE80),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                              const Spacer(),
                              Text(
                                r.m > 0 ? '${hrs(r.m)} · ${r.s} جلسة' : '-',
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: max > 0 && r.m > 0
                                  ? math.max(.03, r.m / max)
                                  : 0,
                              minHeight: 6,
                              color: i == 0 && r.m > 0
                                  ? _gold
                                  : r.g == gov
                                  ? _orange
                                  : _teal,
                              backgroundColor: Colors.white10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        TextButton(
          onPressed: () => setState(() => all = !all),
          child: Text(
            all ? 'عرض أول 5 بس' : 'عرض كل المحافظات (${rows.length})',
          ),
        ),
      ],
    );
  }

  Widget _rules() => Container(
    padding: const EdgeInsets.all(14),
    decoration: _box,
    child: Column(
      children: [
        for (final (i, t) in [
          (
            Icons.gps_fixed,
            'ابدأ هجوم بهاي الصفحة: كل دقيقة دراسة تكمّلها تنحسب لمحافظتك، والهجوم اللي ينقطع ما ينحسب',
          ),
          (
            Icons.timer_outlined,
            'جلسات وضع التركيز وغابة العراق هم تنحسب لمحافظتك',
          ),
          (Icons.date_range, 'الجولة من السبت للجمعة، وكل سبت تبدي جولة جديدة'),
          (
            Icons.card_giftcard,
            'طلاب المحافظة الفائزة اللي شاركوا ياخذون $warPrize نقطة',
          ),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AkIcon(i, size: 18, color: _teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

// ---------- the map layer: columns, live rings, missiles ----------

class _Missile {
  final String a, b;
  final double t0, dur;
  _Missile(this.a, this.b, this.t0, this.dur);
}

class _WarLayer implements IraqLayer {
  Map<String, GwRow> rows = {};
  int max = 1;
  String leader = '', mine = '', sel = '', attacking = '';
  double selAt = 0, now = 0, _last = 0;
  (String, double)? victory;
  final salvo = <(String, double)>[];
  final missiles = <_Missile>[];
  final booms = <(Offset, double, Color)>[];
  final _r = math.Random();

  Color _col(String g) => g == leader
      ? _gold
      : g == mine
      ? _orange
      : _teal;

  String _target(String from) {
    // the leader and strong governorates get hit more
    final names = rows.keys.where((g) => g != from).toList();
    if (names.isEmpty) return from;
    if (_r.nextDouble() < .35 && leader.isNotEmpty && leader != from) {
      return leader;
    }
    return names[_r.nextInt(names.length)];
  }

  @override
  void paint(Canvas c, IraqGeo g, Map<String, Path> paths, double t, double z) {
    now = t;
    final dt = (t - _last).clamp(0, .1);
    _last = t;
    Offset at(String gov) {
      final cc = g.g[gov]!.c;
      return g.px(cc[0], cc[1]);
    }

    final k = 1 / z;
    // fills
    for (final e in paths.entries) {
      final r = rows[e.key];
      final f = r == null ? 0.0 : math.sqrt(r.m / max);
      c.drawPath(
        e.value,
        Paint()..color = _col(e.key).withValues(alpha: .08 + .32 * f),
      );
      c.drawPath(
        e.value,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1 * k
          ..color = Colors.white.withValues(alpha: .55),
      );
    }
    if (mine.isNotEmpty && mine != sel && paths[mine] != null) {
      c.drawPath(
        paths[mine]!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * k
          ..color = _orange.withValues(alpha: .55 + .3 * math.sin(t * 3)),
      );
    }
    if (sel.isNotEmpty && paths[sel] != null) {
      final a = math.min(1.0, (t - selAt) / .5);
      c.drawPath(
        paths[sel]!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (3 + 1.5 * math.sin(t * 7)) * k
          ..maskFilter = MaskFilter.blur(BlurStyle.solid, 3 * k)
          ..color = const Color(0xFF4ADE80).withValues(alpha: a),
      );
    }
    // live rings
    for (final r in rows.values) {
      if (r.l <= 0) continue;
      final p = at(r.g);
      for (var j = 0; j < 2; j++) {
        final pu = (t * .55 + j * .5 + r.g.length * .13) % 1;
        c.drawCircle(
          p,
          (6 + 34 * pu) * k,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * k
            ..color = const Color(0xFF4ADE80).withValues(alpha: .8 * (1 - pu)),
        );
      }
    }
    // columns: height grows with the minutes
    final order = rows.values.toList()
      ..sort((a, b) => at(a.g).dy.compareTo(at(b.g).dy));
    for (final r in order) {
      final p = at(r.g), f = math.sqrt(r.m / max), col = _col(r.g);
      final h = (6 + 70 * f) * k, w = 5 * k;
      final rect = Rect.fromLTRB(p.dx - w / 2, p.dy - h, p.dx + w / 2, p.dy);
      c.drawRect(
        rect.inflate(3 * k),
        Paint()
          ..color = col.withValues(alpha: .25)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * k),
      );
      c.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [col.withValues(alpha: .35), col],
          ).createShader(rect),
      );
      c.drawCircle(
        Offset(p.dx, p.dy - h),
        3.2 * k,
        Paint()..color = Colors.white,
      );
      c.drawOval(
        Rect.fromCenter(center: p, width: 14 * k, height: 6 * k),
        Paint()..color = col.withValues(alpha: .5),
      );
    }
    // missiles: stronger and live governorates fire more
    for (final r in rows.values) {
      final pw =
          .02 +
          (r.m / max) * .1 +
          math.min(4, r.l) * .05 +
          (r.g == attacking ? .6 : 0);
      if (r.m == 0 && r.l == 0 && r.g != attacking) continue;
      if (_r.nextDouble() < pw * dt) {
        missiles.add(
          _Missile(r.g, _target(r.g), t, 1.3 + _r.nextDouble() * .7),
        );
      }
    }
    salvo.removeWhere((s) {
      if (s.$2 > t) return false;
      if (rows.containsKey(s.$1)) {
        missiles.add(
          _Missile(s.$1, _target(s.$1), t, 1.1 + _r.nextDouble() * .6),
        );
      }
      return true;
    });
    missiles.removeWhere((m) {
      final u = (t - m.t0) / m.dur;
      final a = at(m.a), b = at(m.b);
      if (u >= 1) {
        booms.add((b, t, _col(m.a)));
        return true;
      }
      final d = (b - a).distance;
      final ctl = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 - d * .45);
      Offset q(double s) => Offset(
        (1 - s) * (1 - s) * a.dx + 2 * (1 - s) * s * ctl.dx + s * s * b.dx,
        (1 - s) * (1 - s) * a.dy + 2 * (1 - s) * s * ctl.dy + s * s * b.dy,
      );
      final col = _col(m.a);
      for (var j = 12; j >= 0; j--) {
        final s = u - j * .018;
        if (s < 0) continue;
        c.drawCircle(
          q(s),
          (2.4 - j * .14) * k,
          Paint()..color = col.withValues(alpha: (1 - j / 13) * .8),
        );
      }
      c.drawCircle(
        q(u),
        4.5 * k,
        Paint()
          ..color = Colors.white
          ..maskFilter = MaskFilter.blur(BlurStyle.solid, 3 * k),
      );
      return false;
    });
    booms.removeWhere((b) {
      final u = (t - b.$2) / .7;
      if (u >= 1) return true;
      c.drawCircle(
        b.$1,
        (3 + 22 * u) * k,
        Paint()..color = b.$3.withValues(alpha: .5 * (1 - u)),
      );
      c.drawCircle(
        b.$1,
        (2 + 10 * u) * k,
        Paint()..color = Colors.white.withValues(alpha: .8 * (1 - u)),
      );
      return false;
    });
    // a finished attack: a golden wave from the student's governorate
    final v = victory;
    if (v != null) {
      final u = (t - v.$2) / 2.4;
      if (u >= 1) {
        victory = null;
      } else if (g.g[v.$1] != null) {
        for (var j = 0; j < 3; j++) {
          final s = u - j * .15;
          if (s <= 0) continue;
          c.drawCircle(
            at(v.$1),
            (10 + 300 * s) * k,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4 * k
              ..color = _gold.withValues(alpha: (1 - s) * .8),
          );
        }
      }
    }
  }
}
