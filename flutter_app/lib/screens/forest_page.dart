import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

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
import '../widgets/embed/g3d.dart';
import '../widgets/embed/g3d_cover.dart';
import '../widgets/iraq_map.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show filterBadWords;
import 'live_session.dart';
import '../widgets/mascot.dart';

/// غابة العراق (js/app.js goToForest, js/maps.js IraqForest3D): a study
/// session on this page grows a tree on the student's governorate. Leaving
/// the page or the app, or missing a "still studying?" check, kills it.
/// forest/govs/{gov} = {t: trees, m: minutes}, forest/gold/{gov}/{i} = true
/// for trees planted in the golden hour, forest/last = the latest planting.
/// Date palms grow in the south, pines in the north, round trees between,
/// all swaying in the wind; the real weather of every governorate is on
/// the map (Open-Meteo).

num _n(Object? v) => v is num ? v : 0;

const _green = Color(0xFF16A34A);

/// Real trees and minutes plus the companions' ones.
Map<String, ({int t, int m})> frGovData(Object? real, BotSim sim) {
  final r = real is Map ? real : const {};
  final out = <String, ({int t, int m})>{};
  for (final g in iraqGovernorates) {
    final x = r[g] is Map ? r[g] as Map : const {};
    final t = _n(x['t']).toInt() + (sim.trees[g] ?? 0);
    final m = _n(x['m']).toInt() + (sim.mins[g] ?? 0);
    if (t > 0 || m > 0) out[g] = (t: t, m: m);
  }
  return out;
}

class ForestPage extends StatefulWidget {
  const ForestPage({super.key});
  @override
  State<ForestPage> createState() => _ForestPageState();
}

class _ForestPageState extends State<ForestPage>
    with
        KeepScreenOn<ForestPage>,
        WidgetsBindingObserver,
        LiveSession<ForestPage>,
        McHold<ForestPage> {
  @override
  String get mcHold => 'busy';

  final layer = _ForestLayer();
  final map = IraqMapController();
  Object? govsRaw, liveRaw, bots, lastRaw;
  Map gold = {};
  Map<String, GovWx> wx = {};
  String pick = '', ticker = '';
  bool mini = false;
  Timer? _poll, _botT, _tickT;
  int _seen = DateTime.now().millisecondsSinceEpoch;
  int _lastAt = -1;

  // the 3D forest (forest3d.html): null where there is none, then the flat
  // map is drawn. While it gets ready a cover shows (not the flat map, which
  // used to flash first); the flat map comes only if it fails or is too slow.
  final _link = G3dLink();
  Widget? _scene;
  bool _live = false;
  bool _slow = false;
  bool _booted = false;
  Timer? _slowT;
  String _sent = '';

  @override
  String get sessionKey => 'isp_forest_session';
  @override
  String get logKind => 'forest';
  @override
  List<String> get words => forestWords;
  @override
  String get awayText => 'طلعت من التطبيق أثناء الجلسة';
  @override
  String get brokenText =>
      'ذبلت شجرتك بغابة العراق لأن التطبيق انسد قبل ما تخلص';
  @override
  String get failToast => 'ذبلت شجرتك';

  @override
  void initState() {
    super.initState();
    _scene = g3dView(
      // ?v=: a new version of the app loads the new 3D code, not a cached one
      src: '${kIsWeb ? '' : appSiteUrl}forest3d.html?v=$appVersion',
      link: _link,
      onMsg: _sceneMsg,
    );
    if (_scene != null) {
      _slowT = Timer(const Duration(seconds: 25), () {
        if (mounted && !_live) setState(() => _slow = true);
      });
    }
    initSession().then((_) {
      layer.mine = myGov;
      if (mounted) setState(() {});
    });
    _load();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
    _botT = Timer.periodic(const Duration(seconds: 5), (_) => _botEvents());
    _loadWx();
  }

  @override
  void dispose() {
    disposeSession();
    _slowT?.cancel();
    _poll?.cancel();
    _botT?.cancel();
    _tickT?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        Rtdb.instance.get('forest/govs'),
        Rtdb.instance.get('focusLive'),
        Rtdb.instance.get('forest/gold'),
        Rtdb.instance.get('forestConfig/bots'),
        Rtdb.instance.get('forest/last'),
      ]);
      govsRaw = r[0];
      liveRaw = r[1];
      gold = r[2] is Map ? r[2] as Map : {};
      bots = r[3];
      final last = r[4];
      if (last is Map) {
        final at = _n(last['at']).toInt();
        if (_lastAt >= 0 &&
            at != _lastAt &&
            DateTime.now().millisecondsSinceEpoch - at < 120000 &&
            last['u'] != Auth.instance.uid) {
          _ticker(
            '${last['n'] ?? ''}',
            '${last['g'] ?? ''}',
            _n(last['m']).toInt(),
          );
        }
        _lastAt = at;
      } else {
        _lastAt = 0;
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _loadWx() async {
    final geo = await loadIraqGeo();
    final centers = {
      for (final e in geo.g.entries)
        e.key: (
          (geo.b[2] + e.value.c[1] / 100).toDouble(),
          (geo.b[0] + e.value.c[0] / 100).toDouble(),
        ),
    };
    try {
      wx = await loadIraqWeather(centers);
      layer.wx = wx;
      _sayWx();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  BotSim get _sim => botSim(bots, DateTime.now().millisecondsSinceEpoch);

  void _botEvents() {
    final c = bots;
    if (c is! Map || c['on'] != true) return;
    final ev = _sim.recent.where((e) => e.at > _seen).toList();
    if (ev.isEmpty) return;
    final e = ev.last;
    _seen = e.at;
    _ticker(e.n, e.g, e.m);
    setState(() {});
  }

  void _ticker(String n, String g, int m) {
    if (!mounted) return;
    setState(
      () => ticker =
          '${n.isEmpty ? 'طالب' : n} من ${g.isEmpty ? 'العراق' : g} زرع شجرة بعد $m دقيقة دراسة',
    );
    _tickT?.cancel();
    _tickT = Timer(const Duration(milliseconds: 5200), () {
      if (mounted) setState(() => ticker = '');
    });
  }

  void _pick(String g) {
    setState(() => pick = (g.isEmpty || g == pick) ? '' : g);
    layer.sel = pick;
    layer.selAt = layer.now;
    _say({'t': 'sel', 'g': pick});
    if (pick.isNotEmpty) _fly(pick);
  }

  // ---------- the 3D forest ----------

  void _sceneMsg(Map m) {
    if (!mounted) return;
    if (m['t'] == 'hello') {
      // built and getting ready: the data goes in before it shows
      _booted = true;
      _sync();
    } else if (m['t'] == 'ok') {
      setState(() => _live = true);
      // the data is there already (hello): only the view and the session again
      _sync(fresh: !_booted);
    } else if (m['t'] == 'fail') {
      setState(() {
        _live = false;
        _scene = null;
      });
    } else if (m['t'] == 'tap') {
      final g = '${m['g'] ?? ''}';
      if (g.isEmpty && pick.isEmpty) return;
      _pick(g);
    }
  }

  void _say(Map<String, Object> m) {
    if (_live || _booted) _link.send(m);
  }

  void _fly(String g, [double zoom = 2.6]) => _live || _booted
      ? _say({'t': 'fly', 'g': g, 'z': zoom})
      : map.flyTo(g, zoom);

  void _home() => _live || _booted ? _say({'t': 'home'}) : map.home();

  /// The forest's counts, the students studying now and the golden trees.
  void _sayData(Map<String, ({int t, int m})> govs, Map<String, int> live) {
    if (!_live && !_booted) return;
    final m = {
      't': 'data',
      'govs': {for (final e in govs.entries) e.key: e.value.t},
      'live': live,
      'gold': {
        for (final e in gold.entries)
          '${e.key}': [
            if (e.value is Map)
              for (final k in (e.value as Map).entries)
                if (k.value == true) int.tryParse('${k.key}') ?? -1,
            if (e.value is List)
              for (final (i, v) in (e.value as List).indexed)
                if (v == true) i,
          ],
      },
      'mine': myGov,
    };
    final k = jsonEncode(m);
    if (k == _sent) return;
    _sent = k;
    _link.send(m);
  }

  void _sayWx() => _say({
    't': 'wx',
    'wx': {
      for (final e in wx.entries)
        e.key: {
          'code': e.value.code,
          'cc': e.value.cc,
          'ws': e.value.ws,
          'wd': e.value.wd,
          'dust': e.value.dust,
          'pm': e.value.pm,
        },
    },
  });

  /// Everything the scene should show now (after it loads).
  void _sync({bool fresh = true}) {
    if (fresh) _sent = '';
    final now = DateTime.now().millisecondsSinceEpoch;
    final sim = _sim;
    final live = liveCounts(liveRaw, now);
    sim.live.forEach((g, n) => live[g] = (live[g] ?? 0) + n);
    _sayData(frGovData(govsRaw, sim), live);
    _sayWx();
    _say({'t': 'sel', 'g': pick});
    final s = layer.sess;
    if (s != null && (s.state == 'grow' || layer.now - s.t < 8)) {
      _say({'t': 'plant', 'g': s.g, 'idx': s.idx});
      _say({'t': 'grow', 'p': layer.grow});
      if (s.state != 'grow') {
        _say({'t': 'finish', 'ok': s.state == 'done', 'golden': s.gold});
      }
    } else if (pick.isNotEmpty) {
      _fly(pick);
    }
  }

  // ---------- session ----------

  @override
  void onTickRun(LiveRun r, double p) {
    layer.grow = p;
    _say({'t': 'grow', 'p': p});
  }

  Future<void> _start() async {
    await startRun();
    final r = run;
    if (r == null) return;
    _pick('');
    layer.plant(r.g);
    if (_live || _booted) {
      _say({'t': 'plant', 'g': r.g, 'idx': layer.sess?.idx ?? 0});
    } else {
      map.flyTo(r.g, 3.2);
    }
  }

  @override
  Future<void> onWin(LiveRun r, int cm) async {
    final golden = goldenNow(r.start);
    layer.finish(true, golden);
    _say({'t': 'finish', 'ok': true, 'golden': golden});
    final a = Auth.instance;
    await bumpStats({'forestTrees': 1, 'forestMinutes': cm});
    final saved = await a.transact('forest/govs/${r.g}', (cur) {
      final c = cur is Map ? cur : const {};
      return {'t': _n(c['t']) + 1, 'm': _n(c['m']) + r.minutes};
    });
    // a tree planted with golden minutes stays golden on the map
    if (r.golden > 0 && saved is Map && _n(saved['t']) > 0) {
      await a.putAs('forest/gold/${r.g}/${_n(saved['t']).toInt() - 1}', true);
    }
    final first = '${user['fullName'] ?? ''}'
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    final clean = filterBadWords(first).clean;
    await a.putAs('forest/last', {
      'g': r.g,
      'n': clean.length > 20 ? clean.substring(0, 20) : clean,
      'm': r.minutes,
      'at': DateTime.now().millisecondsSinceEpoch,
      'u': a.uid ?? '',
    });
    _load();
    Timer(const Duration(milliseconds: 4200), () {
      if (mounted && pick.isEmpty) _home();
    });
  }

  @override
  void onLose(LiveRun r) {
    layer.finish(false, false);
    _say({'t': 'finish', 'ok': false, 'golden': false});
    bumpStats({'forestDead': 1});
    Timer(const Duration(seconds: 3), () {
      if (mounted && pick.isEmpty) _home();
    });
  }

  Future<void> _quit() async {
    if (run == null) return;
    if (!await confirmLeave(
      'تنسحب من الجلسة؟',
      'إذا انسحبت هسه تذبل شجرتك وتروح نقاط الجلسة.',
      'انسحب',
      'أكمل الدراسة',
    )) {
      return;
    }
    lose('انسحبت قبل ما يخلص الوقت');
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final sim = _sim;
    final govs = frGovData(govsRaw, sim);
    final live = liveCounts(liveRaw, now);
    sim.live.forEach((g, n) => live[g] = (live[g] ?? 0) + n);
    final trees = govs.values.fold(0, (a, b) => a + b.t);
    final studying = live.values.fold(0, (a, b) => a + b);
    layer
      ..govs = govs
      ..live = live
      ..gold = gold
      ..mine = myGov;
    _sayData(govs, live);
    final r = run;
    return PopScope(
      canPop: r == null,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || run == null) return;
        if (!await confirmLeave(
          'تطلع من الغابة؟',
          'إذا طلعت هسه تذبل شجرتك وتروح نقاط الجلسة.',
          'اطلع',
          'أكمل الدراسة',
        )) {
          return;
        }
        lose('طلعت من صفحة الغابة', away: true);
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0A1A12),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0A1A12),
          foregroundColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'غابة العراق',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$trees شجرة · $studying يدرسون هسه',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
          actions: [
            if (Auth.instance.signedIn)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Chip(
                  backgroundColor: const Color(0xFF14532D),
                  side: BorderSide.none,
                  avatar: const Icon(
                    Icons.park,
                    color: Color(0xFF86EFAC),
                    size: 18,
                  ),
                  label: Text(
                    '${_n(user['forestTrees']).toInt()} شجراتي',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
        body: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      if (_scene != null) Positioned.fill(child: _scene!),
                      if (!_live && (_scene == null || _slow))
                        Positioned.fill(
                          child: IraqMap(
                            layer: layer,
                            controller: map,
                            onTap: _pick,
                            shade: const Color(0x80050E09),
                            zoom: 1.3,
                            label: (g, z) => _label(g, z, govs, live),
                          ),
                        ),
                      if (_scene != null)
                        Positioned.fill(
                          child: G3dCover(
                            show: !_live && !_slow,
                            icon: Icons.forest_rounded,
                            text: 'جاري تجهيز غابة العراق…',
                          ),
                        ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _wxChip(
                              pick.isNotEmpty
                                  ? pick
                                  : (myGov.isNotEmpty ? myGov : 'بغداد'),
                            ),
                            const SizedBox(height: 6),
                            if (myGov.isNotEmpty)
                              IconButton.filledTonal(
                                tooltip: 'محافظتي',
                                onPressed: () =>
                                    pick == myGov ? _fly(myGov) : _pick(myGov),
                                icon: const Icon(Icons.my_location),
                              ),
                          ],
                        ),
                      ),
                      if (ticker.isNotEmpty)
                        Positioned(
                          left: 10,
                          right: 10,
                          bottom: 10,
                          child: _tickerBox(ticker),
                        ),
                      if (pick.isNotEmpty)
                        Positioned(
                          left: 10,
                          right: 10,
                          bottom: ticker.isNotEmpty ? 64 : 10,
                          child: _govCard(pick, govs, live),
                        ),
                    ],
                  ),
                ),
                _sheet(),
              ],
            ),
            if (r?.check != null)
              Positioned.fill(
                child: LiveCheck(
                  r: r!,
                  what: 'حتى تبقى شجرتك عايشة',
                  onPick: answer,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _label(
    String g,
    double z,
    Map<String, ({int t, int m})> govs,
    Map<String, int> live,
  ) {
    final t = govs[g]?.t ?? 0, l = live[g] ?? 0;
    if (z < 1.3 && g != pick && g != myGov && t == 0) return null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: g == pick ? .8 : .5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: g == pick
              ? const Color(0xFF4ADE80)
              : g == myGov
              ? const Color(0xFFFBBF24)
              : Colors.white24,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            g,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (t > 0) ...[
            const SizedBox(width: 4),
            const Icon(Icons.park, size: 10, color: Color(0xFF86EFAC)),
            Text(
              '$t',
              style: const TextStyle(
                color: Color(0xFF86EFAC),
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (l > 0) ...[
            const SizedBox(width: 4),
            const Icon(
              Icons.local_fire_department,
              size: 10,
              color: Color(0xFFFB923C),
            ),
            Text(
              '$l',
              style: const TextStyle(
                color: Color(0xFFFB923C),
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _wxChip(String g) {
    final v = wx[g];
    if (v == null) return const SizedBox();
    final (ic, lb) = wxInfo(v);
    const dirs = [
      'شمالية',
      'شمالية شرقية',
      'شرقية',
      'جنوبية شرقية',
      'جنوبية',
      'جنوبية غربية',
      'غربية',
      'شمالية غربية',
    ];
    final dn = dirs[(((v.wd % 360) + 360) % 360 / 45).round() % 8];
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AkIcon(ic, color: Colors.white, size: 22),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lb,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
              Text(
                '$g ${v.t.round()}° · ${v.ws < 2 ? 'الهوا ساكن' : 'رياح $dn ${v.ws.round()} كم/س'}',
                style: const TextStyle(color: Colors.white70, fontSize: 10.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tickerBox(String t) => TweenAnimationBuilder<double>(
    key: ValueKey(t),
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 350),
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child),
    ),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xE6052E16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF22C55E)),
      ),
      child: Row(
        children: [
          const Icon(Icons.spa, color: Color(0xFF4ADE80), size: 18),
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

  Widget _govCard(
    String g,
    Map<String, ({int t, int m})> govs,
    Map<String, int> live,
  ) {
    final ranks = [...iraqGovernorates]
      ..sort((a, b) => (govs[b]?.t ?? 0).compareTo(govs[a]?.t ?? 0));
    final rank = ranks.indexOf(g) + 1;
    final d = govs[g], t = d?.t ?? 0, m = d?.m ?? 0, l = live[g] ?? 0;
    final v = wx[g];
    Widget st(String n, String s, [bool on = false]) => Expanded(
      child: Column(
        children: [
          Text(
            n,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: on ? const Color(0xFFEA580C) : AppColors.text,
            ),
          ),
          Text(s, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 14)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g == myGov ? 'محافظتك' : 'محافظة',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      g,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '#$rank',
                  style: const TextStyle(
                    color: _green,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _pick(''),
                icon: const AkIcon(Icons.close),
              ),
            ],
          ),
          Row(
            children: [
              st('$t', 'شجرة'),
              st(
                m >= 60 ? '${(m / 6).round() / 10}' : '$m',
                m >= 60 ? 'ساعة دراسة' : 'دقيقة دراسة',
              ),
              st('$l', 'يدرسون هسه', l > 0),
            ],
          ),
          if (v != null) ...[
            const Divider(height: 16),
            Row(
              children: [
                Icon(wxInfo(v).$1, color: const Color(0xFF0EA5E9)),
                const SizedBox(width: 6),
                Text(
                  wxInfo(v).$2,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 6),
                Text(
                  '${v.t.round()}°',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFEA580C),
                  ),
                ),
                const Spacer(),
                Text(
                  'رياح ${v.ws.round()} كم/س · رطوبة ${v.rh.round()}%',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _sheet() {
    final gov = myGov, r = run, res = result;
    final gold = goldenNow(Points.instance.now());
    Widget body;
    if (r != null) {
      final p = progress;
      body = Column(
        children: [
          Row(
            children: [
              LiveRing(
                p: p,
                clock: mmss(leftMs),
                stage: forestStage(p),
                color: _green,
                gold: gold,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'شجرتك تكبر ب${r.g}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'ابقَ بهاي الصفحة. بنهاية الجلسة تكسب +${r.minutes} نقطة',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 14,
                          color: AppColors.red,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'الطلعة من الصفحة تذبّل الشجرة',
                          style: TextStyle(
                            color: AppColors.red,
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
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _quit,
              child: const Text('انسحاب'),
            ),
          ),
        ],
      );
    } else if (res != null) {
      final f = res.r;
      body = Column(
        children: [
          Icon(
            res.ok ? Icons.forest : Icons.eco_outlined,
            size: 44,
            color: res.ok ? _green : const Color(0xFF92400E),
          ),
          Text(
            res.ok ? 'انزرعت شجرتك ب${f.g}' : 'ذبلت شجرتك',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            res.ok
                ? 'كملت ${f.minutes} دقيقة دراسة وكسبت +${res.pts} نقطة'
                      '${f.golden > 0 ? ' (منها ${f.golden} نقطة ذهبية، وشجرتك طلعت ذهبية)' : ''}. شجرتك صارت جزء من غابة العراق.'
                : '${res.reason}. راحت ${f.minutes} نقطة كانت تنتظرك.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, height: 1.6),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () => setState(() => result = null),
            icon: AkIcon(res.ok ? Icons.spa : Icons.replay),
            label: Text(res.ok ? 'ازرع شجرة ثانية' : 'حاول مرة ثانية'),
          ),
        ],
      );
    } else if (!Auth.instance.signedIn) {
      body = Column(
        children: [
          const Text(
            'سجّل دخولك حتى تزرع شجرتك',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const Text(
            'كل جلسة دراسة تكملها تصير شجرة بمحافظتك، وتكسب نقاط',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _green),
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
      body = const Column(
        children: [
          Text(
            'حدد محافظتك أول',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          Text(
            'شجرتك تنزرع بمحافظتك، فلازم تكون محددة بحسابك',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ازرع شجرة ب$gov',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          if (!mini) ...[
            const Text(
              'ادرس بهاي الصفحة لحد ما يخلص الوقت، وشجرتك تكبر قدامك على الخارطة',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
            if (gold)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'الساعة الذهبية شغالة: كل دقيقة بنقطتين وشجرتك تطلع ذهبية',
                  style: TextStyle(
                    color: Color(0xFFB45309),
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            LiveDurs(
              value: minutes,
              color: _green,
              onPick: (m) => setState(() => minutes = m),
            ),
            const SizedBox(height: 10),
          ],
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: starting ? null : _start,
            icon: const Icon(Icons.spa),
            label: const Text('ابدأ وازرع'),
          ),
          if (!mini)
            for (final (i, t) in [
              (
                Icons.logout,
                'تطلع من الصفحة أو التطبيق؟ تذبل شجرتك وتروح النقاط',
              ),
              (
                Icons.back_hand_outlined,
                'كل شوية يسألك "لسه تدرس؟" وعندك دقيقة ترد',
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    AkIcon(i, size: 14, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        t,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      );
    }
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        14 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: run == null && result == null
                ? () => setState(() => mini = !mini)
                : null,
            child: Container(
              width: 60,
              height: 20,
              alignment: Alignment.center,
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          body,
        ],
      ),
    );
  }
}

// ---------- the forest on the map ----------

class _Slot {
  final Offset p;
  final double ph, s;
  final int kind; // 0 palm, 1 round, 2 pine
  _Slot(this.p, this.ph, this.s, this.kind);
}

class _ForestLayer implements IraqLayer {
  Map<String, ({int t, int m})> govs = {};
  Map<String, int> live = {};
  Map gold = {};
  Map<String, GovWx> wx = {};
  String mine = '', sel = '';
  double selAt = 0, now = 0, grow = 0;
  final _slots = <String, List<_Slot>>{};
  ({String g, int idx, String state, double t, bool gold})? sess;
  final fx = <({String k, Offset q, double t0})>[];

  List<_Slot> _slotsOf(
    IraqGeo geo,
    String g,
    Path path,
  ) => _slots.putIfAbsent(g, () {
    final b = path.getBounds();
    final r = math.Random(
      g.codeUnits.fold<int>(7, (a, c) => a * 31 + c) & 0x7FFFFFFF,
    );
    final cc = geo.g[g]!.c, c = geo.px(cc[0], cc[1]);
    final out = <(Offset, double)>[];
    final want = math.min(260, math.max(40, (b.width * b.height / 60).round()));
    for (var i = 0; i < want * 12 && out.length < want; i++) {
      final p = Offset(
        b.left + r.nextDouble() * b.width,
        b.top + r.nextDouble() * b.height,
      );
      if (!path.contains(p)) continue;
      // keep the label readable: no trees right on the centre
      if ((p - c).distance < math.min(16, b.shortestSide * .18)) continue;
      // near the centre first, but spread out over the governorate
      out.add((p, (p - c).distance * (.25 + r.nextDouble() * 1.5)));
    }
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return [
      for (final (p, _) in out)
        () {
          final lat = geoLatLon(geo, p).$1;
          return _Slot(
            p,
            r.nextDouble() * 6.283,
            .8 + r.nextDouble() * .4,
            lat < 32.2 ? 0 : (lat > 35.4 ? 2 : (r.nextDouble() < .25 ? 0 : 1)),
          );
        }(),
    ];
  });

  void plant(String g) {
    final n = govs[g]?.t ?? 0;
    sess = (g: g, idx: n, state: 'grow', t: now, gold: false);
    grow = 0;
    fx.add((k: 'seed', q: Offset.zero, t0: now));
  }

  void finish(bool ok, bool golden) {
    final s = sess;
    if (s == null) return;
    sess = (
      g: s.g,
      idx: s.idx,
      state: ok ? 'done' : 'fail',
      t: now,
      gold: golden,
    );
    if (ok) grow = 1;
  }

  void _tree(
    Canvas c,
    Offset p,
    double s,
    int kind,
    double sway,
    bool isGold,
    double life,
  ) {
    // life 0..1 (growing), wither < 0
    final h = s * 2.4 * life.abs().clamp(.15, 1);
    final top = p + Offset(math.sin(sway) * h * .35, -h);
    final dead = life < 0;
    final trunk = Paint()
      ..color = dead ? const Color(0xFF78716C) : const Color(0xFF6B4423)
      ..strokeWidth = s * .28
      ..strokeCap = StrokeCap.round;
    c.drawOval(
      Rect.fromCenter(
        center: p + Offset(s * .4, s * .1),
        width: s * 1.8,
        height: s * .6,
      ),
      Paint()..color = const Color(0x44000000),
    );
    final leaf = isGold
        ? const Color(0xFFFBBF24)
        : dead
        ? const Color(0xFF92400E)
        : kind == 0
        ? const Color(0xFF4D7C0F)
        : kind == 2
        ? const Color(0xFF166534)
        : const Color(0xFF15803D);
    final light = Color.lerp(leaf, Colors.white, .28)!;
    if (kind == 0) {
      c.drawLine(p, top, trunk);
      final fr = Paint()
        ..color = leaf
        ..strokeWidth = s * .26
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (var j = 0; j < 6; j++) {
        final a = -math.pi / 2 + (j - 2.5) * .55 + math.sin(sway * 1.3) * .2;
        final e =
            top + Offset(math.cos(a) * s * 1.2, math.sin(a) * s * .9 + s * .45);
        final path = Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(
            (top.dx + e.dx) / 2,
            top.dy - s * .35,
            e.dx,
            e.dy,
          );
        c.drawPath(path, j.isEven ? fr : (fr..color = light));
        fr.color = leaf;
      }
    } else if (kind == 2) {
      c.drawLine(p, p + (top - p) * .4, trunk);
      for (var j = 0; j < 3; j++) {
        final y = h * (.25 + j * .26), w = s * (1.05 - j * .25);
        final base = p + Offset(math.sin(sway) * y * .35, -y);
        final tip = base + Offset(math.sin(sway) * s * .2, -s * 1.0);
        c.drawPath(
          Path()
            ..moveTo(base.dx - w, base.dy)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo(base.dx + w, base.dy)
            ..close(),
          Paint()..color = j == 2 ? light : leaf,
        );
      }
    } else {
      c.drawLine(p, p + (top - p) * .6, trunk);
      c.drawCircle(top + Offset(0, s * .3), s * .95, Paint()..color = leaf);
      c.drawCircle(
        top + Offset(-s * .3, s * .05),
        s * .55,
        Paint()..color = light,
      );
    }
  }

  @override
  void paint(Canvas c, IraqGeo g, Map<String, Path> paths, double t, double z) {
    now = t;
    final k = 1 / z;
    final ts = math.max(4.5, math.min(14.0, 7 * k));
    for (final e in paths.entries) {
      c.drawPath(
        e.value,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 * k
          ..color = Colors.white.withValues(alpha: .35),
      );
    }
    Offset at(String gov) {
      final cc = g.g[gov]!.c;
      return g.px(cc[0], cc[1]);
    }

    // weather: soft clouds and rain where it is cloudy or raining now
    for (final e in wx.entries) {
      if (g.g[e.key] == null) continue;
      final v = e.value, p = at(e.key);
      if (v.cc > 55 || v.pr > 0 || v.code >= 61) {
        for (var j = 0; j < 2; j++) {
          final dx = ((t * 6 + j * 40 + e.key.length * 17) % 120) - 60;
          c.drawCircle(
            p + Offset(dx, -18.0 - j * 10),
            22 + j * 8.0,
            Paint()
              ..color = Colors.white.withValues(alpha: .1 + v.cc / 1000)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
          );
        }
      }
      if (v.pr > 0 || (v.code >= 51 && v.code < 70) || v.code >= 80) {
        final rp = Paint()
          ..color = const Color(0x8893C5FD)
          ..strokeWidth = 1.1 * k;
        for (var j = 0; j < 14; j++) {
          final y = (t * 120 + j * 37) % 60;
          final x = p.dx - 30 + (j * 53 % 60);
          c.drawLine(
            Offset(x, p.dy - 30 + y),
            Offset(x - 3, p.dy - 22 + y),
            rp,
          );
        }
      }
      if (math.max(v.dust, v.pm * .5) > 140) {
        c.drawCircle(
          p,
          50,
          Paint()
            ..color = const Color(0x40D6A15B)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
        );
      }
    }
    // the student's governorate (soft gold) and the tapped one (bright)
    if (mine.isNotEmpty && mine != sel && paths[mine] != null) {
      c.drawPath(
        paths[mine]!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * k
          ..color = const Color(0xFFFBBF24)
              .withValues(alpha: .45 + .25 * math.sin(t * 3)),
      );
    }
    if (sel.isNotEmpty && paths[sel] != null) {
      c.drawPath(
        paths[sel]!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (2.6 + math.sin(t * 6)) * k
          ..maskFilter = MaskFilter.blur(BlurStyle.solid, 3 * k)
          ..color = const Color(0xFF4ADE80)
              .withValues(alpha: math.min(1, (t - selAt) / .5)),
      );
    }
    // the trees, back to front, swaying in the north-westerly wind
    final draw = <(double, void Function())>[];
    final s0 = sess;
    for (final e in paths.entries) {
      final n = govs[e.key]?.t ?? 0;
      final sl = _slotsOf(g, e.key, e.value);
      final goldOf = gold[e.key] is Map
          ? gold[e.key] as Map
          : (gold[e.key] is List
                ? {for (final (i, v) in (gold[e.key] as List).indexed) '$i': v}
                : const {});
      final shown = math.min(n, sl.length);
      for (var i = 0; i < shown; i++) {
        final s = sl[i];
        if (s0 != null && s0.g == e.key && i == s0.idx) continue;
        final gust =
            math.max(0, math.sin(t * .7 - s.p.dx * .01 + s.p.dy * .006)) * .25;
        final sway = math.sin(t * 1.7 + s.ph) * .07 + gust;
        draw.add((
          s.p.dy,
          () => _tree(c, s.p, ts * s.s, s.kind, sway, goldOf['$i'] == true, 1),
        ));
      }
    }
    // the sapling growing now
    if (s0 != null && paths[s0.g] != null) {
      final sl = _slotsOf(g, s0.g, paths[s0.g]!);
      final s = sl[math.min(s0.idx, sl.length - 1)];
      final age = t - s0.t;
      if (s0.state == 'grow') {
        final pl = .8 + .2 * math.sin(t * 3);
        c.drawCircle(
          s.p,
          ts * 1.8,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 * k
            ..color = const Color(0xFFFBBF24).withValues(alpha: .6 * pl),
        );
        for (var j = 0; j < 8; j++) {
          final u = (j / 8 + t * .25) % 1;
          c.drawCircle(
            s.p + Offset(math.cos(j * 2.4 + t) * ts * (1 - u), -u * ts * 4),
            1.4 * k,
            Paint()
              ..color = const Color(0xFFFDE68A).withValues(alpha: .9 * (1 - u)),
          );
        }
        draw.add((
          s.p.dy,
          () => _tree(
            c,
            s.p,
            ts * 1.4,
            s.kind,
            math.sin(t * 2) * .06,
            false,
            .12 + .88 * grow,
          ),
        ));
      } else if (s0.state == 'done') {
        draw.add((
          s.p.dy,
          () => _tree(
            c,
            s.p,
            ts * s.s,
            s.kind,
            math.sin(t * 1.7) * .07,
            s0.gold,
            1,
          ),
        ));
        if (age < 3.2) {
          final a = age / 3.2;
          for (var j = 0; j < 24; j++) {
            final u = (j / 24 + age * .35) % 1;
            c.drawCircle(
              s.p +
                  Offset(
                    math.cos(u * 18 + age * 3) * ts * 1.6 * (1 - u),
                    -u * ts * 7,
                  ),
              1.6 * k,
              Paint()
                ..color = const Color(0xFFFBBF24)
                    .withValues(alpha: (1 - a) * (1 - u)),
            );
          }
        }
      } else if (age < 2.6) {
        draw.add((
          s.p.dy,
          () => _tree(c, s.p, ts * 1.2, s.kind, 0, false, -(1 - age / 2.6)),
        ));
      }
    }
    draw.sort((a, b) => a.$1.compareTo(b.$1));
    for (final d in draw) {
      d.$2();
    }
    // students studying right now: little flames circling their governorate
    var gi = 0;
    for (final e in live.entries) {
      gi++;
      if (g.g[e.key] == null) continue;
      final p = at(e.key);
      final n = math.min(12, e.value);
      for (var j = 0; j < n; j++) {
        final an = t * .45 + j / n * 6.283 + gi;
        final q =
            p +
            Offset(
              math.cos(an) * 22 * k * 2,
              math.sin(an) * 18 * k * 2 - 6 * k,
            );
        final fl = .8 + .2 * math.sin(t * 13 + j * 5);
        c.drawCircle(
          q,
          4.5 * k,
          Paint()
            ..color = const Color(0xFFFF9E33).withValues(alpha: .9 * fl)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * k),
        );
        c.drawCircle(q, 1.6 * k, Paint()..color = const Color(0xFFFFF3C4));
      }
      final pu = (t * .55 + gi * .3) % 1;
      c.drawCircle(
        p,
        (6 + 40 * pu) * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * k
          ..color = const Color(0xFFFFBF4D).withValues(alpha: .5 * (1 - pu)),
      );
    }
    // fireflies over the forests
    for (final e in govs.entries) {
      if (g.g[e.key] == null) continue;
      final sl = _slots[e.key];
      if (sl == null || sl.isEmpty) continue;
      final nf = math.min(6, (e.value.t / 6).ceil());
      for (var j = 0; j < nf; j++) {
        final s = sl[(j * 5) % math.min(sl.length, math.max(1, e.value.t))];
        final a = .5 + .5 * math.sin(t * 2.3 + s.ph * 3 + j);
        c.drawCircle(
          s.p +
              Offset(
                math.sin(t * .6 + s.ph + j) * 8,
                -ts * 2.5 + math.sin(t * .9 + j) * 5,
              ),
          1.5 * k,
          Paint()
            ..color = const Color(0xFFD9F99D).withValues(alpha: .8 * a)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.5 * k),
        );
      }
    }
    // a seed falling onto the student's governorate when a session starts
    fx.removeWhere((f) {
      final s = sess;
      if (s == null || paths[s.g] == null) return true;
      final sl = _slotsOf(g, s.g, paths[s.g]!);
      final q = sl[math.min(s.idx, sl.length - 1)].p;
      final u = (t - f.t0) / .95;
      if (u >= 1) return true;
      final y = q.dy - 300 * k * (1 - u * u);
      c.drawCircle(
        Offset(q.dx, y),
        5 * k,
        Paint()
          ..color = const Color(0xFFFFFDE0)
          ..maskFilter = MaskFilter.blur(BlurStyle.solid, 4 * k),
      );
      return false;
    });
  }
}
