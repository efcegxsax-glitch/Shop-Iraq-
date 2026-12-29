import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/window_clock.dart';
import '../widgets/common.dart' show appOnScreen;
import '../widgets/float_clock.dart';
import '../widgets/my_room_sound/room_sound.dart';
import '../widgets/storm_window.dart';
import '../data/study_block.dart';
import '../widgets/block_bits.dart';
import '../widgets/gold_seal.dart';

const _cream = Color(0xFFFFF8E8),
    _amber = Color(0xFFFFCC83),
    _ink = Color(0xFF261B13);
const _panel = Color(0xFF201D1A);

class StormWindowPage extends StatefulWidget {
  const StormWindowPage({super.key, this.clock, this.silent = false});
  final WindowClock? clock;
  final bool silent;
  @override
  State<StormWindowPage> createState() => _StormWindowPageState();
}

class _StormWindowPageState extends State<StormWindowPage>
    with KeepScreenOn<StormWindowPage>, WidgetsBindingObserver {
  late WindowClock clock;
  Squall _kind = Squall.thunder;
  bool _sound = false, _moving = true, _visible = true, _clean = false;
  double _power = .68, _volume = .52;
  SharedPreferences? _prefs;
  Timer? _strikeTimer, _echo;
  int _strike = 0;
  final _random = math.Random();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    clock = widget.clock ?? WindowClock.current;
    if (widget.clock == null) Auth.instance.addListener(_account);
    unawaited(clock.load());
    unawaited(_restore());
  }

  void _account() {
    if (!mounted || clock.owner == Auth.instance.uid) return;
    setState(() => clock = WindowClock.current);
    unawaited(clock.load());
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!mounted) return;
      _prefs = p;
      final v = p.getStringList('storm.window.weather');
      if (v != null && v.length == 5) {
        _kind = Squall.values.byName(v[0]);
        _power = double.parse(v[1]).clamp(.1, 1.0);
        _volume = double.parse(v[2]).clamp(0.0, 1.0);
        _moving = v[3] == 'true';
        _sound = v[4] == 'true';
      }
    } catch (_) {}
    if (!mounted) return;
    _apply(save: false);
  }

  void _apply({bool save = true}) {
    if (save) {
      unawaited(
        _prefs?.setStringList('storm.window.weather', [
          _kind.name,
          '$_power',
          '$_volume',
          '$_moving',
          '$_sound',
        ]),
      );
    }
    if (!_visible || _kind != Squall.thunder) {
      _strikeTimer?.cancel();
      _strikeTimer = null;
      _echo?.cancel();
    } else {
      _strikeTimer ??= Timer(const Duration(milliseconds: 1650), _lightning);
    }
    if (!_sound) _echo?.cancel();
    if (!widget.silent) {
      if (_sound && _visible) {
        unawaited(
          roomSoundPlay(
            _kind.audio,
            volume: _volume * (.65 + .35 * _power),
            thunder: _volume,
          ),
        );
      } else {
        unawaited(roomSoundStop());
      }
    }
    setState(() {});
  }

  void _lightning() {
    if (!mounted || !_visible || _kind != Squall.thunder) return;
    final near = (_power + .3 * (_random.nextDouble() - .5)).clamp(0.0, 1.0);
    setState(() => _strike++);
    if (!widget.silent && _sound && _volume > 0) {
      _echo = Timer(
        Duration(milliseconds: (520 + 1900 * (1 - near)).round()),
        () {
          if (mounted && _sound && _visible && _kind == Squall.thunder) {
            unawaited(roomThunder(near));
          }
        },
      );
    }
    _strikeTimer = Timer(
      Duration(seconds: 10 + ((1 - _power) * 20).round() + _random.nextInt(9)),
      _lightning,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final on = appOnScreen(state);
    if (_visible == on) return;
    _visible = on;
    clock.tick(checkpoint: true);
    _apply(save: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.clock == null) Auth.instance.removeListener(_account);
    _strikeTimer?.cancel();
    _echo?.cancel();
    if (!widget.silent) unawaited(roomSoundStop());
    super.dispose();
  }

  Widget _icon(IconData icon, String name, VoidCallback action) => IconButton(
    tooltip: name,
    onPressed: action,
    icon: AkIcon(icon, size: 22),
    style: IconButton.styleFrom(
      foregroundColor: _cream,
      backgroundColor: const Color(0x62090807),
      minimumSize: const Size(44, 44),
    ),
  );

  Future<void> _sheet(Widget content) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: DefaultTextStyle(
            style: const TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w700,
              color: _cream,
              fontSize: 16,
            ),
            child: content,
          ),
        ),
      ),
    ),
  );

  Widget _title(String title) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
      ),
      _icon(Icons.close_rounded, 'إغلاق', () => Navigator.pop(context)),
    ],
  );

  void _mix() {
    _sheet(
      StatefulBuilder(
        builder: (context, refresh) {
          void change(VoidCallback edit) {
            edit();
            _apply();
            refresh(() {});
          }

          Widget level(
            String label,
            double value,
            ValueChanged<double> edit,
            double min,
          ) => Column(
            children: [
              Row(
                children: [
                  Expanded(child: Text(label)),
                  Text(
                    '${(value * 100).round()}%',
                    style: const TextStyle(color: _amber),
                  ),
                ],
              ),
              Slider(
                value: value,
                min: min,
                activeColor: _amber,
                inactiveColor: Colors.white24,
                onChanged: (v) => change(() => edit(v)),
              ),
            ],
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _title('أجواء الشباك'),
              const SizedBox(height: 15),
              level('قوّة العاصفة', _power, (v) => _power = v, .1),
              level('مستوى الصوت', _sound ? _volume : 0, (v) {
                _volume = v;
                _sound = v > 0;
              }, 0),
              Row(
                children: [
                  const Expanded(child: Text('الحركة ووميض البرق')),
                  Switch(
                    value: _moving,
                    activeThumbColor: _amber,
                    onChanged: (v) => change(() => _moving = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'العدّاد يستمر إذا طلعت من الصفحة. أوقفه وقت الاستراحة حتى ما تنحسب من الدراسة.',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _history() {
    final current = clock;
    _sheet(
      ListenableBuilder(
        listenable: current,
        builder: (context, _) {
          final list = current.history;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _title('سجلّ الدراسة'),
              const SizedBox(height: 12),
              if (current.owner == null)
                const Text(
                  'سجّل دخولك قبل بدء الجلسة حتى تكسب النقاط.',
                  style: TextStyle(color: _amber),
                ),
              if (current.needsSync)
                TextButton.icon(
                  onPressed: current.syncing ? null : current.retry,
                  style: TextButton.styleFrom(
                    foregroundColor: _amber,
                    disabledForegroundColor: _cream,
                  ),
                  icon: const Icon(Icons.sync),
                  label: Text(
                    current.syncing
                        ? 'جاري الحفظ…'
                        : 'إعادة المزامنة · ${current.pending} نقطة معلّقة',
                  ),
                ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 26),
                  child: Text('جلساتك تظهر هنا بعد ما تنهيها وتحفظها.'),
                ),
              for (final session in list) _record(session),
            ],
          );
        },
      ),
    );
  }

  Widget _record(WindowSession s) {
    final d = DateTime.fromMillisecondsSinceEpoch(s.at);
    String two(int n) => n.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  WindowClock.format(s.ms),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontFamily: 'BaghdadClock',
                    fontSize: 21,
                  ),
                ),
                Text(
                  '${d.year}/${two(d.month)}/${two(d.day)}   ${two(d.hour)}:${two(d.minute)}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const Icon(Icons.star_rounded, color: _amber, size: 19),
          const SizedBox(width: 5),
          GoldPoints(
            child: Text(
              '${s.points} نقطة',
              style: const TextStyle(color: _amber),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _finish() async {
    final current = clock;
    final resume = current.running;
    current.pause();
    if (!current.active) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: _panel,
          title: const Text(
            'تنهي جلسة الدراسة؟',
            style: TextStyle(color: _cream),
          ),
          content: Text(
            'راح ينحفظ وقتك ${WindowClock.format(current.elapsed)} بسجلّ الدراسة. النقاط تنحسب لكل 20 دقيقة كاملة.',
            style: const TextStyle(color: _cream),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('رجوع', style: TextStyle(color: _cream)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _amber,
                foregroundColor: _ink,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إنهاء وحفظ'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || current != clock) return;
    if (ok == true) {
      current.finish();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('انحفظت الجلسة بسجلّ الدراسة')),
      );
    } else if (resume) {
      current.start();
    }
  }

  Widget _header() => Row(
    children: [
      _icon(
        Icons.arrow_back_rounded,
        'رجوع',
        () => Navigator.maybePop(context),
      ),
      const SizedBox(width: 9),
      const Expanded(
        child: Text(
          'شباك العاصفة',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _cream,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      _icon(Icons.history_rounded, 'سجلّ الدراسة', _history),
      const SizedBox(width: 7),
      _icon(
        _sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
        _sound ? 'كتم الصوت' : 'تشغيل الصوت',
        () {
          _sound = !_sound;
          if (_volume == 0) _volume = .5;
          _apply();
        },
      ),
    ],
  );

  Widget _modes() => Container(
    height: 44,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xB5181614),
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: Colors.white24),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final kind in Squall.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: _kind == kind,
              child: InkWell(
                borderRadius: BorderRadius.circular(25),
                onTap: () {
                  _kind = kind;
                  _apply();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    color: _kind == kind ? _amber : Colors.transparent,
                    borderRadius: BorderRadius.circular(23),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AkIcon(
                        kind.icon,
                        color: kind == _kind ? _ink : _cream,
                        size: 17,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            kind.label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: _kind == kind ? _ink : _cream,
                            ),
                          ),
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
  );

  Widget _console() {
    final label = clock.running
        ? 'إيقاف مؤقت'
        : clock.ended
        ? 'كمّل جلسة ثانية'
        : clock.active
        ? 'كمّل الدراسة'
        : 'ابدأ الدراسة';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _modes(),
        const SizedBox(height: 12),
        SizedBox(
          width: 292,
          height: 63,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Text(
              WindowClock.format(clock.elapsed),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: _cream,
                fontFamily: 'BaghdadClock',
                fontSize: 64,
                height: 1.06,
                fontFeatures: [FontFeature.tabularFigures()],
                letterSpacing: 1.2,
                shadows: [Shadow(blurRadius: 16, color: Colors.black)],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (clock.owner != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                const Icon(Icons.star_rounded, size: 20, color: _amber),
                const SizedBox(width: 3),
                GoldPoints(
                  child: Text(
                    '${clock.earned} نقطة',
                    style: const TextStyle(
                      color: _amber,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      clock.active
                          ? 'للنقطة الجاية  ${clock.next}'
                          : 'نقطة كل 20 دقيقة',
                      style: const TextStyle(color: _cream, fontSize: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          LinearProgressIndicator(
            value: clock.progress,
            backgroundColor: Colors.white24,
            color: _amber,
            borderRadius: BorderRadius.circular(8),
            minHeight: 4,
          ),
        ] else
          const Text(
            'سجّل دخولك حتى تكسب نقطة كل 20 دقيقة',
            style: TextStyle(color: _amber, fontSize: 14),
          ),
        const SizedBox(height: 12),
        if (clock.ended)
          Text(
            blockEndedText(clock.goal),
            key: const Key('window-ended'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _amber,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          )
        else if (!clock.active)
          BlockPicker(
            value: BlockLen.last,
            keys: 'window-len',
            color: _amber,
            ink: _cream,
            onPick: (m) => setState(() => unawaited(BlockLen.pick(m))),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            _icon(Icons.tune_rounded, 'أجواء الشباك', _mix),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: !clock.ready
                    ? null
                    : clock.running
                    ? clock.pause
                    : () => clock.start(minutes: BlockLen.last),
                icon: AkIcon(
                  clock.running
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 24,
                ),
                label: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _amber,
                  foregroundColor: _ink,
                  disabledBackgroundColor: Colors.white24,
                  minimumSize: const Size(0, 51),
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                ),
              ),
            ),
            const SizedBox(width: 10),
            if (clock.active)
              _icon(Icons.stop_rounded, 'إنهاء الجلسة', _finish)
            else
              _icon(
                Icons.fullscreen_rounded,
                'مشاهدة الأجواء',
                () => setState(() => _clean = true),
              ),
          ],
        ),
        if (clock.needsSync && !clock.syncing)
          TextButton(
            onPressed: clock.retry,
            style: TextButton.styleFrom(foregroundColor: _cream),
            child: Text('${clock.pending} نقطة معلّقة · إعادة المزامنة'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xff130e0a),
        body: ListenableBuilder(
          listenable: clock,
          builder: (context, _) => FloatShell(
            armed: clock.running,
            face: () => FloatFace(
              icon: AkArt.stormWindow,
              title: 'شباك العاصفة',
              clock: WindowClock.format(clock.elapsed),
              running: clock.running,
              color: _amber,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth > box.maxHeight;
                final side = wide
                    ? math.min(355.0, math.max(262.0, box.maxWidth * .36))
                    : 350.0;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _clean = !_clean),
                      child: StormWindow(
                        kind: _kind,
                        power: _power,
                        wide: wide,
                        moving: _visible && _moving,
                        strike: _strike,
                      ),
                    ),
                    if (!_clean) ...[
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: wide
                                  ? Alignment.centerLeft
                                  : Alignment.topCenter,
                              end: wide
                                  ? Alignment.centerRight
                                  : Alignment.bottomCenter,
                              colors: wide
                                  ? const [
                                      Colors.transparent,
                                      Color(0xA6000000),
                                      Color(0xB5000000),
                                    ]
                                  : const [
                                      Color(0xA3000000),
                                      Colors.transparent,
                                      Colors.transparent,
                                      Color(0x9B060403),
                                      Color(0xDE090604),
                                    ],
                              stops: wide
                                  ? const [.54, .71, 1]
                                  : const [0, .19, .53, .765, 1],
                            ),
                          ),
                        ),
                      ),
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 9, 16, 14),
                          child: Column(
                            children: [
                              _header(),
                              const SizedBox(height: 7),
                              Expanded(
                                child: Align(
                                  alignment: wide
                                      ? Alignment.centerRight
                                      : Alignment.bottomCenter,
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(maxWidth: side),
                                    child: SingleChildScrollView(
                                      child: _console(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
