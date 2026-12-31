import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/honor_store.dart';
import '../data/honors.dart';
import '../data/models.dart' show arabicNumber;
import '../data/mods.dart';
import 'common.dart';

const honorNight = Color(0xff091a20);
const honorGold = Color(0xffffdd91);
const _tones = [
  0xff34e594,
  0xffff683a,
  0xff5298ff,
  0xffbc7aff,
  0xffffc34c,
  0xff42ecd5,
  0xffffb081,
  0xffc6daff,
  0xffffcc55,
  0xffcaa0ff,
  0xffffdc89,
  0xff55f5a5,
  0xff44b9ff,
  0xffce80ff,
  0xffff5060,
  0xffffae36,
  0xff27deff,
];
Color honorColor(Honor h) => Color(_tones[h.index]);
String honorDate(int? at) {
  if (at == null || at <= 0 || at > 8640000000000000) {
    return 'تاريخ الحصول غير متوفر';
  }
  final day = DateTime.fromMillisecondsSinceEpoch(
    at,
    isUtc: true,
  ).add(const Duration(hours: 3));
  const months = [
    'كانون الثاني',
    'شباط',
    'آذار',
    'نيسان',
    'أيار',
    'حزيران',
    'تموز',
    'آب',
    'أيلول',
    'تشرين الأول',
    'تشرين الثاني',
    'كانون الأول',
  ];
  return '${day.day} ${months[day.month - 1]} ${day.year}';
}

String honorGoal(Honor h) => h.kind == HonorKind.study
    ? h.description
    : h.minimum == 0
    ? 'أول رتبة من بداية المسيرة الدراسية'
    : 'جمع ${arabicNumber(h.minimum)} نقطة';

/// A single low-frequency pulse for visible labels. No animation controller
/// runs between glints and offstage lists do not rebuild on animation frames.
final _pulse = ValueNotifier<int>(0);
void startHonorEffects() {
  Timer.periodic(const Duration(seconds: 6), (_) {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _pulse.value++;
    }
  });
  HonorStore.instance.changes.listen((entry) {
    final (uid, item) = entry;
    final messenger = appMessengerKey.currentState;
    if (messenger == null ||
        Auth.instance.uid != uid ||
        ModStore.instance.isBanned(uid)) {
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: honorNight,
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            HonorArt(item, size: item.kind == HonorKind.points ? 72 : 48),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'مبروك! حصلت على ${item.title}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: honorGold,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'شوفها',
          textColor: Colors.white,
          onPressed: () {
            final ctx = appNavigatorKey.currentState?.overlay?.context;
            if (ctx != null && Auth.instance.uid == uid) {
              showHonor(
                ctx,
                item,
                book: HonorStore.instance.personal.value,
                celebrate: true,
              );
            }
          },
        ),
      ),
    );
  });
}

class HonorArt extends StatelessWidget {
  final Honor item;
  final double size;
  final Widget? portrait;
  final bool animate;
  const HonorArt(
    this.item, {
    super.key,
    required this.size,
    this.portrait,
    this.animate = true,
  });
  @override
  Widget build(BuildContext context) {
    final plaque = item.kind == HonorKind.points;
    final h = plaque ? size * (size < 145 ? 0.45 : .417) : size;
    final stamp = Image.asset(
      item.asset(small: plaque && size < 145),
      fit: plaque ? BoxFit.fill : BoxFit.contain,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(
        50,
        740,
      ),
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    Widget art = stamp;
    if (plaque) {
      art = OverflowBox(
        maxHeight: size * (size < 145 ? 0.665 : .55),
        minHeight: size * (size < 145 ? 0.665 : .55),
        child: SizedBox(
          width: size,
          height: size * (size < 145 ? 0.665 : .55),
          child: stamp,
        ),
      );
    } else if (item.kind == HonorKind.rank) {
      // Normalised socket centre and radius for each of the five artworks.
      const slots = [
        (.5, .502, .225),
        (.5, .501, .225),
        (.496, .499, .225),
        (.499, .524, .211),
        (.499, .509, .198),
      ];
      final (cx, cy, r) = slots[item.art];
      art = Stack(
        fit: StackFit.expand,
        children: [
          stamp,
          Positioned(
            left: size * (cx - r),
            top: size * (cy - r),
            width: size * r * 2,
            height: size * r * 2,
            child: ClipOval(
              child: portrait == null
                  ? Padding(
                      padding: EdgeInsets.all(size * r * .22),
                      child: Image.asset(
                        'assets/honors/star.webp',
                        excludeFromSemantics: true,
                      ),
                    )
                  : FittedBox(fit: BoxFit.cover, child: portrait),
            ),
          ),
        ],
      );
    }
    final still =
        !animate ||
        !TickerMode.valuesOf(context).enabled ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    return Semantics(
      label: item.title,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: h,
          child: still
              ? art
              : ValueListenableBuilder<int>(
                  valueListenable: _pulse,
                  child: art,
                  builder: (context, tick, child) =>
                      TweenAnimationBuilder<double>(
                        duration: Duration(
                          milliseconds: 1320 + item.index % 4 * 110,
                        ),
                        tween: Tween(begin: tick.toDouble(), end: tick + 1.0),
                        child: child,
                        builder: (context, v, child) {
                          final p = ((v - tick) * 1.37 - item.index % 4 * .11)
                              .clamp(0.0, 1.0);
                          return Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.none,
                            children: [
                              ShaderMask(
                                blendMode: BlendMode.srcATop,
                                shaderCallback: (bounds) => LinearGradient(
                                  begin: Alignment(p * 3.2 - 1.98, -.2),
                                  end: Alignment(p * 3.2 - 1.16, .2),
                                  colors: const [
                                    Color(0x00ffffff),
                                    Color(0x10ffffff),
                                    Color(0x8dffffed),
                                    Color(0x00ffffff),
                                  ],
                                ).createShader(bounds),
                                child: child,
                              ),
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: _Glint(p, honorColor(item)),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                ),
        ),
      ),
    );
  }
}

class _Glint extends CustomPainter {
  final double progress;
  final Color color;
  _Glint(this.progress, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    for (final s in [-1, 1]) {
      final sparkle = (1 - (progress - (s == 1 ? 0.72 : .31)).abs() * 6).clamp(
        0.0,
        1.0,
      );
      if (sparkle <= 0) continue;
      final r = math.min(17.0, size.shortestSide * .29) * sparkle;
      final at = Offset(
        size.width * (.5 + .325 * s),
        size.height * (s == 1 ? 0.61 : .245),
      );
      canvas.drawCircle(
        at,
        r * 1.7,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .83), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: at, radius: r * 1.7)),
      );
      final path = Path()
        ..moveTo(at.dx - r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
        ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
        ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy);
      canvas.drawPath(path, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Glint old) =>
      old.progress != progress || old.color != color;
}

class RankFrame extends StatelessWidget {
  final String? uid;
  final Widget child;
  final double size;
  const RankFrame({
    super.key,
    required this.uid,
    required this.size,
    required this.child,
  });
  @override
  Widget build(BuildContext context) {
    if (!validStudent(uid)) return child;
    return ValueListenableBuilder<int?>(
      valueListenable: HonorStore.instance.score(uid!),
      builder: (_, n, _) => n == null
          ? child
          : Stack(
              clipBehavior: Clip.none,
              children: [
                child,
                Positioned(
                  left: -size * .055,
                  bottom: -size * .045,
                  child: HonorArt(
                    Honor.rankOf(n),
                    size: size * .48,
                    animate: size >= 36,
                  ),
                ),
              ],
            ),
    );
  }
}

class HonorMark extends StatelessWidget {
  final String? uid;
  final double width;
  const HonorMark({super.key, required this.uid, this.width = 59});
  @override
  Widget build(BuildContext context) {
    final id = uid;
    if (id == null || !validStudent(id) || ModStore.instance.isBanned(id)) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int?>(
      valueListenable: HonorStore.instance.score(id),
      builder: (context, n, _) {
        final item = Honor.badgeOf(n ?? 0);
        if (item == null) return const SizedBox.shrink();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showHonor(
            context,
            item,
            book: id == Auth.instance.uid
                ? HonorStore.instance.personal.value
                : null,
          ),
          child: HonorArt(item, size: width),
        );
      },
    );
  }
}

Future<void> showHonor(
  BuildContext context,
  Honor item, {
  HonorBook? book,
  Widget? portrait,
  bool celebrate = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: honorNight,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (context) => _HonorDetail(item, book, portrait, celebrate),
  );
}

class _HonorDetail extends StatefulWidget {
  final Honor item;
  final HonorBook? book;
  final Widget? portrait;
  final bool celebrate;
  const _HonorDetail(this.item, this.book, this.portrait, this.celebrate);
  @override
  State<_HonorDetail> createState() => _HonorDetailState();
}

class _HonorDetailState extends State<_HonorDetail> {
  int _replay = 0;
  @override
  Widget build(BuildContext context) {
    final h = widget.item, b = widget.book;
    final earned = b == null || b.dates.containsKey(h), color = honorColor(h);
    final still = MediaQuery.disableAnimationsOf(context);
    final max = math.min(430.0, MediaQuery.sizeOf(context).width);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 470),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.celebrate ? 'مبروك! شارة جديدة' : h.kind.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _replay++),
                  behavior: HitTestBehavior.opaque,
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_replay),
                    duration: Duration(milliseconds: still ? 0 : 1600),
                    tween: Tween(begin: still ? 1 : 0, end: 1),
                    builder: (context, t, child) => CustomPaint(
                      painter: _Orbit(color, t),
                      child: SizedBox(
                        width: max,
                        height: max * .64,
                        child: Center(
                          child: Transform.scale(
                            scale:
                                .67 +
                                .33 *
                                    Curves.easeOutBack.transform(
                                      (t * 2.55).clamp(0, 1),
                                    ),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                    child: HonorArt(
                      h,
                      size: max * (h.kind == HonorKind.points ? 0.79 : .45),
                      portrait: widget.portrait,
                    ),
                  ),
                ),
                Text(
                  h.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: h.kind == HonorKind.rank ? color : honorGold,
                    fontWeight: FontWeight.w900,
                    fontSize: 28,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                  child: Text(
                    honorGoal(h),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (h.kind != HonorKind.study)
                  Text(
                    h.description,
                    style: const TextStyle(color: honorGold, fontSize: 15),
                  ),
                const SizedBox(height: 18),
                if (earned) ...[
                  if (b != null)
                    Text(
                      honorDate(b.dates[h]),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  const Text(
                    'تبقى بالمعرض حتى بعد صرف النقاط',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ] else
                  Text(
                    h.minimum > 0
                        ? 'باقي ${arabicNumber(h.minimum - b.earned)} نقطة'
                        : 'ما انفتحت بعد',
                    style: const TextStyle(color: honorGold),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(25, 20, 25, 21),
                  child: SizedBox(
                    width: double.infinity,
                    height: 49,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: honorGold,
                        foregroundColor: honorNight,
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'رجوع',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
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

class _Orbit extends CustomPainter {
  final Color color;
  final double t;
  _Orbit(this.color, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                color.withValues(alpha: .34),
                color.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: center, radius: size.height * .51),
            ),
    );
    for (var j = -1; j <= 1; j++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(j * .27 + .12 * t);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: size.width * (.72 + j * .09),
          height: size.height * (.72 - j * .08),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .85
          ..color = color.withValues(alpha: .35),
      );
      canvas.restore();
    }
    for (var i = 0; i < 48; i++) {
      final a = i * 2.4 + t * .24,
          r =
              (.2 + (i % 15) * .024) *
              size.height *
              Curves.easeOut.transform(t);
      canvas.drawCircle(
        center + Offset(math.cos(a) * 1.38 * r, math.sin(a) * r),
        .8 + i % 4 * .45,
        Paint()
          ..color = (i.isEven ? color : honorGold).withValues(
            alpha: .52 + .47 * math.sin(math.pi * t),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_Orbit old) => old.t != t || old.color != color;
}
