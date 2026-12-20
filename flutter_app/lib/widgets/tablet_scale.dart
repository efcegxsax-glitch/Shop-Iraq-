import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// On a tablet (an iPad, an Android tablet) the whole app is drawn larger,
/// as if on a big phone: it lays out at about 620 points on the short side
/// and is scaled up to fill the screen. The pages were made for phones, and
/// at the tablet's own size everything came out small, wide and empty.
/// Phones, and the website in a browser, stay exactly as they were.
class TabletScale extends StatelessWidget {
  final Widget child;

  /// Off on the web (a computer's big window is not a tablet); the preview
  /// build turns it on with --dart-define=TABLET_PREVIEW=true.
  final bool enabled;
  const TabletScale({super.key, required this.child, this.enabled = _on});

  static const _on = !kIsWeb || bool.fromEnvironment('TABLET_PREVIEW');

  /// How much larger for a screen this size (1 = as it is).
  static double factorFor(Size size) {
    final s = size.shortestSide;
    if (s < 600) return 1;
    return (s / 620).clamp(1.0, 1.45);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final k = enabled ? factorFor(mq.size) : 1.0;
    if (k <= 1.01) return child;
    final size = mq.size / k;
    return MediaQuery(
      data: mq.copyWith(
        size: size,
        devicePixelRatio: mq.devicePixelRatio * k,
        padding: mq.padding / k,
        viewPadding: mq.viewPadding / k,
        viewInsets: mq.viewInsets / k,
        systemGestureInsets: mq.systemGestureInsets / k,
      ),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    );
  }
}
