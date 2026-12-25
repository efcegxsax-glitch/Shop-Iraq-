import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/points.dart';
import '../data/study_clock.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import 'account_pages.dart' show LoginPage;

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

/// يوتيوب دراسة: watch a lesson from YouTube; every 3–6 minutes "are you
/// still here?" — answer within 30 s for +10 points, miss it and lose 1000
/// points and 24 hours of points (website: goToYoutubeStudy …
/// stopYoutubeStudySession).
class YtStudyPage extends StatefulWidget {
  const YtStudyPage({super.key, this.checkEvery});

  /// For tests: the wait before each check (default 3–6 minutes).
  final Duration? checkEvery;
  @override
  State<YtStudyPage> createState() => _YtStudyPageState();
}

class _YtStudyPageState extends State<YtStudyPage>
    with KeepScreenOn<YtStudyPage> {
  final input = TextEditingController();
  YoutubePlayerController? ctl;
  Map user = {};
  bool active = false, asking = false;
  int sessionPts = 0, countdown = 30;
  Timer? _check, _resp, _cd;
  final _rnd = math.Random();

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

  int get _cool =>
      ytCooldownLeft(user['youtubeStudyCooldownUntil'], Points.instance.now());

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
      sessionPts = 0;
    });
    StudyClock.ytStudying = true;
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
    if (_cool == 0) {
      _schedule();
    } else {
      _toast('الفيديو يشتغل، بس ما تنحسب نقاط بسبب فترة الإيقاف المؤقت');
    }
  }

  void _schedule() {
    if (!active) return;
    _check?.cancel();
    _check = Timer(
      widget.checkEvery ??
          Duration(milliseconds: ((3 + _rnd.nextDouble() * 3) * 60000).round()),
      _ask,
    );
  }

  void _ask() {
    if (!active || !mounted) return;
    setState(() {
      asking = true;
      countdown = 30;
    });
    _cd?.cancel();
    _cd = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => countdown = math.max(0, countdown - 1));
      if (countdown <= 0) t.cancel();
    });
    _resp?.cancel();
    _resp = Timer(const Duration(seconds: 30), _fail);
  }

  Future<void> _confirm() async {
    _resp?.cancel();
    _cd?.cancel();
    setState(() => asking = false);
    _schedule();
    final r = await Points.instance.add(10);
    if (r == null || !mounted) return;
    unawaited(Points.instance.logActivity(points: 10).catchError((_) {}));
    setState(() => sessionPts += 10);
    _toast('أحسنت! +10 نقاط');
  }

  Future<void> _fail() async {
    _cd?.cancel();
    if (!mounted) return;
    setState(() => asking = false);
    _stop();
    final until = Points.instance.now() + 24 * 3600000;
    setState(() => user = {...user, 'youtubeStudyCooldownUntil': until});
    await Points.instance.add(-1000);
    await Points.instance
        .saveStats({'youtubeStudyCooldownUntil': until})
        .catchError((_) {});
    if (mounted) {
      _toast('تم خصم 1000 نقطة لعدم تأكيد الحضور، وتوقف احتساب النقاط 24 ساعة');
    }
  }

  void _stop({bool paint = true}) {
    _check?.cancel();
    _resp?.cancel();
    _cd?.cancel();
    final wasActive = active;
    active = false;
    asking = false;
    StudyClock.ytStudying = false;
    Mascot.instance.release(this);
    ctl?.close();
    ctl = null;
    final a = Auth.instance;
    if (wasActive && a.signedIn) {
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
          : Stack(
              children: [active ? _player() : _setup(), if (asking) _askCard()],
            ),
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

  Widget _cooldownNote() => Container(
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: AppColors.red.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.red.withValues(alpha: .3)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.hourglass_top_rounded, color: AppColors.red, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'تم إيقاف احتساب نقاط المشاهدة مؤقتاً بسبب تجاهل سؤال التحقق. '
            'تكدر تشوف فيديو بس بدون نقاط لمدة $_cool دقيقة إضافية.',
            style: const TextStyle(color: AppColors.red, fontSize: 13),
          ),
        ),
      ],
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
                if (_cool > 0) _cooldownNote(),
                const Text(
                  'ذاكر من فيديو يوتيوب',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
                ),
                const SizedBox(height: 6),
                const Text(
                  'الصق رابط الدرس. كل 3–6 دقايق نسألك «هل ما زلت هنا؟» — '
                  'أكّد خلال 30 ثانية وتاخذ +10 نقاط، وإذا ما أكدت تنخصم '
                  '1000 نقطة ويتوقف احتساب النقاط 24 ساعة.',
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
                      '3–6 د',
                      'سؤال حضور',
                    ),
                    _rule(
                      Icons.add_circle_outline_rounded,
                      AppColors.copper,
                      '+10',
                      'كل تأكيد',
                    ),
                    _rule(
                      Icons.remove_circle_outline_rounded,
                      AppColors.red,
                      '−1000',
                      'إذا ما أكدت',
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
                      Text(
                        '$sessionPts',
                        key: const Key('ytPts'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 26,
                          color: AppColors.green,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_cool > 0) ...[const SizedBox(height: 12), _cooldownNote()],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: cardDecoration(radius: 16),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.visibility_rounded,
                        color: AppColors.green,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'خلّك وية الدرس، راح نسألك «هل ما زلت هنا؟»',
                          style: TextStyle(fontSize: 12.5),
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

  Widget _askCard() => Positioned.fill(
    child: ColoredBox(
      color: Colors.black54,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(28),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 84,
                height: 84,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: countdown / 30,
                        strokeWidth: 6,
                        color: countdown > 10 ? AppColors.green : AppColors.red,
                        backgroundColor: AppColors.chip,
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Text(
                      '$countdown',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: countdown > 10 ? AppColors.green : AppColors.red,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'هل ما زلت هنا؟',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19),
              ),
              const SizedBox(height: 6),
              Text(
                'أكّد حضورك خلال $countdown ثانية وإلا تنخصم 1000 نقطة',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _confirm,
                  icon: const Icon(Icons.waving_hand_rounded),
                  label: const Text(
                    'نعم، موجود',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
