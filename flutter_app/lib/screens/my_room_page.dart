import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/my_room.dart';
import '../data/room_hall.dart';
import '../data/study_block.dart';
import '../widgets/block_bits.dart';
import '../widgets/common.dart' show appOnScreen;
import '../widgets/my_room_scene.dart';
import '../widgets/my_room_sound/room_sound.dart';
import '../widgets/room_people.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile;
import '../widgets/float_clock.dart';

// غرفتي (in the المؤقتات group of المزيد): a quiet room to study in. The
// student picks the weather (clear, rain, a thunderstorm), the time of the
// sky and the lights; the more they study, the more the room fills. In the
// big room (a huge window, one long table) friends sit and study together
// and write to each other. The timer is in data/my_room.dart, the big room
// in data/room_hall.dart, the drawing in widgets/my_room_scene.dart and
// widgets/room_people.dart, the sounds in widgets/my_room_sound.

const _ink = Color(0xFF2A2018);
const _warm = Color(0xFFD9893A);
const _paper = Color(0xFFFBF6EE);
const _muted = Color(0xFF7A6A5A);
const _font = 'Tajawal';

class MyRoomPage extends StatefulWidget {
  /// For tests: the timer's clock, no account and no sound.
  final int Function()? clock;
  final bool offline;

  /// For tests: a big room to be in.
  final RoomHall? hall;
  const MyRoomPage({super.key, this.clock, this.offline = false, this.hall});
  @override
  State<MyRoomPage> createState() => _MyRoomPageState();
}

class _MyRoomPageState extends State<MyRoomPage>
    with KeepScreenOn<MyRoomPage>, WidgetsBindingObserver {
  late final RoomTimer timer = RoomTimer(
    clock: widget.clock,
    sync: !widget.offline,
  );
  bool _showing = false, _away = false;

  /// The big room I'm in (null: none), and whether it is the one shown.
  RoomHall? hall;
  bool _inHall = false;
  Timer? _beat;
  (bool, String)? _sent;
  String _name = 'طالب';

  /// Watching: the buttons, clock and panel are hidden, only the room shows.
  bool _view = false, _hint = false;

  /// A short screen (a split screen): the panel keeps just the clock and
  /// the buttons.
  bool _short = false;

  /// The phone has the floating window (Android).
  bool _canFloat = false;
  Timer? _hintOff;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer.addListener(_changed);
    unawaited(timer.load());
    unawaited(
      FloatClock.can().then((c) {
        if (mounted && c) setState(() => _canFloat = true);
      }),
    );
    if (widget.hall != null) {
      _use(widget.hall!, show: true);
    } else if (!widget.offline) {
      unawaited(_myName().then((n) => _name = n));
      unawaited(
        RoomHall.mine().then((hid) {
          if (hid != null && mounted && hall == null) _use(RoomHall(hid));
        }),
      );
    }
    // the heartbeat: friends see me at the table while it keeps coming
    _beat = Timer.periodic(const Duration(seconds: 60), (_) {
      _sync(force: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer.removeListener(_changed);
    _beat?.cancel();
    _hintOff?.cancel();
    if (_view && !kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    final h = hall;
    if (h != null) {
      h.removeListener(_hallChanged);
      if (widget.hall == null) {
        unawaited(h.away(name: _name, look: timer.look));
        h.dispose();
      }
    }
    timer.dispose();
    if (!widget.offline) unawaited(roomSoundStop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // beside YouTube or WhatsApp in a split screen: still here, the rain
    // keeps going
    _away = !appOnScreen(s);
    if (s == AppLifecycleState.resumed) timer.resumed();
    _sound();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _sound();
    _sync();
    final a = timer.arrived;
    if (a != null && !_showing) {
      _showing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _newItem(a));
    }
  }

  Future<String> _myName() async {
    try {
      final u = await MyProfile.get();
      final n = '${u['fullName'] ?? ''}'.trim();
      return n.isEmpty ? 'طالب' : n.split(RegExp(r'\s+')).take(2).join(' ');
    } catch (_) {
      return 'طالب';
    }
  }

  Future<bool> _signedIn() async {
    if (Auth.instance.signedIn) return true;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return Auth.instance.signedIn;
  }

  // ----------------------------------------------------------- the big room

  void _use(RoomHall h, {bool show = true}) {
    hall = h;
    _sent = null;
    _inHall = show;
    h.addListener(_hallChanged);
    h.start();
    if (mounted) setState(() {});
  }

  void _drop() {
    final h = hall;
    if (h == null) return;
    h.removeListener(_hallChanged);
    if (widget.hall == null) h.dispose();
    hall = null;
    _inHall = false;
    if (mounted) setState(() {});
  }

  void _hallChanged() {
    final h = hall;
    if (h == null || !mounted) return;
    if (h.gone) {
      _drop();
      unawaited(RoomHall.remember(null));
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('طلعت من الغرفة الكبيرة')));
      return;
    }
    _sync();
    setState(() {});
  }

  /// Tells the big room whether I study and how I look, when they change.
  void _sync({bool force = false}) {
    final h = hall;
    if (h == null || !h.loaded || !h.inside) return;
    final now = (timer.running, timer.look);
    if (!force && now == _sent) return;
    _sent = now;
    unawaited(h.beat(name: _name, look: now.$2, on: now.$1));
  }

  List<RoomSeat> _seats(RoomHall h) {
    final t = h.now;
    final people = h.here;
    if (!people.any((m) => m.uid == h.me)) {
      people.insert(
        0,
        HallMate(uid: h.me, name: _name, look: '', on: false, at: t),
      );
    }
    return [
      for (final m in people.take(roomHallMax))
        RoomSeat(
          name: m.uid == h.me ? 'أنت' : m.short,
          look: m.uid == h.me ? timer.look : m.look,
          studying: m.uid == h.me ? timer.running : m.studyingAt(t),
          me: m.uid == h.me,
          say: h.sayOf(m.uid),
        ),
    ];
  }

  // ------------------------------------------------------------- the sound

  bool get _night {
    final h = timer.skyHour ?? DateTime.now().hour + DateTime.now().minute / 60;
    return h < 5.5 || h >= 19;
  }

  String get _soundKind => switch (timer.weather) {
    'storm' => 'storm',
    'rain' => 'rain',
    _ => _night ? 'night' : 'day',
  };

  /// The rain (or the storm, the night, the day) plays softly while
  /// studying here.
  void _sound() {
    if (widget.offline) return;
    if (timer.running && timer.sound && !_away) {
      unawaited(roomSoundPlay(_soundKind));
    } else {
      unawaited(roomSoundStop());
    }
  }

  /// A lightning strike: its thunder comes after, later when it is far.
  void _bolt(double near) {
    if (widget.offline || !timer.running || !timer.sound || _away) return;
    final ms = (300 + (1 - near) * 2600).round();
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted && timer.running && timer.weather == 'storm') {
        unawaited(roomThunder(near));
      }
    });
  }

  // --------------------------------------------------------------- dialogs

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
        icon: const AkIcon(Icons.weekend_rounded, color: _warm, size: 44),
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

  // ---------------------------------------------------------------- sheets

  Future<void> _sheet(Widget Function(BuildContext) body) =>
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: _paper,
        showDragHandle: true,
        isScrollControlled: true,
        // the room stays seen behind, to watch the change
        barrierColor: Colors.black12,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
        builder: (c) => ListenableBuilder(
          listenable: Listenable.merge([timer, ?hall]),
          builder: (c, _) => SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                16 + MediaQuery.viewInsetsOf(c).bottom,
              ),
              child: body(c),
            ),
          ),
        ),
      );

  Widget _title(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      s,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: _font,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: _ink,
      ),
    ),
  );

  Widget _label(String s) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Text(
      s,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        color: _muted,
        fontSize: 13,
      ),
    ),
  );

  Widget _choices<T>(
    String key,
    List<(T, String)> items,
    T value,
    void Function(T) pick,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (v, label) in items)
        ChoiceChip(
          key: Key('$key-$v'),
          label: Text(label),
          selected: v == value,
          selectedColor: const Color(0xFFF6D9B0),
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFE6D6BE)),
          labelStyle: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
          onSelected: (_) => pick(v),
        ),
    ],
  );

  void _weather() => _sheet(
    (c) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('الجو'),
        _choices(
          'room-w',
          const [
            ('clear', '☀️ صافي'),
            ('rain', '🌧️ مطر'),
            ('storm', '⛈️ عاصفة رعدية'),
          ],
          timer.weather,
          timer.setWeather,
        ),
        _label('الوقت'),
        _choices(
          'room-t',
          const [
            ('auto', '🕰️ مثل هسه'),
            ('day', '🌤️ نهار'),
            ('dusk', '🌇 غروب'),
            ('night', '🌙 ليل'),
          ],
          timer.time,
          timer.setTime,
        ),
        const SizedBox(height: 10),
        const Text(
          'بالعاصفة تسمع الرعد بعد كل برق، وكل ما يكون البرق أقرب يكون الرعد أقوى.',
          style: TextStyle(color: _muted, fontSize: 12.5, height: 1.6),
        ),
      ],
    ),
  );

  void _lights() => _sheet(
    (c) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('إضاءة الغرفة'),
        _label('ضوّاية المكتب'),
        _choices(
          'room-lamp',
          const [
            ('auto', 'تشتغل وقت الدراسة'),
            ('on', 'شغّالة'),
            ('off', 'مطفية'),
          ],
          timer.lamp,
          (v) => timer.setLights(lamp: v),
        ),
        const SizedBox(height: 6),
        SwitchListTile(
          key: const Key('room-ceiling'),
          contentPadding: EdgeInsets.zero,
          activeThumbColor: _warm,
          title: const Text(
            'ضوء السقف',
            style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
          ),
          value: timer.ceiling,
          onChanged: (v) => timer.setLights(ceiling: v),
        ),
        SwitchListTile(
          key: const Key('room-fairy'),
          contentPadding: EdgeInsets.zero,
          activeThumbColor: _warm,
          title: const Text(
            'الأضواء الصغيرة',
            style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
          ),
          subtitle: timer.has.contains('lights')
              ? null
              : Text(
                  'تنضاف لغرفتك بعد ${roomSpan(roomItems.firstWhere((i) => i.id == 'lights').at)} دراسة',
                  style: const TextStyle(fontSize: 12),
                ),
          value: timer.fairy && timer.has.contains('lights'),
          onChanged: timer.has.contains('lights')
              ? (v) => timer.setLights(fairy: v)
              : null,
        ),
        _label('لون الضوء'),
        _choices(
          'room-tone',
          const [(true, '🟠 دافي'), (false, '⚪ أبيض')],
          timer.warm,
          (v) => timer.setLights(warm: v),
        ),
        _label('قوة الضوء'),
        Row(
          children: [
            const Icon(Icons.brightness_low_rounded, color: _muted),
            Expanded(
              child: Slider(
                key: const Key('room-glow'),
                value: timer.glow,
                min: .4,
                max: 1.4,
                divisions: 10,
                activeColor: _warm,
                onChanged: (v) => timer.setLights(glow: v),
              ),
            ),
            const Icon(Icons.brightness_high_rounded, color: _muted),
          ],
        ),
      ],
    ),
  );

  void _look() => _sheet((c) {
    final l = RoomLook.parse(timer.look);
    void set(RoomLook n) => timer.setLook(n.code);
    Widget dots(
      String key,
      List<Color> cols,
      int sel,
      void Function(int) pick,
    ) => Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < cols.length; i++)
          GestureDetector(
            key: Key('$key-$i'),
            onTap: () => pick(i),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: cols[i],
                shape: BoxShape.circle,
                border: Border.all(
                  color: i == sel % cols.length
                      ? _warm
                      : const Color(0xFFE2D6C4),
                  width: i == sel % cols.length ? 3 : 1.5,
                ),
              ),
            ),
          ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('شخصيتي'),
        Center(child: RoomFace(l, size: 110)),
        const SizedBox(height: 6),
        const Text(
          'هيج يشوفك أصدقائك بالغرفة الكبيرة',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        _choices(
          'room-sex',
          const [(false, '👦 ولد'), (true, '👧 بنية')],
          l.girl,
          (v) => set(l.copyWith(girl: v, hair: 0)),
        ),
        _label('الستايل'),
        _choices(
          'room-style',
          [
            for (var i = 0; i < 3; i++)
              (i, (l.girl ? roomGirlStyles : roomBoyStyles)[i]),
          ],
          l.style,
          (v) => set(l.copyWith(style: v, hair: 0)),
        ),
        _label(l.hijab ? 'لون الحجاب' : 'لون الشعر'),
        dots(
          'room-hair',
          l.hairChoices,
          l.hair,
          (i) => set(l.copyWith(hair: i)),
        ),
        _label('لون الملابس'),
        dots('room-top', roomTops, l.top, (i) => set(l.copyWith(top: i))),
        _label('لون البشرة'),
        dots('room-skin', roomSkins, l.skin, (i) => set(l.copyWith(skin: i))),
        const SizedBox(height: 14),
        FilledButton(
          key: const Key('room-look-done'),
          style: FilledButton.styleFrom(backgroundColor: _warm),
          onPressed: () {
            if (timer.look.isEmpty) set(l);
            Navigator.pop(c);
          },
          child: const Text('تمام'),
        ),
      ],
    );
  });

  void _friends() => _sheet((c) => _FriendsBody(page: this));

  void _chat() {
    final h = hall;
    if (h == null) return;
    h.chatOpen = true;
    h.seenChat();
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: _paper,
        showDragHandle: true,
        isScrollControlled: true,
        barrierColor: Colors.black12,
        builder: (c) => _ChatSheet(hall: h, name: () => _name),
      ).whenComplete(() {
        h.chatOpen = false;
        h.seenChat();
      }),
    );
  }

  void _items() => _sheet(
    (c) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('أغراض غرفتي'),
        Text(
          'درست هنا ${roomSpan(timer.mins)} · عندك ${timer.has.length} من ${roomItems.length}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted),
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
            for (final i in roomItems) _itemCard(i, timer.has.contains(i.id)),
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

  void _info() => _sheet(
    (c) => DefaultTextStyle(
      style: const TextStyle(color: _ink, height: 1.7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title('شلون يشتغل؟'),
          const Text(
            '🪔 تدرس، الضوّاية تشتغل والبزونة تنام على المكتب. توكف، تكعد تباوعلك.\n'
            '⛈️ اختار الجو: صافي، مطر، لو عاصفة رعدية ببرق ورعد. والوقت: مثل هسه، نهار، غروب، لو ليل.\n'
            '💡 الإضاءة بيدك: ضوّاية المكتب، ضوء السقف، الأضواء الصغيرة، لونها وقوتها.\n'
            '👥 الغرفة الكبيرة: شباك كبير وميز طويل، تسويها وتنطي الرقم لأصدقائك، يدخلون ويدرسون وياك بنفس الوقت وتكدرون تحجون بالكتابة.\n'
            '🧑‍🎓 شخصيتك: ولد لو بنية، والستايل والألوان على ذوقك.\n'
            '🛋️ كل ما تدرس أكثر، ينضاف شي جديد لغرفتك: چاي، نبتة، بزونة، رف كتب، زولية…\n'
            '⏱️ المؤقت يعد عادي. توكفه وقت ما تريد، ولو طلعت من التطبيق يبقى يعد.\n'
            '🪟 بالأندرويد: إذا طلعت والمؤقت شغال، يبقى العداد بنافذة صغيرة فوك يوتيوب أو واتساب.',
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
  );

  // ------------------------------------------------------------------ page

  /// Hide everything and just watch the room (tap anywhere to come back).
  void _watch(bool on) {
    if (_view == on) return;
    setState(() {
      _view = on;
      _hint = on;
    });
    _hintOff?.cancel();
    if (on) {
      _hintOff = Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _hint = false);
      });
    }
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(
        on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }
  }

  /// Shows or hides a part of the page, sliding it a little.
  Widget _fade(Widget child, {Offset away = const Offset(0, -.15)}) =>
      IgnorePointer(
        ignoring: _view,
        child: AnimatedOpacity(
          opacity: _view ? 0 : 1,
          duration: const Duration(milliseconds: 350),
          child: AnimatedSlide(
            offset: _view ? away : Offset.zero,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => FloatShell(
    armed: timer.run != null,
    face: () => FloatFace(
      icon: '🪔',
      title: 'غرفتي',
      clock: roomClock(timer.run?.elapsed(timer.now) ?? 0),
      running: timer.running,
      sub: timer.ended
          ? 'خلصت الجلسة 🎉'
          : timer.running
          ? 'تدرس بغرفتك'
          : 'متوقف مؤقتاً',
    ),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final r = timer.run;
    final next = timer.next;
    final h = hall;
    final big = _inHall && h != null;
    final mq = MediaQuery.of(context);
    final pad = mq.padding.top;
    final size = mq.size;
    // sideways (or a wide split screen): the panel goes to the side
    final wide = size.width > size.height * 1.15 && size.width >= 560;
    final side = wide ? math.min(360.0, size.width * .42) : 0.0;
    final ui = !_view;
    _short = !wide && size.height < 600;
    final panelH = _short
        ? (r == null ? 130.0 : 160.0)
        : (r == null ? 200.0 : 290.0);
    return PopScope(
      canPop: !_view,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _watch(false);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF2A2018),
        body: Stack(
          children: [
            AnimatedPositionedDirectional(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              start: 0,
              end: ui ? side : 0,
              child: MyRoomScene(
                has: timer.has,
                studying: timer.running,
                weather: timer.weather,
                hour: timer.skyHour,
                lights: RoomLights(
                  lamp: timer.lamp,
                  ceiling: timer.ceiling,
                  fairy: timer.fairy,
                  warm: timer.warm,
                  glow: timer.glow,
                ),
                big: big,
                seats: big ? _seats(h) : const [],
                top: ui ? pad + 112 : pad + 6,
                bottom: ui && !wide ? math.min(panelH, size.height * .45) : 0,
                onBolt: _bolt,
              ),
            ),
            PositionedDirectional(
              top: 0,
              start: 0,
              end: side,
              child: _fade(
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        big ? 'الغرفة الكبيرة' : 'غرفتي',
                                        style: const TextStyle(
                                          fontFamily: _font,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: _ink,
                                        ),
                                      ),
                                      Text(
                                        big
                                            ? 'هنا ${h.here.length} · يدرسون ${h.studying}'
                                            : next == null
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
                                key: const Key('room-view'),
                                tooltip: 'خفّي الأزرار وباوع للمنظر',
                                onPressed: () => _watch(true),
                                icon: const Icon(
                                  Icons.visibility_off_rounded,
                                  color: _ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _glass(
                              IconButton(
                                key: const Key('room-sound'),
                                tooltip: timer.sound
                                    ? 'اسكت الصوت'
                                    : 'شغّل الصوت',
                                onPressed: () => timer.setSound(!timer.sound),
                                icon: AkIcon(
                                  timer.sound
                                      ? Icons.volume_up_rounded
                                      : Icons.volume_off_rounded,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 38,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _chip(
                                  'room-weather',
                                  switch (timer.weather) {
                                    'storm' => Icons.thunderstorm_rounded,
                                    'rain' => Icons.water_drop_rounded,
                                    _ => Icons.wb_sunny_rounded,
                                  },
                                  'الجو',
                                  _weather,
                                ),
                                _chip(
                                  'room-lights',
                                  Icons.lightbulb_rounded,
                                  'الإضاءة',
                                  _lights,
                                ),
                                if (h != null)
                                  _chip(
                                    'room-switch',
                                    big
                                        ? Icons.bed_rounded
                                        : Icons.groups_rounded,
                                    big ? 'غرفتي' : 'الغرفة الكبيرة',
                                    () => setState(() => _inHall = !_inHall),
                                  ),
                                if (big)
                                  _chip(
                                    'room-chat',
                                    Icons.chat_bubble_rounded,
                                    h.unread > 0
                                        ? 'دردشة (${h.unread})'
                                        : 'دردشة',
                                    _chat,
                                    hot: h.unread > 0,
                                  ),
                                _chip(
                                  'room-friends',
                                  Icons.group_add_rounded,
                                  'أصدقائي',
                                  _friends,
                                ),
                                _chip(
                                  'room-look',
                                  Icons.face_rounded,
                                  'شخصيتي',
                                  _look,
                                ),
                                _chip(
                                  'room-items',
                                  Icons.chair_rounded,
                                  'أغراضي',
                                  _items,
                                ),
                                if (_canFloat && r != null)
                                  _chip(
                                    'room-float',
                                    Icons.picture_in_picture_alt_rounded,
                                    'نافذة عائمة',
                                    FloatClock.enter,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (wide)
              PositionedDirectional(
                top: 0,
                bottom: 0,
                end: 0,
                width: side,
                child: _fade(
                  SafeArea(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(top: 10),
                        child: _panel(r),
                      ),
                    ),
                  ),
                  away: const Offset(-.15, 0),
                ),
              )
            else
              Align(
                alignment: Alignment.bottomCenter,
                child: _fade(
                  ConstrainedBox(
                    // a short split screen: the panel scrolls, the bar stays
                    constraints: BoxConstraints(
                      maxHeight: math.max(150, size.height - pad - 104),
                    ),
                    child: SingleChildScrollView(child: _panel(r)),
                  ),
                  away: const Offset(0, .15),
                ),
              ),
            if (_view)
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('room-unview'),
                  behavior: HitTestBehavior.translucent,
                  onTap: () => _watch(false),
                ),
              ),
            IgnorePointer(
              child: Align(
                alignment: const Alignment(0, .86),
                child: AnimatedOpacity(
                  opacity: _hint ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99000000),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'اضغط بأي مكان حتى ترجع الأزرار',
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(
    String key,
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool hot = false,
  }) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 6),
    child: Material(
      color: hot ? const Color(0xF2F6D9B0) : const Color(0xD9FBF6EE),
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        key: Key(key),
        borderRadius: BorderRadius.circular(19),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AkIcon(icon, size: 18, color: hot ? _warm : _ink),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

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
      if (!_short) ...[
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                timer.mins == 0
                    ? 'غرفة هادئة، بس إنت والدراسة'
                    : 'درست هنا ${roomSpan(timer.mins)}',
                style: const TextStyle(color: _muted, fontSize: 12.5),
              ),
            ),
            Text(
              'نقاط اليوم ${timer.dayPts}/$roomDayCap',
              style: const TextStyle(color: Color(0xFF9A8A7A), fontSize: 12),
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      BlockPicker(
        value: BlockLen.last,
        keys: 'room-len',
        color: _warm,
        ink: _ink,
        onPick: (m) => setState(() => unawaited(BlockLen.pick(m))),
      ),
      const SizedBox(height: 10),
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
        onPressed: () => timer.start(minutes: BlockLen.last),
        icon: const Icon(Icons.menu_book_rounded),
        label: const Text('ابدأ الدراسة'),
      ),
    ],
  );

  Widget _running(RoomRun r) {
    final e = r.elapsed(timer.now);
    final full = timer.full, ended = timer.ended;
    final cat = timer.has.contains('cat');
    final storm = timer.weather == 'storm';
    final status = ended
        ? blockEndedText(r.goal)
        : full
        ? 'وصلت ${roomMaxMins ~/ 60} ساعات: خلّص الجلسة وارتاح شوية'
        : r.running
        ? (cat
              ? (storm
                    ? 'البزونة خايفة من الرعد… بس إنت ركّز ⛈️'
                    : 'البزونة نايمة… لا تصحّيها 🤫')
              : 'الغرفة هادئة، ركّز 📖')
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
            fontSize: _short ? 34 : 46,
            height: 1.1,
            fontWeight: FontWeight.w800,
            color: timer.running ? _ink : const Color(0xFF9A8A7A),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          status,
          key: const Key('room-status'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: timer.running || ended ? _warm : const Color(0xFF9A8A7A),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (!_short) ...[
          const SizedBox(height: 10),
          _nextBar(),
          const SizedBox(height: 4),
        ],
        Text(
          'هالجلسة: ${r.got} نقطة',
          key: const Key('room-got'),
          textAlign: _short ? TextAlign.center : TextAlign.start,
          style: const TextStyle(color: _muted, fontSize: 12),
        ),
        if (!Auth.instance.signedIn && !_short)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'سجّل دخولك حتى تنحسب النقاط وتنحفظ غرفتك بحسابك',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF2F6FDE), fontSize: 12),
            ),
          ),
        SizedBox(height: _short ? 8 : 12),
        Row(
          children: [
            if (ended)
              Expanded(
                child: FilledButton.icon(
                  key: const Key('room-more'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: timer.more,
                  icon: const AkIcon(Icons.play_arrow_rounded),
                  label: const Text('كمّل جلسة ثانية'),
                ),
              )
            else if (!full)
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('room-pause'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _ink,
                    side: const BorderSide(color: Color(0xFFD9C4A4)),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: r.running ? timer.pause : timer.resume,
                  icon: AkIcon(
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

// ------------------------------------------------------------- the friends

class _FriendsBody extends StatefulWidget {
  final _MyRoomPageState page;
  const _FriendsBody({required this.page});
  @override
  State<_FriendsBody> createState() => _FriendsBodyState();
}

class _FriendsBodyState extends State<_FriendsBody> {
  final code = TextEditingController();
  bool busy = false;
  String? error;

  _MyRoomPageState get page => widget.page;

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
    page._name = await page._myName();
    final hid = await RoomHall.create(page._name, page.timer.look);
    if (!mounted) return;
    setState(() => busy = false);
    if (hid == null) {
      setState(() => error = 'ما انسوت الغرفة، تأكد من النت');
      return;
    }
    page._use(RoomHall(hid));
    setState(() {});
  }

  Future<void> _join() async {
    final hid = code.text.replaceAll(RegExp(r'\D'), '');
    if (busy || !await page._signedIn()) return;
    setState(() {
      busy = true;
      error = null;
    });
    page._name = await page._myName();
    final why = await RoomHall.join(hid, page._name, page.timer.look);
    if (!mounted) return;
    setState(() => busy = false);
    if (why != null) {
      setState(() => error = why);
      return;
    }
    code.clear();
    page._use(RoomHall(hid));
    setState(() {});
  }

  Future<void> _leave(RoomHall h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تطلع من الغرفة الكبيرة؟'),
        content: const Text('غرفتك وأغراضك تبقى إلك، بس ما تكعد ويّا أصدقائك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('أبقى'),
          ),
          TextButton(
            key: const Key('room-hall-leave-yes'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('أطلع'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    page._drop();
    await h.leave();
    if (mounted) setState(() {});
  }

  Future<void> _share(RoomHall h) => SharePlus.instance.share(
    ShareParams(
      text:
          'تعال ادرس ويّاي بالغرفة الكبيرة بأكاديمي 📚🌧️\n'
          'رقم الغرفة: ${h.hid}\n'
          'افتح المزيد ← غرفتي ← أصدقائي واكتب الرقم.',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final h = page.hall;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        page._title(h == null ? 'ادرس ويّا أصدقائك' : 'الغرفة الكبيرة'),
        if (h == null) ..._lobby() else ..._inside(h),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              key: const Key('room-hall-error'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFC0392B)),
            ),
          ),
      ],
    );
  }

  List<Widget> _lobby() => [
    const Text(
      'غرفة بشباك كبير وميز طويل يكعد عليه لحد $roomHallMax أصدقاء. كلكم تدرسون بنفس الوقت، تشوفون بعض، وتحجون بالكتابة.',
      textAlign: TextAlign.center,
      style: TextStyle(color: _muted, height: 1.6),
    ),
    const SizedBox(height: 14),
    FilledButton.icon(
      key: const Key('room-hall-create'),
      style: FilledButton.styleFrom(
        backgroundColor: _warm,
        minimumSize: const Size.fromHeight(48),
      ),
      onPressed: busy ? null : _create,
      icon: const Icon(Icons.add_home_rounded),
      label: const Text('سوّي غرفة كبيرة'),
    ),
    const SizedBox(height: 16),
    const Text(
      'لو عندك رقم غرفة صديقك:',
      style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('room-hall-code'),
            controller: code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              hintText: '6 أرقام',
              counterText: '',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const Key('room-hall-join'),
          style: FilledButton.styleFrom(backgroundColor: _ink),
          onPressed: busy ? null : _join,
          child: const Text('ادخل'),
        ),
      ],
    ),
  ];

  List<Widget> _inside(RoomHall h) {
    final t = h.now;
    return [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE8D8C0)),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              'رقم الغرفة: ${h.hid}',
              key: const Key('room-hall-id'),
              style: const TextStyle(
                fontFamily: _font,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            IconButton(
              tooltip: 'انسخ',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: h.hid));
                ScaffoldMessenger.maybeOf(context)
                    ?.showSnackBar(const SnackBar(content: Text('انسخ الرقم')));
              },
              icon: const Icon(Icons.copy_rounded, color: _warm),
            ),
            IconButton(
              tooltip: 'شارك',
              onPressed: () => _share(h),
              icon: const AkIcon(Icons.share_rounded, color: _warm),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      for (final m in h.mates)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: RoomFace(
            RoomLook.parse(m.uid == h.me ? page.timer.look : m.look),
            size: 42,
          ),
          title: Text(
            '${m.name}${m.uid == h.me ? ' (أنت)' : ''}',
            style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            m.uid == h.me
                ? (page.timer.running ? 'تدرس هسه' : 'بالغرفة')
                : m.studyingAt(t)
                ? 'يدرس هسه 📖'
                : m.hereAt(t)
                ? 'مرتاح ☕'
                : 'مو موجود',
            style: const TextStyle(fontSize: 12.5),
          ),
          trailing: h.isHost && m.uid != h.me
              ? IconButton(
                  tooltip: 'طلّعه',
                  onPressed: () => h.remove(m.uid),
                  icon: const Icon(
                    Icons.person_remove_rounded,
                    color: Color(0xFFB0564A),
                  ),
                )
              : null,
        ),
      const SizedBox(height: 6),
      if (!page._inHall)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _warm),
          onPressed: () {
            page.setState(() => page._inHall = true);
            Navigator.pop(context);
          },
          icon: const AkIcon(Icons.groups_rounded),
          label: const Text('روح للغرفة الكبيرة'),
        ),
      TextButton.icon(
        key: const Key('room-hall-leave'),
        onPressed: () => _leave(h),
        icon: const Icon(Icons.logout_rounded, color: Color(0xFFB0564A)),
        label: const Text(
          'اطلع من الغرفة',
          style: TextStyle(color: Color(0xFFB0564A)),
        ),
      ),
    ];
  }
}

// ---------------------------------------------------------------- the chat

class _ChatSheet extends StatefulWidget {
  final RoomHall hall;
  final String Function() name;
  const _ChatSheet({required this.hall, required this.name});
  @override
  State<_ChatSheet> createState() => _ChatSheetState();
}

class _ChatSheetState extends State<_ChatSheet> {
  final text = TextEditingController();
  final scroll = ScrollController();
  String? error;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    widget.hall.addListener(_changed);
  }

  @override
  void dispose() {
    widget.hall.removeListener(_changed);
    text.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    if (sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    final why = await widget.hall.send(text.text, widget.name());
    if (!mounted) return;
    setState(() {
      sending = false;
      error = why;
    });
    if (why == null) {
      text.clear();
      _changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hall;
    final msgs = h.chat;
    final mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SizedBox(
        height: mq.size.height * .55,
        child: Column(
          children: [
            const Text(
              'دردشة الغرفة',
              style: TextStyle(
                fontFamily: _font,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: msgs.isEmpty
                  ? const Center(
                      child: Text(
                        'ماكو رسائل بعد. سلّم على أصدقائك 👋',
                        style: TextStyle(color: _muted),
                      ),
                    )
                  : ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: msgs.length,
                      itemBuilder: (c, i) =>
                          _bubble(msgs[i], msgs[i].uid == h.me),
                    ),
            ),
            if (error != null)
              Text(
                error!,
                key: const Key('room-chat-error'),
                style: const TextStyle(
                  color: Color(0xFFC0392B),
                  fontSize: 12.5,
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('room-chat-input'),
                        controller: text,
                        maxLength: roomMsgMax,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'اكتب لأصدقائك…',
                          counterText: '',
                          isDense: true,
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const Key('room-chat-send'),
                      style: IconButton.styleFrom(backgroundColor: _warm),
                      onPressed: sending ? null : _send,
                      icon: const AkIcon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(HallMsg m, bool mine) {
    final t = DateTime.fromMillisecondsSinceEpoch(m.at);
    String p(int n) => n.toString().padLeft(2, '0');
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFFF6D9B0) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE8D8C0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Text(
                m.name,
                style: const TextStyle(
                  color: _warm,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            Text(m.text, style: const TextStyle(color: _ink, height: 1.45)),
            Text(
              '\u2066${p(t.hour)}:${p(t.minute)}\u2069',
              style: const TextStyle(color: Color(0xFF9A8A7A), fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}
