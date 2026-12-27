import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/daily_gift.dart';
import '../data/models.dart';
import '../data/points.dart';
import 'common.dart';

/// The daily gift's button at the top of home: a gift box with a red dot
/// when today's gift is ready, grey with «باجر» once it is taken.
class GiftButton extends StatefulWidget {
  const GiftButton({super.key});
  @override
  State<GiftButton> createState() => _GiftButtonState();
}

class _GiftButtonState extends State<GiftButton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final g = DailyGift.instance;
    g.addListener(_changed);
    // signing in or out (or another account): read the gift again
    Auth.instance.addListener(_authChanged);
    g.load().then((_) async {
      if (mounted && await g.shouldAutoOpen() && mounted) {
        await Future.delayed(const Duration(milliseconds: 900));
        if (mounted) showGiftSheet(context);
      }
    });
    // turns ready again when the 24 hours are up
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _changed());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  String? _who = Auth.instance.uid;
  void _authChanged() {
    if (Auth.instance.uid == _who) return;
    _who = Auth.instance.uid;
    DailyGift.instance.load();
  }

  @override
  void dispose() {
    DailyGift.instance.removeListener(_changed);
    Auth.instance.removeListener(_authChanged);
    _pulse.dispose();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = DailyGift.instance;
    // signed out: no button (the gift needs an account)
    if (!g.on || !g.loaded || !g.signedIn) return const SizedBox.shrink();
    final ready = g.ready;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Semantics(
        button: true,
        label: ready ? 'هديتك اليومية جاهزة' : 'الهدية اليومية',
        child: GestureDetector(
          onTap: () => showGiftSheet(context),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    color: ready ? AppColors.greenLight : AppColors.card,
                    border: Border.all(
                      color: ready ? const Color(0xFFB9D5C3) : AppColors.border,
                    ),
                  ),
                  child: Icon(
                    Icons.card_giftcard_rounded,
                    size: 23,
                    color: ready ? AppColors.green : const Color(0xFFB5ACA2),
                  ),
                ),
                if (ready)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: AnimatedBuilder(
                      animation: _pulse,
                      builder: (_, _) {
                        final v = _pulse.value;
                        return SizedBox(
                          width: 14,
                          height: 14,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 8 + 10 * v,
                                height: 8 + 10 * v,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.red.withValues(
                                    alpha: .45 * (1 - v),
                                  ),
                                ),
                              ),
                              Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.red,
                                  border: Border.all(
                                    color: AppColors.bg,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  )
                else
                  Positioned(
                    bottom: -7,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.chip,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Text(
                          'باجر',
                          style: TextStyle(
                            fontSize: 9,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: AppColors.muted,
                          ),
                        ),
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
}

Future<void> showGiftSheet(BuildContext context) => showGeneralDialog(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'إغلاق',
  barrierColor: Colors.black.withValues(alpha: .55),
  transitionDuration: const Duration(milliseconds: 280),
  pageBuilder: (_, _, _) => const _GiftDialog(),
  transitionBuilder: (_, a, _, child) {
    final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack);
    return FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: .85, end: 1.0).animate(c),
        child: child,
      ),
    );
  },
);

enum _Stage { loading, scratch, done, wait, off, net }

class _GiftDialog extends StatefulWidget {
  const _GiftDialog();
  @override
  State<_GiftDialog> createState() => _GiftDialogState();
}

class _GiftDialogState extends State<_GiftDialog>
    with TickerProviderStateMixin {
  _Stage stage = _Stage.loading;
  GiftDraw? draw;
  bool claimed = false, claimFailed = false;
  Timer? _tick;
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final _confetti = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  final _strokes = <Offset?>[];
  final _cells = <int>{};
  static const _gx = 18, _gy = 12;
  late final List<_Bit> _bits = _makeBits();

  @override
  void initState() {
    super.initState();
    _start();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (stage == _Stage.done || stage == _Stage.wait)) {
        setState(() {});
      }
    });
  }

  Future<void> _start() async {
    final g = DailyGift.instance;
    if (g.loaded && !g.ready && g.on && g.lastAt > 0) {
      setState(() => stage = _Stage.wait);
      return;
    }
    final (d, why) = await g.open();
    if (!mounted) return;
    setState(() {
      draw = d;
      stage = d != null
          ? _Stage.scratch
          : why == 'wait'
          ? _Stage.wait
          : why == 'off'
          ? _Stage.off
          : _Stage.net;
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _reveal.dispose();
    _confetti.dispose();
    super.dispose();
  }

  void _scratch(Offset p, Size s, {bool start = false}) {
    if (stage != _Stage.scratch || _reveal.value > 0) return;
    if (start) _strokes.add(null);
    _strokes.add(p);
    // the share of the card scratched, on a coarse grid
    const r = 22.0;
    for (var i = 0; i < _gx; i++) {
      for (var j = 0; j < _gy; j++) {
        final c = Offset((i + .5) * s.width / _gx, (j + .5) * s.height / _gy);
        if ((c - p).distance < r) _cells.add(i * _gy + j);
      }
    }
    if (_cells.length > _gx * _gy * .5) {
      _open();
    } else {
      setState(() {});
    }
  }

  Future<void> _open() async {
    HapticFeedback.mediumImpact();
    _reveal.forward();
    _confetti.forward(from: 0);
    setState(() {});
    final d = draw!;
    final ok = await DailyGift.instance.claim(d);
    await Future.delayed(const Duration(milliseconds: 1300));
    if (!mounted) return;
    setState(() {
      claimed = ok;
      claimFailed = !ok;
      stage = _Stage.done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = math.min(MediaQuery.sizeOf(context).width - 40, 360.0);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              child: SizedBox(
                width: w,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    child: _body(w - 40),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _confetti,
                  builder: (_, _) => CustomPaint(
                    painter: _ConfettiPainter(_bits, _confetti.value),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _icon(IconData i, {Color c = AppColors.green}) => Container(
    width: 58,
    height: 58,
    decoration: BoxDecoration(
      color: c == AppColors.green ? AppColors.green : AppColors.greenLight,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Icon(
      i,
      size: 32,
      color: c == AppColors.green ? Colors.white : AppColors.green,
    ),
  );

  Widget _title(String t) => Text(
    t,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: AppColors.text,
    ),
  );

  Widget _sub(String t) => Text(
    t,
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 13.5,
      color: AppColors.muted,
      fontWeight: FontWeight.w500,
    ),
  );

  Widget _btn(String t, VoidCallback f) => SizedBox(
    width: double.infinity,
    height: 50,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.green,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
      onPressed: f,
      child: Text(
        t,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
    ),
  );

  Widget _body(double cw) {
    switch (stage) {
      case _Stage.loading:
      case _Stage.scratch:
        return Column(
          key: const ValueKey('scratch'),
          mainAxisSize: MainAxisSize.min,
          children: [
            _icon(Icons.card_giftcard_rounded),
            const SizedBox(height: 12),
            _title('هديتك اليومية بانتظارك!'),
            const SizedBox(height: 4),
            _sub('امسح بإصبعك على البطاقة حتى تطلع هديتك'),
            const SizedBox(height: 16),
            _card(cw),
          ],
        );
      case _Stage.done:
        final d = draw!;
        return Column(
          key: const ValueKey('done'),
          mainAxisSize: MainAxisSize.min,
          children: [
            _icon(Icons.check_rounded, c: AppColors.greenLight),
            const SizedBox(height: 12),
            _title('حصلت على هدية اليوم!'),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: claimFailed ? AppColors.alertBg : AppColors.greenLight,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                claimFailed
                    ? '+${d.pts} نقطة، تنضاف لمن ترجع تفتح الهدية'
                    : '+${d.pts} نقطة انضافت لحسابك',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: claimFailed ? AppColors.red : AppColors.green,
                ),
              ),
            ),
            const SizedBox(height: 14),
            _streak(d.streak),
            const SizedBox(height: 14),
            _countdown(d.next),
            const SizedBox(height: 16),
            _btn('تمام', () => Navigator.of(context).pop()),
          ],
        );
      case _Stage.wait:
        final g = DailyGift.instance;
        return Column(
          key: const ValueKey('wait'),
          mainAxisSize: MainAxisSize.min,
          children: [
            _icon(Icons.check_rounded, c: AppColors.greenLight),
            const SizedBox(height: 12),
            _title('أخذت هدية اليوم'),
            const SizedBox(height: 4),
            _sub('ارجع باجر لهدية جديدة'),
            const SizedBox(height: 14),
            if (g.streak > 0) ...[
              _streak(g.streak),
              const SizedBox(height: 14),
            ],
            _countdown(g.next),
            const SizedBox(height: 16),
            _btn('تمام', () => Navigator.of(context).pop()),
          ],
        );
      case _Stage.off:
      case _Stage.net:
        return Column(
          key: const ValueKey('err'),
          mainAxisSize: MainAxisSize.min,
          children: [
            _icon(Icons.card_giftcard_rounded, c: AppColors.greenLight),
            const SizedBox(height: 12),
            _title(
              stage == _Stage.off ? 'الهدية متوقفة هسه' : 'ما كدرنا نجيب هديتك',
            ),
            const SizedBox(height: 4),
            _sub(
              stage == _Stage.off
                  ? 'ترجع قريباً إن شاء الله'
                  : 'تأكد من الإنترنت وجرّب مرة ثانية',
            ),
            const SizedBox(height: 16),
            if (stage == _Stage.net)
              _btn('جرّب مرة ثانية', () {
                setState(() => stage = _Stage.loading);
                _start();
              })
            else
              _btn('تمام', () => Navigator.of(context).pop()),
          ],
        );
    }
  }

  Widget _card(double cw) {
    final h = cw * .64;
    final size = Size(cw, h);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: cw,
        height: h,
        child: Stack(
          children: [
            // the prize under the cover
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFFFF7E6), Color(0xFFF7E6D8)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: draw == null
                    ? const SizedBox.shrink()
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            draw!.streak % 7 == 0 && DailyGift.instance.x7
                                ? 'هدية اليوم السابع ×٢'
                                : 'هديتك اليوم',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.copper,
                            ),
                          ),
                          Text(
                            '${draw!.pts}',
                            style: const TextStyle(
                              fontSize: 56,
                              height: 1.15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.green,
                            ),
                          ),
                          Text(
                            draw!.pts > 10 || draw!.pts < 3 ? 'نقطة' : 'نقاط',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.copper,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            // the cover, scratched away
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _reveal,
                builder: (_, _) => Opacity(
                  opacity: 1 - _reveal.value,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (e) =>
                        _scratch(e.localPosition, size, start: true),
                    onPanUpdate: (e) => _scratch(e.localPosition, size),
                    child: CustomPaint(
                      size: size,
                      painter: _CoverPainter(_strokes, _strokes.length),
                    ),
                  ),
                ),
              ),
            ),
            if (stage == _Stage.loading)
              const Positioned.fill(
                child: Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Colors.white,
                    ),
                  ),
                ),
              )
            else if (_strokes.isEmpty)
              const Positioned(
                bottom: 12,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Text(
                      'امسح هنا',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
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

  Widget _streak(int streak) {
    final today = giftDayIndex(streak);
    return Column(
      children: [
        LayoutBuilder(
          builder: (_, b) {
            // seven dots that fit small phones too
            final d = math.min(32.0, b.maxWidth / 7 - 6);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 7; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: d,
                    height: d,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < today
                          ? AppColors.green
                          : i == today
                          ? AppColors.copper
                          : AppColors.chip,
                      border: i > today
                          ? Border.all(color: AppColors.border)
                          : null,
                    ),
                    child: FittedBox(
                      child: i == 6 && i > today
                          ? const Icon(
                              Icons.redeem_rounded,
                              size: 16,
                              color: AppColors.copper,
                            )
                          : Text(
                              arabicDigits(i + 1),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: i <= today
                                    ? Colors.white
                                    : AppColors.muted,
                              ),
                            ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          streak <= 1
              ? 'أول يوم، ارجع باجر حتى تكمل السلسلة'
              : '${arabicDigits(streak)} أيام ورا بعض',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _countdown(int next) => Column(
    children: [
      const Text(
        'هديتك الجاية بعد',
        style: TextStyle(fontSize: 13, color: AppColors.muted),
      ),
      const SizedBox(height: 2),
      Text(
        giftLeft(next - Points.instance.now()),
        textDirection: TextDirection.ltr,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w900,
          color: AppColors.copper,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

/// The green scratch cover, with gold and mint curls, minus the strokes.
class _CoverPainter extends CustomPainter {
  final List<Offset?> strokes;
  final int n;
  _CoverPainter(this.strokes, this.n);

  @override
  void paint(Canvas canvas, Size s) {
    canvas.saveLayer(Offset.zero & s, Paint());
    canvas.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF2E7D55), Color(0xFF1C5B3A)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ).createShader(Offset.zero & s),
    );
    final rnd = math.Random(7);
    final curl = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 26; i++) {
      final c = Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height);
      final r = 10 + rnd.nextDouble() * 22;
      curl
        ..strokeWidth = 2 + rnd.nextDouble() * 3
        ..color = (i.isEven ? const Color(0xFFE9C46A) : const Color(0xFF9FD8B8))
            .withValues(alpha: .55);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        rnd.nextDouble() * 6.3,
        3 + rnd.nextDouble() * 2.5,
        false,
        curl,
      );
    }
    final erase = Paint()
      ..blendMode = BlendMode.clear
      ..strokeWidth = 44
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path();
    var pen = false;
    for (final p in strokes) {
      if (p == null) {
        pen = false;
        continue;
      }
      if (!pen) {
        path.moveTo(p.dx, p.dy);
        path.lineTo(p.dx + .1, p.dy + .1);
        pen = true;
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(path, erase);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoverPainter o) => o.n != n;
}

class _Bit {
  final double x, vx, vy, spin, size;
  final Color color;
  _Bit(this.x, this.vx, this.vy, this.spin, this.size, this.color);
}

List<_Bit> _makeBits() {
  final r = math.Random();
  const cs = [
    Color(0xFF2E7D55),
    Color(0xFFB4622D),
    Color(0xFFE9C46A),
    Color(0xFFD9573B),
    Color(0xFF3B82F6),
    Color(0xFF9FD8B8),
  ];
  return [
    for (var i = 0; i < 70; i++)
      _Bit(
        .3 + r.nextDouble() * .4,
        (r.nextDouble() - .5) * 1.6,
        -.9 - r.nextDouble() * .9,
        r.nextDouble() * 12,
        4 + r.nextDouble() * 5,
        cs[i % cs.length],
      ),
  ];
}

class _ConfettiPainter extends CustomPainter {
  final List<_Bit> bits;
  final double t;
  _ConfettiPainter(this.bits, this.t);

  @override
  void paint(Canvas canvas, Size s) {
    if (t <= 0 || t >= 1) return;
    final p = Paint();
    for (final b in bits) {
      final x = s.width * b.x + b.vx * s.width * .5 * t;
      final y = s.height * .45 + (b.vy * t + 1.6 * t * t) * s.height * .55;
      p.color = b.color.withValues(alpha: t > .75 ? (1 - t) * 4 : 1);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.spin * t);
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: b.size,
          height: b.size * .5,
        ),
        p,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.t != t;
}
