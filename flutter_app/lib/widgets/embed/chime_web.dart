import 'package:web/web.dart' as web;

/// The little sound when أبو الهمّة starts talking (website chime: a
/// triangle tone rising 520 to 880 Hz in a quarter second).
void mcChime() {
  try {
    final c = web.AudioContext(), o = c.createOscillator(), g = c.createGain();
    final t = c.currentTime;
    o.type = 'triangle';
    o.frequency.setValueAtTime(520, t);
    o.frequency.exponentialRampToValueAtTime(880, t + .12);
    g.gain.setValueAtTime(.0001, t);
    g.gain.exponentialRampToValueAtTime(.12, t + .02);
    g.gain.exponentialRampToValueAtTime(.0001, t + .22);
    o.connect(g);
    g.connect(c.destination);
    o.start();
    o.stop(t + .24);
    Future.delayed(const Duration(milliseconds: 400), () => c.close());
  } catch (_) {}
}
