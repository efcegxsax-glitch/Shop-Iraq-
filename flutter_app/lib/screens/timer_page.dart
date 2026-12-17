import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';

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

class _TimerPageState extends State<TimerPage> with McHold<TimerPage> {
  @override
  String get mcHold => 'timer';

  static const _key = 'isp:tm:flutter:v1';

  // settings
  String mode = 'focus'; // focus | cd | sw
  String preset = 'pomo';
  int f = 25, s = 5, l = 15, r = 4;
  bool auto = true, sound = true, vib = true;
  int cdSeconds = 600;
  String theme = 'nt';

  // runs: focus / cd / sw
  final Map<String, Map<String, dynamic>> runs = {};

  // today's stats + totals
  String statsDay = '';
  int todayN = 0, todayM = 0, totalN = 0, totalM = 0;

  Timer? _tick;
  bool _ready = false;

  int get _now => DateTime.now().millisecondsSinceEpoch;
  String get _today => dateKey(DateTime.now());

  Map<String, dynamic> _newRun(String m) {
    if (m == 'sw') return {'ph': 'sw', 'running': false, 'acc': 0, 't0': 0};
    if (m == 'cd') {
      return {
        'ph': 'cd',
        'running': false,
        'total': cdSeconds * 1000,
        'left': cdSeconds * 1000,
        'end': 0,
      };
    }
    return {
      'ph': 'f',
      'round': 1,
      'running': false,
      'total': f * 60000,
      'left': f * 60000,
      'end': 0,
    };
  }

  Map<String, dynamic> get _run => runs.putIfAbsent(mode, () => _newRun(mode));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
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
      runs['focus'] = _newRun('focus');
      await _save();
    }
    setState(() => _ready = true);
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_checkEnds()) _save();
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
      if (R['ph'] == 'sw') {
        R['acc'] = _remain(R);
      } else {
        R['left'] = max(0, (R['end'] as int) - _now);
      }
      R['running'] = false;
    } else {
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
    runs[mode] = _newRun(mode);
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
    runs['focus'] = _newRun('focus');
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
  Widget build(BuildContext context) {
    final colors = _themes
        .firstWhere((t) => t.$1 == theme, orElse: () => _themes.first)
        .$3;
    final R = _ready ? _run : null;
    final remain = R == null ? 0 : _remain(R);
    final total = R == null ? 1 : (R['total'] as int? ?? 1);
    final progress = R == null || R['ph'] == 'sw'
        ? null
        : 1 - remain / max(1, total);
    final running = R?['running'] == true;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text(
          'المؤقت',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'الخلفية',
            onPressed: _pickTheme,
            icon: const Icon(Icons.palette_outlined),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: _settings,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
        child: SafeArea(
          child: !_ready
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        _modes(),
                        const SizedBox(height: 14),
                        if (mode == 'focus') _presetRow(),
                        if (mode == 'cd') _cdRow(),
                        const SizedBox(height: 24),
                        Center(
                          child: SizedBox(
                            width: 260,
                            height: 260,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    value: progress ?? (running ? null : 0),
                                    strokeWidth: 10,
                                    color: AppColors.copper,
                                    backgroundColor: Colors.white24,
                                    strokeCap: StrokeCap.round,
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _phaseName[R!['ph']] ?? '',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      _fmt(remain, sw: R['ph'] == 'sw'),
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 56,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    if (mode == 'focus')
                                      Text(
                                        'الجولة ${arabicDigits(R['round'])} من ${arabicDigits(r)}',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _roundBtn(Icons.restart_alt, 'إعادة', _reset),
                            const SizedBox(width: 18),
                            SizedBox(
                              width: 84,
                              height: 84,
                              child: FilledButton(
                                onPressed: _toggle,
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.green,
                                  shape: const CircleBorder(),
                                ),
                                child: Icon(
                                  running ? Icons.pause : Icons.play_arrow,
                                  size: 44,
                                ),
                              ),
                            ),
                            const SizedBox(width: 18),
                            _roundBtn(
                              Icons.skip_next,
                              'تخطي',
                              mode == 'focus' ? _skip : null,
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        _stats(),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _roundBtn(IconData icon, String tip, VoidCallback? onTap) =>
      IconButton.filled(
        tooltip: tip,
        onPressed: onTap,
        iconSize: 28,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white24,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.white10,
          padding: const EdgeInsets.all(14),
        ),
        icon: Icon(icon),
      );

  Widget _modes() {
    Widget b(String id, String label) {
      final sel = mode == id;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            setState(() => mode = id);
            _save();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: sel ? AppColors.green : Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          b('focus', 'تركيز'),
          b('cd', 'عد تنازلي'),
          b('sw', 'ساعة توقيت'),
        ],
      ),
    );
  }

  Widget _presetRow() => SizedBox(
    height: 58,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: _presets.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final p = _presets[i];
        final sel = p.id == preset;
        return GestureDetector(
          onTap: () => _setPreset(p),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: sel ? AppColors.copper : Colors.white12,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  p.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  p.id == 'cus' ? '$f · $s · $l' : p.desc,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _cdRow() => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final m in [5, 10, 15, 20, 30, 45, 60, 90])
        ChoiceChip(
          label: Text('${arabicDigits(m)} د'),
          selected: cdSeconds == m * 60,
          onSelected: (_) {
            cdSeconds = m * 60;
            runs['cd'] = _newRun('cd');
            _save();
            setState(() {});
          },
          selectedColor: AppColors.copper,
          backgroundColor: Colors.white12,
          showCheckmark: false,
          side: BorderSide.none,
          labelStyle: const TextStyle(
            color: Colors.white,
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.w700,
          ),
        ),
    ],
  );

  Widget _stats() {
    Widget box(String v, String label) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              v,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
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
        box(arabicDigits(todayN), 'جولات اليوم'),
        box(mins(todayM), 'تركيز اليوم'),
        box(mins(totalM), 'المجموع'),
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
                  leading: const Icon(Icons.edit_outlined),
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
                icon: const Icon(Icons.add_circle_outline),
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
                    runs['focus'] = _newRun('focus');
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
