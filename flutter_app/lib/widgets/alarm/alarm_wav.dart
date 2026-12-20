import 'dart:math';
import 'dart:typed_data';

/// One round of the alarm as a WAV file (16-bit mono): two bursts of three
/// sharp beeps, then quiet, [roundMs] long in all, so it loops evenly.
/// Made here, so there is no sound file to ship.
const alarmRoundMs = 2000;

Uint8List alarmWav({int rate = 22050}) {
  final n = rate * alarmRoundMs ~/ 1000;
  final pcm = Int16List(n);
  const beeps = [
    (0.00, 1046.5),
    (0.16, 1318.5),
    (0.32, 1568.0),
    (0.70, 1046.5),
    (0.86, 1318.5),
    (1.02, 1568.0),
  ];
  const len = 0.13;
  for (final (at, f) in beeps) {
    final a = (at * rate).round(), b = ((at + len) * rate).round();
    for (var i = a; i < b && i < n; i++) {
      final t = (i - a) / rate;
      // a soft start and end (no clicks), loud in between
      final env = min(1.0, min(t, len - t) / 0.008);
      // a sine with its odd harmonics: a bright tone that carries
      final x = 2 * pi * f * t;
      final v = sin(x) + sin(3 * x) / 3 + sin(5 * x) / 5;
      pcm[i] = (v * env * 0.78 * 32767).round().clamp(-32768, 32767);
    }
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
