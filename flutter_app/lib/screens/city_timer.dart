part of 'city_pages.dart';

const _ivory = Color(0xfffff3d9), _honey = Color(0xffffd78f);
const _soundNames = {
  'night': 'ليل هادئ',
  'rain': 'مطر',
  'river': 'أمواج دجلة',
  'riverRain': 'المطر على النهر',
};

class CityTimerPage extends StatefulWidget {
  const CityTimerPage({super.key, this.plan, this.offline = false});
  final CityRun? plan;

  /// For device layout tests, avoid network and audio plugins.
  final bool offline;
  @override
  State<CityTimerPage> createState() => _CityTimerState();
}

class _CityTimerState extends State<CityTimerPage>
    with KeepScreenOn<CityTimerPage>, WidgetsBindingObserver {
  CityBook? book;
  CityRun? run;
  Timer? pulse, refresh;
  CityPresence? presence;
  int? live;
  bool sound = false, active = true, reading = false, closing = false;
  int _epoch = 0;

  /// The server's clock, as every timer (points.dart).
  int get now => Points.instance.now();
  bool get studying => run?.studying ?? false;
  bool get finished => run?.done ?? false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Auth.instance.addListener(_user);
    OneTimer.watch(
      this,
      cityKey,
      () => studying && run!.left(now) > 0,
      () => _finish(end: true),
    );
    _load();
  }

  void _user() {
    if (book?.current == false && mounted) {
      _stop();
      Navigator.of(context)
          .popUntil((r) => r == ModalRoute.of(context) || r.isFirst);
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    _stop();
    OneTimer.forget(this);
    WidgetsBinding.instance.removeObserver(this);
    Auth.instance.removeListener(_user);
    super.dispose();
  }

  void _stop() {
    pulse?.cancel();
    refresh?.cancel();
    presence?.dispose();
    presence = null;
    if (sound && !widget.offline) unawaited(roomSoundStop());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (book == null) return;
    if (!active) {
      unawaited(book!.save());
      _ambient();
      unawaited(presence?.publish(0));
    } else {
      _tick();
      _broadcast();
      _ambient();
    }
  }

  Future<void> _load() async {
    final b = await CityBook.load();
    if (!mounted || !b.current) return;
    final old = b.run;
    if (old != null && !old.done && old.left(now) == 0) {
      await b.finish(now);
      _send(b);
    }
    if (!mounted) return;
    bool replace = widget.plan != null;
    if (replace && old != null && !old.done) {
      replace =
          await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('عندك جلسة بغداد'),
              content: const Text(
                'تكمّل الجلسة لو تحفظ الدقايق اللي درستها وتبدأ خطتك الجديدة؟',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('أكمّل جلستي'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('ابدأ الخطة'),
                ),
              ],
            ),
          ) ??
          false;
      if (replace) {
        await b.finish(now, end: true);
        _send(b);
      }
    }
    if (!mounted) return;
    final picked = StudyLog.instance.subject;
    final r = replace
        ? widget.plan!
        : b.run ??
              CityRun(picked, const [
                CityStep('جلسة تركيز', 25),
              ]);
    // not beside another timer: the plan waits for a tap
    if (replace && OneTimer.ok(cityKey)) r.start(now);
    sound = b.soundOn;
    b.run = r;
    if (replace) await b.save();
    if (!mounted || !b.current) return;
    setState(() {
      book = b;
      run = r;
    });
    if (!widget.offline) {
      _ambient();
      presence = CityPresence();
      refresh = Timer.periodic(const Duration(seconds: 35), (_) {
        if (active) _broadcast();
      });
      _broadcast();
    }
    pulse = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _send(CityBook b) {
    if (b.owner == null || widget.offline) return;
    unawaited(() async {
      await b.sync();
      if (!mounted || !b.current || book != b) return;
      await b.save();
      await StudyToday.instance.load();
    }());
  }

  Future<void> _broadcast() async {
    final p = presence;
    if (p == null || !active) return;
    final epoch = ++_epoch;
    await p.publish(studying ? now + run!.left(now) : 0);
    if (!mounted || !active || epoch != _epoch || reading) return;
    reading = true;
    final count = await p.read();
    reading = false;
    if (mounted && active && epoch == _epoch) setState(() => live = count);
  }

  void _ambient() {
    if (widget.offline) return;
    if (studying && sound && active) {
      unawaited(roomSoundPlay(book!.audio, volume: .53));
    } else if (sound) {
      unawaited(roomSoundStop());
    }
  }

  void _tick() {
    if (!mounted || closing || run == null || !run!.playing) return;
    if (run!.left(now) <= 0) {
      _finish();
      return;
    }
    if (active) setState(() {});
  }

  Future<void> _finish({bool end = false}) async {
    if (closing || run == null || finished) return;
    closing = true;
    final b = book!;
    await b.finish(now, end: end);
    closing = false;
    if (!mounted) return;
    _send(b);
    _ambient();
    _broadcast();
    setState(() {});
  }

  void _toggle() {
    final r = run!;
    if (closing || r.done) return;
    if (r.left(now) == 0) {
      _finish();
      return;
    }
    if (r.playing) {
      r.pause(now);
    } else {
      if (!r.step.rest && !OneTimer.ok(cityKey)) return;
      r.start(now);
    }
    setState(() {});
    unawaited(book!.save());
    _ambient();
    _broadcast();
  }

  Future<void> _end() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنهي الجلسة؟'),
        content: const Text('راح نحفظ دقايق الدراسة المكتملة فقط.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إنهاء وحفظ'),
          ),
        ],
      ),
    );
    if (mounted && ok == true) await _finish(end: true);
  }

  Future<void> _settings() async {
    final b = book!;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          void change(VoidCallback edit) {
            setState(edit);
            update(() {});
            _ambient();
            unawaited(b.save());
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('أجواء بغداد', style: _title),
                  const SizedBox(height: 10),
                  const Text('الخلفية', style: _body),
                  Wrap(
                    spacing: 7,
                    children: [
                      for (final (i, title) in const [
                        'بغداد',
                        'ليل دجلة',
                        'الفجر',
                      ].indexed)
                        ChoiceChip(
                          label: Text(title),
                          selected: b.theme == i,
                          onSelected: i == 0 || b.count >= (i == 1 ? 1 : 3)
                              ? (_) => change(() => b.theme = i)
                              : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('الصوت', style: _body),
                  Wrap(
                    spacing: 7,
                    children: [
                      for (final e in _soundNames.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: b.audio == e.key,
                          onSelected:
                              e.key == 'river' && b.count < 2 ||
                                  e.key == 'riverRain' && b.count < 4
                              ? null
                              : (_) => change(() {
                                  b.audio = e.key;
                                  sound = b.soundOn = true;
                                }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'الخلفيات والأصوات المقفلة تفتحها من صندوق اليوم. يشتغل الصوت أثناء الدراسة.',
                    style: _muted,
                  ),
                  const SizedBox(height: 16),
                  _primary('تم', () => Navigator.pop(c), symbol: Icons.check),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _round(String label, IconData icon, VoidCallback action) => IconButton(
    tooltip: label,
    onPressed: action,
    icon: Icon(icon, size: 23),
    style: IconButton.styleFrom(
      backgroundColor: const Color(0x6811263a),
      foregroundColor: _ivory,
      side: const BorderSide(color: Colors.white24),
      minimumSize: const Size.square(43),
    ),
  );
  Widget _cta(String label, IconData icon, VoidCallback action) =>
      FilledButton.icon(
        onPressed: action,
        icon: Icon(icon),
        label: FullText(
          label,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: _honey,
          foregroundColor: const Color(0xFF30220a),
          minimumSize: const Size(0, 55),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      );

  void _another(int minutes) {
    setState(() {
      run = book!.run = CityRun(run!.subject, [
        CityStep('جلسة تركيز', minutes),
      ]);
    });
  }

  Widget _bottom(CityRun r) {
    if (r.done) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            r.completed > 0
                ? 'عاشت إيدك! درست ${r.completed} دقيقة'
                : 'انتهت الجلسة',
            style: const TextStyle(
              color: _ivory,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (r.completed > 0)
                TextButton.icon(
                  onPressed: () => shareStudy(context, r.completed),
                  icon: const Icon(Icons.ios_share),
                  label: const Text('شارك الستوري'),
                  style: TextButton.styleFrom(foregroundColor: _ivory),
                ),
              TextButton(
                onPressed: () => _another(25),
                style: TextButton.styleFrom(foregroundColor: _ivory),
                child: const Text('جلسة جديدة'),
              ),
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: _cta('صندوق اليوم', Icons.card_giftcard, () {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(builder: (_) => const ChestPage()),
              );
            }),
          ),
        ],
      );
    }
    final standalone = r.steps.length == 1 && r.started == null;
    final label = r.playing
        ? 'إيقاف مؤقت'
        : r.started != null
        ? (r.step.rest ? 'كمّل الاستراحة' : 'كمّل الدراسة')
        : r.index == 0
        ? 'ابدأ الدراسة'
        : r.step.rest
        ? 'ابدأ الاستراحة'
        : 'ابدأ الفقرة';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (standalone)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final m in [25, 50, 90])
                TextButton(
                  onPressed: () => _another(m),
                  style: TextButton.styleFrom(
                    foregroundColor: r.step.minutes == m ? _honey : _ivory,
                  ),
                  child: Text(
                    '$m د',
                    style: TextStyle(
                      fontWeight: r.step.minutes == m
                          ? FontWeight.w900
                          : FontWeight.normal,
                      fontSize: 17,
                    ),
                  ),
                ),
            ],
          ),
        if (r.steps.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'الفقرة ${r.index + 1} من ${r.steps.length}   •   ${r.completed} د دراسة',
              style: const TextStyle(color: _ivory, fontSize: 14),
            ),
          ),
        Row(
          children: [
            _round('أجواء بغداد', Icons.tune_rounded, _settings),
            const SizedBox(width: 8),
            Expanded(
              child: _cta(
                label,
                r.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                _toggle,
              ),
            ),
            const SizedBox(width: 8),
            _round(
              sound ? 'كتم الصوت' : 'تشغيل الصوت',
              sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              () {
                setState(() => sound = book!.soundOn = !sound);
                unawaited(book!.save());
                if (sound) {
                  _ambient();
                } else if (!widget.offline) {
                  unawaited(roomSoundStop());
                }
              },
            ),
          ],
        ),
        if (!standalone)
          TextButton(
            onPressed: _end,
            style: TextButton.styleFrom(foregroundColor: _ivory),
            child: const Text('إنهاء وحفظ'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = run;
    if (r == null) {
      return const Scaffold(
        backgroundColor: Color(0xff031831),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final n = (r.left(now) + 999) ~/ 1000;
    String d(int n) => n.toString().padLeft(2, '0');
    final setup = !r.done && r.steps.length == 1 && r.started == null;
    return PopScope(
      canPop: !r.playing,
      onPopInvokedWithResult: (did, result) {
        if (!did && r.playing) {
          _toggle();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.maybePop(context);
          });
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xff021428),
        body: Stack(
          fit: StackFit.expand,
          children: [
            CityScene(
              playing: studying || r.done && r.completed > 0,
              live: live ?? 0,
              theme: book!.theme,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .38, .68, 1],
                  colors: [
                    Color(0x95000717),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xec040d15),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (c, b) {
                  final short = b.maxHeight < 660;
                  final width = math.min(b.maxWidth, 530.0);
                  return Center(
                    child: SizedBox(
                      width: width,
                      child: SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: b.maxHeight),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 7, 14, 12),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  children: [
                                    Row(
                                      children: [
                                        _round(
                                          'رجوع',
                                          Icons.arrow_back_rounded,
                                          () => Navigator.maybePop(context),
                                        ),
                                        const SizedBox(width: 6),
                                        const Expanded(
                                          child: FullText(
                                            cityTitle,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 23,
                                              color: _ivory,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 43),
                                      ],
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.circle,
                                          size: 9,
                                          color: live == null
                                              ? Colors.white38
                                              : const Color(0xff63ec9c),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            live == null
                                                ? 'العدد المباشر غير متاح'
                                                : '${arabicDigits(live!)} يدرسون هسه بمؤقّت بغداد',
                                            style: const TextStyle(
                                              fontSize: 14,
                                              color: _ivory,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (!r.done) ...[
                                      SizedBox(height: short ? 6 : 19),
                                      Text(
                                        '${d(n ~/ 60)}:${d(n % 60)}',
                                        textDirection: TextDirection.ltr,
                                        textScaler: TextScaler.noScaling,
                                        style: TextStyle(
                                          fontFamily: 'BaghdadClock',
                                          fontSize: math.min(
                                            width * .268,
                                            short ? 69.0 : 105.0,
                                          ),
                                          height: 1.06,
                                          color: _ivory,
                                          letterSpacing: -3,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      if (setup)
                                        TextButton.icon(
                                          onPressed: () async {
                                            final sub = await _pick(
                                              context,
                                              'المادة',
                                              studySubjects,
                                              r.subject,
                                              (s) => s,
                                            );
                                            if (mounted && sub != null) {
                                              setState(
                                                () => run = book!.run = CityRun(
                                                  sub,
                                                  r.steps,
                                                ),
                                              );
                                            }
                                          },
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                          ),
                                          label: Text(r.subject.isEmpty ? 'اختار المادة' : r.subject),
                                          style: TextButton.styleFrom(
                                            foregroundColor: _ivory,
                                          ),
                                        )
                                      else
                                        FullText(
                                          r.step.rest
                                              ? r.step.name
                                              : r.subject.isEmpty ? r.step.name : '${r.subject} • ${r.step.name}',
                                          maxLines: 2,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            color: _ivory,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 39,
                                          vertical: 10,
                                        ),
                                        child: LinearProgressIndicator(
                                          value:
                                              r.elapsed(now) /
                                              (r.step.minutes * 60000),
                                          minHeight: 4,
                                          backgroundColor: Colors.white24,
                                          color: _honey,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                _bottom(r),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
