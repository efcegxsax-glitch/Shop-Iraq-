import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, lerpDouble;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/calls.dart';
import 'common.dart';
import 'marks.dart' show BanPic;

part 'call_art.dart';
part 'call_controls.dart';

const _mint = Color(0xFF76FFDB);
const _gold = Color(0xFFFFD780);
const _ice = Color(0xFFF6FFFE);
const _dim = Color(0xFFB5CAD1);
const _ink = Color(0xFF0B2630);
const _coral = Color(0xFFFB5352);
const _pillHeight = 74.0;
const _callBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarIconBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
);
const _sky = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF071823),
      Color(0xFF092B30),
      Color(0xFF091E29),
      Color(0xFF08151F),
      Color(0xFF050F1B),
    ],
  ),
);

/// Keep the navigator mounted, including its current chat, focus and scroll.
class CallLayer extends StatefulWidget {
  const CallLayer({super.key, required this.child});
  final Widget child;
  @override
  State<CallLayer> createState() => _CallLayerState();
}

class _CallLayerState extends State<CallLayer> {
  final calls = Calls.instance;
  late final StreamSubscription<String> _toasts;

  @override
  void initState() {
    super.initState();
    _toasts = calls.toasts.stream.listen(
      (text) => appMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(text)),
      ),
    );
  }

  @override
  void dispose() {
    _toasts.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: calls,
    child: widget.child,
    builder: (context, child) {
      final c = calls.cur;
      final small = c != null && c.min && c.st != 'in';
      final mq = MediaQuery.of(context);
      const reserve = _pillHeight + 14;
      // The floating controls must leave the back arrow and chat title usable.
      final under = small
          ? mq.copyWith(
              padding: mq.padding.copyWith(top: mq.padding.top + reserve),
              viewPadding: mq.viewPadding.copyWith(
                top: mq.viewPadding.top + reserve,
              ),
            )
          : mq;
      final covered = c != null && !small;
      return Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: covered,
            child: ExcludeFocus(
              excluding: covered,
              child: MediaQuery(data: under, child: child!),
            ),
          ),
          if (c != null)
            _LiveCall(key: ObjectKey(c), call: c, small: small)
          else if (calls.bye != null)
            _Goodbye(calls),
        ],
      );
    },
  );
}

class _LiveCall extends StatefulWidget {
  const _LiveCall({super.key, required this.call, required this.small});
  final Call call;
  final bool small;
  @override
  State<_LiveCall> createState() => _LiveCallState();
}

class _LiveCallState extends State<_LiveCall> with TickerProviderStateMixin {
  // Only the artwork repaints on each tick. No idle animator behind the app.
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final _voice = AnimationController(vsync: this);
  late final _fold = AnimationController(
    vsync: this,
    value: widget.small ? 1 : 0,
    duration: const Duration(milliseconds: 660),
  );
  late final _join = AnimationController(
    vsync: this,
    value: _talking ? 1 : 0,
    duration: const Duration(milliseconds: 510),
  );
  late final _win = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration: const Duration(milliseconds: 2600),
  );
  late int _points;
  double _target = 0;
  bool _calm = false;
  bool _quality = false;
  Call get c => widget.call;
  bool get _talking => c.st == 'on' || c.st == 'reconnect';
  bool get _ringing => c.st == 'in' || c.st == 'out';

  @override
  void initState() {
    super.initState();
    _points = c.pts;
    _join.value = _talking ? 1 : 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.disableAnimationsOf(context);
    if (_calm) {
      _wave.stop();
      _fold.value = widget.small ? 1 : 0;
      _voice.value = 0;
      _join.value = _talking ? 1 : 0;
    } else if (!_wave.isAnimating) {
      _wave.repeat();
    }
    _syncVoice();
  }

  void _syncVoice() {
    final v = _calm || c.otherMuted || c.st != 'on' ? 0.0 : c.level;
    if (_target == v) return;
    _target = v;
    if (_calm) return;
    _voice.animateTo(
      v,
      duration: Duration(milliseconds: v > _voice.value ? 160 : 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(_LiveCall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.small != oldWidget.small) {
      _quality = false;
      if (_calm) {
        _fold.value = widget.small ? 1 : 0;
      } else if (widget.small) {
        _fold.forward();
      } else {
        _fold.reverse();
      }
    }
    _syncVoice();
    if (!_talking || _calm) {
      _join.value = _talking ? 1 : 0;
    } else if (_join.isDismissed) {
      _join.forward();
    }
    // Call is mutable. React to a confirmed credit, never the timer rollover.
    if (c.pts > _points && !widget.small) _win.forward(from: 0);
    _points = c.pts;
  }

  @override
  void dispose() {
    _voice.dispose();
    _wave.dispose();
    _fold.dispose();
    _join.dispose();
    _win.dispose();
    super.dispose();
  }

  void _closeSheet() {
    if (c.showCode) Calls.instance.toggleCode();
    if (_quality) setState(() => _quality = false);
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final details = !widget.small && (_quality || c.showCode);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: 'Tajawal',
          color: _ice,
          fontWeight: FontWeight.w700,
        ),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final size = bounds.biggest;
            final full = Offset.zero & size;
            final safe = insets.deflateRect(full);
            final w = math.min(
              440.0,
              safe.width - (safe.width < 360 ? 16 : 36),
            );
            final pill = Rect.fromLTWH(
              safe.center.dx - w / 2,
              safe.top + 6,
              w,
              _pillHeight,
            );
            return AnimatedBuilder(
              animation: Listenable.merge([_fold, _join]),
              builder: (context, _) {
                final t = Curves.easeInOutCubic.transform(_fold.value);
                final box = Rect.lerp(full, pill, t)!;
                final radius = BorderRadius.circular(37 * t);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (t > 0)
                      Positioned.fromRect(
                        rect: box,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: radius,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: .22 * t),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned.fromRect(
                      rect: box,
                      child: AnnotatedRegion<SystemUiOverlayStyle>(
                        value: _callBars,
                        child: ClipRRect(
                          borderRadius: radius,
                          child: Material(
                            type: MaterialType.transparency,
                            child: DecoratedBox(
                              decoration: _sky,
                              child: IgnorePointer(
                                ignoring: _fold.isAnimating,
                                child: _content(
                                  safe.shift(-box.topLeft),
                                  pill.shift(-box.topLeft),
                                  box.size,
                                  t,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (details)
                      _Details(
                        call: c,
                        quality: _quality,
                        onClose: _closeSheet,
                        calm: _calm,
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  // The same portrait, clock and name travel into the pill. All full-screen
  // coordinates stay relative to the safe rectangle while its clip shrinks.
  Widget _content(Rect safe, Rect pill, Size box, double t) {
    final k = Calls.instance;
    double mix(double a, double b) => lerpDouble(a, b, t)!;
    final short = safe.height < 466 && safe.width > safe.height;
    final span = math.min(510.0, short ? safe.width * .47 : safe.width);
    final h = safe.height;
    final scale = math
        .min(span / 440, h / (short ? 540 : 862))
        .clamp(.64, 1.16);
    final cx = safe.center.dx;
    final heroX = short ? safe.right - safe.width * .24 : cx;
    final dockX = short ? safe.left + safe.width * .25 : cx;
    final dockH = 118 * scale;
    final dockY = safe.bottom - dockH - (short ? 8 : math.min(55.0, h * .06));
    final cardH = 107 * scale;
    final cardY = dockY - (short ? 42 * scale : 64 * scale) - cardH;
    final cardW = span - (span * .136).clamp(20.0, 60.0);
    final headingY = safe.top + (h >= 600 ? 9 : 1);
    final connected = Curves.easeInOutCubic.transform(_join.value);
    final titleY = short
        ? safe.bottom - 75 * scale
        : lerpDouble(dockY - 139 * scale, cardY - 104 * scale, connected)!;
    final top = headingY + 48;
    final heroY = top + (titleY - top) * .53;
    final d = math.min(176 * scale, math.max(54.0, (titleY - top) * .52));
    // Interpolate to the fixed destination, never the moving clip's center.
    // Separate the name and portrait along opposite sides of a shallow arc.
    final miniTextLeft = pill.left + (pill.width >= 338 ? 154 : 105);
    final miniTextW = math.max(1.0, pill.right - 81 - miniTextLeft);
    final pic = mix(d, 44);
    final x = mix(heroX, pill.right - 45);
    final y = mix(heroY, pill.center.dy);
    final arc = math.sin(t * math.pi);
    final drop = short ? 0.0 : math.min(42.0, h * .08) * arc;
    final titleX =
        mix(heroX, miniTextLeft + miniTextW / 2) -
        (short ? span * .28 : math.min(42.0, span * .10)) * arc;
    final sideBySide = (short ? (t - .08) / .2 : (t - .44) / .24).clamp(
      0.0,
      1.0,
    );
    final besidePhoto = math.max(1.0, 2 * (x - pic / 2 - titleX - 6));
    final titleW = math.min(
      mix(span - 24, miniTextW),
      math.min(besidePhoto + (1 - sideBySide) * span, 2 * titleX - 6),
    );
    final titleTop = mix(titleY - 26 * scale, pill.top + 11) + drop;
    final fade = (1 - t * 2.2).clamp(0.0, 1.0);
    final result = t == 1;
    final info = c.net;
    final muted = c.otherMuted && c.st == 'on';
    final mutedHere = c.muted;
    final showInfo = (muted || info != null) && _talking;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: y - pic * .96,
          left: x - (result ? 45 : math.max(box.width, pic * 1.95) / 2),
          width: result ? 90 : math.max(box.width, pic * 1.95),
          height: pic * 1.92,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _Orbit(
                _wave,
                _voice,
                diameter: pic,
                ringing: _ringing,
                fold: t,
              ),
            ),
          ),
        ),
        if (fade > 0)
          Positioned.fill(
            child: Opacity(
              opacity: fade,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: headingY,
                    left: cx - math.min(safe.width, 520.0) / 2,
                    width: math.min(safe.width, 520.0),
                    height: 48,
                    child: _Header(
                      call: c,
                      onQuality: () => setState(() => _quality = true),
                    ),
                  ),
                  if (_talking)
                    Positioned(
                      left: dockX - cardW / 2,
                      top: cardY,
                      width: cardW,
                      height: cardH,
                      child: Opacity(
                        opacity: connected,
                        child: Transform.translate(
                          offset: Offset(0, (1 - connected) * 18),
                          child: _Reward(call: c, win: _win, calm: _calm),
                        ),
                      ),
                    ),
                  Positioned(
                    top: dockY - (short ? 37 : 48) * scale,
                    left: dockX - span / 2,
                    width: span,
                    height: 34 * scale,
                    child: AnimatedSwitcher(
                      duration: _calm
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: mutedHere
                          ? const _Notice(
                              Icons.mic_off_outlined,
                              'المايك مكتوم',
                            )
                          : null,
                    ),
                  ),
                  Positioned(
                    top: dockY,
                    left: dockX - span / 2,
                    width: span,
                    height: dockH,
                    child: _Dock(call: c, calm: _calm),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          left: x - pic / 2,
          top: y - pic / 2,
          width: pic,
          height: pic,
          child: RepaintBoundary(
            child: _Portrait(call: c, diameter: pic),
          ),
        ),
        if (showInfo && fade > 0)
          Positioned(
            left: heroX - span / 2 + 6,
            width: span - 12,
            top: top,
            height: 32 * scale,
            child: Opacity(
              opacity: fade,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (muted)
                    const Flexible(
                      child: _Notice(Icons.mic_off_outlined, 'كاتم الصوت'),
                    ),
                  if (muted && info != null) const SizedBox(width: 4),
                  if (info != null)
                    Flexible(
                      flex: 2,
                      child: _Notice(Icons.network_check, info.text),
                    ),
                ],
              ),
            ),
          ),
        Positioned(
          left: titleX - titleW / 2,
          top: titleTop,
          width: titleW,
          height: mix(54 * scale, 25),
          child: Center(
            child: Text(
              c.otherName.trim().isEmpty ? 'طالب' : c.otherName,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _font(mix(36 * scale, 16.5), weight: FontWeight.w800),
            ),
          ),
        ),
        Positioned(
          left: titleX - titleW / 2,
          top: mix(titleY + 31 * scale, pill.top + 39) + drop,
          width: titleW,
          height: mix(36 * scale, 22),
          child: _Status(
            call: c,
            wave: _wave,
            voice: _voice,
            size: mix(23.5 * scale, 14),
          ),
        ),
        if (t > .55)
          Positioned.fill(
            child: Opacity(
              opacity: ((t - .55) / .45).clamp(0.0, 1.0),
              child: _MiniActions(c, expand: k.maximize),
            ),
          ),
      ],
    );
  }
}

TextStyle _font(
  double size, {
  Color color = _ice,
  FontWeight weight = FontWeight.w700,
  bool digits = false,
}) => TextStyle(
  fontFamily: digits ? 'BaghdadClock' : 'Tajawal',
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: 1.15,
  fontFeatures: digits ? const [FontFeature.tabularFigures()] : null,
);

class _Portrait extends StatelessWidget {
  const _Portrait({required this.call, required this.diameter});
  final Call call;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final name = call.otherName.trim();
    final src = call.otherAvatar.trim();
    final uri = src.startsWith('http') ? Uri.tryParse(src) : null;
    final remote =
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        uri.host != 'ui-avatars.com' &&
        !uri.host.endsWith('.ui-avatars.com');
    final letter = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF51BBAA), Color(0xFF18576A), Color(0xFF123143)],
        ),
      ),
      child: Center(
        child: Text(
          name.isEmpty ? '؟' : name.characters.first,
          style: _font(diameter * .47, weight: FontWeight.w800),
        ),
      ),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: BanPic(
          uid: call.otherUid,
          size: diameter,
          child: Stack(
            fit: StackFit.expand,
            children: [
              letter,
              if (remote)
                Image.network(
                  src,
                  key: ValueKey(src),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                )
              else if (src.startsWith('data:image/'))
                NetImage(
                  src,
                  key: ValueKey(src),
                  fallbackWidget: const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.call,
    required this.wave,
    required this.voice,
    required this.size,
  });
  final Call call;
  final Animation<double> wave, voice;
  final double size;

  @override
  Widget build(BuildContext context) {
    final live = call.st == 'on';
    final status = switch (call.st) {
      'out' => 'جاي يرن...',
      'in' => 'مكالمة صوتية واردة',
      'connecting' => 'جاي يتصل...',
      'reconnect' => 'جاي يرجع الاتصال...',
      _ => callClock(call.secs),
    };
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live && !call.otherMuted) ...[
            CustomPaint(
              size: Size(size * 1.05, size),
              painter: _VoiceBars(wave, voice),
            ),
            SizedBox(width: size * .34),
          ],
          Text(
            status,
            textDirection: live ? TextDirection.ltr : TextDirection.rtl,
            style: _font(
              live ? size : size * .86,
              weight: live ? FontWeight.w400 : FontWeight.w700,
              digits: live,
              color: call.st == 'reconnect' ? _gold : const Color(0xFFD3EEE8),
            ),
          ),
        ],
      ),
    );
  }
}

class _Goodbye extends StatelessWidget {
  const _Goodbye(this.calls);
  final Calls calls;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: _callBars,
      child: DecoratedBox(
        decoration: _sky,
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.call_end_rounded, size: 58, color: _coral),
                const SizedBox(height: 16),
                Text(calls.bye!, style: _font(22, weight: FontWeight.w800)),
                if (calls.byeSecs > 0)
                  Text(
                    callClock(calls.byeSecs),
                    textDirection: TextDirection.ltr,
                    style: _font(19, digits: true, color: _dim),
                  ),
                if (calls.byePts > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'ربحت ${calls.byePts} نقطة من المكالمة',
                      style: _font(16, color: _gold),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
