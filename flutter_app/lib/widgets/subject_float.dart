import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/study_log.dart';
import 'subject_chip.dart';

/// The subject button over a timer: «📚 المادة», small, and the student can
/// drag it anywhere so it never covers the timer's own buttons. Where it was
/// left is kept for next time.
class SubjectFloat extends StatefulWidget {
  final Widget child;
  const SubjectFloat({super.key, required this.child});

  @override
  State<SubjectFloat> createState() => _SubjectFloatState();
}

class _SubjectFloatState extends State<SubjectFloat> {
  static const _k = 'isp_subject_pos';

  /// Where it sits, as fractions of the screen (x from the left).
  Offset _at = const Offset(.012, .42);
  bool _moved = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getString(_k)?.split(',');
      final x = double.tryParse(v?.first ?? ''),
          y = double.tryParse(v?.last ?? '');
      if (x != null && y != null && mounted) setState(() => _at = Offset(x, y));
    });
  }

  void _save() => SharedPreferences.getInstance().then(
    (p) => p.setString(
      _k,
      '${_at.dx.toStringAsFixed(3)},${_at.dy.toStringAsFixed(3)}',
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const w = 44.0, h = 44.0;
      final pad = MediaQuery.paddingOf(context);
      final maxX = (box.maxWidth - w).clamp(0.0, double.infinity);
      final minY = pad.top + 4,
          maxY = (box.maxHeight - h - pad.bottom - 4).clamp(
            minY,
            double.infinity,
          );
      final left = (_at.dx * box.maxWidth).clamp(0.0, maxX);
      final top = (_at.dy * box.maxHeight).clamp(minY, maxY);
      return Stack(
        children: [
          Positioned.fill(child: widget.child),
          Positioned(
            left: left,
            top: top,
            child: GestureDetector(
              key: const Key('subject-float'),
              onTap: () => SubjectChip.pick(context),
              onPanStart: (_) => _moved = false,
              onPanUpdate: (d) => setState(() {
                _moved = true;
                _at = Offset(
                  ((left + d.delta.dx) / box.maxWidth).clamp(0, 1),
                  ((top + d.delta.dy) / box.maxHeight).clamp(0, 1),
                );
              }),
              onPanEnd: (_) {
                if (_moved) _save();
              },
              child: ValueListenableBuilder<String>(
                valueListenable: StudyLog.instance.subjectChanged,
                builder: (context, sub, _) => Tooltip(
                  message: sub.isEmpty ? 'اختار المادة' : 'المادة: $sub',
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Material(
                        color: Colors.black.withValues(alpha: .45),
                        shape: const CircleBorder(),
                        child: const SizedBox(
                          width: w,
                          height: h,
                          child: Center(
                            child: Icon(
                              Icons.menu_book_rounded,
                              size: 22,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Positioned(
                          top: 1,
                          right: 1,
                          child: Container(
                            key: const Key('subject-float-dot'),
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: const Color(0xFF3DDC84),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
