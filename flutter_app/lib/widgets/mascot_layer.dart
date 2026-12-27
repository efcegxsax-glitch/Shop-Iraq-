import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'ak_icon.dart';
import '../data/mascot.dart';
import 'embed/chime.dart';
import 'mascot.dart';
import 'owl.dart';

// The drawing of أبو الهمّة over the whole app: the owl who comes in from
// an edge (or flies in), talks in a bubble with buttons, reacts to taps
// (30 reactions), likes being petted, flies off when swiped; and his
// surprise stunts (js/mascot2.js): an entrance x a behaviour x an exit x
// a spot on the edge, plus a few skits. Tap him to catch him, tap his
// bubble for a joke.

final _rnd = math.Random();
double _sec() => DateTime.now().millisecondsSinceEpoch / 1000;
double _ease(double x) => Curves.easeInOut.transform(x.clamp(0.0, 1.0));

class _Abort implements Exception {}

/// Where the stunt owl is: position, turn, size, see-through, mirrored.
class _P {
  final double x, y, r, s, o;
  final bool f;
  const _P(
    this.x,
    this.y, {
    this.r = 0,
    this.s = 1,
    this.o = 1,
    this.f = false,
  });
  _P copy({double? x, double? y, double? r, double? s, double? o, bool? f}) =>
      _P(
        x ?? this.x,
        y ?? this.y,
        r: r ?? this.r,
        s: s ?? this.s,
        o: o ?? this.o,
        f: f ?? this.f,
      );
  static _P mix(_P a, _P b, double k) => _P(
    a.x + (b.x - a.x) * k,
    a.y + (b.y - a.y) * k,
    r: a.r + (b.r - a.r) * k,
    s: a.s + (b.s - a.s) * k,
    f: b.f,
  );
  static _P lerp(_P a, _P b, double k) => _P(
    a.x + (b.x - a.x) * k,
    a.y + (b.y - a.y) * k,
    r: a.r + (b.r - a.r) * k,
    s: a.s + (b.s - a.s) * k,
    o: a.o + (b.o - a.o) * k,
    f: k < .5 ? a.f : b.f,
  );
}

/// Effects drawn as icons (the rest are plain letters and shapes).
const _fxIcon = <String, IconData>{
  'hearts': Icons.favorite_rounded,
  'tears': Icons.water_drop_rounded,
  'drops': Icons.water_drop_rounded,
  'anger': Icons.bolt_rounded,
  'steam': Icons.cloud_rounded,
};

class _Fx {
  final String kind, glyph;
  final double x, y, born, delay;
  final Color c;
  _Fx(this.kind, this.glyph, this.x, this.y, this.c, this.born, this.delay);
}

class _Talk {
  final McMsg msg;
  final String pos, side, how;
  final bool fly;
  final double born, delay;
  String mood, mood0, text;
  bool typed = false;
  double? offAt;
  int fling = 0;
  double moodUntil = 0;
  _Talk(
    this.msg,
    this.pos,
    this.side,
    this.how,
    this.fly,
    this.born,
    this.delay,
  ) : mood = msg.mood,
      mood0 = msg.mood,
      text = msg.t;
}

class MascotLayer extends StatefulWidget {
  final Widget child;
  const MascotLayer({super.key, required this.child});
  @override
  State<MascotLayer> createState() => _MascotLayerState();
}

class _MascotLayerState extends State<MascotLayer>
    with SingleTickerProviderStateMixin
    implements McView {
  late final Ticker _tk = createTicker((_) => _frame());
  final _owlKey = GlobalKey(), _stKey = GlobalKey();
  _Talk? talk;
  String? act;
  double actAt = 0, actDur = 0;
  String? react;
  double reactAt = 0;
  double lookX = 0, lookY = 0, lx = 0, ly = 0, glanceAt = 0, dragDx = 0;
  final fx = <_Fx>[];
  Timer? _hideT, _idleT, _petT, _pokeT;
  int pokes = 0;
  List<int> _bag = [];
  String _lastFrom = '';

  @override
  void initState() {
    super.initState();
    Mascot.instance.view = this;
  }

  @override
  void dispose() {
    if (Mascot.instance.view == this) Mascot.instance.view = null;
    _hideT?.cancel();
    _idleT?.cancel();
    _petT?.cancel();
    _pokeT?.cancel();
    _stWatch?.cancel();
    _tk.dispose();
    super.dispose();
  }

  void _run() {
    if (!_tk.isActive) _tk.start();
  }

  void _frame() {
    final t = _sec();
    lx += (lookX - lx) * .2;
    ly += (lookY - ly) * .2;
    fx.removeWhere((f) => t - f.born - f.delay > 2.6);
    final tk = talk;
    if (tk != null && tk.offAt != null && t - tk.offAt! > (tk.fly ? 1.1 : .6)) {
      talk = null;
    }
    for (final g in _goes.toList()) {
      if (t >= g.end) {
        _st = g.to.last;
        _goes.remove(g);
        g.done.complete();
      } else {
        _st = g.at(t);
      }
    }
    if (talk == null && !stuntOn && fx.isEmpty) _tk.stop();
    if (mounted) setState(() {});
  }

  // ====================== the talking owl ======================

  static const _froms = ['bl', 'br', 'tl', 'tr', 'l', 'r', 'fly'];

  String _pickFrom(String how, String force) {
    if (force.isNotEmpty) return _lastFrom = force;
    String f;
    do {
      f = _froms[_rnd.nextInt(_froms.length)];
    } while (f == _lastFrom);
    if (how == 'shake' && _rnd.nextDouble() < .6) f = 'fly';
    return _lastFrom = f;
  }

  @override
  void show(McMsg m, String how, String force) {
    _clear();
    final from = _pickFrom(how, force);
    final right =
        from == 'br' ||
        from == 'tr' ||
        from == 'r' ||
        (from == 'fly' && _rnd.nextBool());
    final fly = from == 'fly';
    final pos = fly ? (right ? 'br' : 'bl') : from;
    final delay = fly ? .9 : .45;
    final tk = _Talk(m, pos, right ? 'r' : 'l', how, fly, _sec(), delay);
    talk = tk;
    dragDx = 0;
    Future.delayed(Duration(milliseconds: (delay * 1000).round()), () {
      if (talk == tk) {
        mcChime();
        Mascot.instance.speak(m.t);
      }
    });
    _idleT = Timer.periodic(const Duration(milliseconds: 2300), (_) {
      final r = _rnd.nextDouble();
      if (_sec() - glanceAt > 2.5 && r < .45) {
        _look((_rnd.nextDouble() - .5) * 12, (_rnd.nextDouble() - .4) * 8);
      } else if (r < .62) {
        _act('hop', .7);
      } else if (r < .76) {
        _act('tilt', 1.2);
      } else if (r < .9) {
        _act('flap', .9);
      }
    });
    _hideT = Timer(
      Duration(
        milliseconds:
            math.max(8000, m.t.length * 120 + 4500) + (delay * 1000).round(),
      ),
      () => hide(true),
    );
    _run();
  }

  void _clear() {
    _hideT?.cancel();
    _idleT?.cancel();
    _petT?.cancel();
    react = null;
    act = null;
  }

  @override
  void hide(bool auto) {
    final tk = talk;
    if (tk == null || tk.offAt != null) return;
    _clear();
    tk.offAt = _sec();
    Mascot.instance.gone(auto);
    _run();
  }

  void _act(String a, double dur) {
    act = a;
    actAt = _sec();
    actDur = dur;
    _run();
  }

  void _look(double dx, double dy) {
    lookX = dx;
    lookY = dy;
  }

  void _quip(String text, String mood, double ms) {
    final tk = talk;
    if (tk == null) return;
    tk
      ..text = text
      ..typed = true
      ..mood = mood
      ..moodUntil = _sec() + ms;
    _act('hop', .6);
    _hideT?.cancel();
    _hideT = Timer(const Duration(seconds: 9), () => hide(true));
  }

  static const _fxN = {
    'hearts': 6,
    'stars': 7,
    'tears': 6,
    'anger': 4,
    'zzz': 3,
    'sparks': 8,
    'steam': 5,
    'confetti': 16,
    'dots': 3,
    'notes': 5,
    'drops': 6,
  };
  static const _fxC = [
    Color(0xFFF43F5E),
    Color(0xFFF59E0B),
    Color(0xFF22C55E),
    Color(0xFF3B82F6),
    Color(0xFFA855F7),
    Color(0xFFEC4899),
  ];

  void _fx(String kind) {
    if (kind.isEmpty) return;
    final n = _fxN[kind] ?? 5, t = _sec();
    for (var i = 0; i < n; i++) {
      final g = switch (kind) {
        'hearts' => '•',
        'stars' => '★',
        'tears' || 'drops' => '•',
        'anger' => '•',
        'zzz' => i.isOdd ? 'z' : 'Z',
        'sparks' => '✦',
        'steam' => '•',
        'confetti' => '■',
        'dots' => '•',
        'notes' => i.isOdd ? '♪' : '♫',
        _ => '•',
      };
      fx.add(
        _Fx(
          kind,
          g,
          _rnd.nextDouble() * 90 - 45,
          _rnd.nextDouble() * 30 - 10,
          _fxC[i % _fxC.length],
          t,
          i * .09,
        ),
      );
    }
    _run();
  }

  void _react() {
    final tk = talk;
    if (tk == null || tk.offAt != null) return;
    if (_bag.isEmpty) {
      _bag = List.generate(mcReact.length, (i) => i)..shuffle(_rnd);
    }
    final r = mcReact[_bag.removeLast()];
    react = r.$1;
    reactAt = _sec();
    _fx(r.$3);
    _quip(r.$4, r.$2, 2);
  }

  void _poke() {
    pokes++;
    _pokeT?.cancel();
    _pokeT = Timer(const Duration(milliseconds: 2600), () => pokes = 0);
    if (pokes >= 6) {
      pokes = 0;
      _quip('خلاص! تلعب وياي لو تدرس؟ اختار!', 'angry', 2.2);
      _act('shake', .7);
      return;
    }
    _react();
  }

  void _pet() {
    final t = _sec();
    for (var i = 0; i < 6; i++) {
      fx.add(
        _Fx(
          'hearts',
          '•',
          _rnd.nextDouble() * 70 - 35,
          0,
          const Color(0xFFF43F5E),
          t,
          i * .12,
        ),
      );
    }
    _quip(mcPick(mcLove), 'happy', 2.2);
  }

  /// A tap on the words: finish typing, or go away.
  void _tapText() {
    final tk = talk;
    if (tk == null) return;
    if (!_typedNow(tk)) {
      tk.typed = true;
      return;
    }
    hide(false);
  }

  bool _typedNow(_Talk tk) => tk.typed || _chars(tk) >= tk.text.length;
  int _chars(_Talk tk) =>
      math.max(0, ((_sec() - tk.born - tk.delay) / .034).floor() * 2);

  /// How the owl moves now: offset, turn (degrees), scale.
  ({double dx, double dy, double r, double sx, double sy}) _motion(double t) {
    var dx = 0.0, dy = 0.0, r = 0.0, sx = 1.0, sy = 1.0;
    dy += math.sin(t * math.pi * 2 / 2.6) * 2.5;
    final tk = talk;
    if (tk != null && !_typedNow(tk) && t > tk.born + tk.delay) {
      r += math.sin(t * math.pi * 2 / 1) * 2.5;
    }
    final land = (t - (tk?.born ?? 0) - .3) / .75;
    if (tk != null && land > 0 && land < 1) {
      sy *= 1 - .08 * math.sin(land * math.pi * 3) * (1 - land);
    }
    if (act != null) {
      final p = (t - actAt) / actDur;
      if (p >= 1) {
        act = null;
      } else {
        switch (act) {
          case 'hop':
            dy -= 16 * math.sin(p * math.pi);
          case 'tilt':
            r += 10 * math.sin(p * math.pi * 2);
          case 'shake':
            dx += 5 * math.sin(p * math.pi * 14);
        }
      }
    }
    if (react != null) {
      final p = (t - reactAt) / 2.3;
      if (p >= 1) {
        react = null;
      } else {
        final s = math.sin(p * math.pi);
        switch (react) {
          case 'laugh' || 'mad' || 'cold':
            dx += 4 * math.sin(p * math.pi * 24) * s;
          case 'flip':
            sx *= math.cos(p * math.pi * 2);
          case 'spin' || 'party':
            r += 360 * _ease(p);
            if (react == 'party') dy -= 30 * s;
          case 'roll':
            r += 720 * _ease(p);
            dx += 40 * s;
          case 'dizzy':
            r += 14 * math.sin(p * math.pi * 6) * s;
          case 'sleep' || 'facepalm' || 'think':
            r += 12 * s;
          case 'cry':
            dy += 4 * s;
          case 'love' || 'kiss' || 'hot':
            final k = 1 + .1 * math.sin(p * math.pi * 8) * s;
            sx *= k;
            sy *= k;
          case 'jump' || 'wings' || 'super':
            dy -= (react == 'super' ? 60 : 40) * s;
          case 'grow':
            sx *= 1 + .3 * s;
            sy *= 1 + .3 * s;
          case 'shrink':
            sx *= 1 - .4 * s;
            sy *= 1 - .4 * s;
          case 'peek':
            dx += 40 * s;
            r += 12 * s;
          case 'salute' || 'teach':
            r -= 8 * s;
            dy -= 6 * s;
          case 'sneeze' || 'shock' || 'pop':
            final k = 1 + .2 * math.sin(math.min(1, p * 4) * math.pi);
            sx *= k;
            sy *= k;
          case 'yawn' || 'stretch':
            sy *= 1 + .18 * s;
          case 'dance':
            r += 14 * math.sin(p * math.pi * 8) * s;
            dy -= 8 * math.sin(p * math.pi * 16).abs() * s;
        }
      }
    }
    return (dx: dx, dy: dy, r: r, sx: sx, sy: sy);
  }

  double _wing(double t, {bool fly = false}) {
    if (fly) return 30 * math.sin(t * math.pi * 2 / .32).abs();
    if (act == 'flap') {
      return 25 * math.sin((t - actAt) * math.pi * 2 / .44).abs();
    }
    if (react == 'wings' || react == 'super') {
      return 30 * math.sin(t * math.pi * 2 / .4).abs();
    }
    return 0;
  }

  double _blink(double t) {
    final k = (t % 4.2) / 4.2;
    return k > .96 ? .1 : 1;
  }

  Widget _owlPic(
    String mood,
    double width,
    bool flip,
    double t, {
    bool talking = false,
    bool fly = false,
  }) {
    final wingUp = mood == 'angry' || mood == 'stern';
    return Owl(
      mood: mood,
      width: width,
      flip: flip,
      dx: flip ? -lx : lx,
      dy: ly,
      jaw: talking ? math.sin(t * math.pi * 2 / .44).abs() : 0,
      blink: _blink(t),
      wing:
          _wing(t, fly: fly) +
          (wingUp ? 8 * math.sin(t * math.pi * 2 / 1.2) : 0),
    );
  }

  Widget _talkView(BoxConstraints box, EdgeInsets pad) {
    final tk = talk!, t = _sec(), vw = box.maxWidth, vh = box.maxHeight;
    if (tk.moodUntil != 0 && t > tk.moodUntil) {
      tk.mood = tk.mood0;
      tk.moodUntil = 0;
    }
    final side = tk.pos == 'l' || tk.pos == 'r';
    final ww = side ? math.min(vw * .96, 380.0) : math.min(vw * .88, 340.0);
    final ow = math.min(vw * .34, 130.0);
    final flip = tk.pos == 'br' || tk.pos == 'tr' || tk.pos == 'r';
    final talking = t > tk.born + tk.delay && !_typedNow(tk);
    // in and out
    final pIn = tk.fly
        ? Curves.easeOutBack.transform(((t - tk.born) / 1.15).clamp(0.0, 1.0))
        : Curves.easeOutCubic.transform(((t - tk.born) / .55).clamp(0.0, 1.0));
    final pOut = tk.offAt == null
        ? 0.0
        : Curves.easeIn.transform(
            ((t - tk.offAt!) / (tk.fly ? .95 : .45)).clamp(0.0, 1.0),
          );
    final hid = switch (tk.pos) {
      'tl' || 'tr' => Offset(0, -vh * .5),
      'l' => Offset(-ww * 1.1, 0),
      'r' => Offset(ww * 1.1, 0),
      _ => Offset(0, vh * .5),
    };
    var off = Offset.zero, rot = 0.0, sc = 1.0, op = 1.0;
    if (tk.fly) {
      final s0 = tk.side == 'r' ? 1.0 : -1.0;
      final k = 1 - pIn;
      off = Offset(s0 * vw * .6 * k, -vh * .8 * k * k);
      rot = s0 * 20 * k;
      sc = 1 - .5 * k;
    } else {
      off = hid * (1 - pIn);
    }
    if (tk.offAt != null) {
      if (tk.fling != 0) {
        off += Offset(tk.fling * vw * 1.3 * pOut, 0);
        rot += tk.fling * 14 * pOut;
      } else if (tk.fly) {
        final s0 = tk.side == 'r' ? 1.0 : -1.0;
        off += Offset(s0 * vw * .3 * pOut, -vh * .9 * pOut);
        rot += s0 * 12 * pOut;
        sc *= 1 - .4 * pOut;
        op = 1 - pOut;
      } else {
        off += hid * pOut;
        op = 1 - pOut;
      }
    }
    off += Offset(dragDx, 0);
    final mo = _motion(t);
    final owl = GestureDetector(
      onTap: _poke,
      onLongPressStart: (_) => _pet(),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Transform(
            alignment: const Alignment(0, .8),
            transform: Matrix4.identity()
              ..translateByDouble(mo.dx, mo.dy, 0, 1)
              ..rotateZ(mo.r * math.pi / 180)
              ..scaleByDouble(mo.sx, mo.sy, 1, 1),
            child: KeyedSubtree(
              key: _owlKey,
              child: _owlPic(
                tk.mood,
                ow,
                flip,
                t,
                talking: talking,
                fly: tk.fly && t - tk.born < 1.3,
              ),
            ),
          ),
          for (final f in fx) _fxView(f, t, ow),
        ],
      ),
    );
    final bubble = _bubble(tk, t);
    final ltr = Directionality(
      textDirection: TextDirection.ltr,
      child: side
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: tk.pos == 'l'
                  ? [
                      Transform.translate(
                        offset: const Offset(-44, 0),
                        child: owl,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 30),
                          child: bubble,
                        ),
                      ),
                    ]
                  : [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 30),
                          child: bubble,
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(44, 0),
                        child: owl,
                      ),
                    ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: tk.pos.endsWith('r')
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: tk.pos.startsWith('t')
                  ? [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: owl,
                      ),
                      const SizedBox(height: 4),
                      bubble,
                    ]
                  : [
                      bubble,
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: owl,
                      ),
                    ],
            ),
    );
    final moved = GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onHorizontalDragUpdate: (d) => setState(() => dragDx += d.delta.dx),
      onHorizontalDragEnd: (d) {
        if (dragDx.abs() > 80) {
          tk.fling = dragDx > 0 ? 1 : -1;
          dragDx = 0;
          hide(true);
        } else {
          setState(() => dragDx = 0);
        }
      },
      child: Opacity(
        opacity: op.clamp(0.0, 1.0),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(off.dx, off.dy, 0, 1)
            ..rotateZ(rot * math.pi / 180)
            ..scaleByDouble(sc, sc, 1, 1),
          child: SizedBox(width: ww, child: ltr),
        ),
      ),
    );
    return switch (tk.pos) {
      'bl' => Positioned(
        left: 6 + pad.left,
        bottom: 86 + pad.bottom,
        child: moved,
      ),
      'br' => Positioned(
        right: 6 + pad.right,
        bottom: 86 + pad.bottom,
        child: moved,
      ),
      'tl' => Positioned(left: 6, top: 70 + pad.top, child: moved),
      'tr' => Positioned(right: 6, top: 70 + pad.top, child: moved),
      'l' => Positioned(left: 0, top: vh * .34, child: moved),
      _ => Positioned(right: 0, top: vh * .34, child: moved),
    };
  }

  Widget _bubble(_Talk tk, double t) {
    final shown = _typedNow(tk)
        ? tk.text
        : tk.text.substring(0, math.min(tk.text.length, _chars(tk)));
    const brown = Color(0xFF7A4D27);
    Widget b(
      String l,
      Color bg,
      Color fg,
      VoidCallback f, {
      bool flat = false,
    }) => Padding(
      padding: const EdgeInsets.only(left: 6, top: 6),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: f,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: flat ? 6 : 14,
              vertical: 8,
            ),
            child: Text(
              l,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: flat ? FontWeight.w600 : FontWeight.w800,
              ),
            ),
          ),
        ),
      ),
    );
    final m = Mascot.instance;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: GestureDetector(
        onTap: _tapText,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFDF6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: brown, width: 2.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 16,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'أبو الهمّة',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB45309),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => showMascotSettings(),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: brown.withValues(alpha: .1),
                        shape: BoxShape.circle,
                      ),
                      child: const AkIcon(Icons.tune, size: 15, color: brown),
                    ),
                  ),
                ],
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 26),
                child: Text(
                  shown,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.75,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2A1A0E),
                  ),
                ),
              ),
              Wrap(
                children: [
                  b('يلا أدرس', const Color(0xFF16A34A), Colors.white, m.study),
                  b(
                    'بعدين',
                    const Color(0xFFF1E6D0),
                    const Color(0xFF5B3A1A),
                    m.later,
                  ),
                  b(
                    'سكّتني اليوم',
                    Colors.transparent,
                    const Color(0xFF8A6A45),
                    m.muteToday,
                    flat: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fxView(_Fx f, double t, double ow) {
    final k = ((t - f.born - f.delay) / 2.2).clamp(0.0, 1.0);
    if (t < f.born + f.delay) return const SizedBox.shrink();
    final fall = f.kind == 'tears' || f.kind == 'drops';
    final spread = f.kind == 'confetti' ? 1.8 : 1.0;
    final y = fall ? ow * .55 + k * 60 : ow * .12 + f.y - k * 80;
    return Positioned(
      left:
          ow / 2 + 10 + f.x * spread * (f.kind == 'confetti' ? k + .3 : 1) - 9,
      top: y,
      child: IgnorePointer(
        child: Opacity(
          opacity: (1 - k).clamp(0.0, 1.0),
          child: Transform.rotate(
            angle: f.kind == 'confetti' ? k * 6 : 0,
            child: Transform.scale(
              scale: .6 + math.min(1, k * 4) * .6,
              child: _fxIcon[f.kind] != null
                  ? Icon(_fxIcon[f.kind], size: 18, color: f.c)
                  : Text(
                      f.glyph,
                      style: TextStyle(
                        fontSize: f.kind == 'zzz' ? 18 : 17,
                        fontWeight: FontWeight.w900,
                        color: f.c,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  // ====================== the stunts ======================

  bool _stOn = false, _forced = false, _stTalk = false, _stFly = false;
  int _runId = 0;
  _P _st = const _P(-200, 0);
  String _stMood = 'stern', _stAct = '';
  double _stActAt = 0, _stActDur = 0;
  String? _stText;
  final _goes = <_Go>[];
  Timer? _stWatch;
  Size _vs = Size.zero;

  @override
  bool get stuntOn => _stOn;

  double get _ow2 => (_vs.width * .27).clamp(78.0, 112.0);
  double get _oh2 => _ow2 * 232 / 200;

  _P _pose(String e, double t, String k) {
    final w = _ow2, h = _oh2, vw = _vs.width, vh = _vs.height;
    final ty = 90 + t * math.max(40, vh - h - 260),
        tx = 14 + t * math.max(20, vw - w - 28);
    return switch ((e, k)) {
      ('L', 'hid') => _P(-w - 8, ty, r: 10),
      ('L', 'peek') => _P(-w * .56, ty, r: 10),
      ('L', _) => _P(10, ty, r: -4),
      ('R', 'hid') => _P(vw + 8, ty, r: -10, f: true),
      ('R', 'peek') => _P(vw - w * .44, ty, r: -10, f: true),
      ('R', _) => _P(vw - w - 10, ty, r: 4, f: true),
      ('T', 'hid') => _P(tx, -h - 8, r: 180),
      ('T', 'peek') => _P(tx, -h * .5, r: 180),
      ('T', _) => _P(tx, 74, r: 360),
      (_, 'hid') => _P(tx, vh + 8),
      (_, 'peek') => _P(tx, vh - h * .52),
      _ => _P(tx, vh - h - 96),
    };
  }

  void _check(int id) {
    if (id != _runId) throw _Abort();
  }

  Future<void> _wait(num ms) async {
    final id = _runId;
    await Future.delayed(Duration(milliseconds: ms.round()));
    _check(id);
  }

  Future<void> _go(
    List<_P> frames,
    num ms, [
    Curve curve = Curves.easeInOut,
  ]) async {
    final id = _runId;
    final g = _Go([_st, ...frames], _sec(), ms / 1000, curve);
    _goes.add(g);
    _run();
    await g.done.future;
    _check(id);
  }

  void _put(_P p) {
    _st = p;
    _run();
  }

  void _sAct(String c, double s) {
    _stAct = c;
    _stActAt = _sec();
    _stActDur = s;
  }

  Future<void> _say(String text, [num? hold]) async {
    _stText = text;
    _stTalk = true;
    final id = _runId;
    Future.delayed(
      Duration(milliseconds: math.min(2400, text.length * 55)),
      () {
        if (id == _runId) _stTalk = false;
      },
    );
    await _wait(hold ?? 900 + text.length * 60);
  }

  void _hush() => _stText = null;
  String _line(String k) => mcPick(mcLines[k]!);
  void _stLook(double dx, double dy) => _look(dx, dy);

  late final Map<String, Future<void> Function(_P h, _P p)> _enter = {
    'slide': (h, p) => _go([p], 650, const Cubic(.2, .9, .3, 1)),
    'pop': (h, p) =>
        _go([_P.mix(h, p, 1.25), p], 520, const Cubic(.3, 1.6, .5, 1)),
    'bounce': (h, p) =>
        _go([_P.mix(h, p, 1.5), _P.mix(h, p, .8), _P.mix(h, p, 1.2), p], 1000),
    'tiptoe': (h, p) async {
      for (var i = 1; i <= 5; i++) {
        await _go([_P.mix(h, p, i / 5)], 240);
        await _wait(200);
      }
    },
    'zoom': (h, p) async {
      _put(p.copy(s: 0, o: 0));
      await _go([p.copy(s: 1.2, o: 1), p], 520);
    },
    'spin': (h, p) =>
        _go([_P.mix(h, p, .5).copy(r: h.r + 360), p.copy(r: p.r + 720)], 850),
    'drop': (h, p) async {
      _put(p.copy(y: p.y - _vs.height * .7));
      await _go(
        [p.copy(y: p.y + 16), p.copy(y: p.y - 12), p],
        950,
        const Cubic(.5, 0, 1, .6),
      );
    },
    'swing': (h, p) => _go([
      _P.mix(h, p, .6).copy(r: h.r + 35),
      _P.mix(h, p, .9).copy(r: h.r - 25),
      p,
    ], 900),
    'flutter': (h, p) async {
      _stFly = true;
      await _go([
        _P.mix(h, p, .3).copy(y: p.y - 60),
        _P.mix(h, p, .6).copy(y: p.y + 30),
        _P.mix(h, p, .85).copy(y: p.y - 20),
        p,
      ], 1200);
      _stFly = false;
    },
    'shakein': (h, p) async {
      await _go([p], 380);
      for (var i = 0; i < 4; i++) {
        await _go([_st.copy(r: p.r + (i.isOdd ? 8 : -8))], 70);
      }
      await _go([_st.copy(r: p.r)], 70);
    },
    'roll': (h, p) =>
        _go([_P.mix(h, p, .5).copy(r: h.r - 360), p.copy(r: p.r - 720)], 900),
    'creep': (h, p) => _go([p], 1500, Curves.easeIn),
  };

  late final Map<String, Future<void> Function(_P h)> _exit = {
    'slide': (h) => _go([h], 550, Curves.easeIn),
    'pop': (h) => _go([h], 220, const Cubic(.6, 0, 1, .5)),
    'dash': (h) async {
      await _go([_st.copy(x: _st.x + (h.x < _st.x ? 14 : -14))], 180);
      await _go([h], 260, const Cubic(.7, 0, 1, .4));
    },
    'spin': (h) => _go([h.copy(r: _st.r + 540)], 800),
    'fall': (h) =>
        _go([_st.copy(y: _vs.height + 140, r: _st.r + 50)], 800, Curves.easeIn),
    'fly': (h) async {
      _stFly = true;
      await _go(
        [
          _st.copy(
            y: -_oh2 - 80,
            x: _st.x + (_st.x < _vs.width / 2 ? -40 : 40),
            r: _st.r - 14,
            s: .7,
          ),
        ],
        1000,
        Curves.easeIn,
      );
      _stFly = false;
    },
    'vanish': (h) => _go([_st.copy(s: .2, o: 0)], 550),
    'tiptoe': (h) async {
      final a = _st;
      for (var i = 1; i <= 4; i++) {
        await _go([_P.mix(a, h, i / 4)], 220);
        await _wait(160);
      }
    },
    'bounce': (h) =>
        _go([_P.mix(_st, h, .1).copy(y: _st.y - 40), h], 700, Curves.easeIn),
    'shrink': (h) async {
      await _go([_st.copy(s: .3)], 450);
      _put(h.copy(s: .3));
      await _wait(10);
    },
    'catapult': (h) async {
      await _go([_P.mix(_st, h, -.25)], 300);
      await _go([h], 260, const Cubic(.8, 0, 1, .5));
    },
    'roll': (h) => _go([h.copy(r: _st.r + 720)], 800, Curves.easeIn),
  };

  late final Map<String, Future<void> Function(String e, double t)> _beh = {
    'watch': (e, t) async {
      unawaited(_say(_line('peek'), 4000).catchError((_) {}));
      for (final d in const [
        (-6.0, 0.0),
        (6.0, 1.0),
        (0.0, -4.0),
        (-5.0, 3.0),
      ]) {
        _stLook(d.$1, d.$2);
        await _wait(600);
      }
    },
    'follow': (e, t) async {
      _stMood = 'stern';
      await _say('عيوني وراك وين ما تروح!', 3600);
    },
    'hideseek': (e, t) async {
      await _say(_line('peek'), 1800);
      _hush();
      await _go([_pose(e, t, 'hid')], 380);
      await _wait(1400);
      unawaited(_say(_line('back'), 1500).catchError((_) {}));
      await _go([_pose(e, t, 'peek')], 260, const Cubic(.3, 1.6, .5, 1));
      _sAct('shake', .6);
    },
    'spy': (e, t) async {
      _stMood = 'stern';
      _stLook(-6, 2);
      await _say('أراقب... أراقب...', 1500);
      _stLook(6, 2);
      await _wait(1000);
      _stLook(0, 5);
      await _say('شفتك تتصفح! يلا للكتاب.', 2600);
    },
    'wave': (e, t) async {
      await _go([_pose(e, t, 'out')], 500);
      _stMood = 'happy';
      _sAct('flap', .9);
      await _say('هلا بيك! شلونك؟', 2200);
    },
    'yawn': (e, t) async {
      _stMood = 'sleepy';
      await _say('آآآآه... نعسان. هسه أنام شوية.', 2600);
      _stMood = 'stern';
      await _say('لا لا، ما أنام! الدراسة أولاً.', 2000);
    },
    'sneeze': (e, t) async {
      _stMood = 'shock';
      await _say('أأأأ... أأأتشووو!', 1500);
      _sAct('shake', .7);
      await _wait(700);
      _stMood = 'happy';
      await _say('غبار الكتب اللي ما تفتحها!', 2400);
    },
    'sleep': (e, t) async {
      _stMood = 'sleepy';
      await _say('زززز... خمس دقايق بس...', 2800);
      _stLook(0, 6);
      await _wait(1200);
      _stMood = 'shock';
      _sAct('hop', .6);
      await _say('مو نايم! كنت أفكر.', 1800);
    },
    'dance': (e, t) async {
      await _go([_pose(e, t, 'out')], 450);
      _stMood = 'happy';
      for (var i = 0; i < 4; i++) {
        await _go([_st.copy(r: _st.r + 12)], 160);
        await _go([_st.copy(r: _st.r - 24)], 160);
        await _go([_st.copy(r: _st.r + 12)], 160);
        _sAct('hop', .4);
      }
      await _say('ما أعرف أدبك، بس أحاول!', 2200);
    },
    'whistle': (e, t) async {
      _stMood = 'happy';
      _stLook(4, -3);
      await _say('♪ ♫ ♪ ما ... ما ... ♫', 2000);
      _stLook(-4, -3);
      await _say('ما أصفر، أسمع هواي!', 2000);
    },
    'munch': (e, t) async {
      _stTalk = true;
      await _say('طق طق... أكل الملزمة', 1800);
      _stMood = 'cry';
      await _say('ما حلوة! حطيت عليها ملح.', 2200);
    },
    'joke': (e, t) async {
      await _say(_line('joke'), 5200);
      _stMood = 'laugh';
      _sAct('hop', .7);
      await _wait(900);
    },
    'scare': (e, t) async {
      _hush();
      await _go([_pose(e, t, 'hid')], 300);
      await _wait(900);
      _stMood = 'shock';
      await _go(
        [_pose(e, t, 'out').copy(s: 1.35)],
        220,
        const Cubic(.2, 2, .4, 1),
      );
      await _say('بووو! خفت؟', 1800);
      await _go([_st.copy(s: 1)], 300);
    },
    'knock': (e, t) async {
      for (var i = 0; i < 3; i++) {
        await _go([_st.copy(r: _st.r - 6)], 90);
        await _go([_st.copy(r: _st.r + 6)], 90);
        await _wait(200);
      }
      await _say('طق طق طق... محد بالبيت؟ آخ، هذا بيتي!', 2800);
    },
    'stare': (e, t) async {
      _stMood = 'shock';
      _stLook(0, 0);
      await _say('شنو كاعد تسوي هسه؟ ليش ما تدرس!', 3200);
    },
    'count': (e, t) async {
      _stLook(-5, -5);
      await _say('واحد... اثنين... ثلاثة...', 1800);
      _stLook(5, -5);
      await _say('... أحسب كم دقيقة ما درست!', 2200);
    },
    'cool': (e, t) async {
      _stMood = 'cool';
      await _say('أني سوبر أبو الهمّة، سري للغاية.', 2800);
    },
    'love': (e, t) async {
      _stMood = 'love';
      await _say('أحبك، بس لازم تدرس!', 2400);
    },
    'angry': (e, t) async {
      _stMood = 'angry';
      _sAct('shake', .9);
      await _say('وين الدراسة يا بطل؟!', 2600);
    },
    'cry': (e, t) async {
      _stMood = 'cry';
      await _say('ما تحبني... ما تدرس ولا تسولف وياي.', 3000);
      _stMood = 'happy';
      await _say('لا لا أمزح، أني سعيد!', 1800);
    },
    'wink': (e, t) async {
      _stMood = 'wink';
      await _say('ولا كلمة لأحد: أنت أشطر طالب.', 2800);
    },
    'point': (e, t) async {
      await _go([_pose(e, t, 'out')], 500);
      _stMood = 'stern';
      _stLook(0, 6);
      await _say('المؤقت هناك تحت، شغّله!', 2600);
    },
    'ball': (e, t) async {
      await _go([_pose(e, t, 'out')], 450);
      _stMood = 'happy';
      for (var i = 0; i < 4; i++) {
        await _go([_st.copy(y: _st.y - 40)], 200, Curves.easeOut);
        await _go([_st.copy(y: _st.y + 40)], 200, Curves.easeIn);
      }
      await _say('تلعب وياي؟ بعد الدراسة!', 2200);
    },
    'peekaboo': (e, t) async {
      for (var i = 0; i < 3; i++) {
        await _go([_pose(e, t, 'hid')], 230);
        await _wait(350);
        await _go([_pose(e, t, 'peek')], 230);
        await _wait(300);
      }
      await _say('كوكو! ${_line('back')}', 1900);
    },
    'chat': (e, t) async {
      for (var i = 0; i < 3; i++) {
        await _say(_line('chat'), 2400);
      }
    },
    'silly': (e, t) async {
      await _say(_line('silly'), 3200);
      _stMood = 'laugh';
      await _wait(500);
    },
    'sneak': (e, t) async {
      await _say('أتسلل... أتسلل...', 1400);
      final to = _pose(e, t > .5 ? 0 : 1, 'peek');
      for (var i = 1; i <= 4; i++) {
        await _go([_P.mix(_pose(e, t, 'peek'), to, i / 4)], 400);
        await _wait(200);
      }
      _stLook(5, 0);
      await _say(_line('hide'), 2000);
    },
    'slideAlong': (e, t) async {
      await _go([_pose(e, t, 'out')], 450);
      await _go([_pose(e, t > .5 ? 0 : 1, 'out')], 900);
      _stMood = 'happy';
      await _say('وووو! أنزلق!', 1800);
    },
  };

  late final Map<String, Future<void> Function(String e, double t)> _skit = {
    'seek3': (e, t) async {
      await _say(_line('hide'), 1500);
      _hush();
      await _go([_pose(e, t, 'hid')], 300);
      await _wait(1200);
      final e2 = e == 'L' ? 'R' : 'L';
      _put(_pose(e2, .35, 'hid'));
      await _go([_pose(e2, .35, 'peek')], 450);
      _stLook(-5, 0);
      await _say('شفتك! ما تكدر تهرب مني!', 2200);
      _hush();
      await _go([_pose(e2, .35, 'hid')], 260);
      await _wait(900);
      _put(_pose('B', .5, 'hid'));
      await _go([_pose('B', .5, 'out')], 280, const Cubic(.2, 2, .4, 1));
      _stMood = 'laugh';
      await _say('بووو! هههه.', 1800);
    },
    'spy2': (e, t) async {
      _stMood = 'stern';
      await _say('عميل أبو الهمّة لقى الهدف... الهدف يتصفح!', 3000);
      _stLook(6, 0);
      await _wait(600);
      await _go([_pose(e, t, 'hid')], 250);
      await _wait(1000);
      await _go([_pose(e, t, 'peek')], 300);
      _stMood = 'angry';
      await _say('الهدف ما درس اليوم. أمر: يلا ادرس!', 3000);
    },
    'sneezeJoke': (e, t) async {
      _stMood = 'shock';
      await _say('أأأأتشووو!', 1300);
      _sAct('shake', .7);
      await _wait(500);
      _stMood = 'laugh';
      await _say(_line('joke'), 5200);
    },
    'fakeExit': (e, t) async {
      await _say('خلاص خلاص، أني رايح...', 1600);
      await _go([_pose(e, t, 'hid')], 400);
      await _wait(1200);
      await _go([_pose(e, t, 'peek')], 250);
      _stMood = 'happy';
      await _say('كنت أمزح! ما أروح.', 2000);
      await _go([_pose(e, t, 'hid')], 300);
      await _wait(800);
      await _go([_pose(e, t, 'peek')], 250);
      await _say('هسه فعلاً أروح.', 1600);
    },
    'gift': (e, t) async {
      await _go([_pose(e, t, 'out')], 500);
      _stMood = 'happy';
      _sAct('flap', .8);
      await _say('جبتلك نصيحة: ادرس 25 دقيقة وارتاح 5، ولا تسألني ليش.', 4200);
      _stMood = 'wink';
      await _say('هذي بدون مقابل!', 1800);
    },
    'marathon': (e, t) async {
      await _go([_pose(e, t, 'out')], 450);
      for (var i = 0; i < 6; i++) {
        await _go([_pose(e, i.isOdd ? .1 : .9, 'out')], 420);
      }
      _stMood = 'dizzy';
      await _say('ركضت ركضت... تعبت! أنت تدرس وأني أركض؟', 3200);
    },
  };

  /// How many different stunts he has (website mcStuntCount).
  int get stuntCount =>
      _enter.length * _beh.length * _exit.length * 12 + _skit.length * 8;

  @override
  Future<bool> stunt(bool force) async {
    if (_stOn || _vs == Size.zero) return false;
    _stOn = true;
    _forced = force;
    final id = ++_runId;
    _stMood = 'stern';
    _stText = null;
    _stWatch = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final m = Mascot.instance;
      if (m.cur != null || !m.visible || (!_forced && m.busy())) abortStunt();
    });
    try {
      final e = mcPick(const ['L', 'R', 'T', 'B']);
      final t = mcPick(const [.15, .5, .85]);
      final hid = _pose(e, t, 'hid'), pk = _pose(e, t, 'peek');
      _put(hid);
      if (_rnd.nextDouble() < .3) {
        await _enter['slide']!(hid, pk);
        await _skit[mcPick(_skit.keys.toList())]!(e, t);
      } else {
        await _enter[mcPick(_enter.keys.toList())]!(hid, pk);
        await _wait(250);
        await _beh[mcPick(_beh.keys.toList())]!(e, t);
        _hush();
        await _wait(200);
        await _exit[mcPick(_exit.keys.toList())]!(_pose(e, t, 'hid'));
      }
      _hush();
      await _wait(300);
    } on _Abort {
      return true;
    }
    if (id == _runId) {
      Mascot.instance.stuntDone();
      _finish();
    }
    return true;
  }

  void _finish() {
    _stWatch?.cancel();
    _goes.clear();
    _stOn = false;
    _forced = false;
    _stText = null;
    _stTalk = false;
    _stFly = false;
    _run();
  }

  @override
  void abortStunt() {
    if (!_stOn) return;
    _runId++;
    for (final g in _goes) {
      if (!g.done.isCompleted) g.done.complete();
    }
    _finish();
  }

  Future<void> _caught() async {
    if (!_stOn) return;
    final id = ++_runId;
    for (final g in _goes.toList()) {
      if (!g.done.isCompleted) g.done.complete();
    }
    _goes.clear();
    final n = Mascot.instance.caught();
    _hush();
    _stMood = 'shock';
    _sAct('shake', .7);
    try {
      await _say(
        n > 2
            ? 'مسكتني $n مرات اليوم! أنت شاطر، بس ادرس هسه!'
            : _line('caught'),
        2600,
      );
      _stMood = 'laugh';
      await _wait(500);
      final e = _st.x < _vs.width / 2 ? 'L' : 'R';
      await _exit['dash']!(_pose(e, .5, 'hid'));
    } on _Abort {
      return;
    }
    if (id == _runId) _finish();
  }

  Future<void> _jokeTime() async {
    if (!_stOn) return;
    final id = ++_runId;
    for (final g in _goes.toList()) {
      if (!g.done.isCompleted) g.done.complete();
    }
    _goes.clear();
    _hush();
    _stMood = 'laugh';
    try {
      await _say(_line('joke'), 5600);
      _stMood = 'happy';
      await _wait(600);
      _hush();
      await _exit[mcPick(_exit.keys.toList())]!(
        _pose(_st.x < _vs.width / 2 ? 'L' : 'R', .5, 'hid'),
      );
    } on _Abort {
      return;
    }
    if (id == _runId) _finish();
  }

  Widget _stView(double t) {
    final p = _st, w = _ow2, h = _oh2;
    var dx = 0.0, dy = 0.0;
    if (_stAct.isNotEmpty) {
      final k = (t - _stActAt) / _stActDur;
      if (k >= 1) {
        _stAct = '';
      } else if (_stAct == 'hop') {
        dy -= 14 * math.sin(k * math.pi);
      } else if (_stAct == 'shake') {
        dx += 5 * math.sin(k * math.pi * 14);
      }
    }
    final owl = Positioned(
      left: p.x + dx,
      top: p.y + dy,
      width: w,
      height: h,
      child: Opacity(
        opacity: p.o.clamp(0.0, 1.0),
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..rotateZ(p.r * math.pi / 180)
            ..scaleByDouble((p.f ? -1 : 1) * p.s, p.s, 1, 1),
          child: GestureDetector(
            key: _stKey,
            onTapDown: (_) => _caught(),
            child: Owl(
              mood: _stMood,
              width: w,
              dx: lx,
              dy: ly,
              jaw: _stTalk ? math.sin(t * math.pi * 2 / .44).abs() : 0,
              blink: _blink(t),
              wing: _stFly
                  ? 30 * math.sin(t * math.pi * 2 / .32).abs()
                  : (_stAct == 'flap'
                        ? 25 *
                              math.sin((t - _stActAt) * math.pi * 2 / .44).abs()
                        : 0),
            ),
          ),
        ),
      ),
    );
    final text = _stText;
    if (text == null) return owl;
    final cx = (p.x + w / 2).clamp(20.0, _vs.width - 20);
    final below = p.y < 130;
    const bw = 230.0;
    return Stack(
      children: [
        owl,
        Positioned(
          left: (cx - bw / 2).clamp(8.0, math.max(8.0, _vs.width - bw - 8)),
          width: bw,
          top: below ? math.max(p.y + h, 40) + 10 : null,
          bottom: below ? null : _vs.height - p.y + 10,
          child: GestureDetector(
            onTap: _jokeTime,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFDF6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF7A4D27), width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 12,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Text(
                text,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.6,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2A1A0E),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ====================== the layer ======================

  void _pointer(Offset g) {
    final ctx = (talk != null ? _owlKey : _stKey).currentContext;
    final box = ctx?.findRenderObject();
    if (box is! RenderBox || !box.attached) return;
    final c = box.localToGlobal(
      Offset(box.size.width / 2, box.size.height * .4),
    );
    final d = math.max(60.0, (g - c).distance);
    glanceAt = _sec();
    _look((g.dx - c.dx) / d * 7, (g.dy - c.dy) / d * 6);
  }

  @override
  Widget build(BuildContext context) {
    final t = _sec();
    final pad = MediaQuery.paddingOf(context);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerMove: (e) =>
          (talk != null || _stOn) ? _pointer(e.position) : null,
      onPointerHover: (e) =>
          (talk != null || _stOn) ? _pointer(e.position) : null,
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) {
                _vs = box.biggest;
                return Material(
                  type: MaterialType.transparency,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (_stOn) _stView(t),
                      if (talk != null) _talkView(box, pad),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One move of the stunt owl through key poses (evenly spaced, the curve
/// over the whole move, like the website's Web Animations).
class _Go {
  final List<_P> to;
  final double start, dur;
  final Curve curve;
  final done = Completer<void>();
  _Go(this.to, this.start, this.dur, this.curve);
  double get end => start + dur;
  _P at(double t) {
    final e = curve.transform(
      ((t - start) / math.max(.001, dur)).clamp(0.0, 1.0),
    );
    final seg = e * (to.length - 1);
    final i = seg.floor().clamp(0, to.length - 2);
    return _P.lerp(to[i], to[i + 1], seg - i);
  }
}
