import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/glow.dart';
import '../data/models.dart';
import '../screens/moodmap_page.dart' show IraqGeo;
import '../widgets/iraq_map.dart' show loadIraqGeo;
import 'chat_pages.dart' show MyProfile;

// ضوّي العراق (in the المؤقتات group of المزيد): Iraq at night in 3D. Every
// student studying right now is a light in their governorate; start the
// timer and yours lights up too, brighter the more you study today.
// The timer and the points are in data/glow.dart.

const _night = Color(0xFF050914);
const _amber = Color(0xFFFFB648);
const _font = 'Tajawal';

class GlowPage extends StatefulWidget {
  /// For tests: the timer's clock and no network.
  final int Function()? clock;
  final bool offline;
  const GlowPage({super.key, this.clock, this.offline = false});
  @override
  State<GlowPage> createState() => _GlowPageState();
}

class _GlowPageState extends State<GlowPage> with WidgetsBindingObserver {
  late final GlowTimer timer = GlowTimer(clock: widget.clock);
  final live = GlowLive();
  final scene = GlowSceneController();
  String gov = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer.addListener(_changed);
    unawaited(timer.load());
    unawaited(_loadGov());
    if (!widget.offline) {
      unawaited(_loadLive());
      _poll = Timer.periodic(const Duration(seconds: 30), (_) => _loadLive());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    timer.removeListener(_changed);
    timer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      timer.resumed();
      if (!widget.offline) unawaited(_loadLive());
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadGov() async {
    final p = await SharedPreferences.getInstance();
    var g = p.getString(glowGovKey) ?? '';
    if (g.isEmpty && Auth.instance.signedIn && !widget.offline) {
      try {
        final u = await MyProfile.get();
        g = normalizeGov('${u['governorate'] ?? ''}');
      } catch (_) {}
    }
    if (!iraqGovernorates.contains(g)) g = '';
    if (mounted) setState(() => gov = g);
  }

  Future<void> _loadLive() async {
    await live.load();
    if (mounted) setState(() {});
  }

  /// Counts on the map: everyone studying, me included while my light is on.
  Map<String, int> get counts {
    final c = live.all;
    final r = timer.run;
    if (r != null && r.running && !timer.full && r.gov.isNotEmpty) {
      if ((live.real[r.gov] ?? 0) == 0) c[r.gov] = (c[r.gov] ?? 0) + 1;
    }
    return c;
  }

  Future<String?> _pickGov() => showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF0B1230),
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'منين تدرس؟',
              style: TextStyle(
                fontFamily: _font,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final g in iraqGovernorates)
                  ChoiceChip(
                    label: Text(g),
                    selected: g == gov,
                    onSelected: (_) => Navigator.pop(c, g),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _chooseGov() async {
    final g = await _pickGov();
    if (g == null) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(glowGovKey, g);
    setState(() => gov = g);
    scene.focus(g);
  }

  Future<void> _start() async {
    if (gov.isEmpty) {
      await _chooseGov();
      if (gov.isEmpty) return;
    }
    await timer.start(gov);
    scene.focus(gov);
  }

  Future<void> _finish() async {
    final r = timer.run;
    if (r == null) return;
    if (r.elapsed(timer.now) < 60000) {
      await timer.finish();
      return;
    }
    await timer.finish();
    if (!mounted) return;
    final l = timer.last;
    if (l != null) _done(l.mins, l.pts);
  }

  void _done(int mins, int pts) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: const Color(0xFF0B1230),
      icon: const Icon(Icons.wb_twilight_rounded, color: _amber, size: 44),
      title: Text(
        'ضوّيت $mins دقيقة',
        textAlign: TextAlign.center,
        style: const TextStyle(fontFamily: _font, color: Colors.white),
      ),
      content: Text(
        pts > 0
            ? 'أخذت $pts نقطة من هالجلسة ✨\nضوّك اليوم: ${glowLevels[glowLevel(timer.todayMins)].$2}'
            : 'كمّل $glowBlock دقيقة حتى تاخذ أول نقطة',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white70, height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('تمام'),
        ),
      ],
    ),
  );

  void _info() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF0B1230),
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: DefaultTextStyle(
          style: const TextStyle(color: Colors.white70, height: 1.7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'شلون يشتغل؟',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: _font,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '🌙 هاي خارطة العراق بالليل. كل ضوّ بيها طالب يدرس هسه.\n'
                '🔆 من تبدي، محافظتك تضوي ويطلع منها عمود نور يشوفه الكل.\n'
                '⏱️ المؤقت يعد عادي. تكدر توقفه وقت ما تريد، ولو طلعت من التطبيق يبقى يعد.',
              ),
              const SizedBox(height: 12),
              const Text(
                'النقاط',
                style: TextStyle(
                  fontFamily: _font,
                  fontWeight: FontWeight.w800,
                  color: _amber,
                  fontSize: 16,
                ),
              ),
              Text(
                '• كل $glowBlock دقيقة دراسة = نقطة.\n'
                '• كل ساعة كاملة = نقطة زيادة.\n'
                '• أول $glowFirstMins دقيقة باليوم = $glowFirstBonus نقاط هدية.\n'
                '• أكثر شي $glowDayCap نقطة باليوم من هالمؤقت.\n'
                '• الجلسة الوحدة تعد لحد ${glowMaxMins ~/ 60} ساعات.',
              ),
              const SizedBox(height: 12),
              const Text(
                'ضوّك اليوم',
                style: TextStyle(
                  fontFamily: _font,
                  fontWeight: FontWeight.w800,
                  color: _amber,
                  fontSize: 16,
                ),
              ),
              for (final l in glowLevels)
                Row(
                  children: [
                    Icon(Icons.circle, size: 12, color: l.$3),
                    const SizedBox(width: 8),
                    Expanded(child: Text(l.$2)),
                    Text(l.$1 == 0 ? 'من أول دقيقة' : 'من ${l.$1} دقيقة'),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = counts;
    final r = timer.run;
    final lvl = glowLevel(timer.todayMins);
    return Scaffold(
      backgroundColor: _night,
      body: Stack(
        children: [
          Positioned.fill(
            child: GlowScene(
              controller: scene,
              counts: c,
              mine: r?.gov ?? gov,
              on: r != null && r.running && !timer.full,
              level: lvl,
              bottom: r == null ? 215 : 290,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ضوّي العراق',
                          style: TextStyle(
                            fontFamily: _font,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          _liveText(c),
                          key: const Key('glow-live'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFFFD48A),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'شلون يشتغل؟',
                    onPressed: _info,
                    icon: const Icon(
                      Icons.help_outline_rounded,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Align(alignment: Alignment.bottomCenter, child: _panel(r, lvl)),
        ],
      ),
    );
  }

  static String _liveText(Map<String, int> c) {
    final n = c.values.fold(0, (s, v) => s + v);
    if (n == 0) return 'العراق نايم.. كون أول ضوّ';
    final where = c.length == 1 ? 'بـ${c.keys.first}' : 'بـ${c.length} محافظات';
    return n == 1 ? 'طالب واحد يدرس هسه $where' : '$n يدرسون هسه $where';
  }

  Widget _panel(GlowRun? r, int lvl) {
    final l = glowLevels[lvl];
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 560),
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xE60B1230),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x3348A8FF)),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24)],
      ),
      child: SafeArea(
        top: false,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: r == null ? _idle(l) : _running(r, l),
        ),
      ),
    );
  }

  Widget _levelRow((int, String, Color) l) => Row(
    children: [
      Icon(Icons.wb_incandescent_rounded, color: l.$3, size: 18),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          'ضوّك اليوم: ${l.$2} · ${timer.todayMins} دقيقة',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ),
      Text(
        'نقاط اليوم ${timer.dayPts}/$glowDayCap',
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
    ],
  );

  Widget _idle((int, String, Color) l) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InkWell(
        key: const Key('glow-gov'),
        borderRadius: BorderRadius.circular(12),
        onTap: _chooseGov,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.location_on_rounded, color: _amber, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  gov.isEmpty ? 'اختار محافظتك' : 'تضوّي من $gov',
                  style: const TextStyle(
                    fontFamily: _font,
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Text(
                'تغيير',
                style: TextStyle(color: Color(0xFF7FD4FF), fontSize: 13),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 6),
      _levelRow(l),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('glow-start'),
        style: FilledButton.styleFrom(
          backgroundColor: _amber,
          foregroundColor: const Color(0xFF2A1700),
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        onPressed: _start,
        icon: const Icon(Icons.flare_rounded),
        label: const Text('ضوّي وابدأ'),
      ),
    ],
  );

  Widget _running(GlowRun r, (int, String, Color) l) {
    final e = r.elapsed(timer.now);
    final full = timer.full;
    final left = glowToNext(e);
    final status = full
        ? 'وصلت ${glowMaxMins ~/ 60} ساعات: خلّص الجلسة وارتاح شوية'
        : r.running
        ? 'ضوّك شغّال بـ${r.gov} 🔆'
        : 'متوقف مؤقتاً، ضوّك مطفي';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          glowClock(e),
          key: const Key('glow-clock'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: _font,
            fontSize: 46,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: r.running ? Colors.white : Colors.white54,
            fontFeatures: const [FontFeature.tabularFigures()],
            shadows: [
              if (r.running)
                Shadow(color: l.$3.withValues(alpha: .7), blurRadius: 18),
            ],
          ),
        ),
        Text(
          status,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: r.running ? const Color(0xFFFFD48A) : Colors.white60,
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 10),
        if (!full) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: 1 - left / (glowBlock * 60000),
              minHeight: 7,
              backgroundColor: const Color(0x22FFFFFF),
              color: l.$3,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'النقطة الجاية بعد ${glowClock(left).replaceFirst('00:', '')}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ),
              Text(
                'هالجلسة: ${r.got} نقطة',
                key: const Key('glow-got'),
                style: const TextStyle(color: _amber, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        _levelRow(l),
        if (!Auth.instance.signedIn)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'سجّل دخولك حتى تنحسب النقاط ويشوف الناس ضوّك',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF7FD4FF), fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (!full)
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('glow-pause'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white30),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: r.running ? timer.pause : timer.resume,
                  icon: Icon(
                    r.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(r.running ? 'إيقاف مؤقت' : 'كمّل'),
                ),
              ),
            if (!full) const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                key: const Key('glow-finish'),
                style: FilledButton.styleFrom(
                  backgroundColor: _amber,
                  foregroundColor: const Color(0xFF2A1700),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _finish,
                icon: const Icon(Icons.check_rounded),
                label: const Text('خلّصت'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ===================================================================== scene

class GlowSceneController {
  _GlowSceneState? _s;
  void focus(String gov) => _s?._focus(gov);
}

/// Iraq at night as a raised block of land under the stars, tilted toward
/// you; drag to turn it. Lit governorates glow by how many study there.
class GlowScene extends StatefulWidget {
  final Map<String, int> counts;
  final String mine;
  final bool on;
  final int level;

  /// Room the panel takes at the bottom.
  final double bottom;
  final GlowSceneController? controller;
  const GlowScene({
    this.bottom = 0,
    super.key,
    required this.counts,
    required this.mine,
    required this.on,
    required this.level,
    this.controller,
  });
  @override
  State<GlowScene> createState() => _GlowSceneState();
}

class _GlowSceneState extends State<GlowScene>
    with SingleTickerProviderStateMixin {
  GlowShape? shape;
  final t = ValueNotifier(0.0);
  late final Ticker _tick;
  double yaw = 0, pitch = .98, _yawTo = 0;

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
    loadIraqGeo().then((g) {
      if (mounted) setState(() => shape = GlowShape.of(g));
    }, onError: (_) {});
    _tick = createTicker((d) {
      t.value = d.inMicroseconds / 1e6;
      yaw += (_yawTo - yaw) * .08;
    })..start();
  }

  @override
  void didUpdateWidget(GlowScene o) {
    super.didUpdateWidget(o);
    widget.controller?._s = this;
  }

  @override
  void dispose() {
    _tick.dispose();
    t.dispose();
    super.dispose();
  }

  /// Turns the map a little so [gov] faces you.
  void _focus(String gov) {
    final c = shape?.centers[gov];
    if (c == null) return;
    _yawTo = (-c.dx * .5).clamp(-.45, .45);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanUpdate: (d) {
      _yawTo = (_yawTo - d.delta.dx * .006).clamp(-.8, .8);
      pitch = (pitch + d.delta.dy * .004).clamp(.55, 1.15);
    },
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: GlowPainter(
          t: t,
          shape: shape,
          counts: widget.counts,
          mine: widget.mine,
          on: widget.on,
          level: widget.level,
          bottom: widget.bottom,
          view: () => (yaw, pitch),
        ),
      ),
    ),
  );
}

/// The governorates as flat outlines, centred on 0 and scaled to ±1.
class GlowShape {
  final Map<String, List<List<Offset>>> rings;
  final Map<String, Offset> centers;
  final List<List<Offset>> all;
  GlowShape(this.rings, this.centers)
    : all = [for (final r in rings.values) ...r];

  static GlowShape of(IraqGeo g) {
    final k = math.cos(33.3 * math.pi / 180);
    final cx = g.sx / 2, cy = g.sy / 2;
    final half = math.max(g.sx * k, g.sy) / 2;
    Offset p(num ix, num iy) =>
        Offset((ix / 100 - cx) * k / half, (iy / 100 - cy) / half);
    return GlowShape(
      {
        for (final e in g.g.entries)
          e.key: [
            for (final r in e.value.r)
              [for (var i = 0; i + 1 < r.length; i += 2) p(r[i], r[i + 1])],
          ],
      },
      {for (final e in g.g.entries) e.key: p(e.value.c[0], e.value.c[1])},
    );
  }
}

class GlowPainter extends CustomPainter {
  final ValueNotifier<double> t;
  final GlowShape? shape;
  final Map<String, int> counts;
  final String mine;
  final bool on;
  final int level;
  final double bottom;
  final (double, double) Function() view;
  GlowPainter({
    this.bottom = 0,
    required this.t,
    required this.shape,
    required this.counts,
    required this.mine,
    required this.on,
    required this.level,
    required this.view,
  }) : super(repaint: t);

  static const _h = .075;
  static final _labels = <String, TextPainter>{};

  late Size _s;
  late double _rad, _cx, _cy, _cosY, _sinY, _cosP, _sinP;

  /// Map (x north-up, y) at height z → the screen.
  Offset _pt(double x, double y, double z) {
    final xr = x * _cosY - y * _sinY, yr = x * _sinY + y * _cosY;
    final v = yr * _cosP + z * _sinP, d = yr * _sinP - z * _cosP;
    final k = 2.8 / (2.8 + d);
    return Offset(_cx + xr * k * _rad, _cy - v * k * _rad);
  }

  Path _path(List<List<Offset>> rings, double z) {
    final p = Path();
    for (final r in rings) {
      for (var i = 0; i < r.length; i++) {
        final o = _pt(r[i].dx, r[i].dy, z);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      p.close();
    }
    return p;
  }

  double _hash(int a, int b) {
    final x = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas c, Size s) {
    final time = t.value;
    _s = s;
    _sky(c, time);
    final sh = shape;
    if (sh == null) return;
    final (yaw0, pitch) = view();
    final yaw = yaw0 + math.sin(time * .18) * .05;
    _cosY = math.cos(yaw);
    _sinY = math.sin(yaw);
    _cosP = math.cos(pitch);
    _sinP = math.sin(pitch);
    // fit the land in the space above the panel, whichever way it turns
    _rad = 1;
    _cx = _cy = 0;
    var b = Rect.zero;
    var first = true;
    for (final r in sh.all) {
      for (var i = 0; i < r.length; i += 3) {
        for (final z in const [0.0, _h]) {
          final q = _pt(r[i].dx, r[i].dy, z);
          b = first
              ? Rect.fromLTWH(q.dx, q.dy, 0, 0)
              : b.expandToInclude(Rect.fromLTWH(q.dx, q.dy, 0, 0));
          first = false;
        }
      }
    }
    const y0 = 70.0;
    final y1 = math.max(y0 + 120, s.height - bottom);
    _rad = math.min((s.width - 24) / b.width, (y1 - y0) / b.height);
    _cx = s.width / 2 - b.center.dx * _rad;
    _cy = (y0 + y1) / 2 - b.center.dy * _rad;

    // the land: a shadow, then the cliffs built up layer by layer
    c.drawPath(
      _path(sh.all, 0).shift(Offset(0, _rad * .05)),
      Paint()
        ..color = const Color(0xAA000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    const layers = 7;
    for (var i = 0; i < layers; i++) {
      final z = _h * i / layers;
      c.drawPath(
        _path(sh.all, z),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF07102A),
            const Color(0xFF1E3B7E),
            i / layers,
          )!,
      );
    }

    // the top: each governorate, warmer the more study there
    final top = <String, Path>{};
    for (final e in sh.rings.entries) {
      final p = top[e.key] = _path(e.value, _h);
      final n = counts[e.key] ?? 0;
      final heat = math.min(1.0, n / 10) * .5 + (on && e.key == mine ? .3 : 0);
      c.drawPath(
        p,
        Paint()
          ..color = Color.lerp(
            const Color(0xFF101C40),
            const Color(0xFF5A3A12),
            heat,
          )!,
      );
    }
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0x445B8CFF);
    for (final p in top.values) {
      c.drawPath(p, border);
    }
    c.drawPath(
      _path(sh.all, _h),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0x8836C5FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    if (mine.isNotEmpty && top[mine] != null) {
      c.drawPath(
        top[mine]!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _amber.withValues(alpha: on ? .9 : .45),
      );
    }

    // the lights: far ones first
    final govs = sh.centers.keys.toList()
      ..sort((a, b) {
        double d(String g) {
          final o = sh.centers[g]!;
          return o.dx * _sinY + o.dy * _cosY;
        }

        return d(b).compareTo(d(a));
      });
    for (var gi = 0; gi < govs.length; gi++) {
      final g = govs[gi];
      final n = counts[g] ?? 0;
      final me = on && g == mine;
      if (n == 0 && !me) continue;
      _lights(c, sh, g, iraqGovernorates.indexOf(g), n, me, time);
    }
    if (mine.isNotEmpty && sh.centers[mine] != null) {
      _beacon(c, sh.centers[mine]!, time);
    }
    // names: the busiest few, and mine
    final named =
        (govs.where((g) => (counts[g] ?? 0) > 0).toList()
              ..sort((a, b) => counts[b]!.compareTo(counts[a]!)))
            .take(6)
            .toSet();
    if (mine.isNotEmpty) named.add(mine);
    for (final g in govs) {
      if (!named.contains(g)) continue;
      final n = counts[g] ?? 0;
      final o = sh.centers[g]!;
      final at = _pt(o.dx, o.dy, _h) + const Offset(0, 9);
      final txt = n > 0 ? '$g · $n' : g;
      final tp = _labels.putIfAbsent(
        txt,
        () => TextPainter(
          text: TextSpan(
            text: txt,
            style: TextStyle(
              fontFamily: _font,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: g == mine ? const Color(0xFFFFE0A8) : Colors.white70,
              shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout(),
      );
      tp.paint(c, at - Offset(tp.width / 2, 0));
    }
  }

  void _sky(Canvas c, double time) {
    final s = _s;
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF03060F), Color(0xFF0A1433), Color(0xFF1A1946)],
          stops: [0, .6, 1],
        ).createShader(Offset.zero & s),
    );
    final star = Paint();
    for (var i = 0; i < 110; i++) {
      final x = _hash(i, 1) * s.width, y = _hash(i, 2) * s.height * .75;
      final tw =
          .35 + .65 * (.5 + .5 * math.sin(time * (1 + _hash(i, 3) * 2) + i));
      star.color = Colors.white.withValues(alpha: tw * (.3 + _hash(i, 4) * .6));
      c.drawCircle(Offset(x, y), .6 + _hash(i, 5) * 1.1, star);
    }
    // a shooting star now and then
    final k = (time / 9).floor(), f = time / 9 - k;
    if (f < .12) {
      final a = Offset(_hash(k, 7) * s.width, _hash(k, 8) * s.height * .3);
      final b = a + Offset(-90 * f / .12, 40 * f / .12);
      c.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 1.6
          ..shader = LinearGradient(
            colors: [Colors.white.withValues(alpha: 0), Colors.white],
          ).createShader(Rect.fromPoints(a, b)),
      );
    }
    // the moon
    final m = Offset(s.width * .16, s.height * .13);
    final r = math.min(s.width, s.height) * .05;
    c.drawCircle(
      m,
      r * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0x33FFF3C4), const Color(0x00FFF3C4)],
        ).createShader(Rect.fromCircle(center: m, radius: r * 2.4)),
    );
    c.saveLayer(Rect.fromCircle(center: m, radius: r * 1.2), Paint());
    c.drawCircle(m, r, Paint()..color = const Color(0xFFFFF1C9));
    c.drawCircle(
      m + Offset(r * .45, -r * .2),
      r * .92,
      Paint()..blendMode = BlendMode.dstOut,
    );
    c.restore();
  }

  void _lights(
    Canvas c,
    GlowShape sh,
    String g,
    int gi,
    int n,
    bool me,
    double time,
  ) {
    final o = sh.centers[g]!;
    final at = _pt(o.dx, o.dy, _h);
    final power = math.log(1 + n + (me ? 2 : 0));
    final rad = _rad * (.045 + .03 * power);
    c.drawCircle(
      at,
      rad,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = RadialGradient(
          colors: [
            const Color(0xE0FFB648),
            const Color(0x55FF8A2A),
            const Color(0x00FF8A2A),
          ],
          stops: const [0, .45, 1],
        ).createShader(Rect.fromCircle(center: at, radius: rad)),
    );
    // the windows of houses where someone studies
    final dots = math.min(40, n * 3 + (me ? 4 : 0));
    final dot = Paint()..blendMode = BlendMode.plus;
    for (var i = 0; i < dots; i++) {
      final a = _hash(gi, i * 2) * math.pi * 2;
      final d = math.sqrt(_hash(gi, i * 2 + 1)) * (.025 + .012 * power);
      final p = _pt(o.dx + math.cos(a) * d, o.dy + math.sin(a) * d, _h);
      final tw = .55 + .45 * math.sin(time * (1.5 + _hash(gi, i + 40)) + i);
      dot.color = Color.lerp(
        const Color(0xFFFFE6A8),
        const Color(0xFFFFA040),
        _hash(gi, i + 90),
      )!.withValues(alpha: tw);
      c.drawCircle(p, 1.8, dot);
    }
    // sparks going up, one more for each few students
    final sparks = math.min(6, 1 + n ~/ 3);
    for (var i = 0; i < sparks; i++) {
      final f = (time * .35 + _hash(gi, i + 200)) % 1;
      final dx = (_hash(gi, i + 300) - .5) * .04;
      final p = _pt(o.dx + dx, o.dy, _h + f * .28);
      c.drawCircle(
        p,
        1.6 * (1 - f) + .4,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFFFFC870).withValues(alpha: (1 - f) * .8),
      );
    }
  }

  /// My light: a column of light from my governorate, taller with my level.
  void _beacon(Canvas c, Offset o, double time) {
    final base = _pt(o.dx, o.dy, _h);
    final col = glowLevels[level].$3;
    if (!on) {
      // paused: a small candle
      c.drawCircle(
        base,
        _rad * .02,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = col.withValues(alpha: .35 + .15 * math.sin(time * 3)),
      );
      return;
    }
    final topZ = _h + .32 + level * .1;
    final tip = _pt(o.dx, o.dy, topZ);
    final w = _rad * .018;
    final rect = Rect.fromPoints(tip, base).inflate(w * 2);
    final beam = Path()
      ..moveTo(base.dx - w, base.dy)
      ..lineTo(tip.dx - w * .25, tip.dy)
      ..lineTo(tip.dx + w * .25, tip.dy)
      ..lineTo(base.dx + w, base.dy)
      ..close();
    c.drawPath(
      beam,
      Paint()
        ..blendMode = BlendMode.plus
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [col.withValues(alpha: .95), col.withValues(alpha: 0)],
        ).createShader(rect),
    );
    c.drawPath(
      beam,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.white.withValues(alpha: .8),
            col.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    // rings of light spreading on the ground
    for (var k = 0; k < 2; k++) {
      final f = (time * .5 + k * .5) % 1;
      final p = Path();
      for (var i = 0; i <= 36; i++) {
        final a = i / 36 * math.pi * 2;
        final q = _pt(
          o.dx + math.cos(a) * f * .12,
          o.dy + math.sin(a) * f * .12,
          _h,
        );
        i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
      }
      c.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..blendMode = BlendMode.plus
          ..color = col.withValues(alpha: (1 - f) * .8),
      );
    }
    c.drawCircle(
      tip,
      w * 1.4 + math.sin(time * 4) * w * .3,
      Paint()
        ..blendMode = BlendMode.plus
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
        ..color = Colors.white.withValues(alpha: .9),
    );
  }

  @override
  bool shouldRepaint(GlowPainter o) =>
      o.shape != shape ||
      o.counts.toString() != counts.toString() ||
      o.mine != mine ||
      o.on != on ||
      o.level != level ||
      o.bottom != bottom;
}
