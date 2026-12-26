import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import '../widgets/embed/g3d.dart';
import '../widgets/iraq_map.dart' show loadIraqGeo;
import '../widgets/float_clock.dart';
import '../data/study_block.dart';

// بوصلة الدراسة (in the المؤقتات group of المزيد): a brass 3D compass that is
// also a study timer (web/compass3d.html). Pick 20..120 minutes by turning the
// bezel; every 20 minutes studied lights a star and gives one point.
// No checks: leave the page or the app, put the phone down, pause and carry
// on. The session is saved, so it keeps going even if the app is closed: the
// points that came due meanwhile are given when the app is opened again.

const _ink = Color(0xFF1B2A44), _brass = Color(0xFFD4AE6A);

/// Minutes for one point.
const compassBlock = 20;

/// The goals the bezel can be set to.
const compassGoals = [20, 40, 60, 80, 100, 120];

typedef CompassSink = Future<void> Function({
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
    kind: 'compass',
    points: points,
    minutes: minutes,
    studySessions: done ? 1 : 0,
  );
}

/// The running session, kept on the phone so closing the app doesn't lose it.
class CompassClock extends ChangeNotifier {
  CompassClock._();
  static final instance = CompassClock._();
  static const prefsKey = 'isp_compass_v1';

  @visibleForTesting
  CompassSink sink = _sendToAccount;
  @visibleForTesting
  int Function() now = () => DateTime.now().millisecondsSinceEpoch;

  int goal = 0; // minutes; 0 = no session
  int _acc = 0; // ms counted before the last start
  int? _from; // when it was started or resumed (wall clock)
  int harvested = 0;
  int _loggedMin = 0;
  bool finished = false;

  /// The next stop (minutes): a long session waits there for «كمّل»
  /// (study_block.dart), so one asleep doesn't count it all.
  int hold = blockMax;
  Timer? _look;
  static const _kind = 'compass';
  bool _restored = false;
  Timer? _tick;

  /// Called when a point was just earned (the page lights the star).
  void Function(int got)? onPoint;

  bool get active => goal > 0 && !finished;
  bool get running => _from != null;
  int get elapsedMs {
    final int e = _acc + (_from == null ? 0 : math.max(0, now() - _from!));
    return math.min(e, math.min(goal, hold) * 60000);
  }

  /// At a stop of a long session: counted so far, «كمّل» goes on.
  bool get waiting => active && !running && hold < goal && _acc >= hold * 60000;

  /// The next part of a long session ([ago]: «كمّل» was pressed on the
  /// notification that long ago).
  void more({int ago = 0}) {
    if (!waiting || !OneTimer.ok(_kind)) return;
    hold += blockMax;
    _look?.cancel();
    _from = now() - ago;
    _run();
    _alarm();
    _save();
    notifyListeners();
  }

  void _alarm() {
    if (!running || hold >= goal) {
      unawaited(BlockAlarm.clear(_kind));
      return;
    }
    unawaited(
      BlockAlarm.set(
        _kind,
        hold * 60000 - elapsedMs,
        title: 'بوصلة الدراسة',
        mins: hold,
      ),
    );
  }

  Future<void> takeMore() async {
    if (!waiting) return;
    final ago = await BlockAlarm.take(_kind);
    if (ago != null && waiting) more(ago: ago);
  }

  int get leftMs => math.max(0, goal * 60000 - elapsedMs);
  double get progress => goal == 0 ? 0 : elapsedMs / (goal * 60000);
  int get total => goal ~/ compassBlock;

  int? get nextMs {
    final next = (harvested + 1) * compassBlock * 60000;
    if (next > goal * 60000) return null;
    return math.max(0, next - elapsedMs);
  }

  /// Reads a saved session (once), and gives what came due while away.
  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    try {
      final s = (await SharedPreferences.getInstance()).getString(prefsKey);
      if (s == null) return;
      final m = jsonDecode(s);
      if (m is! Map || goal > 0) return;
      goal = (m['goal'] as num?)?.toInt() ?? 0;
      _acc = (m['acc'] as num?)?.toInt() ?? 0;
      _from = (m['from'] as num?)?.toInt();
      harvested = (m['got'] as num?)?.toInt() ?? 0;
      _loggedMin = (m['log'] as num?)?.toInt() ?? 0;
      finished = m['fin'] == true;
      final hd = m['hold'];
      // a session saved before the stops came keeps going to its goal
      hold = hd is num && hd > 0 ? hd.toInt() : math.max(goal, blockMax);
      if (goal <= 0) {
        goal = 0;
        return;
      }
      if (_from != null) _run();
      check();
      if (waiting) {
        _look?.cancel();
        _look = Timer.periodic(const Duration(seconds: 5), (_) => takeMore());
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (goal == 0) {
        await p.remove(prefsKey);
        return;
      }
      await p.setString(
        prefsKey,
        jsonEncode({
          'goal': goal,
          'acc': _acc,
          'from': _from,
          'got': harvested,
          'log': _loggedMin,
          'fin': finished,
          'hold': hold,
        }),
      );
    } catch (_) {}
  }

  void start(int minutes) {
    if (!OneTimer.ok(_kind)) return;
    goal = minutes;
    hold = blockMax;
    unawaited(BlockAlarm.drop(_kind));
    _acc = 0;
    harvested = 0;
    _loggedMin = 0;
    finished = false;
    _from = now();
    _run();
    _alarm();
    _save();
    notifyListeners();
  }

  void pause() {
    if (_from == null) return;
    _acc += math.max(0, now() - _from!);
    _from = null;
    _tick?.cancel();
    _alarm();
    check();
    _save();
    notifyListeners();
  }

  void resume() {
    if (waiting) return more();
    if (!active || _from != null || !OneTimer.ok(_kind)) return;
    _from = now();
    _run();
    _alarm();
    _save();
    notifyListeners();
  }

  /// Ends the session: the points earned and the minutes studied stay.
  Future<void> stop() async {
    if (_from != null) {
      _acc += math.max(0, now() - _from!);
      _from = null;
    }
    _tick?.cancel();
    _look?.cancel();
    unawaited(BlockAlarm.clear(_kind));
    unawaited(BlockAlarm.drop(_kind));
    await _settle(end: true);
    goal = 0;
    finished = false;
    _save();
    notifyListeners();
  }

  void clear() {
    goal = 0;
    finished = false;
    _save();
    notifyListeners();
  }

  void _run() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => check());
  }

  @visibleForTesting
  void check() {
    if (goal == 0 || finished) return;
    if (running && hold < goal && elapsedMs >= hold * 60000) {
      // a stop of a long session: it waits there
      _acc = hold * 60000;
      _from = null;
      _tick?.cancel();
      unawaited(BlockAlarm.clear(_kind));
      _look?.cancel();
      _look = Timer.periodic(const Duration(seconds: 5), (_) => takeMore());
      _settle();
      _save();
      notifyListeners();
      return;
    }
    final due = elapsedMs ~/ (compassBlock * 60000);
    if (due > harvested || elapsedMs >= goal * 60000) {
      if (elapsedMs >= goal * 60000) {
        _acc = goal * 60000;
        _from = null;
        _tick?.cancel();
        finished = true;
      }
      _settle(end: finished);
      _save();
    }
    notifyListeners();
  }

  Future<void> _settle({bool end = false}) async {
    final due = math.min(total, elapsedMs ~/ (compassBlock * 60000));
    final pts = due - harvested;
    harvested = math.max(harvested, due);
    if (pts > 0) onPoint?.call(harvested);
    final mins = end ? elapsedMs ~/ 60000 : due * compassBlock;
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
    _look?.cancel();
    hold = blockMax;
    goal = 0;
    _acc = 0;
    _from = null;
    harvested = 0;
    _loggedMin = 0;
    finished = false;
    _restored = false;
    onPoint = null;
    sink = _sendToAccount;
    now = () => DateTime.now().millisecondsSinceEpoch;
  }
}

/// The Qibla's bearing (degrees from north, clockwise) from a place.
double qiblaFrom(double lat, double lon) {
  const kLat = 21.4225, kLon = 39.8262;
  double r(double d) => d * math.pi / 180;
  final y = math.sin(r(kLon - lon));
  final x =
      math.cos(r(lat)) * math.tan(r(kLat)) -
      math.sin(r(lat)) * math.cos(r(kLon - lon));
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

String _mmss(int ms) {
  final s = (ms / 1000).ceil();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

// ============================ the page ============================

class CompassPage extends StatefulWidget {
  const CompassPage({super.key});
  @override
  State<CompassPage> createState() => _CompassPageState();
}

class _CompassPageState extends State<CompassPage>
    with KeepScreenOn<CompassPage> {
  final h = CompassClock.instance;
  int pick = 60;
  final _link = G3dLink();
  final _sheetKey = GlobalKey();
  Widget? _scene;
  bool _live = false;
  double _inset = -1, _qibla = 200;
  int _lastSec = -1;

  @override
  void initState() {
    super.initState();
    _scene = g3dView(
      // ?v=: a new version of the app loads the new 3D code, not a cached one
      src: '${kIsWeb ? '' : appSiteUrl}compass3d.html?v=$appVersion',
      link: _link,
      onMsg: _sceneMsg,
    );
    h.onPoint = (_) => _say({'t': 'point'});
    h.addListener(_changed);
    h.restore();
    _loadQibla();
  }

  @override
  void dispose() {
    h.removeListener(_changed);
    h.onPoint = null;
    super.dispose();
  }

  Future<void> _loadQibla() async {
    try {
      final a = Auth.instance;
      var gov = 'بغداد';
      if (a.signedIn) {
        final g = await a.getAs('users/${a.uid}/governorate');
        if (g is String && g.isNotEmpty) gov = g;
      }
      final geo = await loadIraqGeo();
      final c = (geo.g[gov] ?? geo.g['بغداد'])?.c;
      if (c == null) return;
      _qibla = qiblaFrom(
        (geo.b[2] + c[1] / 100).toDouble(),
        (geo.b[0] + c[0] / 100).toDouble(),
      );
      _say({'t': 'qibla', 'deg': _qibla});
    } catch (_) {}
  }

  bool _wasDone = false;
  void _changed() {
    if (!mounted) return;
    final sec = h.elapsedMs ~/ 1000;
    if (sec != _lastSec || !h.active) {
      _lastSec = sec;
      _sayTime();
    }
    if (h.finished && !_wasDone) _say({'t': 'done'});
    _wasDone = h.finished;
    setState(() {});
  }

  void _sceneMsg(Map m) {
    if (!mounted) return;
    if (m['t'] == 'ok') {
      setState(() => _live = true);
      _inset = -1;
      _sayTime();
      _say({'t': 'qibla', 'deg': _qibla});
    } else if (m['t'] == 'fail') {
      setState(() {
        _live = false;
        _scene = null;
      });
    } else if (m['t'] == 'goal' && h.goal == 0) {
      final g = (m['min'] as num?)?.toInt() ?? pick;
      if (compassGoals.contains(g)) setState(() => pick = g);
    }
  }

  void _say(Map<String, Object> m) {
    if (_live) _link.send(m);
  }

  void _sayTime() {
    _say({'t': 'setup', 'on': h.goal == 0});
    _say({
      't': 'time',
      'ms': h.goal == 0 ? 0 : h.elapsedMs,
      'goal': h.goal == 0 ? pick : h.goal,
      'got': h.harvested,
    });
  }

  void _measure(Duration _) {
    if (!_live || !mounted) return;
    final b = _sheetKey.currentContext?.findRenderObject();
    if (b is! RenderBox || !b.hasSize) return;
    final hh = b.size.height;
    if ((hh - _inset).abs() < 1) return;
    _inset = hh;
    _say({'t': 'inset', 'px': hh});
  }

  void _setPick(int m) {
    setState(() => pick = m);
    _sayTime();
  }

  Future<void> _stop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنهي الجلسة؟'),
        content: Text(
          h.harvested > 0
              ? 'نجومك اللي ضوّت (${h.harvested}) ونقاطها تبقى إلك.'
              : 'باقي ${_mmss(h.nextMs ?? 0)} على أول نجمة.',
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: h,
    builder: (_, _) => FloatShell(
      armed: h.goal != 0 && !h.finished,
      face: () => FloatFace(
        icon: '🧭',
        title: 'بوصلة الدراسة',
        clock: _mmss(h.leftMs),
        running: h.running,
        color: const Color(0xFFC9A45C),
        sub: h.running ? 'باقي من ${h.goal} دقيقة' : 'متوقفة',
      ),
      child: Builder(builder: _page),
    ),
  );

  Widget _page(BuildContext context) {
    if (_live) WidgetsBinding.instance.addPostFrameCallback(_measure);
    return Scaffold(
      backgroundColor: const Color(0xFF120A05),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'بوصلة الدراسة',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
          ),
        ),
      ),
      body: Stack(
        children: [
          if (_scene != null) Positioned.fill(child: _scene!),
          if (!_live)
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -.35),
                    radius: 1.1,
                    colors: [Color(0xFF6B4A26), Color(0xFF120A05)],
                  ),
                ),
                child: LayoutBuilder(
                  builder: (c, k) => Align(
                    alignment: const Alignment(0, -.55),
                    child: SizedBox.square(
                      dimension: math.min(k.maxWidth * .78, 320),
                      child: CustomPaint(
                        painter: _FlatCompass(
                          h.goal == 0 ? 0 : h.progress,
                          h.goal == 0 ? pick : h.goal,
                          h.harvested,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 120,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x88000000), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              // a short split screen: the sheet scrolls under the title
              constraints: BoxConstraints(
                maxWidth: 600,
                maxHeight: math.max(
                  160,
                  MediaQuery.sizeOf(context).height -
                      MediaQuery.paddingOf(context).top -
                      kToolbarHeight,
                ),
              ),
              child: Container(
                key: _sheetKey,
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  14 + MediaQuery.paddingOf(context).bottom,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFFFFFBF2),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  boxShadow: [BoxShadow(blurRadius: 20, color: Colors.black38)],
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: h.goal == 0
                        ? _setup()
                        : h.finished
                        ? _done()
                        : _session(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stars(int n, int got) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < n; i++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Icon(
            i < got ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 26,
            color: i < got ? const Color(0xFFE5A823) : const Color(0xFFB9AA8C),
          ),
        ),
    ],
  );

  List<Widget> _setup() => [
    const Text(
      'شكد تريد تدرس؟',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: _ink),
    ),
    const SizedBox(height: 2),
    Text(
      _live
          ? 'دوّر الحلقة النحاسية بإصبعك، أو اختار من هنا'
          : 'اختار الوقت، كل $compassBlock دقيقة نجمة ونقطة',
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final m in compassGoals)
          ChoiceChip(
            label: Text('$m د'),
            selected: pick == m,
            showCheckmark: false,
            selectedColor: _ink,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: pick == m ? _brass : AppColors.text,
              fontWeight: FontWeight.w800,
            ),
            side: BorderSide(color: pick == m ? _ink : AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            onSelected: (_) => _setPick(m),
          ),
      ],
    ),
    const SizedBox(height: 10),
    _stars(pick ~/ compassBlock, 0),
    Text(
      '${pick ~/ compassBlock} ${pick ~/ compassBlock == 1 ? 'نجمة = نقطة' : 'نجوم = ${pick ~/ compassBlock} نقاط'}',
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: _brass,
        padding: const EdgeInsets.symmetric(vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: () => h.start(pick),
      icon: const AkIcon(Icons.explore_rounded),
      label: Text(
        'ابدأ $pick دقيقة',
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
      ),
    ),
    const SizedBox(height: 8),
    Text(
      Auth.instance.signedIn
          ? 'تكدر تطلع من التطبيق، البوصلة تبقى تحسب'
          : 'سجّل دخولك حتى تنضاف النقاط لحسابك',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 12,
        color: Auth.instance.signedIn ? AppColors.muted : AppColors.copper,
      ),
    ),
  ];

  List<Widget> _session() {
    final next = h.nextMs;
    return [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _mmss(h.leftMs),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      color: _ink,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  h.running
                      ? 'باقي من ${h.goal} دقيقة'
                      : (h.waiting
                            ? 'وصلت ${h.hold} دقيقة 🎉 خذ استراحة وكمّل من تريد'
                            : 'متوقفة، خذ راحتك'),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF6E7C4),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  '${h.harvested}/${h.total}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: _ink,
                  ),
                ),
                const Text(
                  'نقاط',
                  style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _stars(h.total, h.harvested),
      const SizedBox(height: 4),
      Text(
        next == null
            ? 'ما بقت نجوم بهالجلسة، كمّل للآخر'
            : 'النجمة الجاية بعد ${_mmss(next)}',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: h.running ? _ink : _brass,
                foregroundColor: h.running ? _brass : _ink,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              onPressed: h.running ? h.pause : h.resume,
              icon: AkIcon(
                h.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(
                h.running
                    ? 'وقّف شوية'
                    : h.waiting
                    ? 'كمّل الجلسة'
                    : 'كمّل',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.red,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: _stop,
            icon: const AkIcon(Icons.stop_rounded),
            label: const Text('إنهاء'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _done() => [
    const Text(
      '🧭',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 30),
    ),
    Text(
      'وصلت! كمّلت ${h.goal} دقيقة',
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: 17,
        color: _ink,
      ),
    ),
    const SizedBox(height: 6),
    _stars(h.total, h.harvested),
    Text(
      'ضوّت ${h.harvested} ${h.harvested == 1 ? 'نجمة' : 'نجوم'} = ${h.harvested} ${h.harvested == 1 ? 'نقطة' : 'نقاط'}',
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.muted),
    ),
    const SizedBox(height: 12),
    FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: _brass,
        padding: const EdgeInsets.symmetric(vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      onPressed: h.clear,
      icon: const AkIcon(Icons.replay_rounded),
      label: const Text(
        'رحلة جديدة',
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
    ),
  ];
}

/// Where there is no 3D: a flat drawing of the compass.
class _FlatCompass extends CustomPainter {
  final double p;
  final int goal, got;
  const _FlatCompass(this.p, this.goal, this.got);

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2;
    c.drawCircle(o, r, Paint()..color = const Color(0xFFB8914F));
    c.drawCircle(o, r * .8, Paint()..color = const Color(0xFF16284A));
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .05
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFB347);
    if (p > 0) {
      c.drawArc(
        Rect.fromCircle(center: o, radius: r * .74),
        -math.pi / 2,
        p * 2 * math.pi,
        false,
        arc,
      );
    }
    for (var k = 1; k <= 6; k++) {
      final a = k / 6 * 2 * math.pi - math.pi / 2;
      final q = o + Offset(math.cos(a), math.sin(a)) * r * .9;
      c.drawCircle(
        q,
        r * .045,
        Paint()
          ..color = k <= got
              ? const Color(0xFFFFD36A)
              : k <= goal ~/ compassBlock
              ? const Color(0xFF7A5A2C)
              : const Color(0xFF9C7A42),
      );
    }
    final n = Path()
      ..moveTo(o.dx, o.dy - r * .62)
      ..lineTo(o.dx + r * .06, o.dy)
      ..lineTo(o.dx - r * .06, o.dy)
      ..close();
    c.drawPath(n, Paint()..color = const Color(0xFFD0261C));
    final sN = Path()
      ..moveTo(o.dx, o.dy + r * .55)
      ..lineTo(o.dx + r * .06, o.dy)
      ..lineTo(o.dx - r * .06, o.dy)
      ..close();
    c.drawPath(sN, Paint()..color = const Color(0xFFA9B6C8));
    c.drawCircle(o, r * .05, Paint()..color = const Color(0xFFD4AE6A));
  }

  @override
  bool shouldRepaint(_FlatCompass o) =>
      o.p != p || o.goal != goal || o.got != got;
}
