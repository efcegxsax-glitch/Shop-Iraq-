import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// A single cold start, inside the first route. The navigator and the
/// app's authentication, notifications and call handling stay live.
class OpeningSplash extends StatefulWidget {
  const OpeningSplash({super.key, required this.child, this.controller});

  static const film = 'assets/launch/opening.mp4';
  static const first = 'assets/launch/first.webp';
  static const still = 'assets/launch/still.webp';
  static const background = Color(0xFF260004);
  final Widget child;

  @visibleForTesting
  final VideoPlayerController? controller;

  @override
  State<OpeningSplash> createState() => _OpeningSplashState();
}

class _OpeningSplashState extends State<OpeningSplash>
    with WidgetsBindingObserver {
  VideoPlayerController? _player;
  Timer? _limit;
  bool _started = false, _moving = false, _poster = false;
  bool _leaving = false, _gone = false;

  bool get _active => mounted && !_leaving;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // No flashes, autoplay or decoder allocation with Reduce Motion.
      _poster = true;
      _limit = Timer(const Duration(milliseconds: 400), _remove);
      return;
    }
    _limit = Timer(const Duration(milliseconds: 2200), _fallback);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_active && !_poster) unawaited(_start());
    });
  }

  Future<void> _start() async {
    try {
      final player = _player = widget.controller ??
          VideoPlayerController.asset(
            OpeningSplash.film,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
      player.addListener(_watch);
      await player.initialize();
      if (!_active || _poster) return;
      await player.setVolume(0);
      if (!_active || _poster) return;
      // Mount the texture under the matching first frame. Uncover it
      // only once the playhead actually moves, including on the web.
      setState(() {});
      await player.play();
    } catch (_) {
      _fallback();
    }
  }

  void _watch() {
    if (!_active || _poster) return;
    final v = _player!.value;
    if (v.hasError) return _fallback();
    if (!v.isInitialized) return;
    if (v.isCompleted ||
        (v.duration > Duration.zero && v.position >= v.duration)) {
      _finish();
    } else if (!_moving && v.position > Duration.zero) {
      _limit?.cancel();
      _limit = Timer(const Duration(milliseconds: 4700), _finish);
      setState(() => _moving = true);
    }
  }

  void _fallback() {
    if (!_active || _poster) return;
    _limit?.cancel();
    setState(() => _poster = true);
    _limit = Timer(const Duration(milliseconds: 520), _finish);
  }

  void _finish() {
    if (!_active) return;
    _limit?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) return _remove();
    setState(() => _leaving = true);
    // A pushed notification route can mute animation tickers mid-fade.
    _limit = Timer(const Duration(milliseconds: 270), _remove);
  }

  void _remove() {
    if (!mounted || _gone) return;
    setState(() {
      _leaving = true;
      _gone = true;
    });
    _release();
  }

  void _release() {
    _limit?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final player = _player;
    _player = null;
    if (player == null) return;
    player.removeListener(_watch);
    unawaited(player.dispose().catchError((Object _) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _remove();
    }
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    // Keep the child in the same slot through the fade. Start the home
    // promotions, reels and first-run tutorial only when they can be seen.
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_leaving) widget.child else const SizedBox.expand(),
        if (!_gone)
          AnimatedOpacity(
            opacity: _leaving ? 0 : 1,
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOut,
            onEnd: _remove,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light.copyWith(
                systemNavigationBarColor: OpeningSplash.background,
                systemNavigationBarIconBrightness: Brightness.light,
              ),
              child: Semantics(
                button: true,
                label: 'تخطّي افتتاحية أكاديمي',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _finish,
                  child: ColoredBox(
                    color: OpeningSplash.background,
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        // Crop only the empty margins, even in split view.
                        final width = math.min(
                          bounds.maxWidth,
                          bounds.maxHeight * .68,
                        );
                        final height = math.min(bounds.maxHeight, width * 2.6);
                        return Center(
                          child: SizedBox(
                            width: width,
                            height: height,
                            child: ClipRect(
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: 720,
                                  height: 1560,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (!_poster &&
                                          player != null &&
                                          player.value.isInitialized)
                                        VideoPlayer(player),
                                      if (!_moving || _poster)
                                        Image.asset(
                                          _poster
                                              ? OpeningSplash.still
                                              : OpeningSplash.first,
                                          excludeFromSemantics: true,
                                          gaplessPlayback: true,
                                          errorBuilder: (_, _, _) =>
                                              const SizedBox.expand(),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
