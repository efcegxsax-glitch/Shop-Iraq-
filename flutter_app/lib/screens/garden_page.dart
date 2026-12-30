import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../widgets/alarm/alarm.dart';
import '../widgets/common.dart';
import '../widgets/embed/g3d.dart';
import '../widgets/embed/g3d_cover.dart';
import '../widgets/mascot.dart';

// "My tree" (شجرتي), the website's js/gardenui.js: plant a seed and study. The
// tree grows with the session and bears fruit at the end. Leaving the app for
// more than 3 seconds, leaving the page, or missing a "still studying?" check
// kills it and its points. Points: one a minute (plus golden-hour minutes),
// paid at the end, written the way the website writes them (data/points.dart).
// The tree is a real-looking 3D fruit tree (web/tree3d/scene.js through
// web/garden3d.html: an iframe on the web, a WebView on phones) that grows from
// the seed to fruit with the session. The page only tells it what to show;
// where 3D can't run, the tree is drawn flat here.

const gardenDurations = [15, 25, 45, 60, 90];
const _grace = 3000, _checkSec = 60;
const _words = [
  'شجرة',
  'نخلة',
  'غيمة',
  'نجمة',
  'وردة',
  'قمر',
  'نهر',
  'جبل',
  'بذرة',
  'ثمرة',
];
const gardenSpecies = [
  ('pom', 'رمان', Color(0xFFB91C1C)),
  ('orange', 'برتقال', Color(0xFFEA7A0C)),
  ('apple', 'تفاح', Color(0xFFDC2626)),
];
const _sessionKey = 'isp_garden_session';

String gardenStage(double g) => g < 0.03
    ? 'بذرة'
    : g < 0.1
    ? 'تنبت'
    : g < 0.25
    ? 'بادرة'
    : g < 0.5
    ? 'شتلة'
    : g < 0.7
    ? 'شجيرة'
    : g < 0.84
    ? 'تزهر'
    : g < 1
    ? 'تثمر'
    : 'أثمرت';

String _clock(int ms) {
  final s = max(0, (ms / 1000).ceil());
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

num _n(Object? v) => v is num ? v : 0;

/// A session still saved at start-up means the app was closed during it
/// (website: checkInterruptedGarden). Returns true when a tree died that way.
Future<bool> checkInterruptedGarden() async {
  final p = await SharedPreferences.getInstance();
  if (p.getString(_sessionKey) == null) return false;
  await p.remove(_sessionKey);
  final a = Auth.instance;
  if (a.signedIn) {
    try {
      final d = await a.getAs('users/${a.uid}/gardenDead');
      await Points.instance.saveStats({'gardenDead': _n(d) + 1});
    } catch (_) {}
  }
  return true;
}

class _Run {
  final int start, dur, minutes, seed;
  final String sp;
  final Stopwatch steady = Stopwatch()..start();
  int next;
  ({int until, String right, List<String> words, bool flip})? check;
  int? hiddenAt, hiddenWall;
  _Run({
    required this.start,
    required this.minutes,
    required this.sp,
    required this.seed,
    required this.next,
  }) : dur = minutes * 60000;
}

class _Result {
  final bool ok;
  final _Run f;
  final int pts, golden;
  final String reason;
  const _Result(
    this.ok,
    this.f, {
    this.pts = 0,
    this.golden = 0,
    this.reason = '',
  });
}

class GardenPage extends StatefulWidget {
  /// For tests and screenshots: the counters instead of reading users/{uid}.
  final Map<String, dynamic>? sampleUser;
  const GardenPage({super.key, this.sampleUser});

  @override
  State<GardenPage> createState() => _GardenPageState();
}

class _GardenPageState extends State<GardenPage>
    with KeepScreenOn<GardenPage>, McHold<GardenPage> {
  @override
  String get mcHold => 'busy';

  final _rnd = Random();
  Map<String, dynamic> user = {};
  String species = 'pom';
  int minutes = 25;
  int seed = 1;
  _Run? run;
  _Result? result;
  bool starting = false;
  Timer? _timer;
  late final AppLifecycleListener _life;
  double _grow = 0;
  int _left = 0;

  // the 3D scene: null where there is none (then the flat tree is drawn)
  final _link = G3dLink();
  final _sheetKey = GlobalKey();
  Widget? _scene;
  bool _live = false;
  bool _booted = false;

  /// still getting ready after this long: the flat tree is drawn instead
  bool _slow = false;
  Timer? _slowT;

  /// The page looks 3D: the scene runs, or is getting ready under its cover.
  bool get _looks3d => _live || (_scene != null && !_slow);
  double _inset = -1;

  @override
  void initState() {
    super.initState();
    seed = 1 + _rnd.nextInt(1000000);
    OneTimer.watch(
      this,
      'garden',
      () => run != null,
      () => _fail('الإدارة أنهت الجلسة'),
    );
    _life = AppLifecycleListener(onHide: _onHide, onShow: _onShow);
    _scene = g3dView(
      // ?v=: a new version of the app loads the new 3D code, not a cached one
      src: '${kIsWeb ? '' : appSiteUrl}garden3d.html?v=$appVersion',
      link: _link,
      onMsg: _sceneMsg,
    );
    if (_scene != null) {
      _slowT = Timer(const Duration(seconds: 25), () {
        if (mounted && !_live) setState(() => _slow = true);
      });
    }
    if (widget.sampleUser != null) {
      user = widget.sampleUser!;
    } else {
      _loadUser();
      checkInterruptedGarden().then((died) {
        if (died && mounted) {
          _toast('ذبلت شجرتك لأن التطبيق انسد قبل ما تخلص الجلسة');
          _loadUser();
        }
      });
    }
  }

  Future<void> _loadUser() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map && mounted) {
        setState(() => user = Map<String, dynamic>.from(u));
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    unawaited(alarmStop());
    _timer?.cancel();
    _slowT?.cancel();
    _life.dispose();
    // the page closed while the tree was growing (the back gesture already
    // asked; anything else that closes it counts as leaving the page)
    if (run != null) _fail('طلعت من صفحة شجرتي', away: true, closing: true);
    super.dispose();
  }

  void _sceneMsg(Map m) {
    if (!mounted) return;
    if (m['t'] == 'hello') {
      // built and getting ready: the tree is grown to its size before it shows
      _booted = true;
      _inset = -1;
      _sync();
      WidgetsBinding.instance.addPostFrameCallback(_measure);
    } else if (m['t'] == 'ok') {
      setState(() => _live = true);
      if (!_booted) {
        _inset = -1;
        _sync();
      }
    } else if (m['t'] == 'fail') {
      setState(() {
        _live = false;
        _scene = null;
      });
    }
  }

  void _say(Map<String, Object> m) {
    if (_live || _booted) _link.send(m);
  }

  /// Tells the scene everything it should show now (after it loads).
  void _sync() {
    final r = result;
    _say({
      't': 'reset',
      'k': run?.sp ?? r?.f.sp ?? species,
      'seed': run?.seed ?? r?.f.seed ?? seed,
    });
    if (run == null && r == null) return;
    _say({'t': 'plant'});
    _say({'t': 'grow', 'g': r?.ok == true ? 1 : _grow});
    if (r != null) _say({'t': 'finish', 'ok': r.ok});
  }

  /// Keeps the tree centred above the card at the bottom.
  void _measure(Duration _) {
    if (!(_live || _booted) || !mounted) return;
    final b = _sheetKey.currentContext?.findRenderObject();
    if (b is! RenderBox || !b.hasSize) return;
    final h = b.size.height;
    if ((h - _inset).abs() < 1) return;
    _inset = h;
    _say({'t': 'inset', 'px': h});
  }

  void _toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  int _gap(bool first) =>
      ((first ? 5 + _rnd.nextDouble() * 4 : 7 + _rnd.nextDouble() * 6) * 60000)
          .round();

  String get _gov {
    final g = normalizeGov('${user['governorate'] ?? ''}'.trim());
    return iraqGovernorates.contains(g) ? g : '';
  }

  Future<void> _start() async {
    if (run != null || starting) return;
    final a = Auth.instance;
    if (!a.signedIn) {
      _toast('سجّل دخولك حتى تزرع وتكسب نقاط');
      return;
    }
    if (!OneTimer.ok('garden')) return;
    setState(() => starting = true);
    final free = await Points.instance.sessionFree();
    if (!mounted) return;
    setState(() => starting = false);
    if (!free) {
      _toast('عندك جلسة شغالة بجهاز ثاني، كمّلها أو وقفها أول');
      return;
    }
    if (run != null) return;
    final now = Points.instance.now();
    final r = _Run(
      start: now,
      minutes: minutes,
      sp: species,
      seed: seed,
      next: now + _gap(true),
    );
    (await SharedPreferences.getInstance()).setString(
      _sessionKey,
      jsonEncode({'start': now, 'dur': r.dur}),
    );
    unawaited(Points.instance.sessionLock(now + r.dur + 60000, _gov, 'garden'));
    if (!mounted) return;
    setState(() {
      run = r;
      result = null;
      _grow = 0;
      _left = r.dur;
    });
    _say({'t': 'reset', 'k': r.sp, 'seed': r.seed});
    _say({'t': 'plant'});
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    _tick();
  }

  void _tick() {
    final f = run;
    if (f == null || f.hiddenAt != null) return;
    final now = Points.instance.now();
    final c = f.check;
    if (c != null && now > c.until) {
      _fail('ما رديت على سؤال "لسه تدرس؟"');
      return;
    }
    // the phone's clock moved (forward to finish early, or back)
    final wall = now - f.start, steady = f.steady.elapsedMilliseconds;
    if ((wall - steady).abs() > 20000) {
      _fail('تغيّر وقت الجهاز أثناء الجلسة');
      return;
    }
    final left = f.dur - min<int>(wall, steady + 2000);
    if (left <= 0) {
      _complete();
      return;
    }
    if (c == null && now >= f.next && left > 60000) _ask();
    setState(() {
      _left = left;
      _grow = (1 - left / f.dur).clamp(0, 1).toDouble();
    });
    _say({'t': 'grow', 'g': _grow});
  }

  void _ask() {
    final f = run;
    if (f == null) return;
    final words = [..._words]..shuffle(_rnd);
    final three = words.take(3).toList();
    f.check = (
      until: Points.instance.now() + _checkSec * 1000,
      right: three[_rnd.nextInt(3)],
      words: three,
      flip: _rnd.nextBool(),
    );
    // a loud alarm and strong vibration until answered: many students
    // missed the single soft sound
    unawaited(alarmStart());
  }

  void _answer(String w) {
    final f = run;
    if (f == null || f.check == null) return;
    if (w != f.check!.right) {
      HapticFeedback.vibrate();
      return;
    }
    unawaited(alarmStop());
    setState(() {
      f.check = null;
      f.next = Points.instance.now() + _gap(false);
    });
    _toast('تمام، كمّل دراستك');
  }

  void _onHide() {
    final f = run;
    if (f == null) return;
    f.hiddenAt = f.steady.elapsedMilliseconds;
    unawaited(alarmStop());
    f.hiddenWall = DateTime.now().millisecondsSinceEpoch;
  }

  void _onShow() {
    final f = run;
    if (f == null || f.hiddenAt == null) return;
    final away = max(
      f.steady.elapsedMilliseconds - f.hiddenAt!,
      DateTime.now().millisecondsSinceEpoch - (f.hiddenWall ?? 0),
    );
    f.hiddenAt = null;
    if (away > _grace) {
      _fail('طلعت من التطبيق أثناء الجلسة', away: true);
    } else {
      // back within the grace time with the question still open: ring again
      if (f.check != null) unawaited(alarmStart());
      _tick();
    }
  }

  _Run? _stop() {
    unawaited(alarmStop());
    _timer?.cancel();
    _timer = null;
    SharedPreferences.getInstance().then((p) => p.remove(_sessionKey));
    unawaited(Points.instance.sessionUnlock());
    final f = run;
    run = null;
    return f;
  }

  Future<void> _complete() async {
    final f = _stop();
    if (f == null) return;
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.mediumImpact();
    setState(() {
      _grow = 1;
      result = _Result(true, f, pts: f.minutes);
    });
    _say({'t': 'finish', 'ok': true});
    final pts = Points.instance;
    final got = await pts.session(f.minutes), cm = got.paid;
    final note = Points.sessionNote(f.minutes, got);
    if (note != null) _toast(note);
    final golden = cm > 0
        ? (await pts.goldenCredit(f.start, f.dur, f.minutes) * cm / f.minutes)
              .round()
        : 0;
    final total = cm + golden;
    if (mounted) {
      setState(() => result = _Result(true, f, pts: total, golden: golden));
    }
    final u = user;
    final stats = {
      'gardenTrees': _n(u['gardenTrees']) + 1,
      'gardenMinutes': _n(u['gardenMinutes']) + got.time,
      'garden_${f.sp}': _n(u['garden_${f.sp}']) + 1,
    };
    if (mounted) setState(() => user = {...u, ...stats});
    await pts.saveStats(stats);
    if (total > 0 || got.time > 0) {
      // the time first: the points may have to wait for their turn
      await pts.logActivity(
        kind: 'garden',
        points: total,
        studySessions: 1,
        minutes: got.time,
      );
      if (total > 0) await pts.add(total);
    }
  }

  void _fail(String reason, {bool away = false, bool closing = false}) {
    final f = _stop();
    if (f == null) return;
    HapticFeedback.heavyImpact();
    final dead = _n(user['gardenDead']) + 1;
    user = {...user, 'gardenDead': dead};
    unawaited(Points.instance.saveStats({'gardenDead': dead}));
    if (closing) return;
    setState(() => result = _Result(false, f, reason: reason));
    _say({'t': 'finish', 'ok': false});
    if (away) _toast('ذبلت شجرتك: $reason');
  }

  Future<bool> _confirm(String title) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: const Text('إذا طلعت هسه تذبل شجرتك وتروح نقاط الجلسة.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('أكمل الدراسة'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('اطلع', style: TextStyle(color: AppColors.red)),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _quit() async {
    if (run == null) return;
    if (!await _confirm('تنسحب؟')) return;
    _fail('انسحبت قبل ما يخلص الوقت');
  }

  void _again() {
    setState(() {
      result = null;
      _grow = 0;
      seed = 1 + _rnd.nextInt(1000000);
    });
    _say({'t': 'reset', 'k': species, 'seed': seed});
  }

  (String, String, Color) get _sp => gardenSpecies.firstWhere(
    (s) => s.$1 == (run?.sp ?? result?.f.sp ?? species),
    orElse: () => gardenSpecies.first,
  );

  @override
  Widget build(BuildContext context) {
    final r = result;
    final dead = r != null && !r.ok;
    if (_live || _booted) {
      WidgetsBinding.instance.addPostFrameCallback(_measure);
    }
    return PopScope(
      canPop: run == null,
      onPopInvokedWithResult: (popped, _) async {
        if (popped || run == null) return;
        if (!await _confirm('تطلع من الصفحة؟')) return;
        _fail('طلعت من صفحة شجرتي', away: true);
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        extendBodyBehindAppBar: _looks3d,
        appBar: AppBar(
          backgroundColor: _looks3d ? Colors.transparent : AppColors.bg,
          foregroundColor: _looks3d ? Colors.white : AppColors.green,
          iconTheme: IconThemeData(
            color: _looks3d ? Colors.white : AppColors.green,
          ),
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(
            'شجرتي',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: _looks3d ? Colors.white : AppColors.green,
              shadows: _looks3d
                  ? const [Shadow(color: Color(0x88000000), blurRadius: 8)]
                  : null,
            ),
          ),
        ),
        body: Stack(
          children: [
            if (_scene != null) Positioned.fill(child: _scene!),
            if (_scene != null)
              Positioned.fill(
                child: G3dCover(
                  show: !_live && !_slow,
                  icon: Icons.park_rounded,
                  text: 'جاري تجهيز شجرتك…',
                  colors: const [Color(0xFF16301F), Color(0xFF07130C)],
                ),
              ),
            if (_looks3d)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 130,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x66000000), Color(0x00000000)],
                      ),
                    ),
                  ),
                ),
              ),
            Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      if (!_looks3d)
                        Positioned.fill(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: r?.ok == true ? 1 : _grow),
                            duration: const Duration(milliseconds: 600),
                            builder: (_, g, _) => CustomPaint(
                              painter: TreePainter(
                                grow: g,
                                color: _sp.$3,
                                seed: run?.seed ?? r?.f.seed ?? seed,
                                dead: dead,
                                planted: run != null || r != null,
                              ),
                            ),
                          ),
                        ),
                      if (run != null || r != null)
                        Positioned(
                          top: _looks3d
                              ? MediaQuery.paddingOf(context).top +
                                    kToolbarHeight +
                                    6
                              : 12,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Tag(
                              dead
                                  ? 'ذبلت'
                                  : gardenStage(r?.ok == true ? 1 : _grow),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  key: _sheetKey,
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
                  decoration: const BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    boxShadow: [
                      BoxShadow(color: Color(0x22000000), blurRadius: 16),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: r != null
                        ? _resultSheet(r)
                        : run != null
                        ? _runningSheet(run!)
                        : _setupSheet(),
                  ),
                ),
              ],
            ),
            if (run?.check != null) _checkBox(run!),
          ],
        ),
      ),
    );
  }

  Widget _setupSheet() {
    final trees = _n(user['gardenTrees']), dead = _n(user['gardenDead']);
    final mins = _n(user['gardenMinutes']);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'ازرع بذرة وادرس',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
        const Text(
          'تكبر شجرتك ويا وقت دراستك وتطلع ثمارها بالنهاية',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final s in gardenSpecies)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    selected: species == s.$1,
                    onSelected: (_) {
                      setState(() {
                        species = s.$1;
                        seed = 1 + _rnd.nextInt(1000000);
                      });
                      _say({'t': 'reset', 'k': species, 'seed': seed});
                    },
                    avatar: CircleAvatar(backgroundColor: s.$3, radius: 6),
                    label: Text(
                      _n(user['garden_${s.$1}']) > 0
                          ? '${s.$2} ${_n(user['garden_${s.$1}'])}'
                          : s.$2,
                    ),
                    showCheckmark: false,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final d in gardenDurations)
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => minutes = d),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: minutes == d ? AppColors.green : AppColors.chip,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '$d',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: minutes == d ? Colors.white : AppColors.text,
                          ),
                        ),
                        Text(
                          'دقيقة',
                          style: TextStyle(
                            fontSize: 11,
                            color: minutes == d
                                ? Colors.white70
                                : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: starting ? null : _start,
          icon: const Icon(Icons.spa_outlined),
          label: Text(
            'ازرع البذرة  +$minutes نقطة',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 10),
        const Row(
          children: [
            Icon(Icons.shield_outlined, size: 18, color: AppColors.copper),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'لا تطلع من التطبيق ولا من هاي الصفحة لحد ما تخلص، الطلعة تذبّل شجرتك',
                style: TextStyle(fontSize: 12.5, color: AppColors.copper),
              ),
            ),
          ],
        ),
        if (trees > 0 || dead > 0) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              _stat('$trees', 'شجرة أثمرت'),
              _stat('${(mins / 6).round() / 10}', 'ساعة دراسة'),
              _stat('$dead', 'ذبلت'),
            ],
          ),
        ],
      ],
    );
  }

  Widget _stat(String v, String l) => Expanded(
    child: Column(
      children: [
        Text(
          v,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
        Text(l, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      ],
    ),
  );

  Widget _runningSheet(_Run f) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          SizedBox(
            width: 92,
            height: 92,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: _grow,
                  strokeWidth: 7,
                  color: AppColors.green,
                  backgroundColor: AppColors.greenLight,
                ),
                Center(
                  child: Text(
                    _clock(_left),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'شجرة ${_sp.$2} تكبر',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green,
                  ),
                ),
                Text(
                  'بالنهاية تثمر وتكسب +${f.minutes} نقطة',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 4),
                const Text(
                  'الطلعة من الصفحة تذبّلها',
                  style: TextStyle(fontSize: 12.5, color: AppColors.copper),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: _quit,
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
          child: const Text('انسحاب'),
        ),
      ),
    ],
  );

  Widget _resultSheet(_Result r) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircleAvatar(
        radius: 26,
        backgroundColor: r.ok ? AppColors.greenLight : AppColors.alertBg,
        child: Icon(
          r.ok ? Icons.eco : Icons.energy_savings_leaf_outlined,
          color: r.ok ? AppColors.green : AppColors.red,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        r.ok ? 'أثمرت شجرة ال${_sp.$2}' : 'ذبلت شجرتك',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        r.ok
            ? 'كملت ${r.f.minutes} دقيقة دراسة وكسبت +${r.pts} نقطة'
                  '${r.golden > 0 ? ' (منها ${r.golden} نقطة ذهبية)' : ''}.'
            : '${r.reason}. راحت ${r.f.minutes} نقطة كانت تنتظرك.',
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted, height: 1.5),
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          onPressed: _again,
          icon: Icon(r.ok ? Icons.spa_outlined : Icons.refresh),
          label: Text(r.ok ? 'ازرع بذرة ثانية' : 'حاول مرة ثانية'),
        ),
      ),
    ],
  );

  Widget _checkBox(_Run f) {
    final c = f.check!;
    final sec = max(0, ((c.until - Points.instance.now()) / 1000).ceil());
    final words = c.flip ? c.words.reversed.toList() : c.words;
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x99000000),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(20),
              // flashes with the alarm so the box can't be missed
              border: Border.all(
                color: sec.isEven
                    ? const Color(0xFFE53935)
                    : const Color(0xFFFFB300),
                width: 5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AkIcon(
                  Icons.notifications_active_rounded,
                  key: const Key('garden-alarm-bell'),
                  size: 40,
                  color: sec.isEven
                      ? const Color(0xFFE53935)
                      : const Color(0xFFFFB300),
                ),
                Text(
                  '$sec',
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: AppColors.copper,
                  ),
                ),
                const Text(
                  'لسه تدرس؟',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'اضغط على كلمة '),
                      TextSpan(
                        text: c.right,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.green,
                        ),
                      ),
                      const TextSpan(text: ' حتى تبقى شجرتك عايشة'),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < words.length; i++)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          5,
                          const [0.0, 16.0, 6.0][i],
                          5,
                          0,
                        ),
                        child: OutlinedButton(
                          onPressed: () => _answer(words[i]),
                          child: Text(words[i]),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The tree, drawn flat: a trunk and branches that grow with [grow] (0..1),
/// leaves, then blossoms (0.7) and fruit (0.84) in the species' colour.
class TreePainter extends CustomPainter {
  final double grow;
  final Color color;
  final int seed;
  final bool dead, planted;
  TreePainter({
    required this.grow,
    required this.color,
    required this.seed,
    this.dead = false,
    this.planted = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.clipRect(Offset.zero & size);
    // sky and ground
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dead
              ? const [Color(0xFFD9D4CC), Color(0xFFEDE7DE)]
              : const [Color(0xFFBFE3F2), Color(0xFFF1F7EA)],
        ).createShader(Offset.zero & size),
    );
    final groundY = h * 0.82;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, groundY + h * 0.1),
        width: w * 1.5,
        height: h * 0.32,
      ),
      Paint()..color = dead ? const Color(0xFFA89A84) : const Color(0xFF7FB069),
    );
    final base = Offset(w / 2, groundY);
    if (!planted) {
      _seed(canvas, base, 1);
      return;
    }
    if (grow < 0.03) {
      _seed(canvas, base, 1);
      return;
    }
    final rnd = Random(seed);
    final g = grow.clamp(0.0, 1.0);
    final trunkLen = min(h * 0.3, w * 0.45) * (0.15 + 0.85 * g);
    final depth = 1 + (g * 5).floor().clamp(0, 5);
    final leaves = <Offset>[];
    final wood = Paint()
      ..color = dead ? const Color(0xFF6B5B4B) : const Color(0xFF7A4E2D)
      ..strokeCap = StrokeCap.round;
    void branch(Offset from, double angle, double len, double width, int d) {
      final to = from + Offset(sin(angle) * len, -cos(angle) * len);
      canvas.drawLine(from, to, wood..strokeWidth = width);
      if (d >= depth) {
        leaves.add(to);
        return;
      }
      final n = d == 0 ? 3 : 2;
      for (var i = 0; i < n; i++) {
        final spread = 0.35 + rnd.nextDouble() * 0.3;
        final a =
            angle +
            (n == 2 ? (i == 0 ? -spread : spread) : (i - 1) * spread * 1.2);
        branch(
          to,
          a,
          len * (0.68 + rnd.nextDouble() * 0.1),
          width * 0.68,
          d + 1,
        );
      }
      if (d >= 2) leaves.add(to);
    }

    branch(
      base,
      (rnd.nextDouble() - 0.5) * 0.08,
      trunkLen * 0.55,
      4 + 10 * g,
      0,
    );
    final leafR = 5 + 9 * g;
    final leafPaint = Paint();
    final lr = Random(seed + 1);
    for (final p in leaves) {
      for (var k = 0; k < 3; k++) {
        final o =
            p +
            Offset(
              (lr.nextDouble() - 0.5) * leafR * 2,
              (lr.nextDouble() - 0.5) * leafR * 2,
            );
        leafPaint.color = dead
            ? Color.lerp(
                const Color(0xFF9C8466),
                const Color(0xFFB8A27F),
                lr.nextDouble(),
              )!
            : Color.lerp(
                const Color(0xFF2E7D32),
                const Color(0xFF66BB6A),
                lr.nextDouble(),
              )!;
        canvas.drawCircle(
          dead ? o + Offset(0, groundY - o.dy) * lr.nextDouble() * 0.9 : o,
          leafR * (0.7 + lr.nextDouble() * 0.5),
          leafPaint,
        );
      }
    }
    if (dead) return;
    final fr = Random(seed + 2);
    if (g >= 0.7) {
      final bloom = Paint()
        ..color = g >= 0.84 ? color : const Color(0xFFFBE3EC);
      final r = g >= 0.84 ? 4 + 6 * ((g - 0.84) / 0.16).clamp(0.3, 1.0) : 4.0;
      for (final p in leaves) {
        if (fr.nextDouble() < 0.5) continue;
        final o =
            p +
            Offset(
              (fr.nextDouble() - 0.5) * leafR * 2,
              (fr.nextDouble() - 0.2) * leafR,
            );
        canvas.drawCircle(o, r, bloom);
        if (g >= 0.84) {
          canvas.drawCircle(
            o - Offset(r * 0.35, r * 0.35),
            r * 0.3,
            Paint()..color = const Color(0x66FFFFFF),
          );
        }
      }
    }
  }

  void _seed(Canvas canvas, Offset base, double s) {
    canvas.drawOval(
      Rect.fromCenter(
        center: base - const Offset(0, 4),
        width: 18 * s,
        height: 12 * s,
      ),
      Paint()..color = const Color(0xFF8D6E4A),
    );
  }

  @override
  bool shouldRepaint(TreePainter old) =>
      old.grow != grow ||
      old.color != color ||
      old.seed != seed ||
      old.dead != dead ||
      old.planted != planted;
}
