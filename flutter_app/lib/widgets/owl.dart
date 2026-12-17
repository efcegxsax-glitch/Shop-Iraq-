import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// أبو الهمّة, the owl of js/mascot.js: the same SVG, mood by mood
/// (stern, angry, happy, laugh, love, cry, wink, dizzy, sleepy, shock,
/// cool). The parts the website moves with CSS are parameters here: the
/// pupils ([dx], [dy]), the lower beak ([jaw] 0..1), the eyelids ([blink]
/// 1 = open) and the wings ([wing] degrees of flap).
String owlSvg(
  String mood, {
  double dx = 0,
  double dy = 0,
  double jaw = 0,
  double blink = 1,
  double wing = 0,
}) {
  final love = mood == 'love',
      cry = mood == 'cry',
      wink = mood == 'wink',
      dizzy = mood == 'dizzy',
      laugh = mood == 'laugh',
      cool = mood == 'cool';
  final angry = mood == 'angry',
      happy = mood == 'happy' || laugh,
      sleepy = mood == 'sleepy',
      shock = mood == 'shock',
      stern = mood == 'stern';
  String f(num v) => v.toStringAsFixed(2);
  String eye(int cx, int side) {
    const cy = 100;
    final lid =
        'transform="translate($cx $cy) scale(1 ${f(blink)}) translate(${-cx} ${-cy})"';
    var s =
        '<g $lid><circle cx="$cx" cy="$cy" r="27" fill="#fff6e0" stroke="#e0b070" stroke-width="4"/>';
    if (wink && side == 1) {
      return '$s</g><path d="M${cx - 15} $cy L${cx + 15} $cy" stroke="#3b2412" stroke-width="7" fill="none" stroke-linecap="round"/>';
    }
    if (dizzy) {
      return '$s</g><path d="M${cx - 14} ${cy - 14} L${cx + 14} ${cy + 14} M${cx + 14} ${cy - 14} L${cx - 14} ${cy + 14}" stroke="#3b2412" stroke-width="7" fill="none" stroke-linecap="round"/>';
    }
    if (love) {
      return '$s<path d="M$cx ${cy + 16} C${cx - 26} ${cy - 2} ${cx - 12} ${cy - 20} $cx ${cy - 6} C${cx + 12} ${cy - 20} ${cx + 26} ${cy - 2} $cx ${cy + 16}Z" fill="#f43f5e"/></g>';
    }
    if (happy) {
      return '$s</g><path d="M${cx - 15} ${cy + 6} Q$cx ${cy - 14} ${cx + 15} ${cy + 6}" stroke="#3b2412" stroke-width="7" fill="none" stroke-linecap="round"/>';
    }
    s +=
        '<g transform="translate(${f(dx)} ${f(dy)})"><circle cx="${cx + side * -2}" cy="${cy + 2}" r="${shock ? 6 : 12.5}" fill="#2a1a0e"/><circle cx="${cx + side * -2 - 4}" cy="${cy - 3}" r="${shock ? 2 : 4}" fill="#fff"/></g></g>';
    if (angry || stern) {
      s +=
          '<clipPath id="mcc$cx"><circle cx="$cx" cy="$cy" r="25"/></clipPath><g clip-path="url(#mcc$cx)"><rect x="${cx - 32}" y="${cy - 34}" width="64" height="${angry ? 30 : 22}" fill="#7a4d27" transform="rotate(${side * (angry ? 22 : 8)} $cx ${cy - 8})"/></g>';
    }
    if (sleepy) {
      s +=
          '<clipPath id="mcc$cx"><circle cx="$cx" cy="$cy" r="25"/></clipPath><g clip-path="url(#mcc$cx)"><rect x="${cx - 30}" y="${cy - 30}" width="60" height="40" fill="#7a4d27"/></g>';
    }
    return s;
  }

  final brows = cry
      ? '<path d="M44 80 L88 70 M156 80 L112 70" stroke="#2a1a0e" stroke-width="7" stroke-linecap="round"/>'
      : angry
      ? '<path d="M38 72 L90 90 M162 72 L110 90" stroke="#2a1a0e" stroke-width="9" stroke-linecap="round"/>'
      : stern
      ? '<path d="M40 80 L90 88 M160 80 L110 88" stroke="#2a1a0e" stroke-width="8" stroke-linecap="round"/>'
      : shock
      ? '<path d="M44 66 Q68 54 92 66 M156 66 Q132 54 108 66" stroke="#2a1a0e" stroke-width="6" fill="none" stroke-linecap="round"/>'
      : '';
  final glasses = cool
      ? '<rect x="36" y="84" width="58" height="30" rx="10" fill="#111827"/><rect x="106" y="84" width="58" height="30" rx="10" fill="#111827"/><path d="M94 94 H106" stroke="#111827" stroke-width="5"/><path d="M44 92 l14 0 M114 92 l14 0" stroke="#9ca3af" stroke-width="3" stroke-linecap="round"/>'
      : '';
  final extra = cry
      ? '<path d="M52 124 q-6 14 0 22 q8 -8 0 -22z M148 124 q-6 14 0 22 q8 -8 0 -22z" fill="#60a5fa" stroke="#2563eb" stroke-width="2"/>'
      : laugh
      ? '<path d="M30 112 q-8 10 -2 16 q8 -6 2 -16z M170 112 q8 10 2 16 q-8 -6 -2 -16z" fill="#60a5fa"/>'
      : angry
      ? '<g stroke="#ef4444" stroke-width="5" stroke-linecap="round" fill="none"><path d="M150 38 q8 0 8 8 M170 40 q-8 0 -8 8 M150 62 q8 0 8 -8 M170 62 q-8 0 -8 -8"/></g>'
      : shock
      ? '<path d="M164 64 q-9 14 0 22 q9 -8 0 -22z" fill="#60a5fa" stroke="#2563eb" stroke-width="2"/>'
      : sleepy
      ? '<text x="150" y="52" font-size="26" font-weight="900" fill="#93c5fd" font-family="sans-serif">Z</text><text x="168" y="34" font-size="18" font-weight="900" fill="#bfdbfe" font-family="sans-serif">z</text>'
      : happy
      ? '<g fill="#fbbf24"><path d="M158 44 l4 10 10 4 -10 4 -4 10 -4 -10 -10 -4 10 -4z"/><path d="M34 52 l3 7 7 3 -7 3 -3 7 -3 -7 -7 -3 7 -3z"/></g><ellipse cx="46" cy="124" rx="12" ry="7" fill="#fb7185" opacity=".5"/><ellipse cx="154" cy="124" rx="12" ry="7" fill="#fb7185" opacity=".5"/>'
      : '';
  final wr = angry || stern
      ? '<g transform="rotate(${f(-wing * .6)} 146 146)"><path d="M146 168 Q198 160 192 108 Q176 132 142 142 Z" fill="#6b4220"/><path d="M192 108 q6 -12 12 -6 q-2 10 -12 6z" fill="#8a5a2d"/></g>'
      : '<g transform="rotate(${f(-wing)} 146 150)"><path d="M146 146 Q182 156 170 196 Q150 184 140 160 Z" fill="#6b4220"/></g>';
  return '<svg viewBox="0 0 200 232" xmlns="http://www.w3.org/2000/svg">'
      '<defs><linearGradient id="mcb" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9a6633"/><stop offset="1" stop-color="#6b4220"/></linearGradient>'
      '<linearGradient id="mcv" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff0cf"/><stop offset="1" stop-color="#f0cf96"/></linearGradient></defs>'
      '<ellipse cx="100" cy="224" rx="52" ry="7" fill="#000000" fill-opacity=".18"/>'
      '<path d="M84 206 q-8 14 6 16 q6 -6 4 -16z M116 206 q8 14 -6 16 q-6 -6 -4 -16z" fill="#f59e0b" stroke="#d97706" stroke-width="2"/>'
      '<ellipse cx="100" cy="152" rx="62" ry="68" fill="url(#mcb)"/>'
      '<g transform="rotate(${f(wing)} 54 150)"><path d="M54 146 Q18 156 30 196 Q50 184 60 160 Z" fill="#6b4220"/></g>'
      '$wr'
      '<ellipse cx="100" cy="166" rx="40" ry="46" fill="url(#mcv)"/>'
      '<g fill="none" stroke="#d9ac6a" stroke-width="3" stroke-linecap="round"><path d="M76 150 q8 8 16 0 M92 150 q8 8 16 0 M108 150 q8 8 16 0 M80 170 q8 8 16 0 M104 170 q8 8 16 0 M92 190 q8 8 16 0"/></g>'
      '<ellipse cx="100" cy="92" rx="70" ry="60" fill="url(#mcb)"/>'
      '<path d="M44 56 L52 34 L72 48Z M156 56 L148 34 L128 48Z" fill="#7a4d27"/>'
      '${eye(68, 1)}${eye(132, -1)}'
      '<g fill="none" stroke="#2b2b33" stroke-width="3"><circle cx="68" cy="100" r="32"/><circle cx="132" cy="100" r="32"/><path d="M99 98 q1 -6 2 0"/></g>'
      '<path d="M52 86 q10 -14 26 -16" stroke="#ffffff" stroke-width="3" stroke-linecap="round" fill="none" stroke-opacity=".5"/>'
      '$brows$glasses'
      '<path d="M91 114 L109 114 L100 134Z" fill="#f59e0b" stroke="#d97706" stroke-width="2" stroke-linejoin="round"/>'
      '<g transform="translate(0 ${f(jaw * 5)})"><path d="M93 130 L107 130 L100 142Z" fill="#e8890c" stroke="#d97706" stroke-width="2" stroke-linejoin="round"/></g>'
      '<g><path d="M30 44 L100 8 L170 44 L100 70Z" fill="#161b26"/><path d="M30 44 L100 70 L100 76 L30 50Z" fill="#0b0f18"/><path d="M70 58 L70 74 Q100 88 130 74 L130 58 L100 70Z" fill="#232b3b"/>'
      '<path d="M100 38 L158 50 L158 78" stroke="#f5b82e" stroke-width="3.5" fill="none" stroke-linecap="round"/><circle cx="100" cy="38" r="4.5" fill="#f5b82e"/><path d="M153 78 h10 l-2 20 h-6z" fill="#f5b82e"/></g>'
      '$extra</svg>';
}

/// The owl drawn at [width] (the picture is 200 x 232).
class Owl extends StatelessWidget {
  final String mood;
  final double width, dx, dy, jaw, blink, wing;
  final bool flip;
  const Owl({
    super.key,
    this.mood = 'stern',
    this.width = 110,
    this.dx = 0,
    this.dy = 0,
    this.jaw = 0,
    this.blink = 1,
    this.wing = 0,
    this.flip = false,
  });

  @override
  Widget build(BuildContext context) {
    final pic = SvgPicture.string(
      owlSvg(mood, dx: dx, dy: dy, jaw: jaw, blink: blink, wing: wing),
      width: width,
      height: width * 232 / 200,
    );
    return flip
        ? Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(-1, 1, 1),
            child: pic,
          )
        : pic;
  }
}
