import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/baghdad_clock.dart';
import '../data/baghdad_weather.dart';
import '../widgets/baghdad_scene.dart';
import '../widgets/common.dart' show appOnScreen;
import '../widgets/embed/chime.dart';
import '../widgets/float_clock.dart';
import '../data/study_block.dart';

const _cream = Color(0xFFFFF9EB), _gold = Color(0xFFFFDDA0);
const _ink = Color(0xFF301E10), _glass = Color(0x66121B20);
const _dark = Color(0xFF142530);

class BaghdadRainPage extends StatefulWidget {
  const BaghdadRainPage({super.key, this.clock, this.silent = false});

  final BaghdadClock? clock;
  final bool silent;

  @override
  State<BaghdadRainPage> createState() => _BaghdadRainPageState();
}

class _BaghdadRainPageState extends State<BaghdadRainPage>
    with KeepScreenOn<BaghdadRainPage>, WidgetsBindingObserver {
  late final BaghdadClock timer = widget.clock ?? BaghdadClock.current;
  late final BaghdadWeather weather = BaghdadWeather(silent: widget.silent);
  bool hidden = false, visible = true, canFloat = false;
  bool _wasRunning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer.addListener(_onTime);
    weather.addListener(_refresh);
    unawaited(timer.load());
    unawaited(weather.restore());
    unawaited(
      FloatClock.can().then((v) {
        if (mounted && v) setState(() => canFloat = true);
      }),
    );
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _onTime() {
    if (_wasRunning && timer.finished) {
      hidden = false;
      if (!widget.silent && weather.sound && visible) mcChime();
    }
    _wasRunning = timer.running;
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = appOnScreen(state);
    weather.visible(visible);
    if (visible) timer.tick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer.removeListener(_onTime);
    weather.removeListener(_refresh);
    weather.dispose();
    super.dispose();
  }

  void _switchScene() {
    weather.sunset = !weather.sunset;
    weather.update();
  }

  void _switchSound() {
    weather.sound = !weather.sound;
    if (weather.sound &&
        (weather.rain == 0 || weather.rainVolume == 0) &&
        (!weather.storm || weather.thunderVolume == 0)) {
      weather.rain = .55;
      weather.rainVolume = .45;
    }
    weather.update();
  }

  Future<T?> _sheet<T>(Widget child) => showModalBottomSheet<T>(
    context: context,
    backgroundColor: _dark,
    isScrollControlled: true,
    useSafeArea: true,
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
              color: _cream,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            child: child,
          ),
        ),
      ),
    ),
  );

  Future<bool> _confirmReset() async {
    if (!timer.active) return true;
    final yes = await _sheet<bool>(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading('نرجّع المؤقّت للبداية؟'),
          const SizedBox(height: 14),
          Text(
            timer.rest
                ? 'راح تنتهي الاستراحة.'
                : 'تنتهي الجلسة وتبقى النقاط اللي كسبتها.',
          ),
          const SizedBox(height: 20),
          _primary(
            'إعادة الضبط',
            Icons.refresh_rounded,
            () => Navigator.of(context).pop(true),
            key: const Key('rain-confirm'),
          ),
        ],
      ),
    );
    return yes == true && mounted;
  }

  Future<void> _reset() async {
    if (await _confirmReset() && mounted) timer.reset();
  }

  Future<void> _custom() async {
    var rest = timer.rest;
    var minutes = rest ? timer.breakTime : timer.focus;
    final save = await _sheet<bool>(
      StatefulBuilder(
        builder: (ctx, redraw) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading('ضبط المؤقّت'),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final r in [false, true])
                    Expanded(
                      child: _choice(
                        r ? 'استراحة' : 'دراسة',
                        r ? Icons.local_cafe_outlined : Icons.menu_book_rounded,
                        rest == r,
                        () => redraw(() {
                          if (rest != r) {
                            minutes = r ? timer.breakTime : timer.focus;
                          }
                          rest = r;
                        }),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _circle(Icons.add, 'إضافة دقيقة', () {
                    if (minutes < (rest ? 180 : blockMax)) {
                      redraw(() => minutes++);
                    }
                  }),
                  SizedBox(
                    width: 130,
                    child: Column(
                      children: [
                        Text(
                          '$minutes',
                          style: const TextStyle(
                            fontFamily: 'BaghdadClock',
                            fontSize: 46,
                            height: 1.1,
                            color: _cream,
                          ),
                        ),
                        const Text('دقيقة', style: TextStyle(color: _gold)),
                      ],
                    ),
                  ),
                  _circle(Icons.remove, 'إنقاص دقيقة', () {
                    if (minutes > 1) redraw(() => minutes--);
                  }),
                ],
              ),
              Slider(
                value: minutes.toDouble().clamp(
                  1,
                  rest ? 180.0 : blockMax.toDouble(),
                ),
                min: 1,
                max: rest ? 180 : blockMax.toDouble(),
                divisions: rest ? 179 : blockMax - 1,
                activeColor: _gold,
                inactiveColor: Colors.white24,
                onChanged: (v) => redraw(() => minutes = v.round()),
              ),
              const SizedBox(height: 8),
              _primary(
                'حفظ الوقت',
                Icons.check_rounded,
                () => Navigator.pop(ctx, true),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || save != true) return;
    if (rest == timer.rest &&
        minutes == timer.duration ~/ BaghdadClock.minute) {
      return;
    }
    if (await _confirmReset() && mounted) {
      timer.reset();
      timer.choose(minutes, isRest: rest);
    }
  }

  void _settings() {
    _sheet<void>(
      ListenableBuilder(
        listenable: weather,
        builder: (ctx, _) {
          final w = weather;
          void change(void Function() f) {
            f();
            w.update();
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading('أجواء الغرفة'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _choice(
                      'ليل بغداد',
                      Icons.nightlight_round,
                      !w.sunset,
                      () => change(() => w.sunset = false),
                    ),
                  ),
                  Expanded(
                    child: _choice(
                      'غروب دجلة',
                      Icons.wb_twilight,
                      w.sunset,
                      () => change(() => w.sunset = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _choice(
                      'مطر',
                      Icons.water_drop_outlined,
                      !w.storm,
                      () => change(() => w.storm = false),
                    ),
                  ),
                  Expanded(
                    child: _choice(
                      'عاصفة رعدية',
                      Icons.thunderstorm_rounded,
                      w.storm,
                      () => change(() => w.storm = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _slider('شدّة المطر', w.rain, (v) => change(() => w.rain = v)),
              _slider(
                'صوت المطر',
                w.rainVolume,
                (v) => change(() {
                  w.rainVolume = v;
                  if (v > 0) {
                    if (w.rain == 0) w.rain = .55;
                    w.sound = true;
                  }
                }),
              ),
              if (w.storm) ...[
                _slider(
                  'قوّة الرعد',
                  w.power,
                  (v) => change(() => w.power = v),
                ),
                _slider(
                  'صوت الرعد',
                  w.thunderVolume,
                  (v) => change(() {
                    w.thunderVolume = v;
                    if (v > 0) w.sound = true;
                  }),
                ),
                _slider(
                  'لمعة البرق',
                  w.flash,
                  (v) => change(() => w.flash = v),
                ),
                _choice(
                  'جرّب الرعد',
                  Icons.graphic_eq_rounded,
                  false,
                  w.preview,
                ),
              ],
              _toggle('الصوت', w.sound, _switchSound),
              _toggle(
                'حركة المشهد والبرق',
                w.moving,
                () => change(() => w.moving = !w.moving),
              ),
              const SizedBox(height: 8),
              _primary('تم', Icons.check_rounded, () => Navigator.pop(ctx)),
            ],
          );
        },
      ),
    );
  }

  Widget _slider(String title, double value, ValueChanged<double> changed) =>
      Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title),
              Text(
                '${(value * 100).round()}٪',
                style: const TextStyle(color: _gold),
              ),
            ],
          ),
          SizedBox(
            height: 42,
            child: Slider(
              key: ValueKey(title),
              value: value,
              divisions: 100,
              activeColor: _gold,
              inactiveColor: Colors.white24,
              semanticFormatterCallback: (v) => '${(v * 100).round()}٪',
              onChanged: changed,
            ),
          ),
        ],
      );

  Widget _toggle(String title, bool value, VoidCallback action) => Row(
    children: [
      Expanded(child: Text(title)),
      Switch(value: value, activeThumbColor: _gold, onChanged: (_) => action()),
    ],
  );

  Widget _heading(String label) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: _cream,
          ),
        ),
      ),
      _circle(Icons.close_rounded, 'إغلاق', () => Navigator.of(context).pop()),
    ],
  );

  void _points() {
    _sheet<void>(
      ListenableBuilder(
        listenable: timer,
        builder: (ctx, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heading('نقاط مطر بغداد'),
            const SizedBox(height: 14),
            const Text(
              'كل 10 دقايق دراسة متواصلة أو بعد الإيقاف والاستئناف بنفس الجلسة تكسبك نقطة. وقت الاستراحة ما ينحسب.',
            ),
            const SizedBox(height: 12),
            if (timer.owner == null)
              const Text(
                'سجّل دخولك قبل الدراسة حتى تنضاف النقاط لحسابك.',
                style: TextStyle(color: _gold),
              )
            else ...[
              Text(
                'نقاط اليوم  ${timer.today} / ${BaghdadClock.dailyLimit}',
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: timer.today / BaghdadClock.dailyLimit,
                  color: _gold,
                  backgroundColor: Colors.white24,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'الحد اليومي 40 نقطة أساسية لهذا المؤقّت، ويتجدّد بنص الليل بتوقيت بغداد.',
              ),
              if (timer.sending) const Text('جارٍ تسجيل الدراسة…'),
              if (timer.pending > 0) ...[
                const SizedBox(height: 14),
                _choice(
                  'إعادة مزامنة النقاط (${timer.pending})',
                  Icons.sync_rounded,
                  false,
                  timer.retry,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String get _status => timer.finished
      ? (timer.rest ? 'خلصت الاستراحة' : 'أحسنت، خلّصت جلستك!')
      : timer.paused
      ? 'توقّف مؤقّت'
      : timer.rest
      ? 'استراحة'
      : 'جلسة تركيز';

  String get _pointsLabel {
    if (timer.owner == null) return 'سجّل دخولك لكسب النقاط';
    if (timer.pending > 0) return '${timer.pending} بانتظار المزامنة';
    if (timer.rest) {
      return 'نقاط اليوم  ${timer.today} / ${BaghdadClock.dailyLimit}';
    }
    if (timer.finished) return 'نقاط الجلسة  ${timer.earned}';
    if (timer.today >= BaghdadClock.dailyLimit) {
      return 'اكتمل حدّ اليوم • 40 نقطة';
    }
    if (!timer.active) return 'نقطة كل 10 دقايق دراسة';
    return 'نقاط الجلسة  ${timer.earned} / ${timer.earned + timer.possible}';
  }

  void _action() {
    if (timer.finished) {
      timer.choose(
        timer.rest ? timer.focus : timer.breakTime,
        isRest: !timer.rest,
      );
    }
    if (timer.running) {
      timer.pause();
    } else {
      timer.start();
    }
  }

  Widget _header(bool tight) {
    final small = tight ? 38.0 : 44.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                _circle(
                  Icons.arrow_back_rounded,
                  'رجوع',
                  () => Navigator.maybePop(context),
                  size: small,
                ),
                const SizedBox(width: 9),
                const AkIcon(
                  Icons.thunderstorm_outlined,
                  size: 25,
                  color: _gold,
                ),
                const SizedBox(width: 6),
                Text(
                  'مطر بغداد',
                  style: TextStyle(
                    color: _cream,
                    fontFamily: 'Tajawal',
                    fontSize: tight ? 19 : 23,
                    fontWeight: FontWeight.w800,
                    shadows: _shadow,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _circle(
              weather.sunset ? Icons.nightlight_round : Icons.wb_twilight,
              weather.sunset ? 'الليل' : 'الغروب',
              _switchScene,
              size: small,
              color: _gold,
            ),
            const SizedBox(width: 7),
            _circle(
              weather.sound
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              weather.sound ? 'كتم الصوت' : 'تشغيل الصوت',
              _switchSound,
              size: small,
            ),
            const SizedBox(width: 7),
            _circle(
              Icons.visibility_off_outlined,
              'إخفاء الواجهة',
              () => setState(() => hidden = true),
              size: small,
            ),
          ],
        ),
      ],
    );
  }

  Widget _duration() {
    if (timer.active) {
      return SizedBox(
        width: 218,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: timer.progress,
                minHeight: 4,
                color: _gold,
                backgroundColor: Colors.white30,
              ),
            ),
          ],
        ),
      );
    }
    if (timer.finished) {
      return _choice('جلسة جديدة', Icons.replay_rounded, false, timer.reset);
    }
    return _surface(
      Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in (timer.rest ? [5, 10, 15] : [25, 45, 60]))
              _pill(
                '$m د',
                timer.duration == m * BaghdadClock.minute,
                () => timer.choose(m, isRest: timer.rest),
              ),
            const SizedBox(width: 4),
            Container(width: 1, height: 18, color: Colors.white30),
            _icon(
              Icons.edit_outlined,
              'تخصيص الوقت',
              _custom,
              size: 39,
              iconSize: 17,
            ),
          ],
        ),
      ),
    );
  }

  Widget _readout(double font, bool short) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final i in [0, 1, 2])
              if (i == 1)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Text(
                    _status,
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: _gold,
                      fontSize: 17,
                      shadows: _shadow,
                    ),
                  ),
                )
              else
                Container(
                  width: 39,
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: const [_gold, Color(0x00FFDDA0)],
                      begin: i == 0
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      end: i == 0
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                    ),
                  ),
                ),
          ],
        ),
        Semantics(
          button: true,
          hint: 'تعديل مدة الجلسة',
          child: GestureDetector(
            onTap: _custom,
            child: Text(
              timer.text,
              textDirection: TextDirection.ltr,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'BaghdadClock',
                fontFeatures: const [FontFeature.tabularFigures()],
                fontSize: timer.text.length > 5 ? font * .85 : font,
                height: 1.09,
                fontWeight: FontWeight.w400,
                letterSpacing: -font * .045,
                shadows: _shadow,
                color: _cream,
              ),
            ),
          ),
        ),
        SizedBox(height: short ? 3 : 8),
        _duration(),
      ],
    );
  }

  Widget _footer(bool short, bool narrow) {
    final label = timer.running
        ? 'إيقاف مؤقت'
        : timer.paused
        ? 'كمّل الجلسة'
        : (timer.finished != timer.rest)
        ? 'ابدأ الاستراحة'
        : 'ابدأ الدراسة';
    final side = short || narrow ? 44.0 : 52.0;
    final showFloat = timer.running && canFloat;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _surface(
          _tap(
            _points,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    timer.pending > 0 ? Icons.sync_rounded : Icons.star_rounded,
                    color: _gold,
                    size: 17,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _pointsLabel,
                    style: const TextStyle(
                      color: _cream,
                      fontSize: 14,
                      fontFamily: 'Tajawal',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: short ? 6 : 12),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _circle(Icons.tune_rounded, 'أجواء الغرفة', _settings, size: side),
            const SizedBox(width: 12),
            SizedBox(
              width: narrow || short ? 151 : 195,
              child: _primary(
                label,
                timer.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                _action,
                compact: short,
                key: const Key('rain-play'),
              ),
            ),
            const SizedBox(width: 12),
            _circle(
              Icons.replay_rounded,
              'إعادة ضبط المؤقّت',
              _reset,
              size: side,
            ),
            if (showFloat) ...[
              const SizedBox(width: 9),
              _circle(
                Icons.picture_in_picture_alt_rounded,
                'نافذة عائمة',
                () => FloatClock.enter(),
                size: side,
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _overlay(BoxConstraints box) {
    final w = box.maxWidth, h = box.maxHeight;
    final short = h < 480, horizontal = w >= h;
    final narrow = w < 370;
    final sideBySide = horizontal && w >= 600 && h >= 300;
    final margin = narrow ? 10.0 : 17.0;
    final top = short ? 6.0 : 15.0;
    final bottom = short ? 8.0 : 17.0;
    final available = w - 2 * margin;
    final readoutTop = sideBySide ? h * .02 : top + (short || narrow ? 42 : 54);
    final footerHeight = math.min(short ? 86.0 : 109.0, h * .34);
    final room = math.max(1.0, h - readoutTop - footerHeight - bottom - 5);
    final height = math.min(room, h * (horizontal ? .335 : .29));
    final font = math.min(
      118.0,
      math.min(w * .24, h * (horizontal ? .146 : .12)),
    );
    final centerWidth = sideBySide ? math.min(370.0, w - 338) : available;
    return Stack(
      children: [
        Positioned(
          top: top,
          right: margin,
          left: margin,
          child: _header(short || narrow),
        ),
        Positioned(
          top: readoutTop,
          height: height,
          left: (w - centerWidth) / 2,
          width: centerWidth,
          child: FittedBox(fit: BoxFit.scaleDown, child: _readout(font, short)),
        ),
        Positioned(
          bottom: bottom,
          left: margin,
          right: margin,
          height: footerHeight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _footer(short, narrow),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.black,
        ),
        child: FloatShell(
          armed: timer.running,
          face: () => FloatFace(
            icon: weather.storm ? '⛈️' : '🌧️',
            title: 'مطر بغداد',
            clock: timer.text,
            sub: _status,
            color: _gold,
          ),
          child: Scaffold(
            backgroundColor: _dark,
            body: Stack(
              fit: StackFit.expand,
              children: [
                BaghdadScene(
                  sunset: weather.sunset,
                  storm: weather.storm,
                  moving: visible && weather.moving,
                  rain: weather.rain,
                  flash: weather.flash,
                  strike: weather.strike,
                ),
                if (hidden)
                  Semantics(
                    label: 'إظهار المؤقّت',
                    button: true,
                    child: GestureDetector(
                      key: const Key('rain-reveal'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => hidden = false),
                    ),
                  )
                else ...[
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x70040C16),
                            Color(0x37081220),
                            Colors.transparent,
                            Colors.transparent,
                            Color(0x880C0704),
                          ],
                          stops: [0, .24, .39, .76, 1],
                        ),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: timer.ready
                        ? LayoutBuilder(builder: (_, b) => _overlay(b))
                        : const Center(
                            child: CircularProgressIndicator(color: _gold),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _shadow = [
  Shadow(color: Color(0x80041322), blurRadius: 14, offset: Offset(0, 2)),
];

Widget _surface(Widget child) => ClipRRect(
  borderRadius: BorderRadius.circular(100),
  child: BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _glass,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: Colors.white30),
      ),
      child: child,
    ),
  ),
);

Widget _tap(VoidCallback action, Widget child) => Material(
  type: MaterialType.transparency,
  child: InkWell(
    onTap: action,
    borderRadius: BorderRadius.circular(100),
    child: child,
  ),
);

Widget _icon(
  IconData icon,
  String label,
  VoidCallback action, {
  double size = 44,
  double iconSize = 22,
  Color color = _cream,
}) => Tooltip(
  message: label,
  child: _tap(
    action,
    SizedBox.square(
      dimension: size,
      child: AkIcon(icon, size: iconSize, color: color),
    ),
  ),
);

Widget _circle(
  IconData icon,
  String label,
  VoidCallback action, {
  double size = 44,
  Color color = _cream,
}) => _surface(_icon(icon, label, action, size: size, color: color));

Widget _pill(String label, bool selected, VoidCallback onTap) => Semantics(
  selected: selected,
  child: _tap(
    onTap,
    Container(
      alignment: Alignment.center,
      constraints: const BoxConstraints(minWidth: 57),
      height: 37,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: selected ? _gold : null,
        borderRadius: BorderRadius.circular(50),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: selected ? _ink : _cream,
        ),
      ),
    ),
  ),
);

Widget _primary(
  String text,
  IconData icon,
  VoidCallback onTap, {
  bool compact = false,
  Key? key,
}) => DecoratedBox(
  key: key,
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFFFFEEC6), Color(0xFFFFCE87)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(55),
    boxShadow: const [BoxShadow(color: Color(0x3EFBA040), blurRadius: 18)],
  ),
  child: _tap(
    onTap,
    Container(
      height: compact ? 46 : 57,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AkIcon(icon, color: _ink, size: 24),
            const SizedBox(width: 7),
            Text(
              text,
              style: const TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                fontFamily: 'Tajawal',
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);

Widget _choice(
  String label,
  IconData icon,
  bool selected,
  VoidCallback onTap,
) => Semantics(
  selected: selected,
  child: _tap(
    onTap,
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(35),
        color: selected ? const Color(0x1FFFDDA0) : Colors.white10,
        border: Border.all(color: selected ? _gold : Colors.white24),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AkIcon(icon, color: selected ? _gold : _cream, size: 18),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected ? _gold : _cream,
                fontFamily: 'Tajawal',
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);
