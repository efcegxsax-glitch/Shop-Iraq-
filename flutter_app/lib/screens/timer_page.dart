import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/subject_chip.dart';
import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/points.dart';
import '../data/one_timer.dart';
import '../data/study_block.dart' show blockMax;
import '../data/timer_count.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import '../widgets/float_clock.dart';

// The study timer, same rules as the website's js/timer.js:
// focus rounds with short and long breaks (pomodoro and the other known
// timers, or custom), a free countdown and a stopwatch. Everything stays on
// the phone; times are wall-clock based so they survive closing the app.

class _Preset {
  final String id, name, desc;
  final int f, s, l, r;
  const _Preset(this.id, this.name, this.desc, this.f, this.s, this.l, this.r);
}

const _presets = [
  _Preset('pomo', 'بومودورو', '25 تركيز · 5 راحة', 25, 5, 15, 4),
  _Preset('p50', '50 / 10', '50 تركيز · 10 راحة', 50, 10, 20, 3),
  _Preset('p52', '52 / 17', '52 تركيز · 17 راحة', 52, 17, 30, 3),
  _Preset('p90', 'دورة 90', '90 تركيز · 20 راحة', 90, 20, 30, 2),
  _Preset('p45', 'حصة 45 / 15', '45 تركيز · 15 راحة', 45, 15, 30, 3),
  _Preset('p30', '30 / 5', '30 تركيز · 5 راحة', 30, 5, 15, 4),
  _Preset('p15', 'سريع 15 / 3', '15 تركيز · 3 راحة', 15, 3, 10, 4),
  _Preset('cus', 'مخصص', 'اختار أنت', 25, 5, 15, 4),
];

const _phaseName = {
  'f': 'تركيز',
  's': 'راحة قصيرة',
  'l': 'راحة طويلة',
  'cd': 'عد تنازلي',
  'sw': 'ساعة توقيت',
};

/// Backgrounds (gradients), by the website's categories
const _themes = <(String, String, List<Color>)>[
  ('ap', 'أكادمي', [Color(0xFF2A7A50), AppColors.green, AppColors.greenDark]),
  (
    'nt',
    'ليلة نجوم',
    [Color(0xFF03050D), Color(0xFF142755), Color(0xFF26407A)],
  ),
  (
    'ct',
    'مدينة بالليل',
    [Color(0xFF080B1F), Color(0xFF241A4D), Color(0xFF7A3A72)],
  ),
  ('na', 'طبيعة', [Color(0xFF1C5B3A), Color(0xFF2F7D4F), Color(0xFF9CCB86)]),
  (
    'iq',
    'غروب بغداد',
    [Color(0xFF3B1F2B), Color(0xFFB4622D), Color(0xFFF2B33D)],
  ),
  ('sp', 'فضاء', [Color(0xFF000000), Color(0xFF1B0B3A), Color(0xFF4B1D6E)]),
  ('ca', 'هدوء', [Color(0xFF5B7C99), Color(0xFF9DB4C0), Color(0xFFE6D5C3)]),
];

class TimerPage extends StatefulWidget {
  /// Opens on a focus session of this many minutes (from "مزاجي اليوم"),
  /// unless a focus session is already running.
  final int? focusMinutes;
  const TimerPage({super.key, this.focusMinutes});

  @override
  State<TimerPage> createState() => _TimerPageState();
}

class _TimerPageState extends State<TimerPage>
    with KeepScreenOn<TimerPage>, McHold<TimerPage> {
  @override
  String get mcHold => 'timer';

  static const _key = 'isp:tm:flutter:v1';

  // settings
  String mode = 'focus'; // focus | cd | sw
  String preset = 'pomo';
  int f = 25, s = 5, l = 15, r = 4;
  bool auto = true, sound = true, vib = true;
  int cdSeconds = 600;
  String theme = 'ap';

  // runs: focus / cd / sw
  final Map<String, Map<String, dynamic>> runs = {};

  // today's stats + totals
  String statsDay = '';
  int todayN = 0, todayM = 0, totalN = 0, totalM = 0;

  Timer? _tick;
  bool _ready = false;

  int get _now => Points.instance.now();
  String get _today => dateKey(Points.instance.today());

  Map<String, dynamic> _newRun(String m) {
    // log: minutes of this round sent already, fin: the round is over
    const sent = {'log': 0, 'fin': false};
    if (m == 'sw') {
      return {'ph': 'sw', 'running': false, 'acc': 0, 't0': 0, ...sent};
    }
    if (m == 'cd') {
      return {
        'ph': 'cd',
        'running': false,
        'total': cdSeconds * 1000,
        'left': cdSeconds * 1000,
        'end': 0,
        ...sent,
      };
    }
    return {
      'ph': 'f',
      'round': 1,
      'running': false,
      'total': f * 60000,
      'left': f * 60000,
      'end': 0,
      ...sent,
    };
  }

  /// Sends the minutes studied in [R] and not sent yet (timer_count.dart):
  /// whole pieces as they come, the rest when it stops ([all]) or its round
  /// is over ([end]). True when something changed.
  bool _count(Map<String, dynamic>? R, {bool all = false, bool end = false}) {
    if (R == null || R['fin'] == true) return false;
    final had = R['log'], now = _now;
    final g = TimerCount.take(R, now, all: all || end);
    final over = end && (R['log'] as int) > 0;
    if (over) R['fin'] = true;
    if (g != null || over) {
      unawaited(
        TimerCount.send(
          g?.minutes ?? 0,
          g?.points ?? 0,
          over,
          TimerCount.until(R, now),
        ),
      );
    }
    return over || R['log'] != had;
  }

  /// A fresh run for [m]; what the old one counted stays counted.
  void _renew(String m) {
    _count(runs[m], end: true);
    runs[m] = _newRun(m);
  }

  Map<String, dynamic> get _run => runs.putIfAbsent(mode, () => _newRun(mode));

  @override
  void initState() {
    super.initState();
    TimerCount.open++;
    OneTimer.watch(this, 'timer', () => OneTimer.timerRuns(runs, _now), () {
      for (final R in runs.values) {
        _count(R, all: true);
      }
      OneTimer.pauseRuns(runs, _now);
      _save();
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    OneTimer.forget(this);
    TimerCount.open--;
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final o = jsonDecode(p.getString(_key) ?? 'null');
      if (o is Map) {
        mode = o['mode'] ?? mode;
        preset = o['preset'] ?? preset;
        final c = (o['cfg'] as Map?) ?? {};
        f = c['f'] ?? f;
        s = c['s'] ?? s;
        l = c['l'] ?? l;
        r = c['r'] ?? r;
        auto = c['auto'] ?? auto;
        sound = c['sound'] ?? sound;
        vib = c['vib'] ?? vib;
        cdSeconds = o['cd'] ?? cdSeconds;
        theme = o['theme'] ?? theme;
        (o['runs'] as Map?)?.forEach(
          (k, v) => runs['$k'] = Map<String, dynamic>.from(v),
        );
        final st = (o['stats'] as Map?) ?? {};
        statsDay = st['d'] ?? '';
        todayN = st['n'] ?? 0;
        todayM = st['m'] ?? 0;
        totalN = st['tn'] ?? 0;
        totalM = st['tm'] ?? 0;
      }
    } catch (_) {}
    if (statsDay != _today) {
      statsDay = _today;
      todayN = 0;
      todayM = 0;
    }
    // a phase that ended while the app was closed
    if (_checkEnds(late: true)) await _save();
    final fm = widget.focusMinutes;
    if (fm != null && runs['focus']?['running'] != true) {
      mode = 'focus';
      preset = 'cus';
      f = fm;
      _renew('focus');
      await _save();
    }
    setState(() => _ready = true);
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      var changed = _checkEnds();
      for (final R in runs.values) {
        if (_count(R)) changed = true;
      }
      if (changed) _save();
      if (mounted) setState(() {});
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode({
        'mode': mode,
        'preset': preset,
        'cfg': {
          'f': f,
          's': s,
          'l': l,
          'r': r,
          'auto': auto,
          'sound': sound,
          'vib': vib,
        },
        'cd': cdSeconds,
        'theme': theme,
        'runs': runs,
        'stats': {
          'd': statsDay,
          'n': todayN,
          'm': todayM,
          'tn': totalN,
          'tm': totalM,
        },
      }),
    );
  }

  bool _checkEnds({bool late = false}) {
    var changed = false;
    for (final m in ['focus', 'cd']) {
      final R = runs[m];
      if (R != null && R['running'] == true && (R['end'] as int) - _now <= 0) {
        _finish(
          R,
          m,
          manual: false,
          late: late || _now - (R['end'] as int) > 60000,
        );
        changed = true;
      }
    }
    return changed;
  }

  void _finish(
    Map<String, dynamic> R,
    String m, {
    required bool manual,
    bool late = false,
  }) {
    _count(R, end: true);
    if (m == 'cd') {
      R['running'] = false;
      R['left'] = 0;
      if (!late) _alert('انتهى الوقت');
      return;
    }
    var msg = '';
    if (R['ph'] == 'f') {
      if (!manual) {
        todayN++;
        todayM += f;
        totalN++;
        totalM += f;
      }
      final long = (R['round'] as int) >= r;
      R['ph'] = long ? 'l' : 's';
      msg = long ? 'خلصت جولة التركيز، خذ راحة طويلة' : 'أحسنت، خذ راحة قصيرة';
    } else {
      R['round'] = R['ph'] == 'l' ? 1 : (R['round'] as int) + 1;
      R['ph'] = 'f';
      msg = 'خلصت الراحة، يلا نكمل';
    }
    R['log'] = 0;
    R['fin'] = false;
    final total =
        (R['ph'] == 'f'
            ? f
            : R['ph'] == 's'
            ? s
            : l) *
        60000;
    R['total'] = total;
    R['left'] = total;
    final cont = manual ? R['running'] == true : (auto && !late);
    R['running'] = cont;
    R['end'] = cont ? _now + total : 0;
    if (!manual && !late) _alert(msg);
  }

  void _alertText(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  void _alert(String msg) {
    if (sound) SystemSound.play(SystemSoundType.alert);
    if (vib) HapticFeedback.heavyImpact();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  int _remain(Map R) {
    if (R['ph'] == 'sw') {
      return (R['acc'] as int) +
          (R['running'] == true ? _now - (R['t0'] as int) : 0);
    }
    return R['running'] == true
        ? max(0, (R['end'] as int) - _now)
        : R['left'] as int;
  }

  void _toggle() {
    final R = _run;
    if (R['running'] == true) {
      _count(R, all: true);
      if (R['ph'] == 'sw') {
        R['acc'] = _remain(R);
      } else {
        R['left'] = max(0, (R['end'] as int) - _now);
      }
      R['running'] = false;
    } else {
      if (!OneTimer.ok('timer')) return;
      // the page's own three clocks: one of them at a time too
      for (final e in runs.entries) {
        if (e.key != mode && OneTimer.timerRuns({'x': e.value}, _now)) {
          _alertText('عندك مؤقت ثاني شغّال بهاي الصفحة، وقفه أول');
          return;
        }
      }
      if (R['ph'] != 'sw' && (R['left'] as int) <= 0) R.addAll(_newRun(mode));
      R['running'] = true;
      if (R['ph'] == 'sw') {
        R['t0'] = _now;
      } else {
        R['end'] = _now + (R['left'] as int);
      }
    }
    _save();
    setState(() {});
  }

  void _reset() {
    _renew(mode);
    _save();
    setState(() {});
  }

  void _skip() {
    if (mode != 'focus') return;
    _finish(_run, 'focus', manual: true);
    _save();
    setState(() {});
  }

  void _setPreset(_Preset p) {
    preset = p.id;
    if (p.id != 'cus') {
      f = p.f;
      s = p.s;
      l = p.l;
      r = p.r;
    }
    _renew('focus');
    _save();
    setState(() {});
    if (p.id == 'cus') _editCustom();
  }

  String _fmt(int ms, {bool sw = false}) {
    final total = sw ? ms ~/ 1000 : (ms / 1000).ceil();
    final h = total ~/ 3600, m = (total % 3600) ~/ 60, sec = total % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  // ----- UI -----

  @override
  Widget build(BuildContext context) => FloatShell(
    armed: _run['running'] == true,
    face: () => FloatFace(
      icon: AkArt.timer,
      title: switch (mode) {
        'cd' => 'عد تنازلي',
        'sw' => 'ساعة إيقاف',
        _ => 'مؤقت التركيز',
      },
      clock: _fmt(_remain(_run), sw: _run['ph'] == 'sw'),
      color: const Color(0xFF7FB3FF),
    ),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final colors = _themes
        .firstWhere((t) => t.$1 == theme, orElse: () => _themes.first)
        .$3;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: !_ready
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      _hero(colors),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 34),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(child: SubjectChip()),
                            if (mode == 'focus') ...[
                              _head(Icons.timer_outlined, 'نوع المؤقت'),
                              _presetGrid(),
                              if (f > blockMax)
                                _note(
                                  'أول ${arabicDigits(blockMax)} دقيقة من كل جولة تنحسب لك بالأوائل.',
                                ),
                            ],
                            if (mode == 'cd') ...[
                              _head(Icons.hourglass_bottom_rounded, 'المدة'),
                              _cdRow(),
                            ],
                            if (mode == 'sw')
                              _note(
                                'ساعة التوقيت تحسب الوقت من تبدي لحد ما توقفها، تنفعك تعرف شكد قريت. أول ${arabicDigits(blockMax)} دقيقة منها تنحسب لك بالأوائل.',
                              ),
                            _head(Icons.insights_rounded, 'إحصائياتك'),
                            _stats(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  // ----- the top: modes, the ring and the buttons, on the chosen background -----
  Widget _hero(List<Color> colors) {
    final R = _run;
    final running = R['running'] == true;
    final remain = _remain(R);
    final top = MediaQuery.paddingOf(context).top;
    Widget glassBtn(IconData ic, String tip, VoidCallback on) => Material(
      color: Colors.white.withValues(alpha: .14),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tip,
        onPressed: on,
        icon: AkIcon(ic, color: Colors.white, size: 22),
      ),
    );
    Widget ring(double d) => IgnorePointer(
      child: Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: .07),
            width: 22,
          ),
        ),
      ),
    );
    return ClipPath(
      clipper: _Curve(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 58),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: colors,
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PositionedDirectional(top: -60, start: -70, child: ring(200)),
            PositionedDirectional(bottom: -40, end: -50, child: ring(160)),
            Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    const Text(
                      'المؤقت',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Row(
                      children: [
                        glassBtn(
                          Icons.arrow_forward_rounded,
                          'رجوع',
                          () => Navigator.of(context).maybePop(),
                        ),
                        const Spacer(),
                        glassBtn(Icons.palette_outlined, 'الخلفية', _pickTheme),
                        const SizedBox(width: 6),
                        glassBtn(
                          Icons.settings_outlined,
                          'الإعدادات',
                          _settings,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _modes(),
                const SizedBox(height: 22),
                SizedBox(
                  width: 250,
                  height: 250,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: _TimeRing(
                          progress: () {
                            final x = _run;
                            if (x['ph'] == 'sw') return null;
                            final total = x['total'] as int? ?? 1;
                            return 1 - _remain(x) / max(1, total);
                          },
                          running: running,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _phaseName[R['ph']] ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            child: Text(
                              _fmt(remain, sw: R['ph'] == 'sw'),
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 56,
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          if (mode == 'focus') ...[
                            const SizedBox(height: 8),
                            _roundDots(R['round'] as int? ?? 1),
                            const SizedBox(height: 4),
                            Text(
                              'الجولة ${arabicDigits(R['round'])} من ${arabicDigits(r)}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .75),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _roundBtn(Icons.restart_alt_rounded, 'إعادة', _reset),
                    const SizedBox(width: 22),
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .25),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: 82,
                        height: 82,
                        child: FilledButton(
                          onPressed: _toggle,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: colors[colors.length > 2 ? 1 : 0],
                            shape: const CircleBorder(),
                            padding: EdgeInsets.zero,
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (c, a) =>
                                ScaleTransition(scale: a, child: c),
                            child: AkIcon(
                              running
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              key: ValueKey(running),
                              size: 44,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 22),
                    _roundBtn(
                      Icons.skip_next_rounded,
                      'تخطي',
                      mode == 'focus' ? _skip : null,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundDots(int round) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= r; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == round ? 18 : 7,
          height: 7,
          decoration: BoxDecoration(
            color: i <= round
                ? const Color(0xFFE9C987)
                : Colors.white.withValues(alpha: .3),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
    ],
  );

  Widget _roundBtn(IconData icon, String tip, VoidCallback? onTap) =>
      IconButton.filled(
        tooltip: tip,
        onPressed: onTap,
        iconSize: 26,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white.withValues(alpha: .16),
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.white.withValues(alpha: .06),
          disabledForegroundColor: Colors.white38,
          padding: const EdgeInsets.all(14),
        ),
        icon: AkIcon(icon),
      );

  Widget _modes() {
    Widget b(String id, String label, IconData ic) {
      final sel = mode == id;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => mode = id);
            _save();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: sel ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AkIcon(
                    ic,
                    size: 16,
                    color: sel ? AppColors.green : Colors.white70,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(
                      color: sel ? AppColors.green : Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Row(
        children: [
          b('focus', 'تركيز', Icons.center_focus_strong_rounded),
          b('cd', 'عد تنازلي', Icons.hourglass_bottom_rounded),
          b('sw', 'ساعة توقيت', Icons.timer_outlined),
        ],
      ),
    );
  }

  Widget _head(IconData ic, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AkIcon(ic, color: AppColors.green, size: 18),
        ),
        const SizedBox(width: 8),
        Text(
          t,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
        ),
      ],
    ),
  );

  // ----- the timer kinds, two by two -----
  Widget _presetGrid() => LayoutBuilder(
    builder: (context, c) {
      final w = (c.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final p in _presets) SizedBox(width: w, child: _presetCard(p)),
        ],
      );
    },
  );

  Widget _presetCard(_Preset p) {
    final sel = p.id == preset;
    return Material(
      color: sel ? AppColors.green : AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.selectionClick();
          _setPreset(p);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: sel ? AppColors.green : const Color(0x0F2A2622),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: sel
                      ? Colors.white.withValues(alpha: .16)
                      : AppColors.copperLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AkIcon(
                  p.id == 'cus' ? Icons.tune_rounded : Icons.timer_outlined,
                  size: 19,
                  color: sel ? Colors.white : AppColors.copper,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FullText(
                      p.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: sel ? Colors.white : AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FullText(
                      p.id == 'cus' ? '$f · $s · $l' : p.desc,
                      style: TextStyle(
                        fontSize: 11,
                        color: sel ? Colors.white70 : AppColors.muted,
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

  Widget _cdRow() => LayoutBuilder(
    builder: (context, c) {
      final w = (c.maxWidth - 30) / 4;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final m in [5, 10, 15, 20, 30, 45, 60, 90])
            SizedBox(
              width: w,
              child: Builder(
                builder: (_) {
                  final sel = cdSeconds == m * 60;
                  return Material(
                    color: sel ? AppColors.green : AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        cdSeconds = m * 60;
                        _renew('cd');
                        _save();
                        setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: sel
                                ? AppColors.green
                                : const Color(0x0F2A2622),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              arabicDigits(m),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: sel ? Colors.white : AppColors.text,
                              ),
                            ),
                            Text(
                              'دقيقة',
                              style: TextStyle(
                                fontSize: 11,
                                color: sel ? Colors.white70 : AppColors.muted,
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
        ],
      );
    },
  );

  Widget _note(String text) => Container(
    margin: const EdgeInsets.only(top: 20),
    padding: const EdgeInsets.all(14),
    decoration: cardDecoration(radius: 20),
    child: Row(
      children: [
        const Icon(Icons.info_outline_rounded, color: AppColors.copper),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, height: 1.6)),
        ),
      ],
    ),
  );

  Widget _stats() {
    Widget box(IconData ic, Color c, String v, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: cardDecoration(radius: 20),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: AkIcon(ic, color: c, size: 19),
            ),
            const SizedBox(height: 8),
            FullText(
              v,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 2),
            FullText(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
    String mins(int m) => m >= 60
        ? '${arabicDigits(m ~/ 60)} س ${arabicDigits(m % 60)} د'
        : '${arabicDigits(m)} د';
    return Row(
      children: [
        box(
          Icons.local_fire_department_rounded,
          AppColors.copper,
          arabicDigits(todayN),
          'جولات اليوم',
        ),
        const SizedBox(width: 10),
        box(Icons.bolt_rounded, AppColors.green, mins(todayM), 'تركيز اليوم'),
        const SizedBox(width: 10),
        box(
          Icons.emoji_events_rounded,
          const Color(0xFFB45309),
          mins(totalM),
          'المجموع',
        ),
      ],
    );
  }

  void _pickTheme() => showModalBottomSheet(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (final t in _themes)
              GestureDetector(
                onTap: () {
                  setState(() => theme = t.$1);
                  _save();
                  Navigator.pop(c);
                },
                child: Container(
                  alignment: Alignment.bottomCenter,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: t.$3,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: theme == t.$1
                        ? Border.all(color: AppColors.copper, width: 3)
                        : null,
                  ),
                  child: Text(
                    t.$2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  void _settings() =>
      showModalBottomSheet(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  value: auto,
                  activeThumbColor: AppColors.green,
                  title: const Text('ابدأ المرحلة الجاية تلقائي'),
                  subtitle: const Text('من تخلص الجولة تبدأ الراحة لحالها'),
                  onChanged: (v) => set(() => auto = v),
                ),
                SwitchListTile(
                  value: sound,
                  activeThumbColor: AppColors.green,
                  title: const Text('صوت التنبيه'),
                  onChanged: (v) => set(() => sound = v),
                ),
                SwitchListTile(
                  value: vib,
                  activeThumbColor: AppColors.green,
                  title: const Text('اهتزاز'),
                  onChanged: (v) => set(() => vib = v),
                ),
                ListTile(
                  leading: const AkIcon(Icons.edit_outlined),
                  title: const Text('أوقات المخصص'),
                  subtitle: Text('تركيز $f · راحة $s · طويلة $l · كل $r جولات'),
                  onTap: () {
                    Navigator.pop(c);
                    _editCustom();
                  },
                ),
              ],
            ),
          ),
        ),
      ).then((_) {
        _save();
        setState(() {});
      });

  void _editCustom() {
    var cf = f, cs = s, cl = l, cr = r;
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          Widget row(
            String label,
            int v,
            int lo,
            int hi,
            void Function(int) on,
          ) => Row(
            children: [
              Expanded(child: Text(label)),
              IconButton(
                onPressed: v > lo ? () => set(() => on(v - 1)) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              SizedBox(
                width: 36,
                child: Text(
                  arabicDigits(v),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                onPressed: v < hi ? () => set(() => on(v + 1)) : null,
                icon: const AkIcon(Icons.add_circle_outline),
              ),
            ],
          );
          return AlertDialog(
            title: const Text('مؤقت مخصص'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                row('التركيز (دقيقة)', cf, 1, 180, (v) => cf = v),
                row('راحة قصيرة', cs, 1, 60, (v) => cs = v),
                row('راحة طويلة', cl, 1, 90, (v) => cl = v),
                row('جولات قبل الطويلة', cr, 1, 10, (v) => cr = v),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
                onPressed: () {
                  setState(() {
                    preset = 'cus';
                    f = cf;
                    s = cs;
                    l = cl;
                    r = cr;
                    _renew('focus');
                  });
                  _save();
                  Navigator.pop(c);
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Curve extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 34)
    ..quadraticBezierTo(s.width / 2, s.height + 8, s.width, s.height - 34)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(_Curve oldClipper) => false;
}

/// The ring round the time. It reads the progress every frame while the
/// timer runs, so it moves smoothly (the page itself only updates a few
/// times a second); [progress] null = the stopwatch, a light that circles.
class _TimeRing extends StatefulWidget {
  final double? Function() progress;
  final bool running;
  const _TimeRing({required this.progress, required this.running});

  @override
  State<_TimeRing> createState() => _TimeRingState();
}

class _TimeRingState extends State<_TimeRing>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void initState() {
    super.initState();
    if (widget.running) _c.repeat();
  }

  @override
  void didUpdateWidget(_TimeRing old) {
    super.didUpdateWidget(old);
    if (widget.running && !_c.isAnimating) _c.repeat();
    if (!widget.running && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _RingPainter(widget.progress, _c)),
  );
}

class _RingPainter extends CustomPainter {
  final double? Function() progress;
  final Animation<double> spin;
  _RingPainter(this.progress, this.spin) : super(repaint: spin);

  @override
  void paint(Canvas canvas, Size s) {
    const w = 12.0;
    final c = s.center(Offset.zero), r = s.width / 2 - w;
    final rect = Rect.fromCircle(center: c, radius: r);
    // the soft disc and the track
    canvas.drawCircle(
      c,
      r - w,
      Paint()..color = Colors.white.withValues(alpha: .06),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = Colors.white.withValues(alpha: .14),
    );
    // little marks round the dial
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: .22)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i += 5) {
      final a = i / 60 * 2 * pi - pi / 2;
      final o = Offset(cos(a), sin(a));
      canvas.drawLine(c + o * (r - w - 6), c + o * (r - w - 12), tick);
    }
    final p = progress();
    final double start, sweep;
    if (p == null) {
      start = spin.value * 2 * pi - pi / 2;
      sweep = pi / 2;
    } else {
      start = -pi / 2;
      sweep = 2 * pi * p.clamp(0.0, 1.0);
    }
    if (sweep <= 0.001) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * pi,
        colors: const [Color(0xFFE9C987), AppColors.copper, Color(0xFFE9C987)],
        transform: GradientRotation(start),
      ).createShader(rect);
    canvas.drawArc(rect, start, sweep, false, arc);
    // the bright head of the arc
    final e = start + sweep;
    final head = c + Offset(cos(e), sin(e)) * r;
    canvas.drawCircle(head, w * .95, Paint()..color = const Color(0x40FFF1D6));
    canvas.drawCircle(head, w * .42, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingPainter old) => true;
}
