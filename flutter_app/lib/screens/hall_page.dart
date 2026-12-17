import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/points.dart';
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
  const HallPage({super.key});
  @override
  State<HallPage> createState() => _HallPageState();
}

class _HallPageState extends State<HallPage>
    with WidgetsBindingObserver, McHold<HallPage> {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('قاعة الهمّة')),
      body: off
          ? const EmptyState(
              icon: Icons.local_fire_department_outlined,
              text: 'القاعة مسكّرة هسه',
            )
          : !Auth.instance.signedIn
          ? _guest()
          : !loaded
          ? const Center(child: CircularProgressIndicator())
          : _hall(),
    );
  }

  Widget _guest() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _Hero(
        children: [
          const _BigFlame(),
          const SizedBox(height: 8),
          const Text(
            'قاعة الهمّة',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'سجّل دخولك حتى تدخل القاعة وتشوف زملاءك من كل المحافظات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, height: 1.6),
          ),
          const SizedBox(height: 12),
          _HallButton(
            text: 'تسجيل الدخول',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoginPage()),
            ),
          ),
        ],
      ),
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _Hero(
            children: [
              const _BigFlame(),
              const SizedBox(height: 6),
              Text(
                '${list.length} طالب بالقاعة',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                child: joined
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                          children: [
                            const Text(
                              'وقتك بالقاعة',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              mine == null
                                  ? '00:00'
                                  : hallClock(now - (mine['at'] as num)),
                              style: const TextStyle(
                                color: Color(0xFFFFD58A),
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
              const SizedBox(height: 12),
              _HallButton(
                text: joined ? 'اطلع من القاعة' : 'ادخل القاعة',
                leave: joined,
                busy: busy,
                onTap: joined ? () => _leave() : _join,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 30, horizontal: 20),
              child: Text(
                'القاعة فارغة هسه. كون أول من يدخل وتشعل الهمّة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.6),
              ),
            )
          else
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: .58,
              children: [
                for (final (u, r) in list)
                  _HallCard(
                    key: ValueKey(u),
                    row: r,
                    ms: now - (r['at'] as num),
                    me: u == _uid,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final List<Widget> children;
  const _Hero({required this.children});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF3B1306), Color(0xFF7C2D12), Color(0xFFC2410C)],
      ),
    ),
    child: Column(children: children),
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
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween(
      begin: .92,
      end: 1.08,
    ).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)),
    child: const Icon(
      Icons.local_fire_department,
      size: 54,
      color: Color(0xFFFFB347),
      shadows: [Shadow(color: Color(0xFFFF6A00), blurRadius: 24)],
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
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: leave ? Colors.white24 : const Color(0xFFFFB347),
        foregroundColor: leave ? Colors.white : const Color(0xFF3B1306),
        padding: const EdgeInsets.symmetric(vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: busy ? null : onTap,
      child: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(text, style: const TextStyle(fontWeight: FontWeight.w900)),
    ),
  );
}

class _HallCard extends StatelessWidget {
  final Map row;
  final num ms;
  final bool me;
  const _HallCard({
    super.key,
    required this.row,
    required this.ms,
    this.me = false,
  });

  @override
  Widget build(BuildContext context) {
    final n = '${row['n'] ?? ''}';
    final a = '${row['a'] ?? ''}';
    final t = hallTier(ms);
    const fire = [
      Colors.transparent,
      Color(0xFFFDBA74),
      Color(0xFFF97316),
      Color(0xFFDC2626),
    ];
    final photo = a.startsWith('data:image/') || a.startsWith('https:');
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
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        decoration: BoxDecoration(
          color: me ? const Color(0xFFFFF4E6) : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: me ? const Color(0xFFF97316) : AppColors.border,
          ),
        ),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t == 0 ? AppColors.border : fire[t],
                boxShadow: [
                  if (t > 0)
                    BoxShadow(
                      color: fire[t].withValues(alpha: .7),
                      blurRadius: 6.0 + t * 5,
                      spreadRadius: t * 1.5,
                    ),
                ],
              ),
              child: ClipOval(
                child: photo
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          init,
                          NetImage(a, fallbackWidget: const SizedBox()),
                        ],
                      )
                    : init,
              ),
            ),
            if (t > 0)
              Text('🔥' * t, style: const TextStyle(fontSize: 9, height: 1.4))
            else
              const SizedBox(height: 12.6),
            Text(
              n,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '${row['g'] ?? ''}'.isEmpty ? 'العراق' : '${row['g']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: AppColors.muted),
            ),
            const Spacer(),
            Text(
              hallClock(ms),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: Color(0xFFC2410C),
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
