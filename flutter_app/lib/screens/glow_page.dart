import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/glow.dart';
import '../data/models.dart';
import '../screens/moodmap_page.dart' show IraqGeo;
import '../widgets/iraq_map.dart' show loadIraqGeo;
import 'chat_pages.dart' show MyProfile;
import '../widgets/float_clock.dart';
import '../data/study_block.dart';
import '../widgets/block_bits.dart';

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

class _GlowPageState extends State<GlowPage>
    with KeepScreenOn<GlowPage>, WidgetsBindingObserver {
  late final GlowTimer timer = GlowTimer(clock: widget.clock);
  final live = GlowLive();
  final scene = GlowSceneController();
  String gov = '';
  (double, double)? gps;
  bool locating = false;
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
      _poll = Timer.periodic(const Duration(seconds: 15), (_) => _loadLive());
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
    if (Auth.instance.signedIn && !widget.offline) {
      try {
        final u = await MyProfile.get();
        timer.name = glowName(u['fullName']);
        if (g.isEmpty) g = normalizeGov('${u['governorate'] ?? ''}');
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
      c[r.gov] = (c[r.gov] ?? 0) + 1;
    }
    return c;
  }

  /// Who studies there: a first name and for how long ([d] null: me).
  void _showDot(GlowDot? d) {
    final r = timer.run;
    final mine = d == null;
    if (mine && r == null) return;
    final name = mine ? 'انت' : (d.name.isEmpty ? 'طالب' : d.name);
    final g = mine ? r!.gov : d.gov;
    final since = mine ? null : d.since;
    final what = mine
        ? (r!.running
              ? glowFor(r.elapsed(timer.now))
                    .replaceFirst('صارله', 'صارلك')
                    .replaceFirst('يدرس', 'تدرس')
              : 'متوقف مؤقتاً')
        : since == null
        ? 'يدرس هسه'
        : glowFor(timer.now - since);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF0B1230),
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0xFFFFF2C8), _amber, Color(0x00FFB648)],
                    stops: [0, .45, 1],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      key: const Key('glow-who'),
                      style: const TextStyle(
                        fontFamily: _font,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'من $g',
                      style: const TextStyle(color: Colors.white60),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$what 🔆',
                      key: const Key('glow-for'),
                      style: const TextStyle(
                        color: Color(0xFFFFD48A),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
    final c = glowCities[g];
    if (c != null) scene.focus(c, 8);
  }

  Future<void> _start() async {
    if (gps == null && !widget.offline) await _locate(quiet: true);
    if (gov.isEmpty) {
      await _chooseGov();
      if (gov.isEmpty) return;
    }
    await timer.start(gov, ll: gps, minutes: BlockLen.last);
    final m = _me;
    if (m != null) scene.focus(m, 8.5);
  }

  /// My spot: the real GPS when allowed, else my governorate's city.
  (double, double)? get _me =>
      timer.run?.ll ?? gps ?? glowCities[timer.run?.gov ?? gov];

  /// Asks the phone where I am (real GPS); inside Iraq it also finds my
  /// governorate on the map's borders.
  Future<void> _locate({bool quiet = false}) async {
    if (locating) return;
    setState(() => locating = true);
    void say(String t) {
      if (quiet || !mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(t)));
    }

    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        say('اسمح للتطبيق يعرف موقعك حتى يطلع ضوّك بمكانك الحقيقي');
        return;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final here = glowLL([p.latitude, p.longitude]);
      if (here == null) {
        say('موقعك برّه العراق، ضوّك يطلع بمدينة محافظتك');
        return;
      }
      final g = govAt(await loadIraqGeo(), here.$1, here.$2);
      final pr = await SharedPreferences.getInstance();
      if (g.isNotEmpty) await pr.setString(glowGovKey, g);
      if (!mounted) return;
      setState(() {
        gps = here;
        if (g.isNotEmpty) gov = g;
      });
      if (timer.run == null) scene.focus(here, 8.5);
      say(g.isEmpty ? 'حددت موقعك' : 'حددت موقعك: $g 📍');
    } catch (_) {
      say('ما كدرت أحدد موقعك');
    } finally {
      if (mounted) setState(() => locating = false);
    }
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
                '🌙 هاي خارطة العراق الحقيقية بالليل. كل ضوّ بيها طالب يدرس بهذا المؤقت هسه.\n'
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
  Widget build(BuildContext context) => FloatShell(
    armed: timer.run != null,
    face: () => FloatFace(
      icon: '🌙',
      title: 'ضوّي العراق',
      clock: glowClock(timer.run?.elapsed(timer.now) ?? 0),
      running: timer.run?.running ?? false,
      color: const Color(0xFFFFD48A),
      sub: (timer.run?.running ?? false) ? 'محافظتك تضوي' : 'متوقف مؤقتاً',
    ),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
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
              dots: live.dots,
              counts: c,
              mine: r?.gov ?? gov,
              me: r == null && gps == null ? null : _me,
              on: r != null && r.running && !timer.full,
              level: lvl,
              bottom: r == null ? 215 : 290,
              tiles: !widget.offline,
              onDot: _showDot,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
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
              TextButton.icon(
                key: const Key('glow-gps'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF7FD4FF),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: locating || widget.offline ? null : _locate,
                icon: Icon(
                  gps == null
                      ? Icons.my_location_rounded
                      : Icons.gps_fixed_rounded,
                  size: 18,
                ),
                label: Text(gps == null ? 'حدد موقعي' : 'موقعي محدد'),
              ),
              const Icon(
                Icons.edit_location_alt_outlined,
                color: Color(0xFF7FD4FF),
                size: 18,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 6),
      _levelRow(l),
      const SizedBox(height: 10),
      BlockPicker(
        value: BlockLen.last,
        keys: 'glow-len',
        color: _amber,
        ink: Colors.white,
        onPick: (m) => setState(() => unawaited(BlockLen.pick(m))),
      ),
      const SizedBox(height: 10),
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
    final ended = timer.ended;
    final status = ended
        ? blockEndedText(r.goal)
        : full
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
                  icon: AkIcon(
                    r.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(
                    r.running
                        ? 'إيقاف مؤقت'
                        : ended
                        ? 'كمّل جلسة ثانية'
                        : 'كمّل',
                  ),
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
                icon: const AkIcon(Icons.check_rounded),
                label: Text(ended ? 'استلم نقاطك' : 'خلّصت'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ===================================================================== map

class GlowSceneController {
  _GlowSceneState? _s;
  void focus((double, double) p, [double zoom = 9]) => _s?._focus(p, zoom);
}

/// The real map of Iraq at night: NASA's Black Marble (the real lights of
/// the cities seen from space) when far, and the real satellite picture
/// made dark when close. A light for everyone studying right now, at the
/// spot they shared (rounded) or near their governorate's city.
class GlowScene extends StatefulWidget {
  final List<GlowDot> dots;
  final Map<String, int> counts;
  final String mine;

  /// My light (real GPS when allowed, else my city); null when off.
  final (double, double)? me;
  final bool on;
  final int level;

  /// Room the panel takes at the bottom.
  final double bottom;
  final bool tiles;

  /// Someone's light was tapped (null for mine).
  final ValueChanged<GlowDot?>? onDot;
  final GlowSceneController? controller;
  const GlowScene({
    super.key,
    required this.dots,
    required this.counts,
    required this.mine,
    required this.me,
    required this.on,
    required this.level,
    this.bottom = 0,
    this.tiles = true,
    this.onDot,
    this.controller,
  });
  @override
  State<GlowScene> createState() => _GlowSceneState();
}

/// Iraq, a little wider than its borders.
final _iraq = LatLngBounds(
  const ll.LatLng(28.9, 38.7),
  const ll.LatLng(37.5, 48.8),
);

/// The satellite picture at night: dark, a little blue.
const _nightMatrix = ColorFilter.matrix([
  .30, .05, 0, 0, 0, //
  .03, .32, .05, 0, 0,
  0, .06, .45, 0, 8,
  0, 0, 0, 1, 0,
]);

class _GlowSceneState extends State<GlowScene>
    with SingleTickerProviderStateMixin {
  final map = MapController();
  late final AnimationController blink = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();
  Map<String, List<List<ll.LatLng>>> rings = {};
  double zoom = 5;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    widget.controller?._s = this;
    loadIraqGeo().then((g) {
      if (!mounted) return;
      setState(() => rings = _rings(g));
    }, onError: (_) {});
  }

  @override
  void didUpdateWidget(GlowScene o) {
    super.didUpdateWidget(o);
    widget.controller?._s = this;
    if (o.bottom != widget.bottom && ready && zoom < 6.5) _home();
  }

  @override
  void dispose() {
    blink.dispose();
    map.dispose();
    super.dispose();
  }

  Map<String, List<List<ll.LatLng>>> _rings(IraqGeo g) => {
    for (final e in g.g.entries)
      e.key: [
        for (final r in e.value.r)
          [
            for (var i = 0; i + 1 < r.length; i += 2)
              ll.LatLng(
                (g.b[2] + r[i + 1] / 100).toDouble(),
                (g.b[0] + r[i] / 100).toDouble(),
              ),
          ],
      ],
  };

  EdgeInsets get _pad => EdgeInsets.fromLTRB(12, 86, 12, widget.bottom + 12);

  void _home() {
    try {
      map.fitCamera(CameraFit.bounds(bounds: _iraq, padding: _pad));
    } catch (_) {}
  }

  /// Flies to [p], put in the middle of the part the panel doesn't cover
  /// (after the next frame, when the panel has its new size).
  void _focus((double, double) p, double z) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ready || !mounted) return;
      try {
        map.move(
          ll.LatLng(p.$1, p.$2),
          z,
          offset: Offset(0, (86 - widget.bottom - 12) / 2),
        );
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final named =
        (widget.counts.keys.toList()
              ..sort((a, b) => widget.counts[b]!.compareTo(widget.counts[a]!)))
            .take(zoom < 6 ? 6 : 19)
            .toSet();
    if (widget.mine.isNotEmpty) named.add(widget.mine);
    final dotSize = (6 + (zoom - 5) * 2.2).clamp(6, 18).toDouble();
    return Stack(
      children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCameraFit: CameraFit.bounds(bounds: _iraq, padding: _pad),
            backgroundColor: const Color(0xFF02040A),
            minZoom: 4.5,
            maxZoom: 15,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () => ready = true,
            onPositionChanged: (c, _) {
              if ((c.zoom - zoom).abs() > .25) setState(() => zoom = c.zoom);
            },
          ),
          children: [
            if (widget.tiles)
              TileLayer(
                urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'iq.akadmy.app',
                maxNativeZoom: 18,
                tileBuilder: (c, w, t) =>
                    ColorFiltered(colorFilter: _nightMatrix, child: w),
              ),
            if (widget.tiles && zoom < 9.5)
              Opacity(
                // the city lights fade out as you come close
                opacity: ((9.5 - zoom) / 1.5).clamp(0, 1).toDouble(),
                child: TileLayer(
                  urlTemplate: 'https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Black_Marble/default/2016-01-01/GoogleMapsCompatible_Level8/{z}/{y}/{x}.png',
                  userAgentPackageName: 'iq.akadmy.app',
                  maxNativeZoom: 8,
                ),
              ),
            if (zoom < 9)
              PolygonLayer(
                polygons: [
                  for (final e in rings.entries)
                    for (final r in e.value)
                      Polygon(
                        points: r,
                        color: e.key == widget.mine && widget.on
                            ? const Color(0x22FFB648)
                            : null,
                        borderColor: e.key == widget.mine
                            ? const Color(0xAAFFB648)
                            : const Color(0x55A8C8FF),
                        borderStrokeWidth: e.key == widget.mine ? 1.6 : .9,
                      ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (var i = 0; i < widget.dots.length; i++)
                  Marker(
                    point: ll.LatLng(widget.dots[i].lat, widget.dots[i].lon),
                    width: math.max(40, dotSize * 2.4),
                    height: math.max(40, dotSize * 2.4),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onDot?.call(widget.dots[i]),
                      child: _Light(
                        blink: blink,
                        phase: i * .37,
                        size: dotSize,
                      ),
                    ),
                  ),
                for (final g in named)
                  if (glowCities[g] != null)
                    Marker(
                      point: ll.LatLng(glowCities[g]!.$1, glowCities[g]!.$2),
                      width: 120,
                      height: 22,
                      child: Transform.translate(
                        offset: const Offset(0, 20),
                        child: _label(g, widget.counts[g] ?? 0),
                      ),
                    ),
                if (widget.me != null)
                  Marker(
                    point: ll.LatLng(widget.me!.$1, widget.me!.$2),
                    width: 90,
                    height: 90,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => widget.onDot?.call(null),
                      child: _Beacon(
                        blink: blink,
                        on: widget.on,
                        color: glowLevels[widget.level].$3,
                      ),
                    ),
                  ),
              ],
            ),
            const Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.only(top: 80, left: 8),
                child: Text(
                  'NASA Black Marble · Esri',
                  style: TextStyle(color: Colors.white38, fontSize: 9),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          left: 10,
          bottom: widget.bottom + 18,
          child: Column(
            children: [
              _round(Icons.add, () => _zoomBy(1)),
              const SizedBox(height: 6),
              _round(Icons.remove, () => _zoomBy(-1)),
              const SizedBox(height: 6),
              _round(Icons.fit_screen_rounded, _home, key: 'glow-home'),
            ],
          ),
        ),
      ],
    );
  }

  void _zoomBy(double d) {
    if (!ready) return;
    try {
      map.move(map.camera.center, (map.camera.zoom + d).clamp(4.5, 15));
    } catch (_) {}
  }

  Widget _round(IconData i, VoidCallback f, {String? key}) => Material(
    key: key == null ? null : Key(key),
    color: const Color(0xCC0B1230),
    shape: const CircleBorder(side: BorderSide(color: Color(0x3348A8FF))),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: f,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: AkIcon(i, color: Colors.white70, size: 20),
      ),
    ),
  );

  Widget _label(String g, int n) => Center(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0x99050914),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        n > 0 ? '$g · $n' : g,
        maxLines: 1,
        style: TextStyle(
          fontFamily: _font,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: g == widget.mine ? const Color(0xFFFFE0A8) : Colors.white70,
        ),
      ),
    ),
  );
}

/// One student studying: a warm light that breathes.
class _Light extends StatelessWidget {
  final Animation<double> blink;
  final double phase, size;
  const _Light({required this.blink, required this.phase, required this.size});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: blink,
    builder: (_, _) {
      final a = .6 + .4 * math.sin((blink.value + phase) * 2 * math.pi);
      return Center(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Color.lerp(
              const Color(0xFFFFB648),
              const Color(0xFFFFF2C8),
              a,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFA530).withValues(alpha: .55 * a),
                blurRadius: size * 1.1,
                spreadRadius: size * .35,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Me: rings of light spreading from where I study (a small candle when
/// paused).
class _Beacon extends StatelessWidget {
  final Animation<double> blink;
  final bool on;
  final Color color;
  const _Beacon({required this.blink, required this.on, required this.color});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: blink,
    builder: (_, _) =>
        CustomPaint(painter: _BeaconPainter(blink.value, on, color)),
  );
}

class _BeaconPainter extends CustomPainter {
  final double t;
  final bool on;
  final Color color;
  _BeaconPainter(this.t, this.on, this.color);

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    if (on) {
      for (var k = 0; k < 3; k++) {
        final f = (t + k / 3) % 1;
        c.drawCircle(
          o,
          r * (.2 + .8 * f),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..color = color.withValues(alpha: (1 - f) * .9),
        );
      }
    }
    c.drawCircle(
      o,
      r * .42,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: on ? .8 : .35),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: o, radius: r * .42)),
    );
    c.drawCircle(
      o,
      r * .13,
      Paint()..color = on ? Colors.white : color.withValues(alpha: .7),
    );
    c.drawCircle(
      o,
      r * .13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_BeaconPainter o) =>
      o.t != t || o.on != on || o.color != color;
}

/// The governorate a point is in (the map's borders), or ''.
String govAt(IraqGeo g, double lat, double lon) {
  final x = (lon - g.b[0]) * 100, y = (lat - g.b[2]) * 100;
  for (final e in g.g.entries) {
    for (final r in e.value.r) {
      var inside = false;
      for (var i = 0, j = r.length - 2; i + 1 < r.length; j = i, i += 2) {
        final xi = r[i], yi = r[i + 1], xj = r[j], yj = r[j + 1];
        if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
          inside = !inside;
        }
      }
      if (inside) {
        // حلبجة has no borders of its own in the file (it is drawn inside
        // السليمانية): near its city, it is حلبجة
        final h = glowCities['حلبجة']!;
        if (e.key == 'السليمانية' &&
            (lat - h.$1).abs() < .2 &&
            (lon - h.$2).abs() < .25) {
          return 'حلبجة';
        }
        return e.key;
      }
    }
  }
  return '';
}
