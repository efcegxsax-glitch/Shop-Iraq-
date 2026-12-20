import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Makes the app look right on every screen, phones to computers.
///
/// - A phone (short side under 600 points) is drawn as it is.
/// - A tablet or a computer screen draws the whole app larger, as on a big
///   phone: it lays out at about 620 points on the short side and is scaled
///   up to fill the screen (at most 1.45×). The pages were made for phones,
///   and at a tablet's own size everything came out small, wide and empty.
/// - A very wide screen (a computer, a tablet on its side with a keyboard)
///   keeps the app in a column at most [maxWidth] points wide, in the middle.
class TabletScale extends StatelessWidget {
  final Widget child;
  final bool enabled;
  const TabletScale({super.key, required this.child, this.enabled = true});

  /// The widest the app lays out (in its own points, after scaling).
  static const maxWidth = 900.0;

  /// How much larger for a screen this size (1 = as it is).
  static double factorFor(Size size) {
    final s = size.shortestSide;
    if (s < 600) return 1;
    return (s / 620).clamp(1.0, 1.45);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!enabled || mq.size.isEmpty) return child;
    final k = factorFor(mq.size);
    final full = mq.size / k;
    final w = math.min(full.width, maxWidth);
    if (k <= 1.01 && w == full.width) return child;
    final inner = Size(w, full.height);
    final side = w < full.width;
    Widget app = MediaQuery(
      data: mq.copyWith(
        size: inner,
        devicePixelRatio: mq.devicePixelRatio * k,
        padding: _sides(mq.padding / k, side),
        viewPadding: _sides(mq.viewPadding / k, side),
        viewInsets: mq.viewInsets / k,
        systemGestureInsets: mq.systemGestureInsets / k,
      ),
      child: SizedBox.fromSize(size: inner, child: child),
    );
    if (side) {
      app = ColoredBox(
        color: const Color(0xFFE9E5DC),
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.bg,
              boxShadow: const [
                BoxShadow(color: Color(0x1F000000), blurRadius: 24),
              ],
            ),
            child: app,
          ),
        ),
      );
    }
    if (k <= 1.01) return app;
    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(size: full, child: app),
    );
  }

  /// In the middle column the screen's left and right edges are far away.
  static EdgeInsets _sides(EdgeInsets e, bool side) =>
      side ? EdgeInsets.only(top: e.top, bottom: e.bottom) : e;
}
