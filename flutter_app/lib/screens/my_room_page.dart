import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/my_room.dart';
import '../widgets/my_room_scene.dart';
import '../widgets/my_room_sound/room_sound.dart';

// غرفتي (in the المؤقتات group of المزيد): a quiet room to study in, with
// rain on the window and a cat asleep on the desk; the more you study, the
// more the room fills. The timer is in data/my_room.dart, the drawing in
// widgets/my_room_scene.dart, the rain and the night in widgets/room_sound.

const _ink = Color(0xFF2A2018);
const _warm = Color(0xFFD9893A);
const _paper = Color(0xFFFBF6EE);
const _font = 'Tajawal';

class MyRoomPage extends StatefulWidget {
  /// For tests: the timer's clock, no account and no sound.
  final int Function()? clock;
  final bool offline;
  const MyRoomPage({super.key, this.clock, this.offline = false});
  @override
  State<MyRoomPage> createState() => _MyRoomPageState();
}

class _MyRoomPageState extends State<MyRoomPage> with WidgetsBindingObserver {
  late final RoomTimer timer = RoomTimer(
    clock: widget.clock,
    sync: !widget.offline,
  );
  bool _showing = false, _away = false;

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
    if (!widget.offline) unawaited(roomSoundStop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _away = s != AppLifecycleState.resumed;
    if (!_away) timer.resumed();
    _sound();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _sound();
    final a = timer.arrived;
    if (a != null && !_showing) {
      _showing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _newItem(a));
    }
  }

  /// The rain (or the night) plays softly while studying here.
  void _sound() {
    if (widget.offline) return;
    if (timer.running && timer.sound && !_away) {
      unawaited(roomSoundPlay(rain: timer.rain));
    } else {
      unawaited(roomSoundStop());
    }
  }

  Future<void> _newItem(RoomItem i) async {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _paper,
        icon: Text(i.icon, style: const TextStyle(fontSize: 46)),
        title: Text(
          'انضاف لغرفتك: ${i.name}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: _font, color: _ink),
        ),
        content: Text(
          'درست هنا ${roomSpan(i.at)} 💪 وأخذت $roomItemBonus نقاط هدية.\n'
          '${timer.next == null ? 'غرفتك صارت كاملة!' : 'الجاي: ${timer.next!.name}'}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _ink, height: 1.7),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _warm),
            onPressed: () => Navigator.pop(c),
            child: const Text('حلو، نكمل'),
          ),
        ],
      ),
    );
    timer.seen();
    _showing = false;
  }

  Future<void> _finish() async {
    if (timer.run == null) return;
    await timer.finish();
    if (!mounted) return;
    final l = timer.last;
    if (l == null || l.mins < 1) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: _paper,
        icon: const Icon(Icons.weekend_rounded, color: _warm, size: 44),
        title: Text(
          'درست ${roomSpan(l.mins)}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: _font, color: _ink),
        ),
        content: Text(
          [
            if (l.pts > 0) 'أخذت ${l.pts} نقطة',
            if (l.items.isNotEmpty)
              'انضاف لغرفتك: ${l.items.map((i) => i.name).join('، ')}',
            if (l.pts == 0 && l.items.isEmpty)
              'النقطة تحتاج $roomBlock دقايق دراسة، كمّل المرة الجاية 🙂',
          ].join('\n'),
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

  void _items() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: _paper,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'أغراض غرفتي',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: _font,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'درست هنا ${roomSpan(timer.mins)} · عندك ${timer.has.length} من ${roomItems.length}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF7A6A5A)),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: .8,
              children: [
                for (final i in roomItems)
                  _itemCard(i, timer.has.contains(i.id)),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              key: const Key('room-help'),
              onPressed: () {
                Navigator.pop(c);
                _info();
              },
              icon: const Icon(Icons.help_outline_rounded),
              label: const Text('شلون يشتغل؟'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _itemCard(RoomItem i, bool got) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: got ? Colors.white : const Color(0xFFF0E8DC),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: got ? const Color(0xFFE8C89A) : const Color(0xFFE2D8C8),
      ),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Opacity(
            opacity: got ? 1 : .3,
            child: Text(i.icon, style: const TextStyle(fontSize: 30)),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: 86,
            child: Text(
              i.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: got ? _ink : const Color(0xFF9A8A7A),
              ),
            ),
          ),
          Text(
            got ? '✓ عندك' : '🔒 ${roomSpan(i.at)}',
            style: TextStyle(
              fontSize: 10.5,
              color: got ? const Color(0xFF3E8A4A) : const Color(0xFF9A8A7A),
            ),
          ),
        ],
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
              const Text(
                '🪔 تدرس، الضوّاية تشتغل والبزونة تنام على المكتب. توكف، تكعد تباوعلك.\n'
                '🌧️ اختار الجو: مطر على الشباك، لو سما صافية. والصوت يشتغل وانت تدرس.\n'
                '🌅 الوقت حقيقي: الصبح الشمس، والليل أضوية بغداد من الشباك.\n'
                '🛋️ كل ما تدرس أكثر، ينضاف شي جديد لغرفتك: چاي، نبتة، بزونة، رف كتب، زولية…\n'
                '⏱️ المؤقت يعد عادي. توكفه وقت ما تريد، ولو طلعت من التطبيق يبقى يعد.',
              ),
              const SizedBox(height: 10),
              const Text(
                'النقاط',
                style: TextStyle(
                  fontFamily: _font,
                  fontWeight: FontWeight.w800,
                  color: _warm,
                  fontSize: 16,
                ),
              ),
              Text(
                '• كل $roomBlock دقايق = نقطة (أكثر شي $roomDayCap باليوم).\n'
                '• كل غرض جديد بغرفتك = $roomItemBonus نقاط هدية.\n'
                '• الجلسة الوحدة تعد لحد ${roomMaxMins ~/ 60} ساعات.\n'
                '• غرفتك محفوظة بحسابك، ما تضيع لو بدّلت تلفونك.',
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
    final next = timer.next;
    return Scaffold(
      backgroundColor: const Color(0xFF2A2018),
      body: Stack(
        children: [
          Positioned.fill(
            child: MyRoomScene(
              has: timer.has,
              studying: timer.running,
              rain: timer.rain,
              bottom: r == null ? 200 : 290,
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
                              'غرفتي',
                              style: TextStyle(
                                fontFamily: _font,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                            Text(
                              next == null
                                  ? 'غرفتك كاملة 🎉'
                                  : 'الجاي: ${next.icon} ${next.name}',
                              key: const Key('room-next'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF7A5A3A),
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
                      key: const Key('room-rain'),
                      tooltip: timer.rain ? 'خلّيها صافية' : 'خلّيها تمطر',
                      onPressed: () => timer.setRain(!timer.rain),
                      icon: Icon(
                        timer.rain
                            ? Icons.water_drop_rounded
                            : Icons.nights_stay_rounded,
                        color: _ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _glass(
                    IconButton(
                      key: const Key('room-sound'),
                      tooltip: timer.sound ? 'اسكت الصوت' : 'شغّل الصوت',
                      onPressed: () => timer.setSound(!timer.sound),
                      icon: Icon(
                        timer.sound
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        color: _ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _glass(
                    IconButton(
                      key: const Key('room-items'),
                      tooltip: 'أغراض غرفتي',
                      onPressed: _items,
                      icon: const Icon(Icons.chair_rounded, color: _ink),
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
      color: const Color(0xD9FBF6EE),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );

  Widget _panel(RoomRun? r) => Container(
    width: double.infinity,
    constraints: const BoxConstraints(maxWidth: 560),
    margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: _paper,
      borderRadius: BorderRadius.circular(24),
      boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 24)],
    ),
    child: SafeArea(
      top: false,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: r == null ? _idle() : _running(r),
      ),
    ),
  );

  Widget _nextBar() {
    final n = timer.next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                n == null
                    ? 'غرفتك كاملة، كل الأغراض عندك ✨'
                    : 'باقي ${roomSpan(n.at - timer.mins)} وينضاف: ${n.icon} ${n.name}',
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
              '${timer.has.length}/${roomItems.length}',
              style: const TextStyle(color: _warm, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: timer.toNext,
            minHeight: 8,
            backgroundColor: const Color(0xFFEDE3D4),
            color: _warm,
          ),
        ),
      ],
    );
  }

  Widget _idle() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _nextBar(),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: Text(
              timer.mins == 0
                  ? 'غرفة هادئة، بس إنت والدراسة'
                  : 'درست هنا ${roomSpan(timer.mins)}',
              style: const TextStyle(color: Color(0xFF7A6A5A), fontSize: 12.5),
            ),
          ),
          Text(
            'نقاط اليوم ${timer.dayPts}/$roomDayCap',
            style: const TextStyle(color: Color(0xFF9A8A7A), fontSize: 12),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('room-start'),
        style: FilledButton.styleFrom(
          backgroundColor: _warm,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        onPressed: timer.start,
        icon: const Icon(Icons.menu_book_rounded),
        label: const Text('ابدأ الدراسة'),
      ),
    ],
  );

  Widget _running(RoomRun r) {
    final e = r.elapsed(timer.now);
    final full = timer.full;
    final cat = timer.has.contains('cat');
    final status = full
        ? 'وصلت ${roomMaxMins ~/ 60} ساعات: خلّص الجلسة وارتاح شوية'
        : r.running
        ? (cat ? 'البزونة نايمة… لا تصحّيها 🤫' : 'الغرفة هادئة، ركّز 📖')
        : (cat ? 'البزونة صحت تباوعلك 👀' : 'متوقف مؤقتاً ☕');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          roomClock(e),
          key: const Key('room-clock'),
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
          key: const Key('room-status'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: r.running ? _warm : const Color(0xFF9A8A7A),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        _nextBar(),
        const SizedBox(height: 4),
        Text(
          'هالجلسة: ${r.got} نقطة',
          key: const Key('room-got'),
          style: const TextStyle(color: Color(0xFF7A6A5A), fontSize: 12),
        ),
        if (!Auth.instance.signedIn)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'سجّل دخولك حتى تنحسب النقاط وتنحفظ غرفتك بحسابك',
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
                  key: const Key('room-pause'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: const BorderSide(color: Color(0xFFD9C4A4)),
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
                key: const Key('room-finish'),
                style: FilledButton.styleFrom(
                  backgroundColor: _warm,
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
