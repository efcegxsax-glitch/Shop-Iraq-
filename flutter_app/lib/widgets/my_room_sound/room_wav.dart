import 'dart:math';
import 'dart:typed_data';

/// غرفتي's quiet sounds, made here so there is no sound file to ship: rain
/// on the window, a storm, a still night with crickets, a calm day with
/// birds. Each is [roomLoopMs] long and loops without a seam (its end fades
/// into its start). And thunder, played once after each lightning.
const roomLoopMs = 8000;

Uint8List roomRainWav({int rate = 22050}) => _wav(_rain(rate), rate);
Uint8List roomNightWav({int rate = 22050}) => _wav(_night(rate), rate);
Uint8List roomStormWav({int rate = 22050}) => _wav(_storm(rate), rate);
Uint8List roomDayWav({int rate = 22050}) => _wav(_day(rate), rate);

/// Thunder: a crack (louder when [near]) and a long rolling rumble. [seed]
/// makes each one a little different.
Uint8List roomThunderWav({int seed = 0, bool near = true, int rate = 22050}) =>
    _wav(_thunder(rate, seed, near), rate, gain: near ? .9 : .55);

/// The loop's samples for [kind] ('rain', 'storm', 'sand', 'night', 'day').
Uint8List roomLoopWav(String kind) => switch (kind) {
  'river' => _river(false),
  'riverRain' => _river(true),
  'storm' => roomStormWav(),
  'sand' => roomSandWav(),
  'night' => roomNightWav(),
  'day' => roomDayWav(),
  _ => roomRainWav(),
};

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

/// A softly lapping river, with a second, rainy mix for the daily chest.
Uint8List _river(bool rain) {
  const rate=22050;
  final rng=Random(134);
  double slow=0,fast=0;
  final n=rate*roomLoopMs~/1000;
  final bed=_loop(n,rate~/2,(i){
    final noise=rng.nextDouble()*2-1;
    slow+=.018*(noise-slow);
    fast+=.24*(noise-fast);
    final t=i/rate;
    final swell=.6+.21*sin(t*pi/2)+.13*sin(t*pi*1.25);
    return swell*(slow+.085*fast)+.01*fast*sin(2*pi*613*t);
  });
  if(rain){
    final drops=_rain(rate);
    for(int i=0;i<n;i++){bed[i]+=drops[i]*.42;}
  }
  return _wav(bed,rate,gain:.5);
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

/// Gusts through an old window frame, with dry grains hitting the glass.
Uint8List roomSandWav({int rate = 22050}) {
  final rnd = Random(29);
  var low = 0.0, mid = 0.0, drift = 0.0, grit = 0.0, phase = 0.0;
  final bed = _loop(rate * roomLoopMs ~/ 1000, rate ~/ 2, (i) {
    final t = i / rate;
    final gust = .60 + .24 * sin(1.57 * t) + .14 * sin(3.92 * t + 2);
    final w = rnd.nextDouble() * 2 - 1;
    mid += .13 * (w - mid);
    low += .028 * (mid - low);
    drift += .005 * (low - drift);
    if (rnd.nextDouble() < .009 * gust) grit = .15 * w;
    grit *= .87;
    phase += 2 * pi * (214 + 56 * gust + drift * 46) / rate;
    return gust *
        (low -
            drift +
            (mid - low) * .18 +
            grit +
            .013 * sin(phase) * gust * gust +
            w * .012);
  });
  return _wav(bed, rate);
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

Float64List _storm(int rate) {
  final rnd = Random(13);
  final n = rate * roomLoopMs ~/ 1000, fade = rate ~/ 2;
  // heavy rain: a thicker hiss, many drops, and the wind in gusts
  var a = 0.0, b = 0.0, lo = 0.0, w1 = 0.0, w2 = 0.0;
  final drops = List.filled(n + fade, 0.0);
  for (var k = 0; k < (n + fade) * 90 ~/ rate; k++) {
    final at = rnd.nextInt(n + fade);
    final big = rnd.nextDouble() < .18;
    final len = (rate * (big ? .03 : .005)).round();
    final amp = (big ? .14 : .08) * (.4 + rnd.nextDouble() * .6);
    final f = big ? 1200 + rnd.nextDouble() * 1600 : 0.0;
    for (var j = 0; j < len && at + j < drops.length; j++) {
      final env = exp(-j / (len / 4));
      final v = big ? sin(2 * pi * f * j / rate) : rnd.nextDouble() * 2 - 1;
      drops[at + j] += v * env * amp;
    }
  }
  return _loop(n, fade, (i) {
    final t = i / rate;
    final w = rnd.nextDouble() * 2 - 1;
    a += .4 * (w - a);
    b += .4 * (a - b);
    lo += .003 * (b - lo);
    // the wind: low noise, rising in two gusts each loop
    w1 += .012 * (w - w1);
    w2 += .012 * (w1 - w2);
    final gust = .55 + .45 * pow(sin(pi * t / (roomLoopMs / 2000)), 2);
    final swell = .8 + .2 * sin(2 * pi * i / (rate * 4.0));
    return (b - lo) * .8 * swell + drops[i] + w2 * 3.2 * gust;
  });
}

Float64List _day(int rate) {
  final rnd = Random(17);
  final n = rate * roomLoopMs ~/ 1000, fade = rate ~/ 2;
  var a = 0.0, b = 0.0;
  // a few birds: quick rising chirps, now and then
  final birds = List.filled(n + fade, 0.0);
  for (var k = 0; k < 5; k++) {
    final at = rnd.nextInt(n + fade - rate);
    final f0 = 2600 + rnd.nextDouble() * 1400;
    final notes = 2 + rnd.nextInt(3);
    for (var c = 0; c < notes; c++) {
      final s0 = at + (c * rate * .11).round();
      final len = (rate * .07).round();
      var ph = 0.0;
      for (var j = 0; j < len && s0 + j < birds.length; j++) {
        final q = j / len;
        ph += 2 * pi * (f0 + 900 * q) / rate;
        birds[s0 + j] += sin(ph) * sin(pi * q) * .05;
      }
    }
  }
  return _loop(n, fade, (i) {
    final t = i / rate;
    final w = rnd.nextDouble() * 2 - 1;
    a += .015 * (w - a);
    b += .015 * (a - b);
    final breeze = b * 2.4 * (.6 + .4 * sin(2 * pi * t / 8.0));
    return breeze + birds[i];
  });
}

Float64List _thunder(int rate, int seed, bool near) {
  final rnd = Random(31 + seed);
  final n = (rate * (near ? 5.5 : 6.5)).round();
  final out = Float64List(n);
  var a = 0.0, b = 0.0, c = 0.0, hi = 0.0;
  // the rumble's swells: a few rolls that fade one after the other
  final rolls = [
    for (var k = 0; k < 5; k++)
      (
        at: .15 + k * (.5 + rnd.nextDouble() * .5),
        amp: .5 + rnd.nextDouble() * .5,
      ),
  ];
  for (var i = 0; i < n; i++) {
    final t = i / rate;
    final w = rnd.nextDouble() * 2 - 1;
    a += .03 * (w - a);
    b += .03 * (a - b);
    c += .05 * (b - c);
    var env = 0.0;
    for (final r in rolls) {
      final d = t - r.at;
      if (d > 0) env += r.amp * (d / .25).clamp(0, 1) * exp(-d / 1.1);
    }
    env *= exp(-t / 3.2);
    var v = c * 14 * env;
    if (near) {
      // the crack at the start
      hi += .5 * (w - hi);
      v += hi * .9 * exp(-t / .09) * (t < .02 ? t / .02 : 1);
    }
    out[i] = v * (i > n - rate ~/ 2 ? (n - i) / (rate / 2) : 1);
  }
  return out;
}

Uint8List _wav(Float64List x, int rate, {double gain = .6}) {
  var peak = 1e-9;
  for (final v in x) {
    peak = max(peak, v.abs());
  }
  final g = gain / peak;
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
