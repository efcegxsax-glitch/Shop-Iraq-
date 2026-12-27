import 'package:material_ui/material_ui.dart';

/// Drawn icons in place of emoji, which look different on each phone.

/// The news reactions.
const reactIcon = <String, (IconData, Color)>{
  'like': (Icons.thumb_up_rounded, Color(0xFF2F7CF6)),
  'love': (Icons.favorite_rounded, Color(0xFFE5484D)),
  'laugh': (Icons.sentiment_very_satisfied_rounded, Color(0xFFF2A516)),
  'sad': (Icons.sentiment_dissatisfied_rounded, Color(0xFF7A8BA6)),
  'angry': (Icons.mood_bad_rounded, Color(0xFFE5622D)),
};

/// One reaction's icon.
Widget reactGlyph(String? k, double size) {
  final r = reactIcon[k];
  if (r == null) return SizedBox(width: size, height: size);
  return Icon(r.$1, color: r.$2, size: size);
}

/// The study-gathering reactions.
const gatherIcon = <String, (IconData, Color)>{
  'heart': (Icons.favorite_rounded, Color(0xFFE5484D)),
  'fire': (Icons.local_fire_department_rounded, Color(0xFFF26B1D)),
  'clap': (Icons.back_hand_rounded, Color(0xFFF2A516)),
  'book': (Icons.menu_book_rounded, Color(0xFF2F9E6B)),
  'tea': (Icons.emoji_food_beverage_rounded, Color(0xFFB4622D)),
  'star': (Icons.star_rounded, Color(0xFFF2B516)),
};

Widget gatherGlyph(String? k, double size) {
  final r = gatherIcon[k];
  if (r == null) return SizedBox(width: size, height: size);
  return Icon(r.$1, color: r.$2, size: size);
}

/// A small streak flame (a row of them for a streak).
Widget flames(int n, double size) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < n; i++)
      Icon(
        Icons.local_fire_department_rounded,
        size: size,
        color: const Color(0xFFF26B1D),
      ),
  ],
);

/// A medal for places 1 to 3: a gold, silver or bronze disc with its number.
Widget medal(int place, double size) {
  const tones = [
    [Color(0xFFFFE08A), Color(0xFFD9A21B)],
    [Color(0xFFF1F3F5), Color(0xFF9AA4AE)],
    [Color(0xFFF4C29A), Color(0xFFB0662F)],
  ];
  final t = tones[(place - 1).clamp(0, 2)];
  return Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: t,
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .7)),
    ),
    child: Text(
      '$place',
      style: TextStyle(
        color: const Color(0xFF3B2A06),
        fontSize: size * .5,
        fontWeight: FontWeight.w900,
        height: 1,
      ),
    ),
  );
}

/// The «well done» picture at the end of a session or a win.
Widget cheer(double size, {Color color = const Color(0xFFF2A516)}) =>
    Icon(Icons.celebration_rounded, size: size, color: color);
