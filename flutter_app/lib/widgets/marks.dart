import 'package:material_ui/material_ui.dart';

import '../data/mods.dart';
import 'common.dart' show FullText;
import 'gold_seal.dart';
import 'vip.dart';
import 'honor_art.dart';

/// The marks the panel puts on a student (ModStore.marks): «غشاش» on a red
/// plate that shines like the VIP one, and for a banned account «باند» with
/// the BAN picture instead of the photo.

const _red = Color(0xFFD62839);

/// «غشاش»: the VIP plate's shape and light, in red.
class CheatBadge extends StatefulWidget {
  final double height;
  const CheatBadge({super.key, this.height = 20});

  @override
  State<CheatBadge> createState() => _CheatBadgeState();
}

class _CheatBadgeState extends State<CheatBadge>
    with SingleTickerProviderStateMixin, SlowClock {
  @override
  Duration get period => const Duration(seconds: 4);

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    return Semantics(
      label: 'غشاش',
      excludeSemantics: true,
      child: Container(
        height: h,
        width: h * 2.75,
        padding: EdgeInsets.all(h * .075),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(h),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFC2C2),
              Color(0xFF7A0010),
              Color(0xFFFF9A9A),
              Color(0xFF5A000B),
            ],
            stops: [0, .35, .55, 1],
          ),
          boxShadow: [
            BoxShadow(color: _red.withValues(alpha: .45), blurRadius: h * .4),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(h),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFFF6B6B),
                    Color(0xFFE5283C),
                    Color(0xFFB80D22),
                    Color(0xFFDB2A3D),
                  ],
                  stops: [0, .45, .55, 1],
                ),
              ),
            ),
            Center(
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  'غشاش',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: h * .56,
                    fontWeight: FontWeight.w900,
                    height: 1,
                    leadingDistribution: TextLeadingDistribution.even,
                    shadows: const [
                      Shadow(color: Color(0xAA5A000B), offset: Offset(0, 1)),
                    ],
                  ),
                ),
              ),
            ),
            RepaintBoundary(child: CustomPaint(painter: VipLight(clock))),
          ],
        ),
      ),
    );
  }
}

/// «باند» after a banned student's name.
class BanTag extends StatelessWidget {
  const BanTag({super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 7),
    decoration: BoxDecoration(
      color: const Color(0xFF2A0A0E),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: _red),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.block_rounded, size: 12, color: Color(0xFFFF6B78)),
        SizedBox(width: 4),
        Text(
          'باند',
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            height: 1,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
      ],
    ),
  );
}

/// The picture a banned account has: BAN across a barred red disc.
class BanFace extends StatelessWidget {
  final double size;
  const BanFace({super.key, required this.size});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'حساب محظور',
    excludeSemantics: true,
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          colors: [Color(0xFF4A0F17), Color(0xFF17060A)],
        ),
        border: Border.all(color: _red, width: size * .07),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -.785,
            child: Container(width: size * .9, height: size * .07, color: _red),
          ),
          ColoredBox(
            color: _red,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: size * .07,
                vertical: size * .05,
              ),
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  'BAN',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: size * .27,
                    fontWeight: FontWeight.w900,
                    height: 1,
                    letterSpacing: size * .02,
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

/// [child] (a round photo of width [size]), or the BAN picture.
class BanPic extends StatelessWidget {
  final String? uid;
  final double size;
  final Widget child;
  const BanPic({
    super.key,
    required this.uid,
    required this.size,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (_, _) =>
        ModStore.instance.isBanned(uid) ? BanFace(size: size) : child,
  );
}

/// A name on one line that gives way to its marks.
class MarkedName extends StatelessWidget {
  final String? uid;
  final String name;
  final TextStyle? style;

  /// A long name shrinks to show whole, instead of ending in dots.
  final bool fit;
  const MarkedName({
    super.key,
    required this.uid,
    required this.name,
    this.style,
    this.fit = false,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ModStore.instance,
    builder: (_, _) {
      final s = ModStore.instance;
      return Row(
        children: [
          Flexible(
            child: fit
                ? FullText(name, style: style)
                : Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
          ),
          if (s.isPremium(uid)) ...[
            const SizedBox(width: 4),
            GoldSeal(size: ((style?.fontSize ?? 14) * 1.15).clamp(14.0, 22.0)),
          ],
          // one line: «باند» says enough on its own
          if (s.isCheat(uid) && !s.isBanned(uid)) ...[
            const SizedBox(width: 5),
            const CheatBadge(height: 18),
          ],
          if (s.isBanned(uid)) ...[const SizedBox(width: 5), const BanTag()],
          if (!s.isBanned(uid) && !s.isCheat(uid))
            HonorMark(uid: uid, width: 51),
        ],
      );
    },
  );
}
