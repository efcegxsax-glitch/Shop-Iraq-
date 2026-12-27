import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../widgets/glyphs.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import 'account_pages.dart';

/// عجلة الحظ (js/wheel.js): one spin a day after studying (wheel/cfg/min
/// minutes, an hour by default). The prize is drawn by the Worker ("spin"),
/// which checks the day's study (rw/{uid}.dm) and writes
/// wheelSpin/{uid}/{day}; this page turns the wheel to that prize, then
/// claims its points under the database rules. A phone-credit prize asks for
/// the network and the number.

const wheelSeg = ['10', '100', '10', '1000', '10', '100', '10', 'card'];
const _lab = {'10': '10', '100': '100', '1000': '1000', 'card': 'رصيد'};
const _sub = {
  '10': 'نقاط',
  '100': 'نقطة',
  '1000': 'نقطة',
  'card': 'زين · آسيا',
};
const _col = [
  [Color(0xFF9F1239), Color(0xFFE11D48)],
  [Color(0xFF1E3A8A), Color(0xFF2563EB)],
  [Color(0xFF065F46), Color(0xFF059669)],
  [Color(0xFF92400E), Color(0xFFF59E0B)],
  [Color(0xFF9F1239), Color(0xFFE11D48)],
  [Color(0xFF1E3A8A), Color(0xFF2563EB)],
  [Color(0xFF065F46), Color(0xFF059669)],
  [Color(0xFF4C1D95), Color(0xFF7C3AED)],
];
const _tau = math.pi * 2;
const _s = _tau / 8;

/// The wheel's day: Baghdad time on the server's clock (website: _whDay).
({int n, String s}) wheelDay(int serverNow) {
  final t = serverNow + 3 * 3600000;
  final d = DateTime.fromMillisecondsSinceEpoch(t, isUtc: true);
  String p(int x) => x.toString().padLeft(2, '0');
  return (n: t ~/ 86400000, s: '${d.year}-${p(d.month)}-${p(d.day)}');
}

/// What the button says, and whether it can be pressed (website: _whUi).
({String btn, String txt, bool on}) wheelUi({
  required bool signedIn,
  required Map cfg,
  required int mins,
  required bool busy,
  required Map? spin,
}) {
  final need = cfg['min'] is num ? (cfg['min'] as num).toInt() : 60;
  final m = math.min(need, mins);
  if (!signedIn) {
    return (btn: 'سجّل دخول حتى تلف', txt: 'دراسة اليوم', on: true);
  }
  if (cfg['on'] == false) {
    return (btn: 'العجلة متوقفة هسه', txt: 'دراسة اليوم', on: false);
  }
  if (busy) return (btn: 'تدور...', txt: 'دراسة اليوم', on: false);
  if (spin != null) {
    return (btn: 'لفيت اليوم · ترجع باچر', txt: 'خلصت دراسة اليوم', on: false);
  }
  if (m < need) {
    return (
      btn: 'باقيلك ${need - m} دقيقة دراسة',
      txt: 'ادرس وتنفتح لفة اليوم',
      on: false,
    );
  }
  return (btn: 'لفّ العجلة', txt: 'لفة اليوم جاهزة!', on: true);
}

/// How far to turn from [th] at speed [v] to stop with wedge [idx] under
/// the flapper (at least two more turns), and how long it takes while
/// slowing down (ease-out cubic: the start speed stays [v]).
({double d, double t}) wheelAim(double th, double v, int idx, double jit) {
  final want = -((idx + 0.5) * _s + jit);
  final delta = ((want - th) % _tau + _tau) % _tau;
  final k = math.max(2, ((v * 5.2 / 3 - delta) / _tau).round());
  final d = delta + k * _tau;
  return (d: d, t: 3 * d / v);
}

/// The wedge under the flapper when the face is turned by [th].
int wheelWedgeAt(double th) {
  final a = ((-th) % _tau + _tau) % _tau;
  return (a / _s).floor() % 8;
}

/// An Iraqi mobile number as 07XXXXXXXXX, or null (website: _whCard).
String? wheelPhone(String raw) {
  var ph = raw.replaceAllMapped(
    RegExp('[٠-٩]'),
    (m) => '${'٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!)}',
  );
  ph = ph.replaceAll(RegExp(r'\D'), '');
  if (ph.startsWith('964')) ph = '0${ph.substring(3)}';
  if (ph.startsWith('7')) ph = '0$ph';
  return RegExp(r'^07\d{9}$').hasMatch(ph) ? ph : null;
}

class WheelPage extends StatefulWidget {
  const WheelPage({super.key});
  @override
  State<WheelPage> createState() => _WheelPageState();
}

class WheelConfetti {
  double x, y, vx, vy, r, vr, s, l;
  final Color c;
  WheelConfetti(
    this.x,
    this.y,
    this.vx,
    this.vy,
    this.r,
    this.vr,
    this.s,
    this.c,
    this.l,
  );
}

class _WheelPageState extends State<WheelPage>
    with SingleTickerProviderStateMixin {
  final rnd = math.Random();
  late final Ticker ticker;
  Duration last = Duration.zero;

  // state from the database
  Map cfg = {};
  int mins = 0;
  Map? spin;
  ({int n, String s})? day;
  Timer? poll;

  // the motion (website: w.th, w.v, w.mode ...)
  double th = 0, v = 0, flap = 0, fv = 0;
  String mode = '';
  Map? ans;
  double th0 = 0, bigD = 0, bigT = 0, t0 = 0, clock = 0;
  int peg = 0, target = 0;
  int? win;
  bool busy = false, claiming = false;
  final conf = <WheelConfetti>[];
  double lastClick = 0;

  // the credit form
  String net = 'zain';
  final phone = TextEditingController();
  String claimText = '';

  @override
  void initState() {
    super.initState();
    ticker = createTicker(_frame)..start();
    _load();
    poll = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    ticker.dispose();
    poll?.cancel();
    phone.dispose();
    super.dispose();
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _load() async {
    try {
      final c = await Rtdb.instance.get('wheel/cfg');
      cfg = c is Map ? c : {};
    } catch (_) {}
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        await Points.instance.syncClock();
        final d = wheelDay(Points.instance.now());
        day = d;
        final r = await Future.wait([
          a.getAs('rw/${a.uid}'),
          a.getAs('wheelSpin/${a.uid}/${d.s}'),
        ]);
        final rw = r[0];
        mins = rw is Map && rw['d'] == d.n && rw['dm'] is num
            ? (rw['dm'] as num).toInt()
            : 0;
        if (!busy && r[1] is Map) {
          spin = Map.of(r[1] as Map);
          _settle(false);
        }
        if (phone.text.isEmpty) {
          final ph = await a.getAs('users/${a.uid}/phone');
          if (ph is String && phone.text.isEmpty) phone.text = ph;
        }
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  // ---------- motion ----------
  void _frame(Duration now) {
    final dt = math.min(0.05, (now - last).inMicroseconds / 1e6);
    last = now;
    clock = now.inMicroseconds / 1e6;
    if (mode == 'wind') {
      v = math.min(14, v + 28 * dt);
      th += v * dt;
      if (ans != null && v >= 14) _aim();
    } else if (mode == 'stop') {
      final u = math.min(1.0, (clock - t0) / bigT);
      final e = 1 - math.pow(1 - u, 3);
      final prev = th;
      th = th0 + bigD * e;
      v = (th - prev) / math.max(dt, 0.001);
      if (u >= 1) {
        mode = '';
        v = 0;
        _landed();
      }
    }
    // the pegs kick the flapper; each kick clicks
    final pg = (th / (_s / 2)).floor();
    if (pg != peg) {
      peg = pg;
      fv -= math.min(22, 4 + v.abs() * 1.6);
      if (clock - lastClick > .028 && v.abs() < 9) {
        lastClick = clock;
        HapticFeedback.selectionClick();
      }
    }
    fv += (-140 * flap - 10 * fv) * dt;
    flap = (flap + fv * dt).clamp(-0.75, 0.2);
    for (var i = conf.length - 1; i >= 0; i--) {
      final p = conf[i];
      p.vy += 260 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.r += p.vr * dt;
      p.l -= dt;
      if (p.l <= 0 || p.y > 500) conf.removeAt(i);
    }
    if (mounted) setState(() {});
  }

  Future<void> _spin() async {
    final a = Auth.instance;
    if (!a.signedIn) {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    if (busy || spin != null) return;
    final url = await a.tutorUrl();
    final token = await a.token();
    if (url.isEmpty || token == null) {
      _toast('ما نكدر نوصل للسيرفر هسه، جرب بعد شوية');
      return;
    }
    setState(() {
      busy = true;
      win = null;
      ans = null;
      mode = 'wind';
    });
    HapticFeedback.lightImpact();
    Map? res;
    try {
      final r = await http.post(
        Uri.parse('$url/'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'mode': 'spin'}),
      );
      if (r.statusCode == 200) {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        if (j is Map) res = j;
      }
    } catch (_) {}
    ans = res == null || res['ok'] != true
        ? {'fail': true, 'why': res?['why']}
        : res;
    if (mode == 'wind' && v >= 14) _aim();
  }

  // stop on the prize's wedge (or, after a failure, anywhere), a few turns from here
  void _aim() {
    final a = ans;
    if (a == null || mode != 'wind') return;
    int idx;
    if (a['fail'] == true) {
      idx = rnd.nextInt(8);
    } else {
      final opts = [
        for (var i = 0; i < 8; i++)
          if (wheelSeg[i] == '${a['r']}') i,
      ];
      idx = opts.isEmpty ? rnd.nextInt(8) : opts[rnd.nextInt(opts.length)];
    }
    final jit = (rnd.nextDouble() - 0.5) * _s * 0.6;
    final aim = wheelAim(th, v, idx, jit);
    bigD = aim.d;
    bigT = aim.t;
    th0 = th;
    t0 = clock;
    mode = 'stop';
    target = idx;
  }

  void _landed() {
    final a = ans;
    busy = false;
    if (a == null || a['fail'] == true) {
      final why = a?['why'];
      _toast(
        why == 'study'
            ? 'لازم تدرس ${cfg['min'] ?? 60} دقيقة اليوم أول'
            : why == 'off'
            ? 'العجلة متوقفة هسه'
            : 'صار خلل بالاتصال، لفتك باقية. جرب مرة ثانية',
      );
      return;
    }
    win = target;
    final big = a['r'] == '1000' || a['r'] == 'card';
    HapticFeedback.heavyImpact();
    const cols = [
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFF10B981),
      Color(0xFF3B82F6),
      Color(0xFFA855F7),
      Color(0xFFFDE68A),
      Colors.white,
    ];
    for (var i = 0; i < (big ? 180 : 90); i++) {
      conf.add(
        WheelConfetti(
          180,
          160,
          (rnd.nextDouble() - .5) * 520,
          -rnd.nextDouble() * 520 - 120,
          rnd.nextDouble() * 6,
          (rnd.nextDouble() - .5) * 14,
          6 + rnd.nextDouble() * 6,
          cols[i % cols.length],
          2.2 + rnd.nextDouble(),
        ),
      );
    }
    spin = {'r': '${a['r']}', 'pts': a['pts'], 'c': false};
    _settle(true);
  }

  // claim the points of a spin not yet claimed (also when the page opens on one)
  Future<void> _settle(bool fresh) async {
    final s = spin, d = day, a = Auth.instance;
    if (s == null || d == null || !a.signedIn || busy) return;
    if (s['r'] == 'card') return;
    final pts = s['pts'] is num ? (s['pts'] as num).toInt() : 0;
    if (s['c'] == true) {
      claimText = 'انضافت لنقاطك';
      return;
    }
    if (claiming) return;
    claiming = true;
    claimText = 'جاي تنضاف لنقاطك...';
    final path = 'wheelSpin/${a.uid}/${d.s}';
    try {
      final np = await Points.instance.add(
        pts,
        claim: true,
        extra: {'$path/c': true, 'users/${a.uid}/pc': path},
      );
      if (np == null) {
        claimText = 'ما انضافت هسه، تنضاف لمن ترجع تفتح الصفحة';
      } else {
        s['c'] = true;
        claimText = 'انضافت لنقاطك ✓';
        unawaited(addWalletTx(title: 'عجلة الحظ', amount: '+$pts نقطة'));
        if (fresh) _toast('مبروك! +$pts نقطة');
      }
    } finally {
      claiming = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _card() async {
    final a = Auth.instance, d = day;
    if (!a.signedIn || d == null) return;
    final ph = wheelPhone(phone.text);
    if (ph == null) {
      _toast('اكتب رقمك صحيح: 11 رقم يبدي بـ 07');
      return;
    }
    final ok = await a.patchAs('wheelSpin/${a.uid}/${d.s}', {
      'net': net,
      'phone': ph,
    });
    if (ok) {
      spin?['net'] = net;
      spin?['phone'] = ph;
      _toast('وصلنا رقمك، الكارت بالطريق');
      setState(() {});
    } else {
      _toast('ما انرسل، جرب مرة ثانية');
    }
  }

  @override
  Widget build(BuildContext context) {
    final need = cfg['min'] is num ? (cfg['min'] as num).toInt() : 60;
    final m = math.min(need, mins);
    final ui = wheelUi(
      signedIn: Auth.instance.signedIn,
      cfg: cfg,
      mins: mins,
      busy: busy,
      spin: spin,
    );
    const ink = Color(0xFF0E3522), gold = Color(0xFFE9C987);
    final pad = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: const Color(0xFF071C11),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.45),
            radius: 1.1,
            colors: [Color(0xFF1C5B3A), Color(0xFF0E3522), Color(0xFF071C11)],
            stops: [0, .45, 1],
          ),
        ),
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, pad + 6, 16, 30),
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'رجوع',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
                const AkIcon(Icons.casino_rounded, color: gold, size: 22),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'عجلة الحظ',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: gold.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: gold.withValues(alpha: .5)),
                  ),
                  child: const Text(
                    'لفة كل يوم',
                    style: TextStyle(
                      color: gold,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(
                    painter: WheelPainter(
                      th: th,
                      flap: flap,
                      t: clock,
                      mode: win != null
                          ? 'win'
                          : mode.isNotEmpty
                          ? 'run'
                          : 'idle',
                      win: win,
                      conf: conf,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: gold.withValues(alpha: .15),
                                  shape: BoxShape.circle,
                                ),
                                child: const AkIcon(
                                  Icons.timer_outlined,
                                  size: 18,
                                  color: gold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ui.txt,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '$m / $need د',
                                style: const TextStyle(
                                  color: gold,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: need == 0 ? 0 : m / need,
                              minHeight: 9,
                              backgroundColor: Colors.white12,
                              color: gold,
                            ),
                          ),
                          const SizedBox(height: 14),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(30),
                              boxShadow: ui.on
                                  ? [
                                      BoxShadow(
                                        color: gold.withValues(alpha: .5),
                                        blurRadius: 22,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: SizedBox(
                              height: 54,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: gold,
                                  foregroundColor: ink,
                                  disabledBackgroundColor: Colors.white12,
                                  disabledForegroundColor: Colors.white60,
                                  textStyle: const TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontWeight: FontWeight.w900,
                                    fontSize: 17,
                                  ),
                                ),
                                onPressed: ui.on ? _spin : null,
                                child: Text(ui.btn),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          _Odd(Color(0xFFE11D48), '10'),
                          _Odd(Color(0xFF2563EB), '100'),
                          _Odd(Color(0xFFF59E0B), '1000'),
                          _Odd(Color(0xFF7C3AED), 'رصيد'),
                        ],
                      ),
                    ),
                    if (spin != null && !busy) ...[
                      const SizedBox(height: 14),
                      _won(spin!),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'لفة وحدة كل يوم بعد ما تدرس بالتطبيق. النقاط تنضاف لحسابك مباشرة.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 12),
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

  Widget _won(Map s) {
    const white = TextStyle(color: Colors.white);
    Widget box(List<Widget> c, {bool big = false}) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: big ? const Color(0x33E9C987) : Colors.white10,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x66E9C987)),
      ),
      child: Column(children: c),
    );
    if (s['r'] == 'card') {
      if (s['net'] != null) {
        return box([
          const Icon(
            Icons.smartphone_rounded,
            size: 36,
            color: Color(0xFFFDE68A),
          ),
          const Text(
            'كارت الرصيد بالطريق',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
          Text(
            '${s['net'] == 'zain' ? 'زين' : 'آسيا'} · ${s['phone'] ?? ''}',
            style: white,
          ),
          Text(
            s['st'] == 'sent' ? 'وصلك الكارت ✓' : 'نرسله خلال 48 ساعة',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ]);
      }
      return box([
        cheer(36, color: const Color(0xFFFDE68A)),
        const Text(
          'مبروك! ربحت كارت رصيد',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 18,
          ),
        ),
        const Text('اختار شركة خطك واكتب رقمك:', style: white),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'zain', label: Text('زين')),
            ButtonSegment(value: 'asia', label: Text('آسيا')),
          ],
          selected: {net},
          onSelectionChanged: (v) => setState(() => net = v.first),
          style: SegmentedButton.styleFrom(
            foregroundColor: Colors.white,
            selectedForegroundColor: const Color(0xFF0E3522),
            selectedBackgroundColor: const Color(0xFFE9C987),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          maxLength: 13,
          style: white,
          decoration: const InputDecoration(
            hintText: '07XX XXX XXXX',
            hintStyle: TextStyle(color: Colors.white38),
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE9C987),
            foregroundColor: const Color(0xFF0E3522),
          ),
          onPressed: _card,
          child: const Text('أرسل'),
        ),
      ], big: true);
    }
    final pts = s['pts'] is num ? (s['pts'] as num).toInt() : 0;
    return box([
      Icon(
        pts >= 1000
            ? Icons.savings_rounded
            : pts >= 100
            ? Icons.auto_awesome_rounded
            : Icons.star_rounded,
        size: 38,
        color: const Color(0xFFFDE68A),
      ),
      Text(
        '+$pts نقطة',
        style: const TextStyle(
          color: Color(0xFFFDE68A),
          fontWeight: FontWeight.w900,
          fontSize: 24,
        ),
      ),
      Text(
        claimText.isEmpty
            ? (s['c'] == true ? 'انضافت لنقاطك' : 'جاي تنضاف لنقاطك...')
            : claimText,
        style: white,
      ),
      const Text(
        'لفتك الجاية باچر',
        style: TextStyle(color: Colors.white60, fontSize: 12),
      ),
    ], big: pts >= 1000);
  }
}

class _Odd extends StatelessWidget {
  final Color c;
  final String t;
  const _Odd(this.c, this.t);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white54, width: 1.5),
        ),
      ),
      const SizedBox(width: 5),
      Text(
        t,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

ui.Picture? _faceCache;
double _faceR = 0;

/// The wheel face, drawn once for a size (it only turns).
ui.Picture _face(double r) {
  if (_faceCache != null && _faceR == r) return _faceCache!;
  final rec = ui.PictureRecorder();
  final g = Canvas(rec);
  for (var i = 0; i < 8; i++) {
    final a0 = -math.pi / 2 + i * _s;
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    g.drawArc(
      rect,
      a0,
      _s,
      true,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          r,
          [_col[i][1], _col[i][1], _col[i][0]],
          [0, .55, 1],
        ),
    );
    final a1 = a0 + _s;
    g.drawArc(
      rect,
      a0,
      _s,
      true,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(math.cos(a0) * r, math.sin(a0) * r),
          Offset(math.cos(a1) * r, math.sin(a1) * r),
          [
            const Color(0x1AFFFFFF),
            const Color(0x00FFFFFF),
            const Color(0x2E000000),
          ],
          [0, .5, 1],
        ),
    );
  }
  for (var i = 0; i < 8; i++) {
    final a = -math.pi / 2 + i * _s;
    final p0 = Offset(math.cos(a) * r * .2, math.sin(a) * r * .2);
    final p1 = Offset(math.cos(a) * r, math.sin(a) * r);
    g.drawLine(
      p0,
      p1,
      Paint()
        ..color = const Color(0xFF7C5A12)
        ..strokeWidth = 4,
    );
    g.drawLine(
      p0,
      p1,
      Paint()
        ..color = const Color(0xFFFDE68A)
        ..strokeWidth = 1.6,
    );
  }
  for (var i = 0; i < 8; i++) {
    final k = wheelSeg[i], a = -math.pi / 2 + (i + .5) * _s;
    final big = k == '1000' || k == 'card';
    g.save();
    g.rotate(a);
    g.translate(r * .64, 0);
    g.rotate(math.pi / 2);
    final size = r * (k == '1000' || k == 'card' ? .15 : .17);
    final tp = TextPainter(
      text: TextSpan(
        text: _lab[k],
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: size,
          fontWeight: FontWeight.w900,
          color: big ? const Color(0xFFFEF3C7) : Colors.white,
          shadows: [
            Shadow(
              color: big ? const Color(0xE6FDE68A) : const Color(0x99000000),
              blurRadius: big ? 10 : 3,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(g, Offset(-tp.width / 2, -tp.height / 2));
    final sp = TextPainter(
      text: TextSpan(
        text: _sub[k],
        style: TextStyle(
          fontFamily: 'Tajawal',
          fontSize: r * .068,
          fontWeight: FontWeight.w700,
          color: const Color(0xD9FFFFFF),
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    sp.paint(g, Offset(-sp.width / 2, r * .14 - sp.height / 2));
    g.restore();
  }
  g.drawCircle(
    Offset.zero,
    r * .985,
    Paint()
      ..color = const Color(0x59000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .03,
  );
  for (var i = 0; i < 16; i++) {
    final a = -math.pi / 2 + i * _s / 2;
    final o = Offset(math.cos(a) * r * .92, math.sin(a) * r * .92);
    final pr = i.isOdd ? r * .018 : r * .03;
    g.drawCircle(
      o,
      pr,
      Paint()
        ..shader = ui.Gradient.radial(
          o - Offset(pr * .4, pr * .4),
          pr,
          [Colors.white, const Color(0xFFE5E7EB), const Color(0xFF6B7280)],
          [0, .4, 1],
        ),
    );
  }
  _faceR = r;
  return _faceCache = rec.endRecording();
}

class WheelPainter extends CustomPainter {
  final double th, flap, t;
  final String mode;
  final int? win;
  final List<WheelConfetti> conf;
  WheelPainter({
    required this.th,
    required this.flap,
    required this.t,
    required this.mode,
    required this.win,
    required this.conf,
  });

  @override
  void paint(Canvas g, Size size) {
    final wd = size.width, h = size.height;
    final cx = wd / 2, cy = h / 2 + 6, rr = wd * .43, r = rr * .86;
    final c = Offset(cx, cy);
    g.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24)),
    );
    g.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24)),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, cy - rr * .4),
          wd * .8,
          [
            const Color(0xFF2A7350),
            const Color(0xFF154A2F),
            const Color(0xFF071C11),
          ],
          [0, .55, 1],
        ),
    );
    g.drawPath(
      Path()
        ..moveTo(cx - 30, 0)
        ..lineTo(cx + 30, 0)
        ..lineTo(cx + rr * 1.2, h)
        ..lineTo(cx - rr * 1.2, h)
        ..close(),
      Paint()..color = const Color(0x12FFFFFF),
    );
    g.drawOval(
      Rect.fromCenter(
        center: Offset(cx, cy + rr * .08),
        width: rr * 2.04,
        height: rr * 2,
      ),
      Paint()
        ..color = const Color(0x8C000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    // the gold rim
    g.drawCircle(
      c,
      rr,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(cx - rr, cy - rr),
          Offset(cx + rr, cy + rr),
          const [
            Color(0xFFFFF1B8),
            Color(0xFFE5B53A),
            Color(0xFF8A5A0B),
            Color(0xFFE9C25B),
            Color(0xFF7A4E08),
          ],
          [0, .25, .5, .75, 1],
        ),
    );
    g.drawCircle(
      c,
      r * 1.035,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(cx, cy - rr),
          Offset(cx, cy + rr),
          const [Color(0xFF6B4508), Color(0xFFF7D774)],
        ),
    );
    // bulbs
    for (var i = 0; i < 24; i++) {
      final a = i / 24 * _tau;
      final o = Offset(
        cx + math.cos(a) * rr * .935,
        cy + math.sin(a) * rr * .935,
      );
      final on = mode == 'win'
          ? (t * 6).floor() % 2 == 0
          : mode == 'run'
          ? (i + (t * 14).floor()) % 3 == 0
          : (i + (t * 2.5).floor()) % 2 == 0;
      if (on) {
        g.drawCircle(
          o,
          rr * .05,
          Paint()
            ..color = const Color(0x88FDE68A)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
      }
      g.drawCircle(
        o,
        rr * .03,
        Paint()..color = on ? const Color(0xFFFFFBEB) : const Color(0xFF78350F),
      );
    }
    // the turning face
    g.save();
    g.translate(cx, cy);
    g.rotate(th);
    g.drawPicture(_face(r));
    if (win != null) {
      g.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r),
        -math.pi / 2 + win! * _s,
        _s,
        true,
        Paint()
          ..color = const Color(0xFFFFFBEB)
              .withValues(alpha: .25 + .2 * math.sin(t * 8)),
      );
    }
    g.restore();
    // gloss that stays still
    g.drawArc(
      Rect.fromCenter(
        center: Offset(cx, cy - r * .32),
        width: r * 1.64,
        height: r * 1.2,
      ),
      math.pi,
      math.pi,
      false,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(cx, cy - r),
          Offset(cx, cy + r * .2),
          const [Color(0x38FFFFFF), Color(0x00FFFFFF)],
          [0, .6],
        ),
    );
    g.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          const [Color(0x00000000), Color(0x47000000)],
          [.6, 1],
        ),
    );
    // hub
    final hr = r * .2;
    g.drawCircle(c, hr * 1.12, Paint()..color = const Color(0xFF5B3A06));
    g.drawCircle(
      c,
      hr,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx - hr * .35, cy - hr * .4),
          hr,
          const [Color(0xFFFFF7D6), Color(0xFFF2C94C), Color(0xFF8A5A0B)],
          [0, .45, 1],
        ),
    );
    final star = TextPainter(
      text: TextSpan(
        text: '★',
        style: TextStyle(fontSize: hr * .8, color: const Color(0xFF7A4E08)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    star.paint(g, Offset(cx - star.width / 2, cy - star.height / 2));
    // the flapper at the top, on its pin
    g.save();
    g.translate(cx, cy - rr * .99);
    g.rotate(flap);
    final fl = Path()
      ..moveTo(-rr * .075, -rr * .02)
      ..quadraticBezierTo(0, -rr * .09, rr * .075, -rr * .02)
      ..lineTo(0, rr * .17)
      ..close();
    g.drawShadow(fl, Colors.black, 4, false);
    g.drawPath(
      fl,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-rr * .07, 0),
          Offset(rr * .07, 0),
          const [Color(0xFF7F1D1D), Color(0xFFEF4444), Color(0xFF7F1D1D)],
          [0, .5, 1],
        ),
    );
    g.drawCircle(
      Offset.zero,
      rr * .028,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(-2, -2), rr * .03, const [
          Colors.white,
          Color(0xFF9CA3AF),
        ]),
    );
    g.restore();
    // confetti (thrown from the middle of a 360 wide stage)
    final k = wd / 360;
    for (final p in conf) {
      g.save();
      g.translate(p.x * k, p.y * k);
      g.rotate(p.r);
      g.drawRect(
        Rect.fromCenter(center: Offset.zero, width: p.s, height: p.s / 2),
        Paint()..color = p.c.withValues(alpha: math.min(1, p.l)),
      );
      g.restore();
    }
  }

  @override
  bool shouldRepaint(WheelPainter o) => true;
}
