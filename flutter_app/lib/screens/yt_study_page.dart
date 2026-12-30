import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../data/study_clock.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import 'account_pages.dart' show LoginPage;
import '../widgets/gold_seal.dart';

/// The video id in a YouTube link, or a bare 11-character id (website:
/// extractYoutubeId).
String? ytStudyId(String input) {
  final v = input.trim();
  if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(v)) return v;
  final m = RegExp(
    r'(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/embed/|youtube\.com/shorts/)([a-zA-Z0-9_-]{11})',
  ).firstMatch(v);
  return m?.group(1);
}

/// Minutes left of the 24-hour stop after a missed check (0 = none).
int ytCooldownLeft(Object? until, int now) {
  final u = until is num ? until.toInt() : 0;
  return u > now ? ((u - now) / 60000).ceil() : 0;
}

/// Minutes of playing video for one point, as the other timers pay.
const ytPointEvery = 20;

/// The watched minutes for the ranking, sent every [every] and the rest when
/// the session ends. [free]: no study timer runs beside the video (a timer
/// counts the same time itself, and a minute counts once).
class YtMinutes {
  static const every = 5;
  int _ms = 0, _sent = 0;
  int get sent => _sent;
  void add(int ms, {required bool free}) {
    if (free) _ms += ms;
  }

  /// The minutes to send now (0: none yet).
  int take({bool end = false}) {
    final m = _ms ~/ 60000 - _sent;
    if (m <= 0 || (!end && m < every)) return 0;
    _sent += m;
    return m;
  }
}

/// يوتيوب دراسة: watch a lesson from YouTube. No "are you still here?"
/// questions: the minutes count only while the video really plays, and every
/// [ytPointEvery] of them earn a point (doubled with premium, like the other
/// timers).
class YtStudyPage extends StatefulWidget {
  const YtStudyPage({super.key});
  @override
  State<YtStudyPage> createState() => _YtStudyPageState();
}

class _YtStudyPageState extends State<YtStudyPage>
    with KeepScreenOn<YtStudyPage> {
  final input = TextEditingController();
  YoutubePlayerController? ctl;
  Map user = {};
  bool active = false, playing = false;
  int sessionPts = 0, _watchMs = 0, _lastMs = 0;
  YtMinutes _mins = YtMinutes();
  Timer? _tick;
  StreamSubscription<YoutubePlayerValue>? _state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map && mounted) setState(() => user = u);
    } catch (_) {}
  }

  /// Minutes until the next point.
  int get toNext {
    const every = ytPointEvery * 60000;
    return ((every - _watchMs % every) / 60000).ceil();
  }

  void _toast(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _start() {
    final id = ytStudyId(input.text);
    if (id == null) {
      _toast('الرجاء إدخال رابط يوتيوب صحيح');
      return;
    }
    final a = Auth.instance;
    if (!a.signedIn) {
      _toast('يجب تسجيل الدخول لاستخدام هذه الميزة');
      return;
    }
    FocusScope.of(context).unfocus();
    ctl?.close();
    ctl = YoutubePlayerController.fromVideoId(
      videoId: id,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
        strictRelatedVideos: true,
        interfaceLanguage: 'ar',
      ),
    );
    setState(() {
      active = true;
      playing = false;
      sessionPts = 0;
      _watchMs = 0;
      _mins = YtMinutes();
    });
    _state?.cancel();
    _state = ctl!.stream.listen((v) {
      final on = v.playerState == PlayerState.playing;
      if (on == playing || !mounted) return;
      setState(() => playing = on);
      // only a playing video counts as studying
      StudyClock.ytStudying = on;
    });
    _lastMs = Points.instance.now();
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _count());
    Mascot.instance.hold(this, 'timer');
    unawaited(
      a
          .putAs('studyRoom/${a.uid}', {
            'name': '${user['fullName'] ?? 'طالب'}',
            'avatar': '${user['avatar'] ?? ''}'.startsWith('data:')
                ? ''
                : '${user['avatar'] ?? ''}',
            'activity': 'youtube',
            'startedAt': DateTime.now().millisecondsSinceEpoch,
          })
          .catchError((_) => false),
    );
  }

  /// One second more of the video, if it plays; a point at each
  /// [ytPointEvery] minutes.
  Future<void> _count() async {
    final now = Points.instance.now();
    // a phone asleep is not counted
    final d = math.max(0, math.min(now - _lastMs, 3000));
    _lastMs = now;
    if (!active || !playing) return;
    const every = ytPointEvery * 60000;
    final before = _watchMs ~/ every, shown = toNext;
    _watchMs += d;
    _mins.add(d, free: OneTimer.other('youtube') == null);
    _log(_mins.take());
    // the page is drawn again only when the minute shown changes
    if (mounted && toNext != shown) setState(() {});
    if (_watchMs ~/ every > before) await _earn();
  }

  /// The time goes to the ranking, the day and جلساتي.
  void _log(int minutes, {bool end = false}) {
    if (minutes <= 0 && !end) return;
    unawaited(
      Points.instance
          .logActivity(
            kind: 'youtube',
            minutes: minutes,
            studySessions: end ? 1 : 0,
          )
          .catchError((_) {}),
    );
  }

  Future<void> _earn() async {
    final p = Points.instance;
    final r = await p.add(1);
    if (r == null || !mounted) return;
    unawaited(p.logActivity(kind: 'youtube', points: 1).catchError((_) {}));
    setState(() => sessionPts += p.lastGain);
  }

  void _stop({bool paint = true}) {
    _tick?.cancel();
    _state?.cancel();
    _state = null;
    final wasActive = active;
    active = false;
    playing = false;
    StudyClock.ytStudying = false;
    Mascot.instance.release(this);
    ctl?.close();
    ctl = null;
    final a = Auth.instance;
    if (wasActive && a.signedIn) {
      final rest = _mins.take(end: true);
      if (_mins.sent > 0) _log(rest, end: true);
      unawaited(a.putAs('studyRoom/${a.uid}', null).catchError((_) => false));
    }
    if (paint && mounted) setState(() {});
  }

  @override
  void dispose() {
    _stop(paint: false);
    input.dispose();
    super.dispose();
  }

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);
  static const _yt = Color(0xFFE53935);

  @override
  Widget build(BuildContext context) {
    final signed = Auth.instance.signedIn;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !signed
          ? ListView(
              padding: EdgeInsets.zero,
              children: [
                _top(),
                const SizedBox(height: 10),
                const EmptyState(
                  icon: Icons.smart_display_outlined,
                  text: 'سجّل دخولك حتى تذاكر من يوتيوب وتجمع نقاط',
                ),
                Center(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 14,
                      ),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                    ),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('تسجيل الدخول'),
                  ),
                ),
              ],
            )
          : Stack(children: [active ? _player() : _setup()]),
    );
  }

  // a dark cinema with a screen in the middle
  Widget _top({Widget? screen}) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_ink, AppColors.greenDark],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
    ),
    child: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'رجوع',
                  color: Colors.white,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const Expanded(
                  child: Text(
                    'يوتيوب دراسة',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (active)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _yt,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, color: Colors.white, size: 8),
                        SizedBox(width: 5),
                        Text(
                          'مباشر',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
            child:
                screen ??
                AspectRatio(
                  aspectRatio: 16 / 8,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _gold.withValues(alpha: .35)),
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: .1),
                          Colors.white.withValues(alpha: .02),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 70,
                        height: 50,
                        decoration: BoxDecoration(
                          color: _yt,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: _yt.withValues(alpha: .5),
                              blurRadius: 24,
                            ),
                          ],
                        ),
                        child: const AkIcon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                ),
          ),
        ],
      ),
    ),
  );

  Widget _rule(IconData icon, Color c, String big, String small) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: cardDecoration(radius: 16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: c.withValues(alpha: .12),
              shape: BoxShape.circle,
            ),
            child: AkIcon(icon, color: c, size: 18),
          ),
          const SizedBox(height: 6),
          FittedBox(
            child: Text(
              big,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ),
          Text(
            small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    ),
  );

  Widget _setup() => ListView(
    padding: EdgeInsets.zero,
    children: [
      _top(),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ذاكر من فيديو يوتيوب',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
                ),
                const SizedBox(height: 6),
                const Text(
                  'الصق رابط الدرس وشغّله. كل 20 دقيقة مشاهدة تاخذ نقطة، '
                  'ودبل ويا Premium. الوقت ينحسب بس والفيديو شغّال.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _rule(
                      Icons.schedule_rounded,
                      AppColors.green,
                      '20 د',
                      'نقطة',
                    ),
                    _rule(
                      Icons.workspace_premium_rounded,
                      AppColors.copper,
                      '×2',
                      'ويا Premium',
                    ),
                    _rule(
                      Icons.check_circle_outline_rounded,
                      AppColors.green,
                      'بدون',
                      'أسئلة حضور',
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.border),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14154A2F),
                        blurRadius: 14,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: input,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          hintText: 'https://youtu.be/…',
                          prefixIcon: const Icon(
                            Icons.link_rounded,
                            color: _yt,
                          ),
                          filled: true,
                          fillColor: AppColors.chip,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: (_) => _start(),
                      ),
                      const SizedBox(height: 6),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _start,
                        icon: const AkIcon(Icons.play_arrow_rounded),
                        label: const Text(
                          'ابدأ المشاهدة',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _player() => ListView(
    padding: EdgeInsets.zero,
    children: [
      _top(
        screen: ctl == null
            ? null
            : ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: YoutubePlayer(controller: ctl!, aspectRatio: 16 / 9),
              ),
      ),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.copperLight,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: const BoxDecoration(
                          color: AppColors.copper,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.stars_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'نقاط هاي الجلسة',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      GoldPoints(
                        child: Text(
                          '$sessionPts',
                          key: const Key('ytPts'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 26,
                            color: AppColors.green,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: cardDecoration(radius: 16),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.visibility_rounded,
                        color: AppColors.green,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          playing
                              ? 'باقي $toNext د للنقطة الجاية'
                              : 'الفيديو واكف، الوقت ما ينحسب لحد ما تشغّله',
                          key: const Key('ytNext'),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.red,
                    side: BorderSide(
                      color: AppColors.red.withValues(alpha: .5),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _stop,
                  icon: const AkIcon(Icons.stop_rounded, color: AppColors.red),
                  label: const Text(
                    'إنهاء الجلسة',
                    style: TextStyle(
                      color: AppColors.red,
                      fontWeight: FontWeight.w800,
                    ),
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
