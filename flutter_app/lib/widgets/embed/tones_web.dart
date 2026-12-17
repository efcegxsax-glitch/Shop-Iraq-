import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.AudioContext? _ctx;

/// Plays notes (frequency Hz, start s, length s) as soft sine tones
/// (website calls.js tone: no sound files).
void playTones(
  List<(double, double, double)> notes,
  double vol, {
  bool buzz = false,
}) {
  try {
    final c = _ctx ??= web.AudioContext();
    if (c.state == 'suspended') c.resume();
    final t = c.currentTime;
    for (final (f, at, len) in notes) {
      final o = c.createOscillator(), g = c.createGain();
      o.type = 'sine';
      o.frequency.value = f;
      g.gain.setValueAtTime(0, t + at);
      g.gain.linearRampToValueAtTime(vol, t + at + .02);
      g.gain.setValueAtTime(vol, t + at + len - .04);
      g.gain.linearRampToValueAtTime(0, t + at + len);
      o.connect(g);
      g.connect(c.destination);
      o.start(t + at);
      o.stop(t + at + len + .02);
    }
    if (buzz) web.window.navigator.vibrate(400.toJS);
  } catch (_) {}
}
