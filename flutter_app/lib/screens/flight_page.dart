// رحلة الطالب الجوية (website: js/flightsui.js): choose where from and where
// to and how long, and fly it while you study. A HUD in a bottom sheet (a
// side panel on a wide screen), a camera that follows the plane or not,
// other students' flights (no names), my flights and a replay.
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/flight_math.dart';
import '../data/flight_store.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import '../widgets/flight_scene.dart';
import '../widgets/tile_map.dart';
import 'account_pages.dart';
import '../widgets/mascot.dart';
import '../data/flight_hold.dart';
import '../data/study_block.dart';

const _stat = {
  'prepare': ('تجهيز', Color(0xFF64748B)),
  'boarding': ('صعود الركاب', Color(0xFFF59E0B)),
  'flying': ('بالجو', Color(0xFF0EA5E9)),
  'landing': ('هبوط', Color(0xFF8B5CF6)),
  'done': ('وصلت', Color(0xFF22C55E)),
};
const _sky = Color(0xFF1C5B3A),
    _ink = Color(0xFF0E3522),
    _gold = Color(0xFFE9C987);

class FlightPage extends StatefulWidget {
  const FlightPage({super.key, @visibleForTesting this.skipGate = false});

  /// Tests only: open the page without a signed-in student.
  final bool skipGate;
  @override
  State<FlightPage> createState() => _FlightPageState();
}

class _FlightPageState extends State<FlightPage>
    with
        KeepScreenOn<FlightPage>,
        SingleTickerProviderStateMixin,
        McHold<FlightPage> {
  @override
  String get mcHold => 'busy';

  final map = TileMapController();
  late final scene = FlightScene(map);
  late final Ticker _ticker;
  Timer? _hudT, _syncT;
  FlightStore get store => FlightStore.instance;

  String view = 'load'; // load, gate, home, wizard, hud, replay, done, history
  String snap = 'mid';
  bool finished = false;
  String? cardId;
  // the wizard
  FlPlace? wo, wd;
  int minutes = 90;
  bool touched = false;
  String mode = 'solo', sty = 'modern';
  final _q = {'o': TextEditingController(), 'd': TextEditingController()};
  final _res = <String, List<FlHit>>{}, _note = <String, String?>{};
  String? _openField, _banner;
  int _seqO = 0, _seqD = 0;
  bool _starting = false;

  /// The flight's study stops (flight_hold.dart).
  FlightHold? _hold;
  bool _holdLoading = false;
  int _holdLook = 0;
  // done
  Map<String, dynamic>? doneRec;
  List<FlBadge> gained = [];
  Flight? stash;
  List<Map<String, dynamic>>? histList;
  List<Map<String, dynamic>> hist = [];

  @override
  void initState() {
    super.initState();
    OneTimer.watch(this, 'flight', _flying, _end);
    scene.onEvent = _event;
    _ticker = createTicker((_) => scene.frame())..start();
    map.addListener(_moved);
    _open();
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    _ticker.dispose();
    _hudT?.cancel();
    _syncT?.cancel();
    map.removeListener(_moved);
    store.stopCells();
    for (final c in _q.values) {
      c.dispose();
    }
    super.dispose();
  }

  // the view moved: read the cells it covers a moment later (website: syncSoon)
  double _lz = 0, _llat = 0, _llng = 0;
  void _moved() {
    if (!scene.showOthers) return;
    if ((map.z - _lz).abs() < .3 &&
        (map.lat - _llat).abs() < 1 &&
        (map.lng - _llng).abs() < 1) {
      return;
    }
    _lz = map.z;
    _llat = map.lat;
    _llng = map.lng;
    _syncT?.cancel();
    _syncT = Timer(const Duration(milliseconds: 450), scene.syncCells);
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _open() async {
    if (!Auth.instance.signedIn && !widget.skipGate) {
      setState(() => view = 'gate');
      return;
    }
    unawaited(Points.instance.syncClock());
    scene.autoNight();
    map.sat = await store.satellite();
    scene.perf = await store.perf();
    sty = await store.style();
    hist = await store.history();
    var f = await store.loadSaved();
    f ??= await store.loadRemote();
    if (!mounted) return;
    if (f == null) {
      _home();
      return;
    }
    map.setView((f.o.$1 + f.d.$1) / 2, (f.o.$2 + f.d.$2) / 2, 6);
    scene.hero = f;
    finished = false;
    scene.setShowOthers(f.sh);
    _hud();
    final hs = scene.heroState()!;
    if (hs.status == 'done') {
      await _finish(true);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scene.cam = 'follow';
      final sc = scene.shiftCenter(hs.pos, 7.5);
      map.setView(sc.$1, sc.$2, 7.5);
      _event('cam', 'follow');
    });
  }

  void _event(String n, [Object? d]) {
    if (!mounted) return;
    switch (n) {
      case 'cam':
        setState(() {});
      case 'tap-flight':
        setState(() => cardId = d as String?);
      case 'tap-hero':
        if (scene.heroState()?.status == 'flying') scene.stunt();
        _setSnap(snap == 'min' ? 'mid' : 'min');
      case 'tap-empty':
        setState(() => cardId = null);
        if (view == 'hud') _setSnap('min');
      case 'perf':
        _toast('تم تفعيل وضع الأداء لأن الجهاز بطيء شوية');
        setState(() {});
    }
  }

  // ---------- the sheet ----------

  bool get _wide => MediaQuery.sizeOf(context).width >= 900;
  double _sheetH(double h) => switch (snap) {
    'min' => 124,
    'max' => (h * .88).roundToDouble(),
    _ => (h * .46).roundToDouble(),
  };
  void _setSnap(String k) => setState(() => snap = k);
  void _pad(Size s) {
    scene.pad = _wide
        ? (t: 90, b: 60, l: 420, r: 40)
        : (
            t: 96,
            b:
                (_sheetH(s.height) < s.height * .6
                    ? _sheetH(s.height)
                    : s.height * .6) +
                24,
            l: 28,
            r: 28,
          );
  }

  void _set(String v, [String sn = 'mid']) {
    setState(() {
      view = v;
      snap = sn;
    });
  }

  // ---------- home ----------

  void _home() {
    _hudT?.cancel();
    finished = false;
    scene.preview = null;
    scene.pins = [];
    cardId = null;
    store.history().then((h) {
      if (mounted) setState(() => hist = h);
    });
    _set('home');
  }

  void _back() {
    switch (view) {
      case 'wizard' || 'history':
        if (_banner != null) {
          scene.pick = null;
          setState(() => _banner = null);
        }
        scene.hero != null && !finished ? _hud() : _home();
      case 'replay':
        _replayClose();
      default:
        Navigator.of(context).maybePop();
    }
  }

  // ---------- the wizard ----------

  void _new() {
    if (scene.hero != null && !finished) {
      _toast('عندك رحلة شغّالة هسه');
      _hud();
      return;
    }
    _hudT?.cancel();
    wo = wd = null;
    touched = false;
    minutes = 90;
    mode = 'solo';
    scene.preview = null;
    scene.pins = [];
    for (final c in _q.values) {
      c.clear();
    }
    _res.clear();
    _openField = null;
    _set('wizard', 'max');
  }

  void _search(String k, String q) {
    final pre = [
      for (final p in searchPresets(q))
        (name: p.name, sub: '', lat: p.lat, lng: p.lng, preset: true),
    ];
    setState(() {
      _openField = k;
      _res[k] = pre.take(q.isEmpty ? 8 : 5).toList();
      _note[k] = null;
    });
    if (q.trim().length < 2) return;
    final my = k == 'o' ? ++_seqO : ++_seqD;
    Future.delayed(const Duration(milliseconds: 320), () async {
      if (my != (k == 'o' ? _seqO : _seqD)) return;
      try {
        final on = await store.searchOnline(q);
        if (on == null || my != (k == 'o' ? _seqO : _seqD) || !mounted) return;
        final seen = {for (final p in pre) p.name};
        setState(
          () => _res[k] = [
            ...pre.take(4),
            ...on.where((r) => !seen.contains(r.name)),
          ].take(8).toList(),
        );
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _res[k] = pre.take(5).toList();
          _note[k] = 'البحث ما اشتغل هسه. اختار من القائمة أو من الخريطة.';
        });
      }
    });
  }

  String _cut(String s) => s.length > 40 ? s.substring(0, 40) : s;

  void _setPlace(String k, FlPlace p) {
    setState(() {
      if (k == 'o') {
        wo = p;
      } else {
        wd = p;
      }
      _q[k]!.clear();
      _res.remove(k);
      _openField = null;
    });
    _fields(true);
  }

  Future<void> _useMe(String k) async {
    _toast('دا أحدد موقعك...');
    try {
      final p = await store.locate();
      scene.me = p;
      _setPlace(k, (
        lat: p.$1,
        lng: p.$2,
        name: _cut(labelFor(p.$1, p.$2, true)),
        my: true,
      ));
    } catch (e) {
      _toast(
        '$e'.contains('denied')
            ? 'ما انعطت صلاحية الموقع. تكدر تبحث عن مكانك أو تختاره من الخريطة'
            : 'ما كدرت أحدد موقعك هسه، اختار من القائمة',
      );
    }
  }

  void _pickMap(String k) {
    FocusScope.of(context).unfocus();
    setState(() {
      snap = 'min';
      _banner =
          'اضغط على الخريطة لتحديد ${k == 'o' ? 'مكان المغادرة' : 'الوجهة'}';
    });
    scene.setCam('free');
    scene.pick = (ll) {
      setState(() {
        _banner = null;
        snap = 'max';
      });
      _setPlace(k, (
        lat: ll.$1,
        lng: ll.$2,
        name: _cut(labelFor(ll.$1, ll.$2)),
        my: false,
      ));
    };
  }

  void _pickCancel() {
    scene.pick = null;
    setState(() {
      _banner = null;
      snap = 'max';
    });
  }

  void _fields(bool fit) {
    final o = wo, d = wd;
    scene.pins = [
      if (o != null) (lat: o.lat, lng: o.lng, label: o.name, color: _sky),
      if (d != null)
        (lat: d.lat, lng: d.lng, label: d.name, color: const Color(0xFF22C55E)),
    ];
    if (o != null && d != null) {
      final a = (o.lat, o.lng), b = (d.lat, d.lng);
      scene.preview = (a, b);
      if (fit) {
        scene.cam = 'free';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final g = fitView([a, b], map.w, map.h, scene.pad, 12);
          map.setView(g.lat, g.lng, g.z);
        });
      }
      if (!touched) minutes = suggestMinutes(haversine(a, b));
    } else {
      scene.preview = null;
      final p = o ?? d;
      if (fit && p != null) {
        scene.cam = 'free';
        map.setView(p.lat, p.lng, map.z < 7 ? 7 : map.z);
      }
    }
    setState(() {});
  }

  Future<void> _start() async {
    final o0 = wo, d0 = wd;
    if (o0 == null || d0 == null) {
      _toast('اختار مكان المغادرة والوجهة');
      return;
    }
    final o = (coarse(o0.lat, o0.my), coarse(o0.lng, o0.my));
    final d = (coarse(d0.lat, d0.my), coarse(d0.lng, d0.my));
    if (haversine(o, d) < 3) {
      _toast('المكانين قريبين جداً، اختار وجهة أبعد');
      return;
    }
    if (minutes < 5) {
      _toast('أقل مدة 5 دقايق');
      return;
    }
    if (_starting) return;
    if (!OneTimer.ok('flight')) return;
    setState(() => _starting = true);
    final (f, note) = await store.create(
      Flight(
        fid: store.newId(),
        s: store.now(),
        du: minutes * 60000,
        o: o,
        d: d,
        on: o0.name,
        dn: d0.name,
        sty: sty,
        sh: mode == 'shared',
      ),
    );
    if (!mounted) return;
    _starting = false;
    if (note != null) _toast(note);
    await store.saveActive(f);
    unawaited(BlockAlarm.drop('flight'));
    _hold = FlightHold(f.fid);
    unawaited(_hold!.save());
    _holdAlarm(f);
    scene
      ..hero = f
      ..preview = null
      ..pins = [];
    finished = false;
    scene.setShowOthers(f.sh);
    _hud();
    scene.intro();
  }

  // ---------- the HUD ----------

  void _hud() {
    if (scene.heroFlight == null) return _home();
    _set(scene.replay != null ? 'replay' : 'hud');
    _hudT?.cancel();
    _hudT = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    _tick();
  }

  void _tick() {
    if (!mounted) return;
    final f = scene.heroFlight, hs = scene.heroState();
    if (f == null || hs == null) return;
    final r = scene.replay;
    if (r == null) unawaited(store.loadWeather(hs.pos));
    if (r == null && !finished && hs.status == 'done') {
      unawaited(_finish(false));
      return;
    }
    if (r == null && !finished) _holdTick(f);
    if (r != null && r.base >= f.du + 1500 && !r.paused) r.paused = true;
    setState(() {});
  }

  /// Keeps the flight's stops: loads them, and takes a «كمّل» pressed on
  /// the notification.
  void _holdTick(Flight f) {
    final h = _hold;
    if (h == null || h.fid != f.fid) {
      if (_holdLoading) return;
      _holdLoading = true;
      unawaited(
        FlightHold.load().then((x) {
          _holdLoading = false;
          // none: a flight that took off before the stops came
          _hold = x != null && x.fid == f.fid
              ? x
              : FlightHold(f.fid, next: f.du);
          if (x == null || x.fid != f.fid) unawaited(_hold!.save());
          _holdAlarm(f);
        }),
      );
      return;
    }
    final el = store.now() - f.s;
    if (h.waiting(el, f.du) && ++_holdLook % 20 == 1) unawaited(_takeHold(f));
  }

  Future<void> _takeHold(Flight f) async {
    final ago = await BlockAlarm.take('flight');
    final h = _hold;
    if (ago == null || h == null || h.fid != f.fid) return;
    _holdMore(f, store.now() - ago - f.s);
  }

  /// «كمّل»: the minutes count again from [at] (the flight's time).
  void _holdMore(Flight f, int at) {
    final h = _hold;
    if (h == null || !h.waiting(store.now() - f.s, f.du)) return;
    h.more(at < h.next ? h.next : at);
    unawaited(h.save());
    _holdAlarm(f);
    if (mounted) setState(() {});
  }

  void _holdAlarm(Flight f) {
    final h = _hold;
    final el = store.now() - f.s;
    if (h == null || h.next >= f.du || h.waiting(el, f.du)) {
      unawaited(BlockAlarm.clear('flight'));
      return;
    }
    unawaited(
      BlockAlarm.set(
        'flight',
        h.next - el,
        title: 'رحلة الطيارة',
        mins: (h.counted(h.next) / 60000).round(),
      ),
    );
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إنهاء الرحلة'),
        content: const Text('تنهي الرحلة هسه؟ ما تنحسب بين رحلاتك المكتملة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('كمّل'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إنهاء', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) _end();
  }

  /// My flight is in the air and its minutes count.
  bool _flying() {
    final f = scene.hero, h = _hold;
    if (f == null || finished) return false;
    final el = store.now() - f.s;
    return el < f.du && !(h != null && h.fid == f.fid && h.waiting(el, f.du));
  }

  void _end() {
    final f = scene.hero;
    if (f == null || !mounted) return;
    unawaited(store.end(f, 'cancel'));
    unawaited(BlockAlarm.clear('flight'));
    scene.hero = null;
    finished = false;
    scene.setShowOthers(false);
    _toast('انتهت الرحلة');
    _home();
  }

  bool _finishing = false;
  Future<void> _finish(bool silent) async {
    final f = scene.hero;
    if (f == null || finished || _finishing) return;
    _finishing = true;
    finished = true;
    _hudT?.cancel();
    final before = {
      for (final b in flBadges([
        for (final x in await store.history()) FlightStore.rec(x),
      ]))
        if (b.ok) b.id,
    };
    final rec = await store.end(f, 'done');
    // only the minutes before each stop and after each «كمّل»
    final h = _hold;
    final mins =
        ((h != null && h.fid == f.fid ? h.counted(f.du) : f.du) / 60000)
            .round();
    unawaited(BlockAlarm.clear('flight'));
    unawaited(BlockAlarm.drop('flight'));
    try {
      final cm = (await Points.instance.session(mins)).time;
      if (cm > 0) {
        unawaited(
          Points.instance.logActivity(
            kind: 'flight',
            studySessions: 1,
            minutes: cm,
          ),
        );
      }
    } catch (_) {}
    hist = await store.history();
    gained = [
      for (final b in flBadges([for (final x in hist) FlightStore.rec(x)]))
        if (b.ok && !before.contains(b.id)) b,
    ];
    _finishing = false;
    if (!mounted) return;
    doneRec = rec;
    _set('done');
    if (!silent) _toast('انحفظت رحلتك');
  }

  // ---------- my flights, replay ----------

  Future<void> _history() async {
    _hudT?.cancel();
    setState(() {
      histList = null;
      view = 'history';
      snap = 'max';
    });
    final l = await store.loadHistory();
    if (mounted) setState(() => histList = l);
  }

  Future<void> _hisDel(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('تحذف هاي الرحلة من سجلك؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.deleteHistory(id);
    if (mounted) unawaited(_history());
  }

  Future<void> _replay(String id) async {
    final x = (await store.history()).where((h) => h['id'] == id).firstOrNull;
    final rec = x == null ? null : FlightStore.flightOf(x);
    if (rec == null) return _toast('الرحلة مو موجودة');
    stash = scene.hero;
    scene
      ..hero = null
      ..setShowOthers(false)
      ..replay = FlReplay(rec);
    _hud();
    scene.intro();
  }

  void _replayClose() {
    scene.replay = null;
    final h = stash;
    stash = null;
    scene.hero = h != null && !finished ? h : null;
    if (scene.hero != null) {
      scene.setShowOthers(scene.hero!.sh);
      _hud();
      scene.setCam('follow');
    } else {
      scene.setCam('free');
      _history();
    }
  }

  // ---------- the top buttons ----------

  void _toggleOthers() {
    scene.setShowOthers(!scene.showOthers);
    _toast(
      scene.showOthers
          ? 'ظهرت رحلات طلاب العراق (بدون أسماء)'
          : 'انطفت رحلات الطلاب',
    );
    setState(() {});
  }

  void _toggleMap() {
    final on = !map.sat;
    scene.setSatellite(on);
    unawaited(store.setSatellite(on));
    _toast(
      on
          ? 'خريطة القمر الصناعي: كبّر الشاشة لتشوف البيوت والشوارع'
          : 'رجعت الخريطة العادية',
    );
    setState(() {});
  }

  void _togglePerf() {
    scene.perf = !scene.perf;
    scene.perfAuto = false;
    unawaited(store.setPerf(scene.perf));
    _toast(
      scene.perf ? 'وضع الأداء شغّال: جودة أقل وسلاسة أكثر' : 'وضع الأداء مطفي',
    );
    setState(() {});
  }

  void _cam(String m) {
    scene.setCam(m);
    final hs = scene.heroState();
    if (m == 'follow' && hs != null) {
      final z = map.z < 6 ? 6.0 : map.z;
      final sc = scene.shiftCenter(hs.pos, z);
      map.setView(sc.$1, sc.$2, z);
    }
  }

  void _filter(String k) {
    setState(() => scene.filter = k);
    if (k == 'near' && scene.me == null) {
      store.locate().then((p) => scene.me = p).catchError((_) {
        _toast('ما انعطت صلاحية الموقع، رح أستخدم مركز الخريطة');
        return (0.0, 0.0);
      });
    }
  }

  // ---------- building ----------

  @override
  Widget build(BuildContext context) {
    if (view == 'gate') {
      return Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_ink, Color(0xFF154A2F), _sky],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    tooltip: 'رجوع',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Text(
                  'رحلة الطالب الجوية',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: .08),
                            border: Border.all(color: _gold, width: 2),
                          ),
                          child: const AkIcon(
                            Icons.flight_rounded,
                            size: 56,
                            color: _gold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'سجّل دخولك حتى تبدأ رحلتك',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _gold,
                            foregroundColor: _ink,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 13,
                            ),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const LoginPage(),
                            ),
                          ),
                          child: const Text(
                            'تسجيل الدخول',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final size = MediaQuery.sizeOf(context);
    _pad(Size(size.width, size.height));
    final dark = map.night;
    final showCam = view == 'hud' || view == 'replay' || view == 'done';
    return PopScope(
      canPop: !(view == 'wizard' || view == 'history' || view == 'replay'),
      onPopInvokedWithResult: (did, _) {
        if (!did) _back();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0E3522),
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned.fill(
              child: TileMap(
                controller: map,
                overlay: _ScenePainter(scene),
                onTap: scene.tap,
                onDragStart: () {
                  if (scene.cam != 'free') {
                    scene.cam = 'free';
                    setState(() {});
                  }
                },
              ),
            ),
            // the top bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          _ic(Icons.chevron_right_rounded, 'رجوع', _back),
                          const SizedBox(width: 8),
                          Expanded(child: _title(dark)),
                          _ic(
                            Icons.groups_rounded,
                            'رحلات الطلاب',
                            _toggleOthers,
                            on: scene.showOthers,
                          ),
                          _ic(
                            Icons.satellite_alt_rounded,
                            'خريطة القمر الصناعي',
                            _toggleMap,
                            on: map.sat,
                          ),
                          _ic(
                            Icons.speed_rounded,
                            'وضع الأداء',
                            _togglePerf,
                            on: scene.perf,
                          ),
                        ],
                      ),
                      if (scene.showOthers) _chips(),
                      if (_banner != null) _bannerBox(),
                    ],
                  ),
                ),
              ),
            ),
            if (showCam)
              PositionedDirectional(
                end: 10,
                top: MediaQuery.paddingOf(context).top + 120,
                child: _camBar(),
              ),
            if (cardId != null) _card(),
            if (view == 'load')
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            else
              _sheet(size),
          ],
        ),
      ),
    );
  }

  Widget _title(bool dark) {
    final sub = switch (view) {
      'wizard' => 'رحلة جديدة',
      'hud' => 'رحلتك شغّالة',
      'replay' => 'إعادة الرحلة',
      'done' => 'وصلت',
      'history' => 'رحلاتي',
      _ => 'اختار رحلتك وخلّ الوقت يمر وانت تدرس',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: (dark ? const Color(0xFF0E3522) : Colors.white).withValues(
          alpha: .9,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AkIcon(
                Icons.flight_takeoff_rounded,
                size: 15,
                color: dark ? _gold : AppColors.copper,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'رحلة الطالب الجوية',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: dark ? Colors.white : _ink,
                  ),
                ),
              ),
            ],
          ),
          FullText(
            sub,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              color: dark ? Colors.white70 : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _ic(IconData i, String tip, VoidCallback f, {bool on = false}) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 6),
        child: Tooltip(
          message: tip,
          child: Material(
            color: on ? _sky : Colors.white.withValues(alpha: .93),
            shape: const CircleBorder(),
            elevation: 2,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: f,
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: AkIcon(i, size: 21, color: on ? Colors.white : _ink),
              ),
            ),
          ),
        ),
      );

  Widget _chips() {
    const l = [
      ('all', 'الكل'),
      ('iraq', 'طلاب العراق'),
      ('mine', 'رحلتي'),
      ('near', 'القريبة'),
      ('active', 'الشغّالة'),
      ('done', 'المكتملة'),
    ];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(top: 8),
        children: [
          for (final (k, t) in l)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                label: Text(t, style: const TextStyle(fontSize: 12)),
                selected: scene.filter == k,
                onSelected: (_) => _filter(k),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }

  Widget _bannerBox() => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
    decoration: BoxDecoration(
      color: _ink.withValues(alpha: .9),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.place_rounded, color: Colors.white, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _banner!,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
        TextButton(onPressed: _pickCancel, child: const Text('إلغاء')),
      ],
    ),
  );

  Widget _camBar() {
    Widget b(IconData i, String tip, VoidCallback f, [bool on = false]) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _ic(i, tip, f, on: on),
        );
    final c = scene.cam;
    return Column(
      children: [
        b(
          Icons.navigation_rounded,
          'تتبع الطائرة',
          () => _cam('follow'),
          c == 'follow' || c == 'intro',
        ),
        b(
          Icons.zoom_out_map_rounded,
          'عرض الرحلة كاملة',
          () => _cam('overview'),
          c == 'overview',
        ),
        b(Icons.pan_tool_rounded, 'تحريك حر', () => _cam('free'), c == 'free'),
        b(Icons.my_location_rounded, 'ارجع للطائرة', () => _cam('follow')),
        b(Icons.auto_awesome_rounded, 'حركة استعراضية', () {
          if (scene.heroState() != null) scene.stunt();
        }),
      ],
    );
  }

  Widget _card() {
    final o = store.others[cardId];
    if (o == null) return const SizedBox.shrink();
    final st = stateAt(o.f, store.now());
    final s = _stat[st.status] ?? _stat['flying']!;
    return Positioned(
      top: MediaQuery.paddingOf(context).top + (scene.showOthers ? 110 : 70),
      left: 12,
      right: 70,
      child: Material(
        borderRadius: BorderRadius.circular(16),
        elevation: 4,
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const AkIcon(Icons.flight_rounded, size: 18, color: _sky),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'رحلة طالب #${o.f.n ?? anonNo(o.id)}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => cardId = null),
                    icon: const AkIcon(Icons.close_rounded, size: 20),
                    tooltip: 'سد',
                  ),
                ],
              ),
              _routeRow(o.f.on, o.f.dn, 14),
              const SizedBox(height: 8),
              Row(
                children: [
                  _cell('التقدم', '${(st.x * 100).floor()}%'),
                  _cell('المتبقي', st.status == 'done' ? '-' : fmtDur(st.left)),
                  _cell('الحالة', s.$1, s.$2),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${flightNo(o.id)} · موقع تقريبي، بدون أي معلومة شخصية',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheet(Size size) {
    final body = switch (view) {
      'wizard' => _wizard(),
      'hud' || 'replay' => _hudBody(),
      'done' => _doneBody(),
      'history' => _historyBody(),
      _ => _homeBody(),
    };
    final content = Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: _wide
          ? BorderRadius.circular(22)
          : const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (!_wide)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _setSnap(
                snap == 'min' ? 'mid' : (snap == 'mid' ? 'max' : 'min'),
              ),
              onVerticalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v < -150) {
                  _setSnap(snap == 'min' ? 'mid' : 'max');
                } else if (v > 150) {
                  _setSnap(snap == 'max' ? 'mid' : 'min');
                }
              },
              child: Semantics(
                label: 'اسحب لفتح اللوحة',
                child: const SizedBox(
                  height: 26,
                  width: double.infinity,
                  child: Center(
                    child: SizedBox(
                      width: 44,
                      height: 5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0xFFD9D1C6),
                          borderRadius: BorderRadius.all(Radius.circular(3)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: ListView(
              key: ValueKey(view),
              padding: EdgeInsets.fromLTRB(
                16,
                _wide ? 16 : 0,
                16,
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              children: body,
            ),
          ),
        ],
      ),
    );
    if (_wide) {
      return Positioned(
        left: 16,
        top: MediaQuery.paddingOf(context).top + 70,
        bottom: 16,
        width: 380,
        child: content,
      );
    }
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      left: 0,
      right: 0,
      bottom: 0,
      height: (_sheetH(size.height) + kb).clamp(0, size.height * .95),
      child: Padding(
        padding: EdgeInsets.only(bottom: kb),
        child: content,
      ),
    );
  }

  // ---------- the sheet's pages ----------

  List<Widget> _homeBody() {
    final done = [
      for (final x in hist)
        if (x['st'] == 'done') x,
    ];
    final km = done.fold<num>(0, (a, x) => a + ((x['dist'] as num?) ?? 0));
    final mins =
        done.fold<num>(0, (a, x) => a + ((x['du'] as num?) ?? 0)) / 60000;
    final bs = flBadges([for (final x in hist) FlightStore.rec(x)]);
    return [
      PhysicalShape(
        clipper: const _PassClip(),
        color: _ink,
        elevation: 3,
        shadowColor: const Color(0x440E3522),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [_ink, Color(0xFF154A2F), _sky],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _gold,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'BOARDING PASS',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 9.5,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const AkIcon(Icons.flight_rounded, color: _gold, size: 24),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'خلّي دراستك رحلة',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'اختار من وين لوين وكم ساعة، وشوف طيارتك تطير على الخريطة الحقيقية وانت تدرس.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.white70,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              const SizedBox(
                height: 14,
                child: CustomPaint(painter: _Dashes()),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      _go(Icons.flight_takeoff_rounded, 'ابدأ رحلة جديدة', _new),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _tile(
              Icons.history_rounded,
              'رحلاتي',
              '${done.length}',
              _history,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _tile(
              Icons.groups_rounded,
              'رحلات الطلاب',
              scene.showOthers ? 'شغّالة' : 'مطفية',
              _toggleOthers,
              on: scene.showOthers,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _stats([
        ('${done.length}', 'رحلة'),
        ('${km.round()}', 'كم'),
        ('${mins.round()}', 'دقيقة'),
      ]),
      const SizedBox(height: 14),
      const Row(
        children: [
          Icon(Icons.military_tech_rounded, color: AppColors.copper, size: 20),
          SizedBox(width: 6),
          Text(
            'الأوسمة',
            style: TextStyle(fontWeight: FontWeight.w900, color: _ink),
          ),
        ],
      ),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: .92,
        children: [for (final b in bs) _badge(b)],
      ),
      const SizedBox(height: 12),
      _note2(
        'طيرانك محاكاة بصرية لرحلتك على الخريطة، وما يعطيك بيانات طيران حقيقية.',
      ),
    ];
  }

  Widget _badge(FlBadge b) => Tooltip(
    message: b.d,
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: b.ok ? const Color(0xFFECFDF5) : const Color(0xFFF2EEE8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: b.ok ? const Color(0xFF86EFAC) : const Color(0xFFECE6DE),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            b.ok ? Icons.verified_rounded : Icons.lock_outline_rounded,
            color: b.ok ? const Color(0xFF16A34A) : const Color(0xFFA99E92),
          ),
          const SizedBox(height: 4),
          FullText(
            b.n,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: b.v,
              minHeight: 4,
              backgroundColor: const Color(0xFFECE6DE),
              color: b.ok ? const Color(0xFF22C55E) : _sky,
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _wizard() {
    final o = wo, d = wd;
    String? sum;
    if (o != null && d != null) {
      final km = haversine((o.lat, o.lng), (d.lat, d.lng));
      sum =
          'المسافة ${fmtKm(km)} · وقت طيران تقريبي ${fmtDur(suggestMinutes(km) * 60000)}';
    }
    String two(int n) => n.toString().padLeft(2, '0');
    return [
      _head('رحلة جديدة'),
      _field('o', 'من', o),
      _field('d', 'إلى', d),
      _sec('مدة الرحلة'),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            onPressed: () => setState(() {
              touched = true;
              minutes = (minutes - 15).clamp(5, 720);
            }),
            icon: const Icon(Icons.remove_rounded),
            tooltip: 'أقل',
          ),
          const SizedBox(width: 18),
          Text(
            '${two(minutes ~/ 60)}:${two(minutes % 60)}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 18),
          IconButton.filledTonal(
            onPressed: () => setState(() {
              touched = true;
              minutes = (minutes + 15).clamp(5, 720);
            }),
            icon: const AkIcon(Icons.add_rounded),
            tooltip: 'أكثر',
          ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final (m, t) in const [
            (30, '30 د'),
            (60, 'ساعة'),
            (120, 'ساعتين'),
            (180, '3 ساعات'),
            (240, '4 ساعات'),
          ])
            ChoiceChip(
              label: Text(t),
              selected: minutes == m,
              onSelected: (_) => setState(() {
                touched = true;
                minutes = m;
              }),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        sum ?? 'اختار مكان المغادرة والوجهة حتى أحسب المسافة',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      _sec('نوع الرحلة'),
      Row(
        children: [
          Expanded(
            child: _modeBtn(
              'solo',
              Icons.person_rounded,
              'رحلة فردية',
              'طيارتك بس، خريطة نظيفة',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _modeBtn(
              'shared',
              Icons.groups_rounded,
              'اطير وياهم',
              'تشوف طيارات طلاب العراق وتشوفك (بدون اسمك)',
            ),
          ),
        ],
      ),
      _sec('شكل الطائرة'),
      Row(
        children: [
          for (final e in flStyles.entries)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    setState(() => sty = e.key);
                    unawaited(store.setStyle(e.key));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: sty == e.key ? _sky : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 54,
                          width: 54,
                          child: CustomPaint(painter: _PlaneThumb(e.key)),
                        ),
                        Text(
                          e.value,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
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
      const SizedBox(height: 16),
      _go(
        Icons.flight_takeoff_rounded,
        _starting ? 'جاري الإقلاع...' : 'ابدأ الرحلة',
        _starting ? null : _start,
      ),
      const SizedBox(height: 10),
      _note2(
        'المسافة بخط مستقيم على سطح الكرة الأرضية (مسار طيران)، وزمن الرحلة هو اللي تحدده انت.',
      ),
    ];
  }

  Widget _field(String k, String label, FlPlace? p) {
    final res = _openField == k
        ? (_res[k] ?? const <FlHit>[])
        : const <FlHit>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sec(label),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: p != null
                ? _sky.withValues(alpha: .08)
                : const Color(0xFFF2EEE8),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: p != null ? _sky : const Color(0xFFECE6DE),
            ),
          ),
          child: Row(
            children: [
              AkIcon(
                k == 'o'
                    ? Icons.flight_takeoff_rounded
                    : Icons.flight_land_rounded,
                size: 20,
                color: p != null ? _sky : AppColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  p?.name ?? 'اختار المكان',
                  style: TextStyle(
                    fontWeight: p != null ? FontWeight.w800 : FontWeight.w400,
                    color: p != null ? _ink : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _q[k],
          onChanged: (q) => _search(k, q),
          onTap: () => _search(k, _q[k]!.text),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const AkIcon(Icons.search_rounded, size: 20),
            hintText: 'ابحث عن مدينة أو محافظة أو مكان',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        for (final r in res)
          ListTile(
            dense: true,
            leading: Icon(
              r.preset ? Icons.location_city_rounded : Icons.place_rounded,
              size: 20,
            ),
            title: Text(r.name),
            subtitle: r.sub.isEmpty ? null : Text(r.sub),
            onTap: () => _setPlace(k, (
              lat: r.lat,
              lng: r.lng,
              name: _cut(r.name),
              my: false,
            )),
          ),
        if (_openField == k && _note[k] != null)
          Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
              _note[k]!,
              style: const TextStyle(fontSize: 12, color: AppColors.red),
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _useMe(k),
                icon: const Icon(Icons.my_location_rounded, size: 18),
                label: const Text('موقعي الحالي'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickMap(k),
                icon: const Icon(Icons.place_rounded, size: 18),
                label: const Text('اختر من الخريطة'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _modeBtn(String m, IconData i, String t, String s) => InkWell(
    borderRadius: BorderRadius.circular(14),
    onTap: () => setState(() => mode = m),
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: mode == m ? _sky.withValues(alpha: .1) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: mode == m ? _sky : const Color(0xFFECE6DE),
          width: mode == m ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AkIcon(i, color: mode == m ? _sky : AppColors.muted),
          const SizedBox(height: 4),
          Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(s, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    ),
  );

  List<Widget> _hudBody() {
    final f = scene.heroFlight, hs = scene.heroState();
    if (f == null || hs == null) return const [];
    final r = scene.replay;
    final s = _stat[hs.status] ?? _stat['flying']!;
    final sim = flightSim(hs);
    final wx = store.weather;
    final left = r != null ? (f.du - r.base).clamp(0, f.du).round() : hs.left;
    final el = r != null ? r.base.round() : hs.el;
    return [
      Row(
        children: [
          const AkIcon(Icons.flight_rounded, size: 18, color: _sky),
          const SizedBox(width: 4),
          Text(
            flightNo(f.fid),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: s.$2.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              s.$1,
              style: TextStyle(color: s.$2, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _routeRow(f.on, f.dn, 17),
      const SizedBox(height: 6),
      Center(
        child: Text(
          fmtHMS(left),
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontSize: 38,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
      const Center(
        child: Text(
          'الوقت المتبقي',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: hs.x,
                minHeight: 9,
                backgroundColor: const Color(0xFFECE6DE),
                color: _sky,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(hs.x * 100).floor().clamp(0, 100)}%',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 2.7,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          _box('مرّ', fmtHMS(el), ltr: true),
          _box('المسافة المتبقية', fmtKm(hs.distLeft)),
          _box('وقت الوصول', fmtClock(hs.end), ltr: true),
          _box('الطقس', wx == null ? '-' : '${wx.text} ${wx.t}°'),
        ],
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF0E3522),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Row(
              children: [
                _cell('الارتفاع', '${_thousands(sim.alt)} م', Colors.white),
                _cell('السرعة', '${sim.spd} كم/س', Colors.white),
                _cell('الاتجاه', '${hs.head.round()}°', Colors.white),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'محاكاة بصرية، مو بيانات طيران حقيقية',
              style: TextStyle(fontSize: 10.5, color: Colors.white54),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (r == null &&
          _hold?.fid == f.fid &&
          _hold!.waiting(el.toInt(), f.du)) ...[
        Container(
          key: const Key('flight-hold'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4DC),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'وصلت ${(_hold!.next / 60000).round()} دقيقة طيران، خذ استراحة',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'الطيارة تكمّل طريقها، بس الدقايق ما تنحسب لحد ما تضغط «كمّل».',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('flight-more'),
                onPressed: () => _holdMore(f, store.now() - f.s),
                icon: const AkIcon(Icons.play_arrow_rounded),
                label: const Text('كمّل الدراسة'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (r != null) ...[
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filled(
              onPressed: () => setState(() {
                if (r.base >= r.rec.du) r.base = 0;
                r.paused = !r.paused;
              }),
              icon: AkIcon(
                r.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              ),
            ),
            for (final sp in const [1, 2, 4, 8])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ChoiceChip(
                  label: Text('${sp}x'),
                  selected: r.speed == sp,
                  onSelected: (_) => setState(() => r.speed = sp.toDouble()),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            IconButton(
              onPressed: () {
                r
                  ..base = 0
                  ..paused = false;
                scene.intro();
              },
              icon: const AkIcon(Icons.replay_rounded),
              tooltip: 'من البداية',
            ),
          ],
        ),
        OutlinedButton(
          onPressed: _replayClose,
          child: const Text('إغلاق الإعادة'),
        ),
      ] else
        Row(
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.red),
              onPressed: _cancel,
              icon: const Icon(Icons.dangerous_outlined),
              label: const Text('إنهاء الرحلة'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Row(
                children: [
                  AkIcon(
                    f.sh ? Icons.groups_rounded : Icons.lock_rounded,
                    size: 16,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      f.sh
                          ? 'رحلة مشتركة (باسم مجهول #${anonNo(f.fid)})'
                          : 'رحلة فردية',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
    ];
  }

  List<Widget> _doneBody() {
    final f = scene.hero;
    final rec = doneRec;
    if (f == null || rec == null) return const [];
    return [
      const SizedBox(height: 6),
      Center(
        child: Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: Color(0xFF22C55E),
            shape: BoxShape.circle,
          ),
          child: const AkIcon(
            Icons.check_rounded,
            color: Colors.white,
            size: 38,
          ),
        ),
      ),
      const SizedBox(height: 8),
      const Center(
        child: Text(
          'وصلت بالسلامة',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
        ),
      ),
      Center(
        child: Text(
          '${f.on} ← ${f.dn}',
          style: const TextStyle(color: AppColors.muted),
        ),
      ),
      const SizedBox(height: 12),
      _stats([
        (fmtDur(f.du), 'مدة الرحلة'),
        ('${rec['dist']}', 'كم'),
        (flightNo(f.fid), 'رقم الرحلة'),
      ]),
      if (gained.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final b in gained)
              Chip(
                avatar: const Icon(
                  Icons.verified_rounded,
                  color: Color(0xFF16A34A),
                  size: 18,
                ),
                label: Text('وسام جديد: ${b.n}'),
              ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      _go(Icons.flight_takeoff_rounded, 'رحلة جديدة', _new),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _tile(
              Icons.replay_rounded,
              'أعد الرحلة',
              null,
              () => _replay(f.fid),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _tile(Icons.history_rounded, 'رحلاتي', null, _history),
          ),
        ],
      ),
    ];
  }

  List<Widget> _historyBody() {
    final l = histList;
    return [
      _head('رحلاتي'),
      if (l == null)
        const Padding(
          padding: EdgeInsets.all(30),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (l.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 30),
          child: EmptyState(
            icon: Icons.flight_rounded,
            text: 'ما عندك رحلات بعد\nأول رحلة تكملها تطلع هنا',
          ),
        )
      else
        for (final x in l) _hisRow(x),
    ];
  }

  Widget _hisRow(Map<String, dynamic> x) {
    final ok = x['st'] == 'done';
    final d = DateTime.fromMillisecondsSinceEpoch(
      (x['s'] as num?)?.toInt() ?? 0,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      decoration: BoxDecoration(
        color: ok ? Colors.white : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFECE6DE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _routeRow('${x['on']}', '${x['dn']}', 15),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: ok ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  ok ? 'وصلت' : 'انتهت قبل الوصول',
                  style: TextStyle(
                    fontSize: 11,
                    color: ok ? const Color(0xFF15803D) : AppColors.red,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${fmtDur(((x['du'] as num?) ?? 0).toInt())} · ${x['dist']} كم · ${d.year}/${d.month}/${d.day}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              if (ok)
                TextButton.icon(
                  onPressed: () => _replay('${x['id']}'),
                  icon: const AkIcon(Icons.replay_rounded, size: 18),
                  label: const Text('إعادة'),
                ),
              IconButton(
                onPressed: () => _hisDel('${x['id']}'),
                icon: const AkIcon(Icons.delete_outline_rounded, size: 20),
                tooltip: 'حذف',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- small pieces ----------

  Widget _head(String t) => Row(
    children: [
      Expanded(
        child: Text(
          t,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
      ),
      IconButton(
        onPressed: _back,
        icon: const AkIcon(Icons.close_rounded),
        tooltip: 'سد',
      ),
    ],
  );

  Widget _sec(String t) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
  );

  Widget _go(IconData i, String t, VoidCallback? f) => SizedBox(
    height: 52,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: _gold,
        foregroundColor: _ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: f,
      icon: AkIcon(i),
      label: Text(
        t,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
    ),
  );

  Widget _tile(
    IconData i,
    String t,
    String? sub,
    VoidCallback f, {
    bool on = false,
  }) => InkWell(
    borderRadius: BorderRadius.circular(14),
    onTap: f,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: on ? _sky.withValues(alpha: .1) : const Color(0xFFF2EEE8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: on ? _sky : const Color(0xFFECE6DE)),
      ),
      child: Row(
        children: [
          AkIcon(i, size: 20, color: on ? _sky : _ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          if (sub != null)
            Text(
              sub,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
        ],
      ),
    ),
  );

  Widget _stats(List<(String, String)> l) => Row(
    children: [
      for (final (v, t) in l)
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F5F1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFECE6DE)),
            ),
            child: Column(
              children: [
                FullText(
                  v,
                  maxLines: 1,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: _ink,
                  ),
                ),
                Text(
                  t,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _box(String t, String v, {bool ltr = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xFFF2EEE8),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(t, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        FullText(
          v,
          maxLines: 1,
          textDirection: ltr ? TextDirection.ltr : null,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  Widget _cell(String t, String v, [Color? c]) => Expanded(
    child: Column(
      children: [
        Text(
          t,
          style: TextStyle(
            fontSize: 11,
            color: c == Colors.white ? Colors.white60 : AppColors.muted,
          ),
        ),
        Text(
          v,
          style: TextStyle(fontWeight: FontWeight.w800, color: c ?? _ink),
        ),
      ],
    ),
  );

  Widget _routeRow(String a, String b, double fs) => Row(
    children: [
      Flexible(
        child: FullText(
          a,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: fs),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Icon(Icons.arrow_back_rounded, size: 18, color: _sky),
      ),
      Flexible(
        child: FullText(
          b,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: fs),
        ),
      ),
    ],
  );

  Widget _note2(String t) => Text(
    t,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
  );

  String _thousands(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene) : super(repaint: scene.map);
  final FlightScene scene;
  @override
  void paint(Canvas canvas, Size size) => scene.paint(canvas, size);
  @override
  bool shouldRepaint(covariant _ScenePainter old) => old.scene != scene;
}

class _PlaneThumb extends CustomPainter {
  _PlaneThumb(this.sty);
  final String sty;
  @override
  void paint(Canvas canvas, Size size) => drawPlane(
    canvas,
    size.width / 2,
    size.height / 2,
    0,
    size.width * .95,
    0,
    sty,
    1,
    5,
  );
  @override
  bool shouldRepaint(covariant _PlaneThumb old) => old.sty != sty;
}

/// A boarding pass: rounded, with a bite out of each side.
class _PassClip extends CustomClipper<Path> {
  const _PassClip();

  @override
  Path getClip(Size s) {
    final y = s.height - 22;
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(20)),
      ),
      Path()
        ..addOval(Rect.fromCircle(center: Offset(0, y), radius: 10))
        ..addOval(Rect.fromCircle(center: Offset(s.width, y), radius: 10)),
    );
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

class _Dashes extends CustomPainter {
  const _Dashes();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = Colors.white38
      ..strokeWidth = 1.5;
    final y = s.height / 2 + 1;
    for (var x = 8.0; x < s.width - 8; x += 10) {
      c.drawLine(Offset(x, y), Offset(x + 5, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
