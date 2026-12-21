import 'dart:math';
import 'dart:typed_data';

/// غرفتي's quiet sounds, made here so there is no sound file to ship: rain
/// on the window, or a still night with crickets. Each is [roomLoopMs] long
/// and loops without a seam (its end fades into its start).
const roomLoopMs = 8000;

Uint8List roomRainWav({int rate = 22050}) => _wav(_rain(rate), rate);
Uint8List roomNightWav({int rate = 22050}) => _wav(_night(rate), rate);

/// The loop of [make] (n + fade samples), with the tail faded over the head.
Float64List _loop(int n, int fade, double Function(int i) make) {
  final raw = Float64List(n + fade);
  for (var i = 0; i < raw.length; i++) {
    raw[i] = make(i);
  }
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    if (i < fade) {
      final f = i / fade;
      out[i] = raw[i] * sqrt(f) + raw[n + i] * sqrt(1 - f);
    } else {
      out[i] = raw[i];
    }
  }
  return out;
}

Float64List _rain(int rate) {
  final rnd = Random(7);
  final n = rate * roomLoopMs ~/ 1000, fade = rate ~/ 2;
  // the hiss of the rain: noise, softened twice, its low rumble taken out
  var a = 0.0, b = 0.0, lo = 0.0;
  // the drops: short ticks on the glass and a few heavier plinks
  final drops = List.filled(n + fade, 0.0);
  for (var k = 0; k < (n + fade) * 38 ~/ rate; k++) {
    final at = rnd.nextInt(n + fade);
    final big = rnd.nextDouble() < .12;
    final len = (rate * (big ? .035 : .006)).round();
    final amp = (big ? .16 : .09) * (.4 + rnd.nextDouble() * .6);
    final f = big ? 1800 + rnd.nextDouble() * 1800 : 0.0;
    for (var j = 0; j < len && at + j < drops.length; j++) {
      final env = exp(-j / (len / 4));
      final v = big ? sin(2 * pi * f * j / rate) : rnd.nextDouble() * 2 - 1;
      drops[at + j] += v * env * amp;
    }
  }
  return _loop(n, fade, (i) {
    final w = rnd.nextDouble() * 2 - 1;
    a += .28 * (w - a);
    b += .28 * (a - b);
    lo += .004 * (b - lo);
    final swell = .85 + .15 * sin(2 * pi * i / (rate * 4.0));
    return (b - lo) * .55 * swell + drops[i];
  });
}

Float64List _night(int rate) {
  final rnd = Random(11);
  final n = rate * roomLoopMs ~/ 1000, fade = rate ~/ 2;
  var a = 0.0, b = 0.0;
  // two crickets: three quick chirps, then rest, each at its own pace
  double cricket(double t, double f, double every, double off) {
    final p = (t + off) % every;
    var v = 0.0;
    for (var c = 0; c < 3; c++) {
      final s = c * .055;
      if (p >= s && p < s + .035) {
        final q = (p - s) / .035;
        v += sin(pi * q) * sin(2 * pi * f * t);
      }
    }
    return v;
  }

  return _loop(n, fade, (i) {
    final t = i / rate;
    final w = rnd.nextDouble() * 2 - 1;
    // a soft wind: very low noise that rises and falls
    a += .02 * (w - a);
    b += .02 * (a - b);
    final wind = b * 2.2 * (.6 + .4 * sin(2 * pi * t / 8.0));
    final cr =
        cricket(t, 4300, 1.0, 0) * .05 + cricket(t, 4650, 1.333, .41) * .035;
    return wind + cr;
  });
}

Uint8List _wav(Float64List x, int rate) {
  var peak = 1e-9;
  for (final v in x) {
    peak = max(peak, v.abs());
  }
  final g = .6 / peak;
  final pcm = Int16List(x.length);
  for (var i = 0; i < x.length; i++) {
    pcm[i] = (x[i] * g * 32767).round().clamp(-32768, 32767);
  }
  final data = pcm.buffer.asUint8List();
  final h = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + data.length, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // "fmt "
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, data.length, Endian.little);
  return Uint8List.fromList([...h.buffer.asUint8List(), ...data]);
}
