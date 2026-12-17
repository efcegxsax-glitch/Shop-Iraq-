import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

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

class _YtStudyPageState extends State<YtStudyPage> {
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

  @override
  Widget build(BuildContext context) {
    final signed = Auth.instance.signedIn;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('يوتيوب دراسة')),
      body: !signed
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EmptyState(
                    icon: Icons.smart_display_outlined,
                    text: 'سجّل دخولك حتى تذاكر من يوتيوب وتجمع نقاط',
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                    ),
                    child: const Text('تسجيل الدخول'),
                  ),
                ],
              ),
            )
          : Stack(
              children: [active ? _player() : _setup(), if (asking) _askCard()],
            ),
    );
  }

  Widget _cooldownNote() => Container(
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: AppColors.red.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.red.withValues(alpha: .3)),
    ),
    child: Text(
      'تم إيقاف احتساب نقاط المشاهدة مؤقتاً بسبب تجاهل سؤال التحقق. '
      'تكدر تشوف فيديو بس بدون نقاط لمدة $_cool دقيقة إضافية.',
      style: const TextStyle(color: AppColors.red, fontSize: 13),
    ),
  );

  Widget _setup() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (_cool > 0) _cooldownNote(),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.smart_display_rounded,
              size: 48,
              color: AppColors.red,
            ),
            const SizedBox(height: 8),
            const Text(
              'ذاكر من فيديو يوتيوب',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 6),
            const Text(
              'الصق رابط الدرس. كل 3–6 دقايق نسألك «هل ما زلت هنا؟» — '
              'أكّد خلال 30 ثانية وتاخذ +10 نقاط، وإذا ما أكدت تنخصم '
              '1000 نقطة ويتوقف احتساب النقاط 24 ساعة.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: input,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                hintText: 'https://youtu.be/…',
                prefixIcon: Icon(Icons.link),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _start(),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('ابدأ المشاهدة'),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _player() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      if (ctl != null)
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: YoutubePlayer(controller: ctl!, aspectRatio: 16 / 9),
        ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: cardDecoration(),
        child: Row(
          children: [
            const Icon(Icons.stars_rounded, color: AppColors.copper),
            const SizedBox(width: 8),
            const Expanded(child: Text('نقاط هاي الجلسة')),
            Text(
              '$sessionPts',
              key: const Key('ytPts'),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: AppColors.green,
              ),
            ),
          ],
        ),
      ),
      if (_cool > 0) ...[const SizedBox(height: 12), _cooldownNote()],
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _stop,
        icon: const Icon(Icons.stop_rounded, color: AppColors.red),
        label: const Text(
          'إنهاء الجلسة',
          style: TextStyle(color: AppColors.red),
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
          decoration: cardDecoration(radius: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.chip,
                child: Icon(Icons.visibility, color: AppColors.green, size: 30),
              ),
              const SizedBox(height: 12),
              const Text(
                'هل ما زلت هنا؟',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 6),
              Text(
                'أكّد حضورك خلال $countdown ثانية وإلا تنخصم 1000 نقطة',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _confirm,
                child: const Text('نعم، موجود'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
