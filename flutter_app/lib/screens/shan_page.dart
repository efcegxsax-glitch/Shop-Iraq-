import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/glyphs.dart';
import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/shan.dart';
import '../data/shan_street.dart';
import '../widgets/shan_scene.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile;
import '../widgets/float_clock.dart';
import '../data/study_block.dart';
import '../widgets/block_bits.dart';

// شناشيل (in the المؤقتات group of المزيد): study and an old Iraqi house
// goes up, a brick every 10 minutes; finished houses make your street.
// The timer and the bricks are in data/shan.dart, the drawing in
// widgets/shan_scene.dart.

const _ink = Color(0xFF3B2412);
const _clay = Color(0xFFC0622B);
const _paper = Color(0xFFFFF8EC);
const _font = 'Tajawal';

class ShanPage extends StatefulWidget {
  /// For tests: the timer's clock, and no account.
  final int Function()? clock;
  final bool offline;

  /// For tests: a street already open.
  final ShanStreet? street;
  const ShanPage({super.key, this.clock, this.offline = false, this.street});
  @override
  State<ShanPage> createState() => _ShanPageState();
}

class _ShanPageState extends State<ShanPage>
    with KeepScreenOn<ShanPage>, WidgetsBindingObserver {
  late final ShanTimer timer = ShanTimer(
    clock: widget.clock,
    sync: !widget.offline,
  );
  bool _celebrating = false;

  /// The shared street I live in (null: my own street only).
  ShanStreet? street;
  Timer? _beat;
  (int, bool)? _sent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer.addListener(_changed);
    unawaited(timer.load());
    if (widget.street != null) {
      _use(widget.street!);
    } else if (!widget.offline) {
      unawaited(
        ShanStreet.mine().then((sid) {
          if (sid != null && mounted && street == null) _use(ShanStreet(sid));
        }),
      );
    }
    // the heartbeat: friends see me building while it keeps coming
    _beat = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_building) _sync(force: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer.removeListener(_changed);
    _beat?.cancel();
    final s = street;
    if (s != null) {
      s.removeListener(_streetChanged);
      if (widget.street == null) s.dispose();
    }
    timer.dispose();
    super.dispose();
  }

  bool get _building {
    final r = timer.run;
    return r != null && r.running && !timer.full;
  }

  void _use(ShanStreet s) {
    street = s;
    _sent = null;
    s.addListener(_streetChanged);
    s.start();
    if (mounted) setState(() {});
  }

  void _drop() {
    final s = street;
    if (s == null) return;
    s.removeListener(_streetChanged);
    if (widget.street == null) s.dispose();
    street = null;
    if (mounted) setState(() {});
  }

  void _streetChanged() {
    final s = street;
    if (s == null || !mounted) return;
    if (s.gone || (s.loaded && !s.inside)) {
      final gone = s.gone;
      _drop();
      unawaited(ShanStreet.remember(null));
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(gone ? 'الشارع انتهى' : 'طلعت من الشارع')),
      );
      return;
    }
    _sync();
    setState(() {});
  }

  /// Tells the street my bricks and whether I build, when they change.
  void _sync({bool force = false}) {
    final s = street;
    if (s == null || !s.loaded || !s.inside) return;
    final now = (timer.all, _building);
    if (!force && now == _sent) return;
    _sent = now;
    unawaited(
      s.beat(
        all: now.$1,
        on: now.$2,
        week: shanWeek(timer.now),
        weekBricks: timer.thisWeek,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) timer.resumed();
  }

  void _changed() {
    if (!mounted) return;
    _sync();
    setState(() {});
    final f = timer.finished;
    if (f != null && !_celebrating) {
      _celebrating = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate(f));
    }
  }

  Future<void> _celebrate(int count) async {
    final st = shanStyleOf(count - 1);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _paper,
        icon: cheer(44),
        title: Text(
          'خلص ${st.name}!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: _font, color: _ink),
        ),
        content: Text(
          'بنيته بـ$shanHouse طابوقة، يعني ${shanHouse * shanBrickMins ~/ 60} ساعة دراسة\n'
          'انضاف لشارعك وأخذت $shanHouseBonus نقطة هدية.\n'
          'البيت الجاي: ${shanStyleOf(count).name}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _ink, height: 1.7),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _clay),
            onPressed: () => Navigator.pop(c),
            child: const Text('يلا نكمل'),
          ),
        ],
      ),
    );
    timer.seen();
    _celebrating = false;
  }

  Future<void> _finish() async {
    final r = timer.run;
    if (r == null) return;
    await timer.finish();
    if (!mounted) return;
    final l = timer.last;
    if (l == null || l.mins < 1) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _paper,
        icon: const Icon(Icons.home_work_rounded, color: _clay, size: 44),
        title: Text(
          'درست ${l.mins} دقيقة',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: _font, color: _ink),
        ),
        content: Text(
          l.bricks > 0
              ? 'حطيت ${l.bricks} طابوقة وأخذت ${l.pts} نقطة\n'
                    'بيتك صار ${timer.inHouse} من $shanHouse'
              : 'الطابوقة تحتاج $shanBrickMins دقايق دراسة، كمّل المرة الجاية',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _ink, height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  void _street() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: _paper,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => _StreetSheet(page: this),
  );

  Future<String> _myName() async {
    final u = await MyProfile.get();
    final n = '${u['fullName'] ?? ''}'.trim();
    return n.isEmpty ? 'طالب' : n.split(RegExp(r'\s+')).take(2).join(' ');
  }

  Future<bool> _signedIn() async {
    if (Auth.instance.signedIn) return true;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return Auth.instance.signedIn;
  }

  Widget _myHouses() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'بيوتي',
        style: TextStyle(
          fontFamily: _font,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: _ink,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        timer.house == 0
            ? 'بعدك ما خلصت بيت، أول بيت يطلع هنا'
            : 'خلصت ${timer.house} ${timer.house == 1 ? 'بيت' : 'بيوت'} · ${timer.all} طابوقة · ${timer.all * shanBrickMins ~/ 60} ساعة دراسة',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFF7A5A3A)),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 150,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (var i = 0; i <= timer.house; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 110,
                        height: 118,
                        child: ShanScene(
                          house: i,
                          progress: i < timer.house ? 1 : timer.progress,
                          finished: 0,
                          working: false,
                          laid: 0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      i < timer.house ? shanStyleOf(i).name : 'تبنيه هسه',
                      style: const TextStyle(fontSize: 11, color: _ink),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );

  void _info() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: _paper,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: DefaultTextStyle(
          style: const TextStyle(color: _ink, height: 1.7),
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
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '• كل $shanBrickMins دقايق دراسة = طابوقة تنحط ببيتك.\n'
                '• البيت يحتاج $shanHouse طابوقة (${shanHouse * shanBrickMins ~/ 60} ساعات دراسة). يطلع طابق طابق: '
                'الأرضي، الثاني، الشناشيل، السطح والفانوس.\n'
                '• من يخلص ينضاف لشارعك وتبدي بيت جديد: بغدادي، بصراوي، موصلي…\n'
                '• المؤقت يعد عادي. توقفه وقت ما تريد، ولو طلعت من التطبيق يبقى يعد.\n'
                '• السما تمشي ويّا الوقت الحقيقي: الصبح، العصر، الغروب، والليل تضوي الشبابيك.',
              ),
              const SizedBox(height: 10),
              const Text(
                'النقاط',
                style: TextStyle(
                  fontFamily: _font,
                  fontWeight: FontWeight.w800,
                  color: _clay,
                  fontSize: 16,
                ),
              ),
              Text(
                '• كل طابوقة = نقطة (أكثر شي $shanDayCap باليوم).\n'
                '• كل بيت يخلص = $shanHouseBonus نقطة هدية.\n'
                '• الجلسة الوحدة تعد لحد ${shanMaxMins ~/ 60} ساعات.\n'
                '• بيتك محفوظ بحسابك، ما يضيع لو بدّلت تلفونك.',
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
      icon: AkArt.shanasheel,
      title: 'الشناشيل',
      clock: shanClock(timer.run?.elapsed(timer.now) ?? 0),
      running: timer.run?.running ?? false,
      color: const Color(0xFFD98C5F),
      sub: (timer.run?.running ?? false) ? 'بيتك ينبني' : 'متوقف مؤقتاً',
    ),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final r = timer.run;
    final st = timer.style;
    return Scaffold(
      backgroundColor: const Color(0xFFF3DCB2),
      body: Stack(
        children: [
          Positioned.fill(
            child: ShanScene(
              house: timer.house,
              progress: timer.progress,
              finished: timer.house,
              working: r != null && r.running && !timer.full,
              laid: timer.all,
              bottom: r == null ? 200 : 300,
              neighbors: street?.neighbors ?? const [],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _topBar(st),
                  if (street != null && street!.loaded) _streetPill(street!),
                ],
              ),
            ),
          ),
          Align(alignment: Alignment.bottomCenter, child: _panel(r)),
        ],
      ),
    );
  }

  Widget _streetPill(ShanStreet s) {
    final w = s.working;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: w > 0 ? const Color(0xF2FFE2B0) : const Color(0xCCFFF8EC),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: const Key('shan-street-pill'),
          borderRadius: BorderRadius.circular(20),
          onTap: _street,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Text(
              '${s.name} · ${s.mates.length} بيوت'
              '${w > 0 ? ' · $w يبنون هسه' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(ShanStyle st) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _glass(
        IconButton(
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back, color: _ink),
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: _glass(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'شناشيل',
                  style: TextStyle(
                    fontFamily: _font,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                Text(
                  '${st.name} · ${timer.inHouse}/$shanHouse طابوقة',
                  key: const Key('shan-house'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF7A4A1A),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(width: 6),
      _glass(
        IconButton(
          key: const Key('shan-street'),
          tooltip: 'شارعي',
          onPressed: _street,
          icon: const Icon(Icons.holiday_village_rounded, color: _ink),
        ),
      ),
      const SizedBox(width: 6),
      _glass(
        IconButton(
          tooltip: 'شلون يشتغل؟',
          onPressed: _info,
          icon: const Icon(Icons.help_outline_rounded, color: _ink),
        ),
      ),
    ],
  );

  Widget _glass(Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xCCFFF8EC),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );

  Widget _panel(ShanRun? r) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(maxWidth: 560),
    margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: _paper,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFFE9D2AD)),
      boxShadow: const [BoxShadow(color: Color(0x557A4A1A), blurRadius: 24)],
    ),
    child: SafeArea(
      top: false,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: r == null ? _idle() : _running(r),
      ),
    ),
  );

  Widget _houseBar() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Icon(Icons.foundation_rounded, color: _clay, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'تبني: ${shanStage(timer.progress)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '${(timer.progress * 100).round()}%',
            style: const TextStyle(color: _clay, fontWeight: FontWeight.w800),
          ),
        ],
      ),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: timer.progress,
          minHeight: 8,
          backgroundColor: const Color(0xFFECDCC0),
          color: _clay,
        ),
      ),
    ],
  );

  Widget _idle() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _houseBar(),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: Text(
              'باقي ${shanHouse - timer.inHouse} طابوقة (${((shanHouse - timer.inHouse) * shanBrickMins / 60).toStringAsFixed(1)} ساعة) ويخلص',
              style: const TextStyle(color: Color(0xFF7A5A3A), fontSize: 12.5),
            ),
          ),
          Text(
            'نقاط اليوم ${timer.dayPts}/$shanDayCap',
            style: const TextStyle(color: Color(0xFF9A7A5A), fontSize: 12),
          ),
        ],
      ),
      const SizedBox(height: 12),
      BlockPicker(
        value: BlockLen.last,
        keys: 'shan-len',
        color: _clay,
        ink: _ink,
        onPick: (m) => setState(() => unawaited(BlockLen.pick(m))),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        key: const Key('shan-start'),
        style: FilledButton.styleFrom(
          backgroundColor: _clay,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        onPressed: () => timer.start(minutes: BlockLen.last),
        icon: const Icon(Icons.construction_rounded),
        label: Text(timer.all == 0 ? 'ابدأ البناء' : 'كمّل البناء'),
      ),
    ],
  );

  Widget _running(ShanRun r) {
    final e = r.elapsed(timer.now);
    final full = timer.full;
    final left = timer.msToBrick;
    final ended = timer.ended;
    final status = ended
        ? blockEndedText(r.goal)
        : full
        ? 'وصلت ${shanMaxMins ~/ 60} ساعات: خلّص الجلسة وارتاح شوية'
        : r.running
        ? 'تبني ${shanStage(timer.progress)}'
        : 'متوقف مؤقتاً، العمال يرتاحون';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          shanClock(e),
          key: const Key('shan-clock'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: _font,
            fontSize: 46,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: r.running ? _ink : const Color(0xFF9A8A7A),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          status,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: r.running ? _clay : const Color(0xFF9A8A7A),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        if (!full) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: timer.toBrick,
              minHeight: 7,
              backgroundColor: const Color(0xFFECDCC0),
              color: const Color(0xFFE08A3C),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'الطابوقة الجاية بعد ${shanClock(left).replaceFirst('00:', '')}',
                  style: const TextStyle(
                    color: Color(0xFF7A5A3A),
                    fontSize: 12,
                  ),
                ),
              ),
              Text(
                'هالجلسة: ${r.laid} طابوقة',
                key: const Key('shan-laid'),
                style: const TextStyle(
                  color: _clay,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        _houseBar(),
        if (!Auth.instance.signedIn)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'سجّل دخولك حتى تنحسب النقاط وينحفظ بيتك بحسابك',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF2F6FDE), fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (!full)
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('shan-pause'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: const BorderSide(color: Color(0xFFC9A476)),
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
                key: const Key('shan-finish'),
                style: FilledButton.styleFrom(
                  backgroundColor: _clay,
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

/// The street sheet: make a street or move into a friend's, then see who
/// lives there, who is building now, share the number, or leave.
class _StreetSheet extends StatefulWidget {
  final _ShanPageState page;
  const _StreetSheet({required this.page});
  @override
  State<_StreetSheet> createState() => _StreetSheetState();
}

class _StreetSheetState extends State<_StreetSheet> {
  final code = TextEditingController();
  bool busy = false;
  String? error;

  _ShanPageState get page => widget.page;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (busy || !await page._signedIn()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final name = await page._myName();
    final sid = await ShanStreet.create(
      'شارع ${name.split(' ').first}',
      name,
      page.timer.all,
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (sid == null) {
      setState(() => error = 'ما انسوى الشارع، تأكد من النت');
      return;
    }
    page._use(ShanStreet(sid));
    setState(() {});
  }

  Future<void> _join() async {
    final sid = code.text.replaceAll(RegExp(r'\D'), '');
    if (busy || !await page._signedIn()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final why = await ShanStreet.join(
      sid,
      await page._myName(),
      page.timer.all,
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (why != null) {
      setState(() => error = why);
      return;
    }
    code.clear();
    page._use(ShanStreet(sid));
    setState(() {});
  }

  Future<void> _leave(ShanStreet s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تطلع من الشارع؟'),
        content: const Text(
          'بيتك وطابوقك يبقون إلك، بس أصدقائك ما يشوفوك تبني ويّاهم.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('أبقى'),
          ),
          TextButton(
            key: const Key('shan-leave-yes'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('أطلع'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    page._drop();
    await s.leave();
    if (mounted) setState(() {});
  }

  Future<void> _share(ShanStreet s) => SharePlus.instance.share(
    ShareParams(
      text:
          'تعال ابني بيتك بشارعي «${s.name}» بأكاديمي\n'
          'رقم الشارع: ${s.sid}\n'
          'افتح شناشيل ← زر الشارع واكتب الرقم.',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = page.street;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: s == null
            ? _lobby()
            : ListenableBuilder(listenable: s, builder: (_, _) => _inside(s)),
      ),
    );
  }

  Widget _title(String t) => Text(
    t,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontFamily: _font,
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: _ink,
    ),
  );

  Widget _lobby() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('شارع الأصدقاء'),
      const SizedBox(height: 4),
      const Text(
        'سوّي شارع وادعي أصدقائك، كل واحد يبني بيته جنب الثاني. '
        'من يدرس أحد، الكل يشوفه يبني هسه',
        textAlign: TextAlign.center,
        style: TextStyle(color: Color(0xFF7A5A3A), height: 1.6),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('shan-street-new'),
        style: FilledButton.styleFrom(
          backgroundColor: _clay,
          minimumSize: const Size.fromHeight(48),
        ),
        onPressed: busy ? null : _create,
        icon: const Icon(Icons.add_home_work_rounded),
        label: const Text('سوّي شارع جديد'),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('shan-street-code'),
              controller: code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                counterText: '',
                hintText: 'رقم شارع صديقك',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const Key('shan-street-join'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              minimumSize: const Size(84, 48),
            ),
            onPressed: busy ? null : _join,
            child: const Text('ادخل'),
          ),
        ],
      ),
      if (busy)
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Center(child: CircularProgressIndicator()),
        ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFC0392B)),
          ),
        ),
      const Divider(height: 28),
      page._myHouses(),
    ],
  );

  Widget _inside(ShanStreet s) {
    final now = s.now;
    final mates = s.mates;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(s.name),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'رقم الشارع: ',
              style: TextStyle(color: Colors.brown.shade400),
            ),
            SelectableText(
              s.sid,
              key: const Key('shan-street-sid'),
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _clay,
                letterSpacing: 2,
              ),
            ),
            IconButton(
              tooltip: 'انسخ',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: s.sid));
                ScaffoldMessenger.maybeOf(
                  context,
                )?.showSnackBar(const SnackBar(content: Text('تم نسخ الرقم')));
              },
              icon: const Icon(Icons.copy_rounded, size: 20),
            ),
            IconButton(
              tooltip: 'شارك',
              onPressed: () => _share(s),
              icon: const AkIcon(Icons.share_rounded, size: 20),
            ),
          ],
        ),
        Text(
          '${mates.length} من $shanStreetMax بيوت'
          '${s.working > 0 ? ' · ${s.working} يبنون هسه' : ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF7A5A3A), fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        _rank(s, now),
        const SizedBox(height: 10),
        for (final m in mates) _mate(s, m, now),
        const SizedBox(height: 8),
        TextButton.icon(
          key: const Key('shan-street-leave'),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFFB03A2E)),
          onPressed: () => _leave(s),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('اطلع من الشارع'),
        ),
        const Divider(height: 24),
        page._myHouses(),
      ],
    );
  }

  /// This week's ranking: who laid the most bricks since Saturday.
  Widget _rank(ShanStreet s, int now) {
    int week(ShanMate m) => m.uid == s.me ? page.timer.thisWeek : m.weekAt(now);
    final rank = [...s.mates]
      ..sort((a, b) {
        final d = week(b) - week(a);
        return d != 0 ? d : b.all - a.all;
      });
    final top = week(rank.first);
    return Container(
      key: const Key('shan-week-rank'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF0CF), Color(0xFFFBE0B4)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6B866)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.emoji_events_rounded,
                size: 20,
                color: Color(0xFFD9A21B),
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'ترتيب هالأسبوع',
                  style: TextStyle(
                    fontFamily: _font,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: _ink,
                  ),
                ),
              ),
              Text(
                'يبدي من السبت',
                style: TextStyle(color: Color(0xFF9A7A5A), fontSize: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (top == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'بعد محد حط طابوقة هالأسبوع، كون الأول',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF7A5A3A), fontSize: 12.5),
              ),
            )
          else
            for (var i = 0; i < rank.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: i < 3 && week(rank[i]) > 0
                          ? Center(child: medal(i + 1, 22))
                          : Text(
                              '${i + 1}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF9A7A5A),
                              ),
                            ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        rank[i].uid == s.me ? 'أنت' : rank[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _ink,
                          fontWeight: rank[i].uid == s.me
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 70,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: top == 0 ? 0 : week(rank[i]) / top,
                          minHeight: 5,
                          backgroundColor: const Color(0x33C0622B),
                          color: _clay,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 58,
                      child: Text(
                        '${week(rank[i])} طابوقة',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: _clay,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _mate(ShanStreet s, ShanMate m, int now) {
    final me = m.uid == s.me;
    final w = me ? page._building : m.workingAt(now);
    final all = me ? page.timer.all : m.all;
    final p = (all % shanHouse) / shanHouse;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: w ? const Color(0xFFFFEBC8) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: w ? const Color(0xFFE6A54A) : const Color(0xFFEAD9BC),
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 52,
              height: 52,
              child: ShanScene(
                house: all ~/ shanHouse,
                progress: p,
                finished: 0,
                working: w,
                laid: 0,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${m.name}${me ? ' (أنت)' : ''}'
                  '${m.uid == s.meta['host'] ? ' · صاحب الشارع' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${shanStyleOf(all ~/ shanHouse).name} · ${all % shanHouse}/$shanHouse'
                  '${all >= shanHouse ? ' · خلّص ${all ~/ shanHouse}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF7A5A3A),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: p,
                    minHeight: 5,
                    backgroundColor: const Color(0xFFECDCC0),
                    color: _clay,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (w)
            const Text(
              'يبني هسه',
              style: TextStyle(
                color: _clay,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            )
          else if (s.isHost && !me)
            IconButton(
              tooltip: 'طلّعه من الشارع',
              visualDensity: VisualDensity.compact,
              onPressed: () => s.remove(m.uid),
              icon: const Icon(Icons.person_remove_alt_1_outlined, size: 20),
            ),
        ],
      ),
    );
  }
}
