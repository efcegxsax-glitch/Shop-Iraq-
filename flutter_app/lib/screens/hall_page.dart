import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/profile_pictures.dart';
import '../widgets/glyphs.dart';
import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/points.dart';
import '../data/profile_media.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile;
import '../widgets/mascot.dart';

/// قاعة الهمّة (js/hall.js): students from every governorate enter one hall
/// and see each other (photo, name, governorate) in a grid of four columns,
/// each with a clock counting up since they came in. Whoever stays long gets
/// a fire around the photo that grows with the time.
///
/// hall/{uid} = {n, g, a (72px photo), at}. The website removes the row with
/// onDisconnect; the app has no live connection, so it leaves when the app
/// goes to the background, comes back with the same `at` when it returns, and
/// cleans a row left behind (app killed) the next time the page opens.

const hallColors = [
  0xFFF97316,
  0xFF0D9488,
  0xFF7C3AED,
  0xFF2563EB,
  0xFFDB2777,
  0xFF16A34A,
  0xFFD97706,
  0xFF0891B2,
];

/// h:mm:ss or mm:ss, like the website's clock().
String hallClock(num ms) {
  final t = ms < 0 ? 0 : ms ~/ 1000;
  final h = t ~/ 3600, m = (t % 3600) ~/ 60, s = t % 60;
  String p(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${p(m)}:${p(s)}' : '${p(m)}:${p(s)}';
}

/// 5 min a spark, 20 min a flame, 45 min a blaze.
int hallTier(num ms) => ms >= 45 * 60000
    ? 3
    : ms >= 20 * 60000
    ? 2
    : ms >= 5 * 60000
    ? 1
    : 0;

/// The website's hue(): h = h*31 + code (unsigned 32-bit) over code points.
int hallHue(String s) {
  var h = 0;
  for (final c in s.runes) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return hallColors[h % hallColors.length];
}

/// A 72px jpeg copy of a photo so the hall stays light. Short https links
/// are kept as they are when the photo can't be read.
Future<String> hallThumb(String src) async {
  if (src.isEmpty) return '';
  final keep = src.length <= 400 && src.startsWith('https:') ? src : '';
  try {
    Uint8List bytes;
    if (src.startsWith('data:image')) {
      bytes = base64Decode(src.substring(src.indexOf(',') + 1));
    } else if (src.startsWith('https:')) {
      final r = await http
          .get(Uri.parse(src))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return keep;
      bytes = r.bodyBytes;
    } else {
      return '';
    }
    final img = im.decodeImage(bytes);
    if (img == null) return keep;
    final sq = im.copyResizeCropSquare(img, size: 72);
    final out =
        'data:image/jpeg;base64,${base64Encode(im.encodeJpg(sq, quality: 70))}';
    return out.length <= 8000 ? out : keep;
  } catch (_) {
    return keep;
  }
}

class HallPage extends StatefulWidget {
  /// For tests: the hall's rows, shown without loading.
  @visibleForTesting
  final Map<String, Map>? seed;
  const HallPage({super.key, this.seed});
  @override
  State<HallPage> createState() => _HallPageState();
}

class _HallPageState extends State<HallPage>
    with KeepScreenOn<HallPage>, WidgetsBindingObserver, McHold<HallPage> {
  @override
  String get mcHold => 'fun';

  static const _pref = 'isp:hall:in';
  Map<String, Map> rows = {};
  bool joined = false, busy = false, off = false, loaded = false;
  Map? _mine; // what we wrote, to come back with the same `at`
  bool _away = false;
  Timer? _poll, _tick;

  String get _uid => Auth.instance.uid ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _tick?.cancel();
    _leave(quiet: true);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!joined && !_away) return;
    if (s == AppLifecycleState.paused || s == AppLifecycleState.detached) {
      if (joined) {
        _away = true;
        _leave(quiet: true);
      }
    } else if (s == AppLifecycleState.resumed && _away && _mine != null) {
      _away = false;
      final m = _mine!;
      // the row is only valid for a day after `at`
      if (Points.instance.now() - (m['at'] as num) < 86000000) {
        Auth.instance.putAs('hall/$_uid', m).then((ok) {
          if (ok && mounted) setState(() => joined = true);
        });
      }
    }
  }

  Future<void> _start() async {
    final seed = widget.seed;
    if (seed != null) {
      rows = {...seed};
      loaded = true;
      joined = rows.containsKey(_uid);
      return;
    }
    try {
      if (await Rtdb.instance.cached('siteConfig/features/hall') == false) {
        if (mounted) setState(() => off = true);
        return;
      }
    } catch (_) {}
    if (!Auth.instance.signedIn) {
      if (mounted) setState(() => loaded = true);
      return;
    }
    // a row left behind when the app was closed while in the hall
    final p = await SharedPreferences.getInstance();
    if (p.getString(_pref) == _uid) {
      await Auth.instance.putAs('hall/$_uid', null);
      await p.remove(_pref);
    }
    await _load();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _load() async {
    try {
      final v = await Auth.instance.getAs('hall');
      final m = <String, Map>{
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map) '${e.key}': e.value as Map,
      };
      if (!mounted) return;
      setState(() {
        rows = m;
        loaded = true;
        if (!busy && !_away) joined = m.containsKey(_uid);
      });
    } catch (_) {
      if (mounted) setState(() => loaded = true);
    }
  }

  Future<void> _join() async {
    if (busy) return;
    setState(() => busy = true);
    final msg = ScaffoldMessenger.of(context);
    try {
      final u = await MyProfile.get();
      // the small still copy: a published link stops working when the photo
      // changes, and phones with this version show the published one anyway
      final a = await hallThumb('${u['avatar'] ?? ''}');
      final n = '${u['fullName'] ?? ''}'.trim();
      final row = {
        'n': (n.isEmpty ? 'طالب' : n).characters.take(80).toString(),
        'g': '${u['governorate'] ?? ''}'.characters.take(30).toString(),
        'a': a,
        'at': Points.instance.now(),
      };
      final ok = await Auth.instance.putAs('hall/$_uid', row);
      if (!ok) throw 'x';
      _mine = row;
      (await SharedPreferences.getInstance()).setString(_pref, _uid);
      rows[_uid] = row;
      joined = true;
      msg.showSnackBar(
        const SnackBar(content: Text('دخلت القاعة، همّتك تشتعل')),
      );
    } catch (_) {
      msg.showSnackBar(
        const SnackBar(content: Text('ما كدرت أدخل القاعة، حاول مرة ثانية')),
      );
    }
    if (mounted) setState(() => busy = false);
  }

  void _leave({bool quiet = false}) {
    if (!joined || !Auth.instance.signedIn) return;
    if (widget.seed != null) {
      joined = false;
      if (!quiet) setState(() => rows.remove(_uid));
      return;
    }
    joined = false;
    Auth.instance.putAs('hall/$_uid', null);
    SharedPreferences.getInstance().then((p) => p.remove(_pref));
    if (!quiet) {
      rows.remove(_uid);
      _mine = null;
      setState(() {});
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('طلعت من القاعة')));
    }
  }

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: off
          ? Column(
              children: [
                _top(const []),
                const Expanded(
                  child: EmptyState(
                    icon: Icons.local_fire_department_outlined,
                    text: 'القاعة مسكّرة هسه',
                  ),
                ),
              ],
            )
          : !Auth.instance.signedIn
          ? _guest()
          : !loaded
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : _hall(),
    );
  }

  // the dark hall ceiling with the fire in the middle
  Widget _top(List<Widget> children) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_ink, AppColors.greenDark, AppColors.green],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
    ),
    child: SafeArea(
      bottom: false,
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Embers())),
          Column(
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
                        'قاعة الهمّة',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                child: Column(children: children),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _guest() => ListView(
    padding: EdgeInsets.zero,
    children: [
      _top([
        const _BigFlame(),
        const SizedBox(height: 8),
        const Text(
          'قاعة الهمّة',
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'سجّل دخولك حتى تدخل القاعة وتشوف زملاءك من كل المحافظات.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, height: 1.6),
        ),
        const SizedBox(height: 14),
        _HallButton(
          text: 'تسجيل الدخول',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LoginPage()),
          ),
        ),
      ]),
      const SizedBox(height: 18),
      const _Legend(),
    ],
  );

  Widget _hall() {
    final now = Points.instance.now();
    final list = [
      for (final e in rows.entries)
        if ('${e.value['n'] ?? ''}'.isNotEmpty && e.value['at'] is num)
          (e.key, e.value),
    ]..sort((a, b) => (a.$2['at'] as num).compareTo(b.$2['at'] as num));
    final mine = rows[_uid];
    final govs = {
      for (final (_, r) in list)
        if ('${r['g'] ?? ''}'.isNotEmpty) '${r['g']}',
    };
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _top([
            Row(
              children: [
                const _BigFlame(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${list.length} طالب بالقاعة',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        govs.isEmpty
                            ? 'من كل المحافظات'
                            : 'من ${govs.length} محافظة',
                        style: const TextStyle(
                          color: _gold,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: joined
                  ? Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .18),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _gold.withValues(alpha: .4)),
                      ),
                      child: Row(
                        children: [
                          const AkIcon(
                            Icons.timer_outlined,
                            color: _gold,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'وقتك بالقاعة',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            mine == null
                                ? '00:00'
                                : hallClock(now - (mine['at'] as num)),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: _gold,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 14),
            _HallButton(
              text: joined ? 'اطلع من القاعة' : 'ادخل القاعة',
              leave: joined,
              busy: busy,
              onTap: joined ? () => _leave() : _join,
            ),
          ]),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Legend(),
                    const SizedBox(height: 14),
                    if (list.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: 30,
                          horizontal: 20,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.event_seat_outlined,
                              size: 46,
                              color: AppColors.border,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'القاعة فارغة هسه. كون أول من يدخل وتشعل الهمّة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.muted,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (_, c) => GridView.count(
                          crossAxisCount: c.maxWidth < 360 ? 3 : 4,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 8,
                          childAspectRatio: c.maxWidth < 360 ? .62 : .55,
                          children: [
                            for (final (u, r) in list)
                              _HallCard(
                                key: ValueKey(u),
                                uid: u,
                                row: r,
                                ms: now - (r['at'] as num),
                                me: u == _uid,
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
      ),
    );
  }
}

const _fire = [
  Colors.transparent,
  Color(0xFFE9C987),
  Color(0xFFB4622D),
  Color(0xFFD9573B),
];

// what the rings around the photos mean
class _Legend extends StatelessWidget {
  const _Legend();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Row(
      children: [
        for (final (i, l) in const [
          (1, '5 دقايق'),
          (2, '20 دقيقة'),
          (3, '45 دقيقة'),
        ])
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: _fire[i].withValues(alpha: .14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  flames(i, 11),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      l,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _BigFlame extends StatefulWidget {
  const _BigFlame();
  @override
  State<_BigFlame> createState() => _BigFlameState();
}

class _BigFlameState extends State<_BigFlame>
    with SingleTickerProviderStateMixin {
  late final c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: 74,
    height: 74,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: .07),
      border: Border.all(color: const Color(0x55E9C987)),
    ),
    child: ScaleTransition(
      scale: Tween(
        begin: .9,
        end: 1.08,
      ).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)),
      child: const AkIcon(
        Icons.local_fire_department_rounded,
        size: 46,
        color: Color(0xFFE9C987),
        shadows: [Shadow(color: Color(0xFFB4622D), blurRadius: 22)],
      ),
    ),
  );
}

class _HallButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final bool leave, busy;
  const _HallButton({
    required this.text,
    required this.onTap,
    this.leave = false,
    this.busy = false,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: leave
            ? Colors.white.withValues(alpha: .12)
            : const Color(0xFFE9C987),
        foregroundColor: leave ? Colors.white : const Color(0xFF0E3522),
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: leave ? const BorderSide(color: Colors.white24) : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: busy ? null : onTap,
      icon: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              leave ? Icons.logout_rounded : Icons.local_fire_department,
              size: 20,
            ),
      label: Text(text, style: const TextStyle(fontWeight: FontWeight.w900)),
    ),
  );
}

// one seat in the hall: the photo in a ring that burns with the time
class _HallCard extends StatelessWidget {
  final String uid;
  final Map row;
  final num ms;
  final bool me;
  const _HallCard({
    super.key,
    required this.uid,
    required this.row,
    required this.ms,
    this.me = false,
  });

  @override
  Widget build(BuildContext context) {
    final n = '${row['n'] ?? ''}';
    final a = '${row['a'] ?? ''}';
    final t = hallTier(ms);
    final init = Container(
      color: Color(hallHue(n)),
      alignment: Alignment.center,
      child: Text(
        n.isEmpty ? 'ط' : n.characters.first,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.scale(scale: .85 + .15 * v, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
        decoration: BoxDecoration(
          color: me ? AppColors.green : AppColors.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(40),
            bottom: Radius.circular(16),
          ),
          border: Border.all(color: me ? AppColors.green : AppColors.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F2A2622),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: t == 0
                    ? null
                    : SweepGradient(colors: [_fire[t], _fire[1], _fire[t]]),
                color: t == 0 ? (me ? Colors.white24 : AppColors.border) : null,
                boxShadow: [
                  if (t > 0)
                    BoxShadow(
                      color: _fire[t].withValues(alpha: .6),
                      blurRadius: 6.0 + t * 5,
                      spreadRadius: t * 1.2,
                    ),
                ],
              ),
              child: ClipOval(
                child: ValueListenableBuilder<ProfileMedia?>(
                  valueListenable: ProfileMediaStore.instance.watch(uid),
                  builder: (_, media, _) {
                    final photo = media?.avatar, src = photo == null ? a : '';
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        init,
                        if (photo != null)
                          PublishedImage(
                            photo,
                            width: 140,
                            fallback: const SizedBox(),
                          )
                        else if (src.startsWith('data:image/') ||
                            src.startsWith('https:'))
                          NetImage(src, fallbackWidget: const SizedBox()),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (t > 0)
              SizedBox(height: 12.6, child: flames(t, 11))
            else
              const SizedBox(height: 12.6),
            FullText(
              n,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: me ? Colors.white : AppColors.text,
              ),
            ),
            FullText(
              '${row['g'] ?? ''}'.isEmpty ? 'العراق' : '${row['g']}',
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                color: me ? Colors.white70 : AppColors.muted,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: me
                    ? Colors.white.withValues(alpha: .14)
                    : AppColors.greenLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                hallClock(ms),
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: me ? const Color(0xFFE9C987) : AppColors.green,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// small gold sparks floating up in the dark
class _Embers extends CustomPainter {
  const _Embers();
  @override
  void paint(Canvas canvas, Size size) {
    var seed = 11;
    double r() {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    }

    final p = Paint();
    for (var i = 0; i < 34; i++) {
      p.color = const Color(0xFFE9C987).withValues(alpha: .08 + r() * .22);
      canvas.drawCircle(
        Offset(r() * size.width, r() * size.height),
        .8 + r() * 1.8,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
