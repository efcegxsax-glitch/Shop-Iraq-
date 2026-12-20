import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/shan.dart';
import '../widgets/shan_scene.dart';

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
  const ShanPage({super.key, this.clock, this.offline = false});
  @override
  State<ShanPage> createState() => _ShanPageState();
}

class _ShanPageState extends State<ShanPage> with WidgetsBindingObserver {
  late final ShanTimer timer = ShanTimer(
    clock: widget.clock,
    sync: !widget.offline,
  );
  bool _celebrating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer.addListener(_changed);
    unawaited(timer.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer.removeListener(_changed);
    timer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) timer.resumed();
  }

  void _changed() {
    if (!mounted) return;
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
        icon: const Text('🎉', style: TextStyle(fontSize: 44)),
        title: Text(
          'خلص ${st.name}!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: _font, color: _ink),
        ),
        content: Text(
          'بنيته بـ$shanHouse طابوقة، يعني ${shanHouse * shanBrickMins ~/ 60} ساعة دراسة 💪\n'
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
              ? 'حطيت ${l.bricks} طابوقة وأخذت ${l.pts} نقطة 🧱\n'
                    'بيتك صار ${timer.inHouse} من $shanHouse'
              : 'الطابوقة تحتاج $shanBrickMins دقايق دراسة، كمّل المرة الجاية 🙂',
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
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'شارعي',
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
        ),
      ),
    ),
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
                '🧱 كل $shanBrickMins دقايق دراسة = طابوقة تنحط ببيتك.\n'
                '🏠 البيت يحتاج $shanHouse طابوقة (${shanHouse * shanBrickMins ~/ 60} ساعات دراسة). يطلع طابق طابق: '
                'الأرضي، الثاني، الشناشيل، السطح والفانوس.\n'
                '🏘️ من يخلص ينضاف لشارعك وتبدي بيت جديد: بغدادي، بصراوي، موصلي…\n'
                '⏱️ المؤقت يعد عادي. توقفه وقت ما تريد، ولو طلعت من التطبيق يبقى يعد.\n'
                '🌅 السما تمشي ويّا الوقت الحقيقي: الصبح، العصر، الغروب، والليل تضوي الشبابيك.',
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
  Widget build(BuildContext context) {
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
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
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
                      icon: const Icon(
                        Icons.holiday_village_rounded,
                        color: _ink,
                      ),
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
              ),
            ),
          ),
          Align(alignment: Alignment.bottomCenter, child: _panel(r)),
        ],
      ),
    );
  }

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
        onPressed: timer.start,
        icon: const Icon(Icons.construction_rounded),
        label: Text(timer.all == 0 ? 'ابدأ البناء' : 'كمّل البناء'),
      ),
    ],
  );

  Widget _running(ShanRun r) {
    final e = r.elapsed(timer.now);
    final full = timer.full;
    final left = timer.msToBrick;
    final status = full
        ? 'وصلت ${shanMaxMins ~/ 60} ساعات: خلّص الجلسة وارتاح شوية'
        : r.running
        ? 'تبني ${shanStage(timer.progress)} 🔨'
        : 'متوقف مؤقتاً، العمال يرتاحون ☕';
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
                  icon: Icon(
                    r.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(r.running ? 'إيقاف مؤقت' : 'كمّل'),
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
                icon: const Icon(Icons.check_rounded),
                label: const Text('خلّصت'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
