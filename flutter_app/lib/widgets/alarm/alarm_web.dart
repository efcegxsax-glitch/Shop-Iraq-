import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'alarm_wav.dart';

web.AudioContext? _ctx;
Timer? _loop;
bool _on = false;

/// Starts the alarm in the browser: loud beeps every round and the phone's
/// vibration where the browser has it.
Future<void> alarmStart() async {
  if (_on) return;
  _on = true;
  _round();
  _loop = Timer.periodic(
    const Duration(milliseconds: alarmRoundMs),
    (_) => _round(),
  );
}

void _round() {
  if (!_on) return;
  try {
    final c = _ctx ??= web.AudioContext();
    if (c.state == 'suspended') c.resume();
    final t = c.currentTime;
    const beeps = [
      (0.00, 1046.5),
      (0.16, 1318.5),
      (0.32, 1568.0),
      (0.70, 1046.5),
      (0.86, 1318.5),
      (1.02, 1568.0),
    ];
    for (final (at, f) in beeps) {
      final o = c.createOscillator(), g = c.createGain();
      o.type = 'square';
      o.frequency.value = f;
      g.gain.setValueAtTime(0, t + at);
      g.gain.linearRampToValueAtTime(.5, t + at + .01);
      g.gain.setValueAtTime(.5, t + at + .12);
      g.gain.linearRampToValueAtTime(0, t + at + .13);
      o.connect(g);
      g.connect(c.destination);
      o.start(t + at);
      o.stop(t + at + .15);
    }
  } catch (_) {}
  try {
    web.window.navigator.vibrate(
      [650, 180, 650].map((x) => x.toJS).toList().toJS,
    );
  } catch (_) {}
}

/// Stops the alarm (nothing when it is not on).
Future<void> alarmStop() async {
  if (!_on) return;
  _on = false;
  _loop?.cancel();
  _loop = null;
  try {
    web.window.navigator.vibrate(0.toJS);
  } catch (_) {}
}
