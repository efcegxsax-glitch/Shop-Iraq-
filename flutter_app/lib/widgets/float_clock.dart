import 'ak_icon.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The floating window (Android picture-in-picture): while a timer runs,
/// leaving the app (home, YouTube, WhatsApp) keeps its clock in a small
/// window over the other apps. The phone part is in MainActivity.kt.
class FloatClock {
  static const _ch = MethodChannel('akadmy/float');

  /// True while the app is the small window.
  static final floating = ValueNotifier<bool>(false);

  /// Tests: pretend the phone can float.
  static bool? debugCan;
  static final debugCalls = <String>[];

  static bool _ready = false;
  static bool get _phone =>
      debugCan ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static void _setup() {
    if (_ready || debugCan != null) return;
    _ready = true;
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'floating') floating.value = c.arguments == true;
    });
  }

  /// Whether this phone has the floating window.
  static Future<bool> can() async {
    if (!_phone) return false;
    if (debugCan != null) return debugCan!;
    try {
      return await _ch.invokeMethod<bool>('can') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// On: leaving the app now floats the clock. Off: leaving is leaving.
  static Future<void> arm(bool on) async {
    if (!_phone) return;
    _setup();
    if (debugCan != null) {
      debugCalls.add('arm:$on');
      return;
    }
    try {
      await _ch.invokeMethod('arm', on);
    } catch (_) {}
  }

  /// Float now (the button on a timer).
  static Future<bool> enter() async {
    if (!_phone) return false;
    _setup();
    if (debugCan != null) {
      debugCalls.add('enter');
      return true;
    }
    try {
      return await _ch.invokeMethod<bool>('enter') ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// What the small window shows for one timer.
class FloatFace {
  final AkArt icon;
  final String title, clock;
  final String? sub;
  final bool running;
  final Color color;
  const FloatFace({
    required this.icon,
    required this.title,
    required this.clock,
    this.sub,
    this.running = true,
    this.color = const Color(0xFFE8A64A),
  });
}

/// A timer page: armed while its timer runs; as the small window it shows
/// just the clock.
class FloatShell extends StatefulWidget {
  final bool armed;
  final FloatFace Function() face;
  final Widget child;
  const FloatShell({
    super.key,
    required this.armed,
    required this.face,
    required this.child,
  });

  @override
  State<FloatShell> createState() => _FloatShellState();
}

class _FloatShellState extends State<FloatShell> {
  bool _armed = false;

  @override
  void initState() {
    super.initState();
    _set(widget.armed);
  }

  @override
  void didUpdateWidget(FloatShell old) {
    super.didUpdateWidget(old);
    _set(widget.armed);
  }

  void _set(bool on) {
    if (on == _armed) return;
    _armed = on;
    FloatClock.arm(on);
  }

  @override
  void dispose() {
    if (_armed) FloatClock.arm(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: FloatClock.floating,
    builder: (c, f, _) =>
        f && _armed ? FloatView(face: widget.face()) : widget.child,
  );
}

/// The small window itself.
class FloatView extends StatelessWidget {
  final FloatFace face;
  const FloatView({super.key, required this.face});

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Material(
      color: const Color(0xFF17120E),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(face.color, const Color(0xFF17120E), .55)!,
              const Color(0xFF17120E),
            ],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(face.icon.asset, width: 18, height: 18),
                    const SizedBox(width: 5),
                    Text(
                      face.title,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Flexible(
              flex: 3,
              child: FittedBox(
                child: Text(
                  face.clock,
                  key: const Key('float-clock'),
                  style: TextStyle(
                    color: face.running ? Colors.white : Colors.white54,
                    fontWeight: FontWeight.w800,
                    fontSize: 48,
                    height: 1.1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (face.sub != null)
              Flexible(
                child: FittedBox(
                  child: Text(
                    face.sub!,
                    style: TextStyle(
                      color: face.color,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
