import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ak_icon.dart';
import '../data/ban.dart';
import 'appeal_sheet.dart';
import 'common.dart';

/// Covers the whole app with the red ban screen while [BanWatch] has a ban.
class BanLayer extends StatelessWidget {
  final Widget child;
  const BanLayer({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: BanWatch.instance,
    builder: (context, _) {
      final b = BanWatch.instance.ban;
      return Stack(
        children: [
          child,
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 700),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: b == null
                  ? const SizedBox.shrink()
                  : BanScreen(
                      key: ValueKey('ban-${b.until}-${b.reason}'),
                      ban: b,
                      onEnd: BanWatch.instance.release,
                    ),
            ),
          ),
        ],
      );
    },
  );
}

/// «تم حظرك»: a slowly breathing red, rings that pulse out from the badge,
/// the reason, and for a timed ban a countdown that lets the student back in.
class BanScreen extends StatefulWidget {
  final BanInfo ban;
  final VoidCallback? onEnd;
  const BanScreen({super.key, required this.ban, this.onEnd});

  @override
  State<BanScreen> createState() => _BanScreenState();
}

class _BanScreenState extends State<BanScreen> with TickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat(reverse: true);
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();
  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();
  Timer? _tick;
  DateTime _now = DateTime.now();
  bool _appeal = false;

  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
    if (widget.ban.timed) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
        if (widget.ban.left(_now) == Duration.zero) {
          _tick?.cancel();
          widget.onEnd?.call();
        }
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _breath.dispose();
    _pulse.dispose();
    _enter.dispose();
    super.dispose();
  }

  /// Parts of the screen come in one after another.
  Widget _in(double from, Widget child) {
    final a = CurvedAnimation(
      parent: _enter,
      curve: Interval(
        from,
        math.min(1, from + .45),
        curve: Curves.easeOutCubic,
      ),
    );
    return AnimatedBuilder(
      animation: a,
      builder: (context, c) => Opacity(
        opacity: a.value,
        child: Transform.translate(
          offset: Offset(0, 24 * (1 - a.value)),
          child: c,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.ban;
    if (_appeal) return _appealPage();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: const Color(0xFF450A0A),
      ),
      child: PopScope(
        canPop: false,
        child: Material(
          color: Colors.transparent,
          child: AnimatedBuilder(
            animation: _breath,
            builder: (context, child) {
              final t = Curves.easeInOut.transform(_breath.value);
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(.35 - .7 * t, -.75 + .25 * t),
                    radius: 1.35,
                    colors: [
                      Color.lerp(
                        const Color(0xFFEF4444),
                        const Color(0xFFDC2626),
                        t,
                      )!,
                      Color.lerp(
                        const Color(0xFF991B1B),
                        const Color(0xFF7F1D1D),
                        t,
                      )!,
                      const Color(0xFF450A0A),
                    ],
                    stops: const [0, .55, 1],
                  ),
                ),
                child: child,
              );
            },
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _badge(),
                        const SizedBox(height: 22),
                        _in(
                          .15,
                          const Text(
                            'تم حظرك',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _in(.25, _kindChip(b)),
                        const SizedBox(height: 22),
                        _in(.35, _reasonCard(b)),
                        if (b.timed) ...[
                          const SizedBox(height: 16),
                          _in(.45, _countdown(b)),
                        ],
                        const SizedBox(height: 20),
                        _in(
                          .55,
                          Text(
                            b.timed
                                ? 'بعد ما يخلص الوقت ترجع تكدر تسجّل دخول بحسابك.'
                                : 'ما تكدر تستخدم المنصة من هذا الجهاز، ولا تسوي حساب جديد.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .78),
                              fontSize: 13,
                              height: 1.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _in(
                          .6,
                          OutlinedButton.icon(
                            onPressed: () => setState(() => _appeal = true),
                            icon: const Icon(Icons.gavel_rounded, size: 18),
                            label: const Text('الحظر غلط؟ اعترض'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The objection. The screen is above the app's pages, so it brings its own
  /// overlay for the keyboard's tools.
  Widget _appealPage() => Overlay(
    initialEntries: [
      OverlayEntry(
        builder: (_) => Material(
          color: const Color(0xFF7F1D1D),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 460),
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: AppealSheet(
                    kind: 'ban',
                    onClose: () => setState(() => _appeal = false),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  /// The badge, with soft rings pulsing out of it.
  Widget _badge() {
    final pop = CurvedAnimation(
      parent: _enter,
      curve: const Interval(0, .5, curve: Curves.elasticOut),
    );
    return SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => CustomPaint(
              size: const Size.square(190),
              painter: _Rings(_pulse.value),
            ),
          ),
          ScaleTransition(
            scale: pop,
            child: Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .35),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF450A0A).withValues(alpha: .45),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const Icon(
                Icons.block_rounded,
                color: Colors.white,
                size: 54,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kindChip(BanInfo b) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(
          b.timed ? Icons.timer_outlined : Icons.lock_rounded,
          color: Colors.white,
          size: 16,
        ),
        const SizedBox(width: 6),
        Text(
          b.timed ? 'حظر مؤقت' : 'حظر دائم',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
      ],
    ),
  );

  Widget _reasonCard(BanInfo b) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .22)),
    ),
    child: Column(
      children: [
        Text(
          'سبب الحظر',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .75),
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          b.reason.trim().isEmpty ? 'ما انكتب سبب' : b.reason.trim(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            height: 1.6,
          ),
        ),
      ],
    ),
  );

  Widget _countdown(BanInfo b) {
    final l = b.left(_now);
    final parts = [
      if (l.inDays > 0) (l.inDays, 'يوم'),
      (l.inHours % 24, 'ساعة'),
      (l.inMinutes % 60, 'دقيقة'),
      (l.inSeconds % 60, 'ثانية'),
    ];
    final end = DateTime.fromMillisecondsSinceEpoch(b.until);
    String two(int n) => n.toString().padLeft(2, '0');
    final h = end.hour % 12 == 0 ? 12 : end.hour % 12;
    return Column(
      children: [
        Text(
          'ينتهي الحظر بعد',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .8),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (i, (n, label)) in parts.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Container(
                  key: ValueKey('ban-$label'),
                  width: 62,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .18),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        transitionBuilder: (c, a) =>
                            FadeTransition(opacity: a, child: c),
                        child: Text(
                          two(n),
                          key: ValueKey(n),
                          style: const TextStyle(
                            color: Color(0xFFB91C1C),
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Text(
                        label,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'ينتهي يوم ${end.year}/${end.month}/${end.day} الساعة $h:${two(end.minute)} ${end.hour < 12 ? 'ص' : 'م'}',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .75),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

/// Three rings that grow out of the badge and fade, one after another.
class _Rings extends CustomPainter {
  final double t;
  _Rings(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      final r = 52 + 43 * Curves.easeOut.transform(p);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: .45 * (1 - p)),
      );
      canvas.drawCircle(
        c,
        r,
        Paint()..color = Colors.white.withValues(alpha: .05 * (1 - p)),
      );
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.t != t;
}
