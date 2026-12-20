import 'package:material_ui/material_ui.dart';

/// What shows over a 3D page while it gets ready (web/tree3d/lib/warm.js):
/// a calm dark screen with a breathing icon, which fades away once the scene
/// says it is ready. The old flat drawing is no longer shown first, so the
/// page goes straight from this to the finished 3D view.
class G3dCover extends StatefulWidget {
  final bool show;
  final IconData icon;
  final String text;
  final List<Color> colors;
  const G3dCover({
    super.key,
    required this.show,
    required this.icon,
    required this.text,
    this.colors = const [Color(0xFF0B1E14), Color(0xFF050E09)],
  });

  @override
  State<G3dCover> createState() => _G3dCoverState();
}

class _G3dCoverState extends State<G3dCover>
    with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  /// faded away: nothing is drawn (or animated) any more
  late bool _gone = !widget.show;

  @override
  void initState() {
    super.initState();
    if (widget.show) _a.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(G3dCover old) {
    super.didUpdateWidget(old);
    if (!widget.show && old.show) {
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted && !widget.show) {
          _a.stop();
          setState(() => _gone = true);
        }
      });
    } else if (widget.show && !old.show) {
      _gone = false;
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _gone
      ? const SizedBox.shrink()
      : IgnorePointer(
          ignoring: !widget.show,
          child: AnimatedOpacity(
            opacity: widget.show ? 1 : 0,
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOut,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.2),
                  radius: 1.1,
                  colors: widget.colors,
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _a,
                      builder: (_, child) {
                        final k = Curves.easeInOut.transform(_a.value);
                        return Opacity(
                          opacity: 0.55 + 0.45 * k,
                          child: Transform.scale(
                            scale: 0.92 + 0.1 * k,
                            child: child,
                          ),
                        );
                      },
                      child: Icon(
                        widget.icon,
                        size: 54,
                        color: const Color(0xFF86EFAC),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const SizedBox(
                      width: 90,
                      child: LinearProgressIndicator(
                        minHeight: 3,
                        color: Color(0xFF86EFAC),
                        backgroundColor: Color(0x2286EFAC),
                        borderRadius: BorderRadius.all(Radius.circular(3)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.text,
                      style: const TextStyle(
                        color: Color(0xCCFFFFFF),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
}
