import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/mascot.dart';
import '../data/points.dart';
import '../screens/chat_pages.dart';
import '../screens/timer_page.dart';
import 'common.dart';
import 'owl.dart';

// أبو الهمّة (js/mascot.js): the owl who pops up from a screen edge, talks
// in a bubble and nags the student to study: now and then while the app is
// open (not while studying, calling, typing or at night), and whenever the
// phone is shaken. He also watches the chats and pauses them when they run
// too long. The drawing and the stunts live in mascot_layer.dart; this is
// what decides.

/// What a page means to him (website busy()): 'busy' he keeps quiet,
/// 'timer' he keeps quiet but a shake still works, 'fun' a game or a
/// pastime (he says "back to study"), 'chat' a conversation he watches.
mixin McHold<T extends StatefulWidget> on State<T> {
  String get mcHold;
  final _mcId = Object();
  @override
  void initState() {
    super.initState();
    Mascot.instance.hold(_mcId, mcHold);
  }

  @override
  void dispose() {
    Mascot.instance.release(_mcId);
    super.dispose();
  }
}

/// The drawing side (mascot_layer.dart) does these.
abstract class McView {
  void show(McMsg m, String how, String from);
  void hide(bool auto);
  Future<bool> stunt(bool force);
  void abortStunt();
  bool get stuntOn;
}

class Mascot extends ChangeNotifier with WidgetsBindingObserver {
  Mascot._();
  static final instance = Mascot._();

  McSettings s = McSettings();
  McChat c = McChat();
  McView? view;
  McMsg? cur;
  final _holds = <Object, String>{};
  bool visible = true, _started = false;
  int next = 0, ignored = 0, bornAt = DateTime.now().millisecondsSinceEpoch;
  int _lastShake = 0, _stuntNext = 0;
  String forceFrom = '';
  Timer? _tick, _chatT, _stuntT;
  StreamSubscription? _acc;
  FlutterTts? _tts;
  int _tmMin = 0;

  /// Stunts done and times caught today (isp:mcs:v1).
  ({String d, int n, int caught}) cs = (d: '', n: 0, caught: 0);

  void hold(Object id, String kind) {
    _holds[id] = kind;
    if (kind == 'chat') chatTick();
    notifyListeners();
  }

  void release(Object id) {
    final k = _holds.remove(id);
    if (k == 'chat') chatTick();
    notifyListeners();
  }

  bool has(String kind) => _holds.containsValue(kind);
  bool get inChat => has('chat') && visible;

  bool get enabled => s.on && AppData.instance.features['mascot'] != false;

  /// Something he must not talk over (website busy).
  bool busy({bool forShake = false}) {
    if (!Auth.instance.signedIn || !visible) return true;
    if (has('busy') || has('settings')) return true;
    if (!forShake && has('timer')) return true;
    if (!forShake) {
      final f = FocusManager.instance.primaryFocus;
      if (f != null && f.context?.widget is EditableText) return true;
    }
    return false;
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    s = await McSettings.load();
    c = await McChat.load();
    await _csLoad();
    Points.onMinutes = addMinutes;
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => tick());
    _chatT = Timer.periodic(const Duration(seconds: 5), (_) => chatTick());
    _stuntT = Timer.periodic(const Duration(seconds: 30), (_) => stuntTick());
    _sensors();
    _tmLoad();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    if (!visible) view?.abortStunt();
  }

  void addMinutes(int m) {
    if (s.newDay()) ignored = 0;
    s.dayM += m;
    s.save();
  }

  Future<void> _tmLoad() async {
    try {
      final p = await SharedPreferences.getInstance();
      final o = jsonDecode(p.getString('isp:tm:flutter:v1') ?? 'null');
      final st = o is Map && o['stats'] is Map ? o['stats'] as Map : const {};
      _tmMin = st['d'] == mcToday() && st['m'] is num
          ? (st['m'] as num).toInt()
          : 0;
    } catch (_) {
      _tmMin = 0;
    }
  }

  /// Today's study minutes: logged ones and the timer's own count.
  int get minutesToday => (s.dayD == mcToday() ? s.dayM : 0) + _tmMin;

  String get firstName {
    final n = '${_name ?? ''}'.trim().split(RegExp(r'\s+')).first;
    return n.isEmpty ? 'بطل' : n;
  }

  Object? _name;
  Future<void> _loadName() async {
    if (!Auth.instance.signedIn) return;
    try {
      _name = (await MyProfile.get())['fullName'];
    } catch (_) {}
  }

  ({String s, int t})? get nextExam {
    final now = DateTime.now();
    final list =
        AppData.instance.exams.where((e) => e.date.isAfter(now)).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (list.isEmpty) return null;
    final e = list.first;
    return (
      s: e.subject.isEmpty ? 'الامتحان' : e.subject,
      t: e.date.millisecondsSinceEpoch,
    );
  }

  McMsg compose(String? kind) => mcCompose(
    s,
    kind,
    minutes: minutesToday,
    now: DateTime.now(),
    name: firstName,
    exam: nextExam,
    fun: has('fun'),
  );

  Future<void> tick() async {
    if (!enabled) return;
    if (s.newDay()) {
      ignored = 0;
      s.save();
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (next == 0) next = mcNextAt(s.freq, ignored, true, now);
    if (now < next || cur != null) return;
    final f = mcFreq[s.freq] ?? mcFreq['normal']!;
    if (s.mute == mcToday() ||
        s.dayN >= f.$2 ||
        mcQuiet(DateTime.now()) ||
        busy() ||
        now - bornAt < 150000) {
      next = now + 90000;
      return;
    }
    await say(null, 'auto');
    next = mcNextAt(s.freq, ignored, false, now);
  }

  /// He talks: [kind] null lets him choose what to say.
  Future<void> say(String? kind, String how) async {
    if (view == null) return;
    await _loadName();
    await _tmLoad();
    view?.abortStunt();
    final m = compose(kind);
    cur = m;
    if (how != 'shake') s.dayN++;
    s.save();
    final from = forceFrom;
    forceFrom = '';
    view!.show(m, how, from);
    notifyListeners();
  }

  /// Read aloud, when the voice is on.
  void speak(String t) {
    if (!s.voice) return;
    try {
      _tts ??= FlutterTts();
      _tts!
        ..stop()
        ..setLanguage('ar-SA')
        ..setSpeechRate(kIsWeb ? 1.0 : .5)
        ..speak(t);
    } catch (_) {}
  }

  void stopVoice() {
    try {
      _tts?.stop();
    } catch (_) {}
  }

  /// The talk went away: [auto] by itself or swiped (it counts as ignored).
  void gone(bool auto) {
    if (auto && cur != null) ignored++;
    cur = null;
    stopVoice();
    notifyListeners();
  }

  void dismiss() => view?.hide(false);

  /// "يلا أدرس": to the timer, a 25-minute focus session.
  void study() {
    ignored = 0;
    view?.hide(false);
    next = DateTime.now().millisecondsSinceEpoch + 45 * 60000;
    appNavigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const TimerPage(focusMinutes: 25)),
    );
  }

  /// "بعدين".
  void later() {
    view?.hide(true);
    next = DateTime.now().millisecondsSinceEpoch + 25 * 60000;
  }

  /// "سكّتني اليوم".
  void muteToday() {
    s.mute = mcToday();
    s.save();
    view?.hide(false);
    _toast('تمام، سكتّ اليوم. باجر أرجع أذكّرك');
  }

  void _toast(String t) => appMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  // ---------- the shake ----------
  double _lx = 0, _ly = 0, _lz = 0;
  int _lastT = 0, _cnt = 0;
  void _sensors() {
    try {
      _acc =
          accelerometerEventStream(
            samplingPeriod: SensorInterval.gameInterval,
          ).listen(
            (e) => motion(e.x, e.y, e.z, DateTime.now().millisecondsSinceEpoch),
            onError: (_) {},
            cancelOnError: true,
          );
    } catch (_) {}
  }

  /// One reading of the accelerometer (with gravity): three strong jolts
  /// within a second make a shake (website motion()).
  void motion(double x, double y, double z, int t) {
    final d = (x - _lx).abs() + (y - _ly).abs() + (z - _lz).abs();
    _lx = x;
    _ly = y;
    _lz = z;
    if (d < 28) return;
    if (t - _lastT < 90) return;
    _cnt = t - _lastT < 900 ? _cnt + 1 : 1;
    _lastT = t;
    if (_cnt >= 3) {
      _cnt = 0;
      onShake();
    }
  }

  void onShake() {
    if (!enabled || !s.shake) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastShake < 9000 || busy(forShake: true)) return;
    _lastShake = now;
    say('shake', 'shake');
  }

  // ---------- the chats ----------
  bool get chatOn => s.on && s.chat && enabled && Auth.instance.signedIn;

  Future<void> chatTick() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final r = c.tick(now, on: chatOn, inChat: inChat);
    if (r.save) c.save();
    switch (r.ev) {
      case 'free':
        _toast('رجعت الدردشة، لا تطوّل!');
      case 'lock':
        view?.hide(false);
      case 'warn1' || 'warn2':
        forceFrom = 'tr';
        say(r.ev == 'warn1' ? 'chat1' : 'chat2', 'chat');
    }
    if (r.ev.isNotEmpty) notifyListeners();
  }

  bool get chatLocked =>
      chatOn && c.locked(DateTime.now().millisecondsSinceEpoch);

  void lockOff() {
    s.chat = false;
    s.save();
    notifyListeners();
    _toast('تمام، طفّيت مراقبة الدردشة. تكدر ترجّعها من إعدادات أبو الهمّة');
  }

  // ---------- stunts (js/mascot2.js) ----------
  static const _range = {'rare': (16, 30), 'normal': (8, 18), 'often': (4, 9)};
  static const _cap = {'rare': 4, 'normal': 8, 'often': 14};

  Future<void> _csLoad() async {
    try {
      final p = await SharedPreferences.getInstance();
      final o = jsonDecode(p.getString('isp:mcs:v1') ?? 'null');
      if (o is Map && o['d'] == mcToday()) {
        cs = (
          d: mcToday(),
          n: o['n'] is num ? (o['n'] as num).toInt() : 0,
          caught: o['caught'] is num ? (o['caught'] as num).toInt() : 0,
        );
        return;
      }
    } catch (_) {}
    cs = (d: mcToday(), n: 0, caught: 0);
  }

  Future<void> csSave() async =>
      (await SharedPreferences.getInstance()).setString(
        'isp:mcs:v1',
        jsonEncode({'d': cs.d, 'n': cs.n, 'caught': cs.caught}),
      );

  void stuntDone() {
    if (cs.d != mcToday()) cs = (d: mcToday(), n: 0, caught: 0);
    cs = (d: cs.d, n: cs.n + 1, caught: cs.caught);
    csSave();
  }

  int caught() {
    if (cs.d != mcToday()) cs = (d: mcToday(), n: 0, caught: 0);
    cs = (d: cs.d, n: cs.n, caught: cs.caught + 1);
    csSave();
    return cs.caught;
  }

  void stuntTick() {
    final v = view;
    if (v == null || !s.stunts || !enabled || v.stuntOn || cur != null) return;
    if (mcQuiet(DateTime.now())) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rnd = math.Random();
    if (_stuntNext == 0) {
      _stuntNext = now + ((3 + rnd.nextDouble() * 3) * 60000).round();
      return;
    }
    if (now < _stuntNext) return;
    if (cs.d != mcToday()) cs = (d: mcToday(), n: 0, caught: 0);
    final r = _range[s.freq] ?? _range['normal']!;
    if (cs.n >= (_cap[s.freq] ?? 8) || busy() || now - bornAt < 120000) {
      _stuntNext = now + 90000;
      return;
    }
    _stuntNext =
        now + ((r.$1 + rnd.nextDouble() * (r.$2 - r.$1)) * 60000).round();
    v.stunt(false);
  }

  /// From the settings: "جرّبه هسه" and "فاجئني بحركة".
  void test() => Future.delayed(
    const Duration(milliseconds: 350),
    () => say(math.Random().nextBool() ? 'nag' : 'scold', 'test'),
  );
  void stuntNow() {
    view?.hide(false);
    Future.delayed(const Duration(milliseconds: 400), () {
      view?.stunt(true);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _chatT?.cancel();
    _stuntT?.cancel();
    _acc?.cancel();
    super.dispose();
  }
}

/// His settings (website mcSettings).
Future<void> showMascotSettings([BuildContext? context]) async {
  final ctx = context ?? appNavigatorKey.currentContext;
  if (ctx == null) return;
  final m = Mascot.instance;
  m.view?.hide(false);
  final id = Object();
  m.hold(id, 'settings');
  final act = await showModalBottomSheet<String>(
    context: ctx,
    isScrollControlled: true,
    backgroundColor: AppColors.bg,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (_) => const _McSettingsSheet(),
  );
  m.release(id);
  if (act == 'test') m.test();
  if (act == 'stunt') m.stuntNow();
}

class _McSettingsSheet extends StatefulWidget {
  const _McSettingsSheet();
  @override
  State<_McSettingsSheet> createState() => _McSettingsSheetState();
}

class _McSettingsSheetState extends State<_McSettingsSheet> {
  McSettings get s => Mascot.instance.s;

  void _flag(void Function() f, {bool chat = false, bool on = false}) {
    setState(f);
    s.save();
    final m = Mascot.instance;
    if (on && s.on) {
      m.ignored = 0;
      m.next = 0;
    }
    if (chat || on) m.chatTick();
  }

  static const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

  Widget _tg(
    IconData ic,
    String l,
    String d,
    bool v,
    void Function(bool) f,
  ) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 4, 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: v ? AppColors.green.withValues(alpha: .35) : AppColors.border,
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: v ? AppColors.greenLight : AppColors.chip,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            ic,
            size: 20,
            color: v ? AppColors.green : AppColors.muted,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: _ink,
                ),
              ),
              Text(
                d,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
        Switch(
          activeThumbColor: Colors.white,
          activeTrackColor: AppColors.green,
          value: v,
          onChanged: f,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 8, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [_ink, AppColors.greenDark, AppColors.green],
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _gold,
                    boxShadow: [
                      BoxShadow(
                        color: _gold.withValues(alpha: .5),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: const Owl(mood: 'happy', width: 60),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'أبو الهمّة',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 21,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'مرشدك اللي يحثك على الدراسة',
                        style: TextStyle(color: _gold, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'سد',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tg(
                  Icons.power_settings_new_rounded,
                  'تشغيل أبو الهمّة',
                  'يطلع ويحجي وياك من وقت لوقت',
                  s.on,
                  (v) => _flag(() => s.on = v, on: true),
                ),
                _tg(
                  Icons.vibration_rounded,
                  'يطلع إذا هزّيت الموبايل',
                  'هز الهاتف وشوف شنو يكول',
                  s.shake,
                  (v) => _flag(() => s.shake = v),
                ),
                _tg(
                  Icons.chat_bubble_outline_rounded,
                  'يراقب الدردشة',
                  'يعاتبك إذا طوّلت دردشة، ويوقف المحادثة مؤقتاً ويرجعك للدراسة',
                  s.chat,
                  (v) => _flag(() => s.chat = v, chat: true),
                ),
                _tg(
                  Icons.auto_awesome_rounded,
                  'حركات مفاجئة وسوالف',
                  'يطلع من طرف الشاشة، يراقبك ويلبد ويسولف. مسكه لو تريد',
                  s.stunts,
                  (v) => _flag(() => s.stunts = v),
                ),
                _tg(
                  Icons.record_voice_over_outlined,
                  'صوت (يقرا الكلام)',
                  'يعتمد على صوت عربي بهاتفك',
                  s.voice,
                  (v) => _flag(() => s.voice = v),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(2, 8, 2, 8),
                  child: Text(
                    'شكد يطلع؟',
                    style: TextStyle(fontWeight: FontWeight.w900, color: _ink),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.chip,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      for (final (k, l) in const [
                        ('rare', 'قليل'),
                        ('normal', 'عادي'),
                        ('often', 'كثير'),
                      ])
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              final m = Mascot.instance;
                              _flag(() => s.freq = k);
                              m.ignored = 0;
                              m.next = 0;
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: s.freq == k ? _ink : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                l,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: s.freq == k ? _gold : AppColors.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.copperLight,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.nightlight_round,
                        size: 18,
                        color: AppColors.copper,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ما يطلع وانت تدرس أو تحجي أو تكتب، وما يزعجك بالليل. وإذا تتجاهله يقلل نفسه. المكالمات ما تنوقف أبداً. وتكدر تطفّي مراقبة الدردشة من فوق.',
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 12.5,
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _ink,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => Navigator.pop(context, 'test'),
                        icon: const Icon(
                          Icons.play_arrow_rounded,
                          color: _gold,
                        ),
                        label: const Text('جرّبه هسه'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: _ink,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        onPressed: () => Navigator.pop(context, 'stunt'),
                        icon: const Icon(Icons.auto_awesome_rounded),
                        label: const Text(
                          'فاجئني بحركة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The chat thread under his watch: when the chats are paused, the
/// conversation is covered until the time is up (website lockShow).
class McChatGuard extends StatefulWidget {
  final Widget child;
  final VoidCallback onLeave;
  const McChatGuard({super.key, required this.child, required this.onLeave});
  @override
  State<McChatGuard> createState() => _McChatGuardState();
}

class _McChatGuardState extends State<McChatGuard> with McHold<McChatGuard> {
  @override
  String get mcHold => 'chat';
  Timer? _t;
  final _line = mcPick(mcTexts['lock']!);

  @override
  void initState() {
    super.initState();
    Mascot.instance.addListener(_on);
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && Mascot.instance.chatLocked) setState(() {});
      if (Mascot.instance.c.until != 0 && !Mascot.instance.chatLocked) {
        Mascot.instance.chatTick();
      }
    });
  }

  void _on() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _t?.cancel();
    Mascot.instance.removeListener(_on);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = Mascot.instance;
    if (!m.chatLocked) return widget.child;
    FocusManager.instance.primaryFocus?.unfocus();
    final left = math.max(
      0,
      ((m.c.until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil(),
    );
    String p(int n) => '$n'.padLeft(2, '0');
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: Container(
            color: AppColors.bg.withValues(alpha: .97),
            padding: const EdgeInsets.all(22),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const Owl(mood: 'angry', width: 110),
                  const SizedBox(height: 8),
                  const Text(
                    'وقف أبو الهمّة المحادثة',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _line.replaceAll('{name}', m.firstName),
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.6),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${p(left ~/ 60)}:${p(left % 60)}',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFB45309),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Text(
                    'تنفتح الدردشة بعد هذا الوقت، حتى لو طلعت ورجعت',
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                        ),
                        onPressed: m.study,
                        child: const Text('يلا أدرس'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: widget.onLeave,
                        child: const Text('طلعني من المحادثة'),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: m.lockOff,
                    child: const Text(
                      'إيقاف هالميزة (ما أريد أحد يوقف دردشتي)',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
