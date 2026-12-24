import 'package:material_ui/material_ui.dart';

import '../data/study_block.dart';

/// "طول الجلسة": 25, 50 or 90 minutes, picked before a timer starts.
class BlockPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onPick;

  /// Keys: '$keys-25', '$keys-50', '$keys-90'.
  final String keys;
  final Color color, ink;
  final Color? label;
  const BlockPicker({
    super.key,
    required this.value,
    required this.onPick,
    required this.keys,
    required this.color,
    this.ink = const Color(0xFF2A2018),
    this.label,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        'طول الجلسة',
        style: TextStyle(
          color: label ?? ink,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(width: 8),
      for (final m in blockLens)
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Material(
              color: m == value ? color : color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: Key('$keys-$m'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => onPick(m),
                child: SizedBox(
                  height: 34,
                  child: Center(
                    child: Text(
                      '$m د',
                      style: TextStyle(
                        color: m == value ? Colors.white : ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// What a timer says when its session is over.
String blockEndedText(int mins) =>
    'خلصت الجلسة 🎉 انحسبتلك $mins دقيقة، خذ استراحة';
