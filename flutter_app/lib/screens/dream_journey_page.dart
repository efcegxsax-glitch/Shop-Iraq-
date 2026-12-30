import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/dream_journey.dart';
import '../data/uni.dart';
import '../widgets/dream_map.dart';
import 'grades_page.dart';
import 'timer_page.dart';

const _ink = Color(0xff093932),
    _mint = Color(0xff0e7556),
    _sea = Color(0xff032c2d);
const _cream = Color(0xfffffcf4), _sun = Color(0xffffd886);
const _soft = Color(0xff62746b), _bronze = Color(0xff935915);
const _tween = Duration(milliseconds: 360);
const _white = Colors.white;
const _shadow = [
  Shadow(color: Color(0x90012522), blurRadius: 10, offset: Offset(0, 2)),
];
TextStyle _font(
  double s, {
  Color c = _ink,
  FontWeight weight = FontWeight.w800,
  bool glow = false,
}) => TextStyle(
  fontSize: s,
  color: c,
  fontWeight: weight,
  height: 1.32,
  shadows: glow ? _shadow : null,
);
Widget _fit(
  String s,
  double size, {
  Color color = _ink,
  AlignmentGeometry align = AlignmentDirectional.centerStart,
  bool glow = false,
}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: align,
  child: Text(
    s,
    maxLines: 1,
    style: _font(size, c: color, glow: glow),
  ),
);

String _hours(int minutes) {
  if (minutes < 60) return '$minutes دقيقة';
  final h = minutes ~/ 60, tail = minutes % 60;
  if (tail > 0) return '$h س و$tail د';
  return h == 1
      ? 'ساعة'
      : h == 2
      ? 'ساعتين'
      : h > 10
      ? '$h ساعة'
      : '$h ساعات';
}

String _score(double? value) => value == null
    ? '—'
    : value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1);

class DreamJourneyPage extends StatefulWidget {
  const DreamJourneyPage({super.key});
  @override
  State<DreamJourneyPage> createState() => _JourneyState();
}

class _JourneyState extends State<DreamJourneyPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final auth = Auth.instance;
  late final sky = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );
  late final entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2360),
  );
  late final prize = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2860),
  );
  DreamJournal? journal;
  DreamStats stats = const DreamStats(0, null);
  DreamGoal? goal;
  int count = 0, _request = 0;
  String? user;
  bool loading = true,
      refreshing = false,
      busy = false,
      win = false,
      quiet = false,
      editing = false;
  bool get complete => count == dreamStops.length;
  bool get allowed =>
      !complete && goal != null && stats.ready(count, goal!.target);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    auth.addListener(_account);
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    quiet = MediaQuery.disableAnimationsOf(context);
    if (quiet) {
      sky.stop();
    } else if (!sky.isAnimating) {
      sky.repeat();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && journal != null) _refresh();
  }

  void _account() {
    if (user != auth.uid) _start();
  }

  Future<void> _start() async {
    final id = user = auth.uid;
    final seq = ++_request;
    flight.reset();
    prize.reset();
    entry.reset();
    setState(() {
      journal = null;
      goal = null;
      loading = id != null;
      refreshing = false;
      busy = false;
      win = false;
      editing = false;
      count = 0;
      stats = const DreamStats(0, null);
    });
    if (id == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || seq != _request) return;
      final j = DreamJournal(prefs, id);
      final selected = j.chosen;
      setState(() {
        journal = j;
        goal = selected ?? j.suggestion;
        editing = selected == null;
        count = selected == null ? 0 : j.earned(selected);
        stats = j.cached;
        loading = false;
      });
      if (selected != null) _introduce();
      await _refresh();
    } catch (_) {
      if (mounted && seq == _request) setState(() => loading = false);
    }
  }

  void _introduce() {
    if (quiet) {
      entry.value = 1;
    } else {
      entry.forward(from: 0);
    }
  }

  Future<void> _refresh() async {
    final j = journal;
    if (j == null) return;
    final seq = ++_request;
    setState(() => refreshing = true);
    var updated = j.cached;
    try {
      updated = await j.refresh();
    } catch (_) {}
    if (mounted && seq == _request) {
      setState(() {
        stats = updated;
        refreshing = false;
      });
    }
  }

  Future<void> _choose() async {
    final g = goal, j = journal;
    if (busy || g == null || j == null) return;
    setState(() => busy = true);
    try {
      if (!await j.select(g)) throw StateError('select');
      if (!mounted || j != journal) return;
      setState(() {
        editing = false;
        busy = false;
        count = j.earned(g);
      });
      _introduce();
    } catch (_) {
      _failed(j);
    }
  }

  void _failed(DreamJournal j) {
    if (!mounted || j != journal) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ما قدرنا نحفظ التقدّم، جرّب مرّة ثانية')),
    );
  }

  Future<void> _advance() async {
    final g = goal, j = journal;
    if (busy || g == null || j == null || !allowed || refreshing || win) return;
    setState(() => busy = true);
    entry.value = 1;
    try {
      if (!await j.collect(g, stats, count)) throw StateError('collect');
      if (!mounted || j != journal) return;
      if (!quiet) {
        await flight.forward(from: 0).orCancel;
      }
      if (!mounted || j != journal) return;
      if (!quiet) unawaited(HapticFeedback.mediumImpact());
      setState(() {
        count = j.earned(g);
        win = true;
        busy = false;
        flight.reset();
      });
      if (quiet) {
        prize.value = 1;
      } else {
        prize.forward(from: 0);
      }
    } on TickerCanceled {
      return;
    } catch (_) {
      _failed(j);
    }
  }

  void _continue() {
    setState(() => win = false);
    prize.reset();
  }

  void _edit() {
    setState(() => editing = true);
  }

  void _cancelEdit() {
    final old = journal?.chosen;
    if (old == null) {
      Navigator.maybePop(context);
      return;
    }
    setState(() {
      goal = old;
      editing = false;
      count = journal!.earned(old);
    });
    _introduce();
  }

  Future<void> _open(Widget next) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => next));
    if (mounted) await _refresh();
  }

  void _showInfo([int? selected]) {
    final g = goal;
    if (g == null || busy) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (ctx) => _Cabinet(g, count, stats, selected),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth.removeListener(_account);
    sky.dispose();
    flight.dispose();
    entry.dispose();
    prize.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final inset = media.padding;
    final cap = media.textScaler.clamp(maxScaleFactor: 1.2);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _sea,
        body: MediaQuery(
          data: media.copyWith(textScaler: cap),
          child: LayoutBuilder(
            builder: (ctx, b) {
              final scale = math.min(
                1.0,
                math.min(
                  b.maxWidth / 348.0,
                  (b.maxHeight - inset.vertical) / 744.0,
                ),
              );
              if (scale <= 0) return const SizedBox.shrink();
              final height = b.maxHeight / scale;
              final width = math.min(b.maxWidth / scale, height * .625);
              final top = math.max(14.0, inset.top / scale + 4.0);
              final bottom = math.max(14.0, inset.bottom / scale + 6.0);
              final size = Size(width, height);
              final extra = math.max(0.0, top + 114 - height * .18);
              final river = RiverRoute(
                size,
                height - bottom - 226,
                extra + (height - extra) * .356,
              );
              final ready = goal != null && journal != null;
              return Center(
                child: SizedBox(
                  width: width * scale,
                  height: height * scale,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox.fromSize(
                      size: size,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned.fill(
                            top: extra,
                            child: RepaintBoundary(
                              child: Image.asset(
                                dreamBackdrop,
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
                              ),
                            ),
                          ),
                          const IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x3a001917),
                                    Color(0x00001815),
                                    Color(0x00001815),
                                    Color(0xbd001f1b),
                                  ],
                                  stops: [0, .22, .52, 1],
                                ),
                              ),
                            ),
                          ),
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: RiverPainter(
                                route: river,
                                earned: count,
                                sky: sky,
                                flight: flight,
                                entry: entry,
                                showRoute: ready && !editing,
                                quiet: quiet,
                              ),
                            ),
                          ),
                          if (!ready)
                            Center(
                              child: loading
                                  ? const CircularProgressIndicator(color: _sun)
                                  : FilledButton(
                                      onPressed: user == null
                                          ? () => Navigator.maybePop(context)
                                          : _start,
                                      child: Text(
                                        user == null
                                            ? 'سجّل دخولك من حسابي'
                                            : 'إعادة المحاولة',
                                      ),
                                    ),
                            ),
                          if (ready) ...[
                            Positioned(
                              top: top,
                              left: 18,
                              right: 18,
                              child: _top(),
                            ),
                            if (!editing) ...[
                              for (int i = 1; i <= 5; i++) _marker(river, i),
                              Positioned(
                                bottom: bottom,
                                left: 15,
                                right: 15,
                                height: 185,
                                child: AnimatedSlide(
                                  duration: _tween,
                                  curve: Curves.easeInOutCubic,
                                  offset: busy || win
                                      ? const Offset(0, 1.45)
                                      : Offset.zero,
                                  child: IgnorePointer(
                                    ignoring: busy,
                                    child: _panel(),
                                  ),
                                ),
                              ),
                            ],
                            if (editing)
                              Positioned(
                                left: 15,
                                right: 15,
                                bottom: bottom,
                                child: _Destination(
                                  goal: goal!,
                                  onChange: (v) => setState(() => goal = v),
                                  onGo: _choose,
                                  onCancel: _cancelEdit,
                                  first: journal!.chosen == null,
                                  busy: busy,
                                ),
                              ),
                            if (win) Positioned.fill(child: _celebration()),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _top() {
    final g = goal!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _Glass(
              Icons.arrow_back_rounded,
              'رجوع',
              busy
                  ? null
                  : editing
                  ? _cancelEdit
                  : () => Navigator.maybePop(context),
            ),
            const Expanded(
              child: Text(
                'رحلة الحلم',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Marhey',
                  color: _sun,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  shadows: _shadow,
                ),
              ),
            ),
            if (editing)
              const SizedBox.square(dimension: 42)
            else
              _Glass(
                Icons.emoji_events_outlined,
                'أوسمتي',
                busy ? null : () => _showInfo(),
                tint: _sun,
              ),
          ],
        ),
        const SizedBox(height: 9),
        if (editing) ...[
          Text('وين تحب توصل؟', style: _font(25, c: _white, glow: true)),
          const SizedBox(height: 3),
          _fit(
            'كل جلسة دراسة تقرّبك من حلمك',
            14,
            color: const Color(0xffc4e8de),
            glow: true,
          ),
        ] else
          Semantics(
            button: true,
            label: 'تعديل الحلم',
            child: GestureDetector(
              key: const Key('dream-edit'),
              behavior: HitTestBehavior.opaque,
              onTap: busy ? null : _edit,
              child: Column(
                children: [
                  SizedBox(
                    height: 34,
                    child: _fit(
                      'كلية ${g.course.name}',
                      26,
                      color: _white,
                      align: Alignment.center,
                      glow: true,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 16,
                        color: _sun,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: _fit(
                          g.campus.name,
                          15,
                          color: _white,
                          glow: true,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Icon(Icons.edit_outlined, color: _sun, size: 15),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _marker(RiverRoute river, int n) {
    final p = river.node(n), active = n == count + 1;
    return Positioned(
      top: p.dy - 23,
      left: p.dx - 23,
      width: 46,
      height: 46,
      child: FadeTransition(
        opacity: entry.drive(
          CurveTween(curve: Interval(.05 + .12 * n, .33 + .12 * n)),
        ),
        child: Semantics(
          button: true,
          label:
              '${dreamStops[n - 1].label}، ${n <= count
                  ? 'مكتملة'
                  : active
                  ? 'محطتك الجاية'
                  : 'مقفلة'}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: busy ? null : () => _showInfo(n - 1),
            child: active
                ? AnimatedBuilder(
                    animation: flight,
                    builder: (_, child) => Opacity(
                      opacity: 1 - ((flight.value - .42) * 6).clamp(0.0, 1.0),
                      child: child,
                    ),
                    child: Center(child: Text('$n', style: _font(18))),
                  )
                : const SizedBox.expand(),
          ),
        ),
      ),
    );
  }

  Widget _panel() {
    final j = goal!;
    final step = math.min(count, 4);
    final mark = dreamMark(step, j.target);
    final requested = dreamStops[step].minutes;
    final needTime = stats.minutes < requested;
    final ready = allowed;
    final call = complete
        ? 'شوف أوسمتك'
        : refreshing
        ? 'نحدّث تقدّمك…'
        : ready
        ? 'انطلق للمحطة'
        : needTime
        ? 'ابدأ جلسة دراسة'
        : 'راجع درجاتك';
    return _Paper(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 11, 15, 12),
        child: Column(
          children: [
            Row(
              children: [
                DreamMedal(step, size: 44),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 18,
                        child: _fit(
                          complete
                              ? 'اكتملت المحطات'
                              : 'المحطة ${count + 1} من 5',
                          12,
                          color: _bronze,
                        ),
                      ),
                      SizedBox(
                        height: 26,
                        child: _fit(
                          complete
                              ? 'حقّقت هدفك الدراسي'
                              : dreamStops[step].label,
                          20,
                        ),
                      ),
                    ],
                  ),
                ),
                if (stats.offline)
                  InkWell(
                    onTap: _refresh,
                    child: const Tooltip(
                      message: 'تحديث الجلسات المحفوظة',
                      child: Icon(
                        Icons.cloud_off_outlined,
                        size: 19,
                        color: _soft,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Material(
                  color: const Color(0xfff9ebcc),
                  borderRadius: BorderRadius.circular(15),
                  child: InkWell(
                    onTap: () => _showInfo(step),
                    borderRadius: BorderRadius.circular(15),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(9, 5, 9, 4),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.flag_rounded,
                            color: _bronze,
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'هدفي ${j.target}٪',
                            style: _font(12, c: _bronze),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    'درست ${_hours(stats.minutes)}',
                    'المطلوب ${_hours(requested)}',
                    Icons.schedule_rounded,
                    stats.minutes / requested,
                    () => _open(const TimerPage()),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: _Metric(
                    stats.average == null
                        ? 'معدّلي'
                        : 'معدّلي ${_score(stats.average)}٪',
                    mark == null
                        ? (stats.average == null
                              ? 'أضف درجاتك'
                              : 'بدون حدّ أدنى')
                        : 'المطلوب $mark٪',
                    Icons.insights_rounded,
                    mark == null ? 1.0 : (stats.average ?? 0) / mark,
                    () => _open(const GradesPage()),
                    gold: true,
                  ),
                ),
              ],
            ),
            const Spacer(),
            _Action(
              call,
              complete
                  ? Icons.emoji_events_rounded
                  : ready
                  ? Icons.near_me_rounded
                  : needTime
                  ? Icons.play_arrow_rounded
                  : Icons.edit_outlined,
              refreshing
                  ? null
                  : complete
                  ? () => _showInfo()
                  : ready
                  ? _advance
                  : () => _open(
                      needTime ? const TimerPage() : const GradesPage(),
                    ),
              key: const Key('dream-action'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _celebration() {
    final last = count - 1;
    final emblem = DreamMedal(last, size: 168);
    return AnimatedBuilder(
      animation: prize,
      builder: (context, _) {
        final k = quiet ? 1.0 : prize.value;
        final rise = Curves.easeOutBack.transform((k / .32).clamp(0.0, 1.0));
        final fade = Curves.easeOut.transform((k / .18).clamp(0.0, 1.0));
        final after = Curves.easeOutCubic.transform(
          ((k - .16) / .24).clamp(0.0, 1.0),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            ModalBarrier(
              color: _sea.withValues(alpha: .88 * fade),
              dismissible: false,
            ),
            IgnorePointer(
              child: Opacity(
                opacity: fade,
                child: CustomPaint(painter: DreamFireworks(prize, quiet)),
              ),
            ),
            Align(
              alignment: const Alignment(0, -.19),
              child: Opacity(
                opacity: fade,
                child: Transform.translate(
                  offset: Offset(0, 48 * (1 - rise)),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0015)
                      ..rotateY((1 - rise) * math.pi * 1.8),
                    child: Transform.scale(scale: rise, child: emblem),
                  ),
                ),
              ),
            ),
            Align(
              alignment: const Alignment(0, -.53),
              child: Opacity(
                opacity: fade,
                child: Text(
                  complete ? 'وصلت للقمّة!' : 'فتحت وسام جديد!',
                  style: const TextStyle(
                    fontFamily: 'Marhey',
                    fontWeight: FontWeight.w700,
                    fontSize: 26,
                    color: _white,
                    shadows: _shadow,
                  ),
                ),
              ),
            ),
            Align(
              alignment: const Alignment(0, .48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36),
                child: Opacity(
                  opacity: after,
                  child: Transform.translate(
                    offset: Offset(0, 32 * (1 - after)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _fit(
                          'وسام ${dreamStops[last].badge}',
                          27,
                          color: _sun,
                          align: Alignment.center,
                          glow: true,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          complete
                              ? 'أكملت المحطات الخمس وحقّقت هدفك الدراسي.'
                              : 'كملت محطة ${dreamStops[last].label}، وباقيلك ${5 - count} من 5',
                          textAlign: TextAlign.center,
                          style: _font(15, c: _white),
                        ),
                        const SizedBox(height: 26),
                        _Action(
                          complete ? 'شوف رحلتك' : 'كمّل الرحلة',
                          Icons.arrow_forward_rounded,
                          after > .9 ? _continue : null,
                          light: true,
                          key: const Key('dream-continue'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Paper extends StatelessWidget {
  final Widget child;
  const _Paper({required this.child});
  @override
  Widget build(BuildContext context) => Material(
    color: _cream,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: Color(0xfff6db9b), width: 1.2),
      borderRadius: BorderRadius.circular(26),
    ),
    elevation: 14,
    shadowColor: Colors.black54,
    child: child,
  );
}

class _Glass extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  final Color tint;
  const _Glass(this.icon, this.tip, this.onTap, {this.tint = _white});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 42,
    child: IconButton(
      tooltip: tip,
      style: IconButton.styleFrom(
        backgroundColor: const Color(0xcc12403f),
        side: const BorderSide(color: Color(0x39fff2d0)),
      ),
      icon: Icon(icon, color: tint, size: 22),
      onPressed: onTap,
    ),
  );
}

class _Action extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool light;
  const _Action(
    this.label,
    this.icon,
    this.onPressed, {
    super.key,
    this.light = false,
  });
  @override
  Widget build(BuildContext context) {
    final fg = light ? _ink : _white;
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: Material(
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: light
                  ? const [_sun, Color(0xffffeab0)]
                  : const [Color(0xff0e7156), Color(0xff075341)],
            ),
          ),
          child: InkWell(
            onTap: onPressed,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: light ? _ink : _sun, size: 21),
                const SizedBox(width: 9),
                Flexible(child: _fit(label, 16, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final double ratio;
  final VoidCallback action;
  final bool gold;
  const _Metric(
    this.label,
    this.value,
    this.icon,
    this.ratio,
    this.action, {
    this.gold = false,
  });
  @override
  Widget build(BuildContext context) {
    final c = gold ? _bronze : _mint;
    return InkWell(
      onTap: action,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 52,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 19,
              child: Row(
                children: [
                  Icon(icon, size: 15, color: c),
                  const SizedBox(width: 4),
                  Expanded(child: _fit(label, 12, color: _soft)),
                  if (ratio >= 1)
                    Icon(Icons.check_circle_rounded, size: 15, color: c),
                ],
              ),
            ),
            SizedBox(height: 22, child: _fit(value, 14, color: _ink)),
            const Spacer(),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                color: gold ? const Color(0xffdf9e32) : _mint,
                backgroundColor: gold
                    ? const Color(0xfff2e9d4)
                    : const Color(0xffd9e9df),
                borderRadius: BorderRadius.circular(10),
                minHeight: 5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  final DreamGoal goal;
  final ValueChanged<DreamGoal> onChange;
  final VoidCallback onGo, onCancel;
  final bool first, busy;
  const _Destination({
    required this.goal,
    required this.onChange,
    required this.onGo,
    required this.onCancel,
    required this.first,
    required this.busy,
  });
  Future<String?> _pick(
    BuildContext context,
    String title,
    Map<String, String> options,
    String id,
  ) {
    return showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: _cream,
      showDragHandle: false,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .64,
          child: Column(
            children: [
              const SizedBox(height: 12),
              _handle(),
              const SizedBox(height: 16),
              Text(title, style: _font(20)),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  children: [
                    for (final e in options.entries)
                      ListTile(
                        key: Key('choice-${e.key}'),
                        onTap: () => Navigator.pop(ctx, e.key),
                        title: Text(e.value, style: _font(16)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        tileColor: e.key == id ? const Color(0xffe2f1e8) : null,
                        trailing: Icon(
                          e.key == id
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          size: 21,
                          color: e.key == id ? _mint : const Color(0xffa1b1a9),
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

  Widget _choice(
    String key,
    IconData icon,
    String label,
    String value,
    VoidCallback action,
  ) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
      side: const BorderSide(color: Color(0xffe5e7da)),
    ),
    child: InkWell(
      key: Key(key),
      onTap: busy ? null : action,
      borderRadius: BorderRadius.circular(15),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: const Color(0xffe9f3eb),
              ),
              child: Icon(icon, color: _mint, size: 23),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fit(label, 11.5, color: _soft),
                  _fit(value, 16.5),
                ],
              ),
            ),
            const Icon(Icons.expand_more_rounded, color: _mint),
          ],
        ),
      ),
    ),
  );
  Widget _adjust(bool add) {
    final value = goal.target + (add ? 1 : -1);
    return SizedBox.square(
      dimension: 38,
      child: IconButton(
        key: Key(add ? 'target-up' : 'target-down'),
        style: IconButton.styleFrom(
          backgroundColor: const Color(0xffe1eee6),
          foregroundColor: _mint,
          padding: EdgeInsets.zero,
        ),
        onPressed: value < 50 || value > 100 || busy
            ? null
            : () => onChange(DreamGoal(goal.course, goal.campus, value)),
        icon: Icon(add ? Icons.add : Icons.remove, size: 20),
        tooltip: add ? 'رفع المعدّل' : 'خفض المعدّل',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _Paper(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 17, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: _bronze, size: 19),
              const SizedBox(width: 7),
              Expanded(child: _fit(first ? 'اختار حلمك' : 'غيّر وجهتك', 20)),
              if (!first)
                IconButton(
                  tooltip: 'إلغاء',
                  onPressed: busy ? null : onCancel,
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 13),
          _choice(
            'pick-course',
            Icons.school_rounded,
            'الكلية',
            goal.course.name,
            () async {
              final id = await _pick(context, 'اختار الكلية', {
                for (final c in uniColleges) c.id: c.name,
              }, goal.course.id);
              if (!context.mounted || id == null) return;
              final course = uniColleges.firstWhere((c) => c.id == id);
              final list = DreamGoal.campusesFor(course);
              onChange(
                DreamGoal(
                  course,
                  list.contains(goal.campus) ? goal.campus : list.first,
                  goal.target,
                ),
              );
            },
          ),
          const SizedBox(height: 9),
          _choice(
            'pick-campus',
            Icons.account_balance_rounded,
            'الجامعة',
            goal.campus.name,
            () async {
              final id = await _pick(context, 'اختار الجامعة', {
                for (final u in DreamGoal.campusesFor(goal.course))
                  u.id: u.name,
              }, goal.campus.id);
              if (context.mounted && id != null) {
                onChange(
                  DreamGoal(
                    goal.course,
                    uniUnis.firstWhere((u) => u.id == id),
                    goal.target,
                  ),
                );
              }
            },
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(child: _fit('المعدّل اللي أطمح له', 15)),
              _adjust(true),
              SizedBox(
                width: 70,
                child: Center(child: _fit('${goal.target}٪', 21, color: _mint)),
              ),
              _adjust(false),
            ],
          ),
          const SizedBox(height: 10),
          _fit(
            first
                ? 'هدف شخصي للتشجيع، والقبول يعتمد على النتائج الرسمية.'
                : 'لكل هدف أوسمته المحفوظة على هذا الجهاز.',
            12,
            color: _soft,
          ),
          const SizedBox(height: 14),
          _Action(
            first ? 'ابدأ الرحلة' : 'احفظ الهدف',
            Icons.near_me_rounded,
            busy ? null : onGo,
            key: const Key('journey-go'),
          ),
        ],
      ),
    ),
  );
}

Widget _handle() => Container(
  width: 37,
  height: 4,
  decoration: BoxDecoration(
    color: const Color(0xffd5d8c9),
    borderRadius: BorderRadius.circular(8),
  ),
);

class _Cabinet extends StatelessWidget {
  final DreamGoal goal;
  final int earned;
  final DreamStats stats;
  final int? selected;
  const _Cabinet(this.goal, this.earned, this.stats, this.selected);
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _handle(),
          const SizedBox(height: 15),
          Row(
            children: [
              const Icon(Icons.emoji_events_rounded, color: _bronze),
              const SizedBox(width: 8),
              Expanded(child: _fit('أوسمة الرحلة', 21)),
              Text(
                '$earned / 5',
                textDirection: TextDirection.ltr,
                style: _font(16, c: _mint),
              ),
              IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: _ink),
              ),
            ],
          ),
          const SizedBox(height: 7),
          for (int i = 0; i < dreamStops.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: i < earned ? const Color(0xffedf6ee) : Colors.white,
                border: Border.all(
                  color: i == (selected ?? earned)
                      ? const Color(0xffd2a65a)
                      : const Color(0xffe5e8dd),
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  DreamMedal(i, size: 50, locked: i > earned),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fit('وسام ${dreamStops[i].badge}', 16),
                        const SizedBox(height: 3),
                        _fit(
                          '${_hours(dreamStops[i].minutes)} دراسة${i == 0 ? '' : '   •   معدّل ${dreamMark(i, goal.target)}٪'}',
                          12,
                          color: _soft,
                        ),
                      ],
                    ),
                  ),
                  if (i < earned)
                    const Icon(Icons.check_circle_rounded, color: _mint)
                  else if (i == earned)
                    Text(
                      stats.ready(i, goal.target) ? 'جاهز' : 'هسه',
                      style: _font(12, c: _bronze),
                    )
                  else
                    const Icon(
                      Icons.lock_outline_rounded,
                      color: _soft,
                      size: 18,
                    ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'نحسب آخر 300 جلسة والجلسات المفتوحة، ومتوسط آخر درجة لكل مادة مسجّلة. أوسمتك محفوظة على هالجهاز.',
            style: _font(12.5, c: _soft, weight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}
