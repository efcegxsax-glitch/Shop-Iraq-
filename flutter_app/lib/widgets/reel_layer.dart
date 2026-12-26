import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../data/reel_src/reel_src.dart';
import '../data/reels.dart';

/// Puts the panel's reel over the whole app when [ReelHub] says one is due.
class ReelLayer extends StatelessWidget {
  const ReelLayer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ReelHub.instance,
    builder: (context, _) {
      final s = ReelHub.instance.showing;
      return Stack(
        children: [
          child,
          if (s != null)
            Positioned.fill(
              child: ReelView(
                key: ValueKey(s.$1.id),
                reel: s.$1,
                src: s.$2,
                poster: s.$3,
                onClose: (done) => ReelHub.instance.closed(done: done),
                onButton: () {
                  ReelHub.instance.closed(done: false);
                  ReelHub.instance.open(s.$1.go);
                },
              ),
            ),
        ],
      );
    },
  );
}

/// One reel on the full screen: the video in the middle, its blurred still
/// filling the edges, a line that shows how far it played, sound and skip.
class ReelView extends StatefulWidget {
  const ReelView({
    super.key,
    required this.reel,
    required this.src,
    this.poster,
    required this.onClose,
    this.onButton,
    this.controller,
  });
  final Reel reel;
  final String src;
  final String? poster;
  final void Function(bool done) onClose;
  final VoidCallback? onButton;

  /// For tests: a ready-made player.
  final VideoPlayerController? controller;

  @override
  State<ReelView> createState() => _ReelViewState();
}

class _ReelViewState extends State<ReelView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final VideoPlayerController _c =
      widget.controller ?? reelController(widget.src);
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();
  bool _ready = false, _leaving = false, _muted = false;
  int _shown = 0;
  Timer? _tick, _guard;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muted = !widget.reel.sound;
    _c.addListener(_watch);
    _start();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _ready) setState(() => _shown++);
    });
    // a video that never starts does not hold the student
    _guard = Timer(const Duration(seconds: 10), () {
      if (!_ready) _close(false);
    });
  }

  Future<void> _start() async {
    try {
      if (!_c.value.isInitialized) await _c.initialize();
      await _c.setVolume(_muted ? 0 : 1);
      await _c.play();
      if (!mounted) return;
      setState(() => _ready = true);
    } catch (_) {
      _close(false);
    }
  }

  void _watch() {
    final v = _c.value;
    if (v.hasError) {
      _close(false);
      return;
    }
    // the browser may refuse sound before a tap: show the sound as off
    if (v.isInitialized && v.volume == 0 && !_muted && mounted) {
      setState(() => _muted = true);
    }
    if (_ready && v.isInitialized && (v.isCompleted || _atEnd(v))) {
      _close(true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!_ready) return;
    if (s == AppLifecycleState.resumed) {
      _c.play();
    } else if (s == AppLifecycleState.paused ||
        s == AppLifecycleState.inactive) {
      _c.pause();
    }
  }

  Future<void> _close(bool done) async {
    if (_leaving) return;
    _leaving = true;
    _c.pause();
    if (mounted) await _in.reverse();
    widget.onClose(done);
  }

  /// The video's length: its own, or the panel's when the file has none.
  Duration _length(VideoPlayerValue v) => v.duration > Duration.zero
      ? v.duration
      : Duration(seconds: widget.reel.secs);

  bool _atEnd(VideoPlayerValue v) {
    final d = _length(v);
    return d > Duration.zero &&
        !v.isPlaying &&
        v.position >= d - const Duration(milliseconds: 300);
  }

  int get _skipIn =>
      widget.reel.skip < 0 ? -1 : (widget.reel.skip - _shown).clamp(0, 99);

  void _sound() {
    HapticFeedback.selectionClick();
    setState(() => _muted = !_muted);
    _c.setVolume(_muted ? 0 : 1);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _guard?.cancel();
    _c.removeListener(_watch);
    if (widget.controller == null) _c.dispose();
    _in.dispose();
    super.dispose();
  }

  Widget _still() {
    final p = widget.poster;
    if (p == null) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF10261A), Color(0xFF050B08)],
          ),
        ),
      );
    }
    final img = reelImage(p);
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
      child: ColorFiltered(
        colorFilter: const ColorFilter.mode(
          Color(0x66000000),
          BlendMode.darken,
        ),
        child: Transform.scale(scale: 1.2, child: img),
      ),
    );
  }

  Widget _video(Size size) {
    final v = _c.value;
    final ar = v.isInitialized && v.aspectRatio > 0
        ? v.aspectRatio
        : widget.reel.w / widget.reel.h;
    final player = AspectRatio(aspectRatio: ar, child: VideoPlayer(_c));
    // a tall video fills the screen like a reel; a wide one sits in the
    // middle and its top and bottom melt into the blurred still
    if (ar < 0.75) {
      return SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(width: ar * 1000, height: 1000, child: player),
        ),
      );
    }
    return Center(
      child: ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x00000000),
            Color(0xFF000000),
            Color(0xFF000000),
            Color(0x00000000),
          ],
          stops: [0, .1, .9, 1],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: player,
      ),
    );
  }

  String _clock(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final r = widget.reel;
    final pad = MediaQuery.paddingOf(context);
    final skip = _skipIn;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did && skip == 0) _close(false);
      },
      child: FadeTransition(
        opacity: _in,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .06),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: _in, curve: Curves.easeOut)),
          child: Material(
            color: Colors.black,
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                fit: StackFit.expand,
                children: [
                  _still(),
                  if (_ready)
                    _video(box.biggest)
                  else
                    const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  // shade at the top and bottom, for the words on it
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x99000000),
                            Color(0x00000000),
                            Color(0x00000000),
                            Color(0xBB000000),
                          ],
                          stops: [0, .18, .7, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: pad.top + 10,
                    left: 14,
                    right: 14,
                    child: Column(
                      children: [
                        ValueListenableBuilder(
                          valueListenable: _c,
                          builder: (context, v, _) {
                            final d = _length(v).inMilliseconds;
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: d > 0
                                    ? (v.position.inMilliseconds / d).clamp(
                                        0,
                                        1,
                                      )
                                    : 0,
                                minHeight: 3,
                                color: Colors.white,
                                backgroundColor: Colors.white30,
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                                image: const DecorationImage(
                                  image: AssetImage('assets/images/logo.png'),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'أكاديمي',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  'إعلان من الإدارة',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            _Pill(
                              key: const Key('reel_sound'),
                              onTap: _sound,
                              child: Icon(
                                _muted
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            if (skip >= 0) ...[
                              const SizedBox(width: 8),
                              _Pill(
                                key: const Key('reel_skip'),
                                onTap: skip == 0 ? () => _close(false) : null,
                                child: skip == 0
                                    ? const Icon(
                                        Icons.close_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      )
                                    : Text(
                                        'تخطي بعد $skip',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13.5,
                                        ),
                                      ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_muted && r.sound)
                    Positioned(
                      top: pad.top + 74,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _Pill(
                          onTap: _sound,
                          child: const Text(
                            '🔊 دوس حتى تسمع الصوت',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: pad.bottom + 22,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: ValueListenableBuilder(
                            valueListenable: _c,
                            builder: (context, v, _) => Text(
                              _length(v) > Duration.zero
                                  ? '${_clock(v.position)} / ${_clock(_length(v))}'
                                  : '',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                        if (r.text.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            r.text,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (r.button.isNotEmpty && r.go.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              key: const Key('reel_button'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF2FB36B),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: widget.onButton,
                              child: Text(
                                r.button,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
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
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 36,
      constraints: const BoxConstraints(minWidth: 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0x66000000),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white38),
      ),
      child: child,
    ),
  );
}
