import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'calm_page.dart' show Moods, moods;
import 'chat_pages.dart' show MyProfile;

/// خارطة الطلاب (js/moodmap.js): a flat map of Iraq (the satellite picture
/// with the governorate borders of js/maps.js) showing how many of the app's
/// students are in each governorate and how they feel today, with reactions
/// that float up from a governorate for a moment and fade.
///
/// studentMap/{uid} = {g, t, m?, d?, r?}; mapReacts/{key} = {u, g, e, t}.

const mmActive = 30 * 86400000, mmNow = 3 * 60000, mmRxGap = 2600;
const mmH = 940.0;

const mmReacts = [
  ('heart', Icons.favorite, Color(0xFFEF4444), 'حب'),
  ('laugh', Icons.sentiment_very_satisfied, Color(0xFFF59E0B), 'ضحك'),
  ('fire', Icons.local_fire_department, Color(0xFFF97316), 'حماس'),
  ('party', Icons.celebration, Color(0xFFA855F7), 'فرحة'),
  ('support', Icons.volunteer_activism, Color(0xFFEC4899), 'دعم'),
  ('tired', Icons.coffee, Color(0xFFA16207), 'سهران'),
  ('sad', Icons.sentiment_dissatisfied, Color(0xFF3B82F6), 'زعلان'),
  ('angry', Icons.mood_bad, Color(0xFFDC2626), 'معصب'),
];

num _n(Object? v) => v is num ? v : 0;

/// The borders: b = [west, east, south, north], g = {gov: {c, r}}.
class IraqGeo {
  final List<num> b;
  final Map<String, ({List<num> c, List<List<num>> r})> g;
  IraqGeo(this.b, this.g);

  static IraqGeo parse(String raw) {
    final j = jsonDecode(raw) as Map;
    return IraqGeo(
      [for (final x in j['b'] as List) x as num],
      {
        for (final e in (j['g'] as Map).entries)
          '${e.key}': (
            c: [for (final x in e.value['c'] as List) x as num],
            r: [
              for (final ring in e.value['r'] as List)
                [for (final x in ring as List) x as num],
            ],
          ),
      },
    );
  }

  double get sx => (b[1] - b[0]).toDouble();
  double get sy => (b[3] - b[2]).toDouble();
  double get w =>
      (mmH * sx * math.cos(33.3 * math.pi / 180) / sy).roundToDouble();

  Offset px(num ix, num iy) =>
      Offset(ix / 100 / sx * w, (1 - iy / 100 / sy) * mmH);

  Path path(String gov) {
    final p = Path();
    for (final r in g[gov]!.r) {
      for (var i = 0; i + 1 < r.length; i += 2) {
        final o = px(r[i], r[i + 1]);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      p.close();
    }
    return p;
  }
}

/// Per governorate: students active in the last 30 days, those here in the
/// last 3 minutes, and today's moods.
({
  Map<String, ({int n, int now, Map<String, int> moods})> stats,
  int total,
  int online,
})
mmStats(Object? all, Iterable<String> govs, int now, String today) {
  final s = {for (final g in govs) g: (n: 0, now: 0, moods: <String, int>{})};
  var total = 0, online = 0;
  if (all is Map) {
    for (final v in all.values) {
      if (v is! Map || !s.containsKey(v['g'])) continue;
      final t = _n(v['t']);
      if (!(now - t < mmActive)) continue;
      final g = '${v['g']}', x = s[g]!;
      final on = now - t < mmNow;
      final m = Map.of(x.moods);
      if (v['m'] != null && v['d'] == today) {
        m['${v['m']}'] = (m['${v['m']}'] ?? 0) + 1;
      }
      s[g] = (n: x.n + 1, now: x.now + (on ? 1 : 0), moods: m);
      total++;
      if (on) online++;
    }
  }
  return (stats: s, total: total, online: online);
}

class MoodMapPage extends StatefulWidget {
  const MoodMapPage({super.key});
  @override
  State<MoodMapPage> createState() => _MoodMapPageState();
}

class _Fl {
  final int id;
  final Offset at;
  final String k;
  final double dx;
  _Fl(this.id, this.at, this.k, this.dx);
}

class _MoodMapPageState extends State<MoodMapPage> {
  IraqGeo? geo;
  Map<String, Path> paths = {};
  final tc = TransformationController();
  Size? _view;
  String sel = '', myGov = '', myMood = '';
  Map<String, ({int n, int now, Map<String, int> moods})> stats = {};
  int total = 0, online = 0;
  bool loaded = false, denied = false, signedIn = false;
  Timer? _slow, _fast;
  final mine = <String>{}, seen = <String>{};
  final fls = <_Fl>[];
  int _fid = 0, lastRx = 0;
  final rx = <String, int>{};
  final ping = <String, int>{};
  Future<void>? joined;

  @override
  void initState() {
    super.initState();
    signedIn = Auth.instance.signedIn;
    _start();
  }

  @override
  void dispose() {
    _slow?.cancel();
    _fast?.cancel();
    tc.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final g = IraqGeo.parse(
      await rootBundle.loadString('assets/geo/iraq_geo.json'),
    );
    setState(() {
      geo = g;
      paths = {for (final k in g.g.keys) k: g.path(k)};
    });
    if (!signedIn) return;
    try {
      final u = await MyProfile.get();
      final gv = normalizeGov('${u['governorate'] ?? ''}');
      myGov = iraqGovernorates.contains(gv) ? gv : '';
    } catch (_) {}
    myMood = (await Moods.instance.load())[dayKey(DateTime.now())] ?? '';
    if (mounted) setState(() {});
    joined = _ping();
    _load();
    _sweep();
    _slow = Timer.periodic(const Duration(seconds: 60), (_) {
      _ping();
      _load();
    });
    _fast = Timer.periodic(const Duration(milliseconds: 2500), (_) => _rx());
  }

  /// studentMap/{uid}: the governorate and today's mood (app._smPing).
  Future<void> _ping() async {
    final a = Auth.instance;
    if (myGov.isEmpty || !a.signedIn) return;
    final today = dayKey(DateTime.now());
    await a.patchAs('studentMap/${a.uid}', {
      'g': myGov,
      't': {'.sv': 'timestamp'},
      if (myMood.isNotEmpty) ...{'m': myMood, 'd': today},
    });
  }

  Future<void> _load() async {
    try {
      final all = await Auth.instance.getAs('studentMap');
      final r = mmStats(
        all,
        geo!.g.keys,
        Points.instance.now(),
        dayKey(DateTime.now()),
      );
      if (!mounted) return;
      setState(() {
        stats = r.stats;
        total = r.total;
        online = r.online;
        loaded = true;
      });
    } catch (e) {
      if ('$e'.contains('ermission') || '$e'.contains('401')) {
        if (mounted) setState(() => denied = true);
      }
    }
  }

  /// The reactions of the last few seconds, from everybody.
  Future<void> _rx() async {
    final now = Points.instance.now();
    try {
      final v = await Auth.instance.getAs(
        'mapReacts',
        query: {'orderBy': '"t"', 'startAt': '${now - 8000}'},
      );
      if (v is! Map || !mounted) return;
      for (final e in v.entries) {
        final x = e.value;
        if (x is! Map || mine.contains(e.key) || !seen.add('${e.key}')) {
          continue;
        }
        if (!geo!.g.containsKey(x['g']) || now - _n(x['t']) > 20000) continue;
        _float('${x['g']}', '${x['e']}');
      }
    } catch (_) {}
  }

  /// Reactions older than two minutes are cleared by whoever opens the map.
  Future<void> _sweep() async {
    try {
      final v = await Auth.instance.getAs(
        'mapReacts',
        query: {
          'orderBy': '"t"',
          'endAt': '${Points.instance.now() - 120000}',
          'limitToFirst': '40',
        },
      );
      if (v is! Map || v.isEmpty) return;
      await Auth.instance.patchAs('', {
        for (final k in v.keys) 'mapReacts/$k': null,
      });
    } catch (_) {}
  }

  void _float(String g, String k) {
    final c = geo?.g[g];
    if (c == null || fls.length > 30) return;
    final r = math.Random();
    final f = _Fl(
      ++_fid,
      geo!.px(c.c[0], c.c[1]) +
          Offset((r.nextDouble() - .5) * 50, (r.nextDouble() - .5) * 30),
      k,
      (r.nextDouble() - .5) * 40,
    );
    setState(() {
      fls.add(f);
      rx[g] = (rx[g] ?? 0) + 1;
      ping[g] = _fid;
    });
    Future.delayed(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => fls.remove(f));
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && ping[g] == f.id) setState(() => ping.remove(g));
    });
    Future.delayed(const Duration(seconds: 60), () {
      if (mounted) rx[g] = math.max(0, (rx[g] ?? 0) - 1);
    });
  }

  Future<void> _react(String k) async {
    final a = Auth.instance;
    if (myGov.isEmpty || !a.signedIn) return;
    final n = DateTime.now().millisecondsSinceEpoch;
    if (n - lastRx < mmRxGap) {
      HapticFeedback.lightImpact();
      return;
    }
    setState(() => lastRx = n);
    Future.delayed(const Duration(milliseconds: mmRxGap), () {
      if (mounted) setState(() {});
    });
    const abc = '0123456789abcdefghijklmnopqrstuvwxyz';
    final r = math.Random();
    final key =
        '${n.toRadixString(36)}_${a.uid!.substring(0, math.min(6, a.uid!.length))}'
        '${List.generate(4, (_) => abc[r.nextInt(36)]).join()}';
    mine.add(key);
    _float(myGov, k);
    await joined;
    const sv = {'.sv': 'timestamp'};
    await a.patchAs('', {
      'mapReacts/$key': {'u': a.uid, 'g': myGov, 'e': k, 't': sv},
      'studentMap/${a.uid}/r': sv,
    });
  }

  Future<void> _setGov(String g) async {
    final a = Auth.instance;
    setState(() => myGov = g);
    await a.patchAs('users/${a.uid}', {'governorate': g});
    try {
      (await MyProfile.get())['governorate'] = g;
    } catch (_) {}
    joined = _ping();
    await joined;
    Future.delayed(const Duration(milliseconds: 800), _load);
  }

  Future<void> _mood(String k) async {
    setState(() => myMood = k);
    await Moods.instance.set(k, gov: myGov);
    Future.delayed(const Duration(milliseconds: 800), _load);
  }

  // ---------- the map's view ----------

  void _fit(Size v) {
    final g = geo;
    if (g == null) return;
    _view = v;
    final z = math.min(v.width / g.w, v.height / mmH) * .96;
    tc.value = Matrix4.identity()
      ..translateByDouble(
        (v.width - g.w * z) / 2,
        (v.height - mmH * z) / 2,
        0,
        1,
      )
      ..scaleByDouble(z, z, 1, 1);
  }

  void _zoom(double k) {
    final v = _view;
    if (v == null) return;
    final c = Offset(v.width / 2, v.height / 2);
    final s = tc.value.getMaxScaleOnAxis();
    final z0 = geo == null ? 1 : math.min(v.width / geo!.w, v.height / mmH);
    final nk = (s * k).clamp(z0 * .9, z0 * 8) / s;
    tc.value = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(nk, nk, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1)
      ..multiply(tc.value);
  }

  void _tap(Offset local) {
    String hit = '';
    for (final e in paths.entries) {
      if (e.value.contains(local)) {
        hit = e.key;
        break;
      }
    }
    setState(() => sel = sel == hit ? '' : hit);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E3522),
      body: geo == null
          ? Column(
              children: [
                _top(),
                const Expanded(
                  child: Center(child: CircularProgressIndicator(color: _gold)),
                ),
              ],
            )
          : Column(
              children: [
                _top(),
                Expanded(child: _map()),
                _sheet(),
              ],
            ),
    );
  }

  Widget _top() {
    final pad = MediaQuery.paddingOf(context).top;
    Widget pill(IconData ic, String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: .5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AkIcon(ic, size: 13, color: c),
          const SizedBox(width: 4),
          Text(
            t,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 12, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A2A1A), Color(0xFF0E3522)],
        ),
        border: Border(bottom: BorderSide(color: Color(0x33E9C987))),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'رجوع',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ),
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _gold.withValues(alpha: .15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.public_rounded, color: _gold, size: 21),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'خارطة الطلاب',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          if (loaded)
            Flexible(
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  pill(Icons.groups_rounded, '$total طالب', _gold),
                  if (online > 0)
                    pill(Icons.circle, '$online هسه', const Color(0xFF4ADE80)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _map() {
    final g = geo!;
    final max = math.max(1, stats.values.fold(0, (a, s) => math.max(a, s.n)));
    return LayoutBuilder(
      builder: (_, c) {
        if (_view != c.biggest) {
          final first = _view == null;
          _view = c.biggest;
          if (first) _fit(c.biggest);
        }
        return Stack(
          children: [
            InteractiveViewer(
              transformationController: tc,
              constrained: false,
              boundaryMargin: const EdgeInsets.all(600),
              minScale: .1,
              maxScale: 20,
              child: GestureDetector(
                onTapUp: (d) => _tap(d.localPosition),
                child: SizedBox(
                  width: g.w,
                  height: mmH,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: Image.asset(
                          'assets/geo/iraq-sat-2k.jpg',
                          fit: BoxFit.fill,
                        ),
                      ),
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: tc,
                          builder: (_, _) => CustomPaint(
                            painter: _MapPainter(
                              paths,
                              {
                                for (final k in paths.keys)
                                  k:
                                      .06 +
                                      .5 * math.sqrt((stats[k]?.n ?? 0) / max),
                              },
                              sel,
                              ping.keys.toSet(),
                              tc.value.getMaxScaleOnAxis(),
                            ),
                          ),
                        ),
                      ),
                      ..._labels(g),
                      for (final f in fls) _flWidget(f),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              child: Column(
                children: [
                  for (final (i, k) in [
                    (Icons.add, 1.4),
                    (Icons.remove, 1 / 1.4),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: IconButton.filledTonal(
                        onPressed: () => _zoom(k),
                        icon: AkIcon(i),
                      ),
                    ),
                  IconButton.filledTonal(
                    tooltip: 'رجّع الخارطة',
                    onPressed: () => _fit(c.biggest),
                    icon: const AkIcon(Icons.center_focus_strong),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _labels(IraqGeo g) {
    return [
      for (final e in g.g.entries)
        Positioned(
          left: g.px(e.value.c[0], e.value.c[1]).dx,
          top: g.px(e.value.c[0], e.value.c[1]).dy,
          child: AnimatedBuilder(
            animation: tc,
            builder: (_, _) {
              final z = tc.value.getMaxScaleOnAxis();
              final v = _view;
              final z0 = v == null
                  ? z
                  : math.min(v.width / g.w, v.height / mmH);
              final s = stats[e.key];
              final top = s == null
                  ? null
                  : (moods.map((m) => (m, s.moods[m.$1] ?? 0)).toList()
                          ..sort((a, b) => b.$2.compareTo(a.$2)))
                        .first;
              final on = sel == e.key;
              return FractionalTranslation(
                translation: const Offset(-.5, -.5),
                child: Transform.scale(
                  scale: 1 / z,
                  child: GestureDetector(
                    onTap: () => setState(() => sel = on ? '' : e.key),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(9, 3, 7, 3),
                          decoration: BoxDecoration(
                            color: on
                                ? const Color(0xFFE9C987)
                                : const Color(0xC70E3522),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: on
                                  ? const Color(0xFFE9C987)
                                  : Colors.white24,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: top != null && top.$2 > 0
                                      ? top.$1.$4
                                      : Colors.white54,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${s?.n ?? 0}',
                                style: TextStyle(
                                  color: on
                                      ? const Color(0xFF0E3522)
                                      : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (on || z > z0 * 1.8)
                          Text(
                            e.key,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              shadows: [
                                Shadow(blurRadius: 3),
                                Shadow(blurRadius: 8),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
    ];
  }

  Widget _flWidget(_Fl f) {
    final r = mmReacts.where((x) => x.$1 == f.k).firstOrNull;
    if (r == null) return const SizedBox();
    return Positioned(
      left: f.at.dx,
      top: f.at.dy,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(f.id),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 2200),
          curve: Curves.easeOut,
          builder: (_, v, child) => Transform.translate(
            offset: Offset(f.dx * v - 19, -90 * v - 19),
            child: Opacity(
              opacity: v < .75 ? 1 : (1 - (v - .75) / .25),
              child: Transform.scale(
                scale: (v < .15 ? v / .15 : 1) / tc.value.getMaxScaleOnAxis(),
                child: child,
              ),
            ),
          ),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: r.$3,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [BoxShadow(color: r.$3, blurRadius: 14)],
            ),
            child: Icon(r.$2, color: Colors.white, size: 21),
          ),
        ),
      ),
    );
  }

  Widget _sheet() {
    final s = stats[sel];
    final sum = s == null
        ? 0
        : moods.fold<int>(0, (a, m) => a + (s.moods[m.$1] ?? 0));
    final cool = DateTime.now().millisecondsSinceEpoch - lastRx < mmRxGap;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            if (sel.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 18,
                              color: AppColors.copper,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                sel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${s?.n ?? 0} طالب${(s?.now ?? 0) > 0 ? ' · ${s!.now} هسه' : ''}${(rx[sel] ?? 0) > 0 ? ' · ${rx[sel]} تفاعل' : ''}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'سد',
                    onPressed: () => setState(() => sel = ''),
                    icon: const AkIcon(Icons.close),
                  ),
                ],
              ),
              if (sum == 0)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'محد كتب مزاجه اليوم بهاي المحافظة.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              else
                for (final m in moods)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(m.$3, size: 16, color: m.$4),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 52,
                          child: Text(
                            m.$2,
                            style: TextStyle(color: m.$4, fontSize: 12),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (s!.moods[m.$1] ?? 0) / sum,
                              minHeight: 7,
                              color: m.$4,
                              backgroundColor: AppColors.border,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('${s.moods[m.$1] ?? 0}'),
                      ],
                    ),
                  ),
              const Divider(),
            ],
            if (!signedIn) ...[
              const Text(
                'سجّل دخولك حتى تشوف الطلاب وتتفاعل',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _ink,
                  foregroundColor: _gold,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                ),
                child: const Text(
                  'تسجيل الدخول',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ] else if (denied) ...[
              const Text(
                'الخارطة بعدها ما مفعلة',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ] else if (myGov.isEmpty) ...[
              const Text(
                'من يا محافظة انت؟',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 130,
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final g in geo!.g.keys)
                        Material(
                          color: AppColors.greenLight,
                          shape: const StadiumBorder(),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: () => _setGov(g),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              child: Text(
                                g,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.green,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  const Text(
                    'مزاجك',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        runSpacing: 4,
                        children: [
                          for (final m in moods)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: Material(
                                color: myMood == m.$1
                                    ? m.$4
                                    : m.$4.withValues(alpha: .1),
                                shape: const StadiumBorder(),
                                child: InkWell(
                                  customBorder: const StadiumBorder(),
                                  onTap: () => _mood(m.$1),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          m.$3,
                                          size: 16,
                                          color: myMood == m.$1
                                              ? Colors.white
                                              : m.$4,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          m.$2,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                            color: myMood == m.$1
                                                ? Colors.white
                                                : m.$4,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Opacity(
                opacity: cool ? .45 : 1,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final r in mmReacts)
                      Tooltip(
                        message: r.$4,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _react(r.$1),
                          child: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: r.$3,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: r.$3.withValues(alpha: .45),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(r.$2, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'تفاعلك يطلع فوق $myGov ويختفي بثواني، والكل يشوفه',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  final Map<String, Path> paths;
  final Map<String, double> alpha;
  final String sel;
  final Set<String> ping;
  final double zoom;
  _MapPainter(this.paths, this.alpha, this.sel, this.ping, this.zoom);

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()..fillType = PathFillType.evenOdd;
    outline.addRect(
      Rect.fromLTWH(-2000, -2000, size.width + 4000, size.height + 4000),
    );
    for (final p in paths.values) {
      outline.addPath(p, Offset.zero);
    }
    canvas.drawPath(outline, Paint()..color = const Color(0x80071F14));
    final z = zoom <= 0 ? 1 : zoom;
    for (final e in paths.entries) {
      final on = e.key == sel, pg = ping.contains(e.key);
      canvas.drawPath(
        e.value,
        Paint()
          ..color = on
              ? const Color(0x52E9C987)
              : Color.fromRGBO(
                  56,
                  189,
                  248,
                  pg ? .6 : (alpha[e.key] ?? .06).clamp(0, 1),
                ),
      );
      canvas.drawPath(
        e.value,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = (on ? 2.6 : 1.3) / z
          ..color = on ? const Color(0xFFE9C987) : const Color(0xBFFFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => true;
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);
