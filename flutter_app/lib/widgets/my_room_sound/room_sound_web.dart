import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'room_wav.dart';

web.AudioContext? _ctx;
web.AudioBufferSourceNode? _src;
String? _now;
var _thunderN = 0;
final _bufs = <String, web.AudioBuffer>{};

/// Plays the loop of [kind] ('rain', 'storm', 'night', 'day') softly in the
/// browser.
Future<void> roomSoundPlay(String kind) async {
  if (_now == kind) return;
  await roomSoundStop();
  _now = kind;
  try {
    final c = _ctx ??= web.AudioContext();
    if (c.state == 'suspended') await c.resume().toDart;
    final b = _bufs[kind] ??= _buffer(c, roomLoopWav(kind));
    final s = c.createBufferSource()
      ..buffer = b
      ..loop = true;
    final g = c.createGain();
    g.gain.value = .7;
    s.connect(g);
    g.connect(c.destination);
    s.start();
    _src = s;
  } catch (_) {
    _now = null;
  }
}

/// One roll of thunder ([near] 0..1: louder, with its crack).
Future<void> roomThunder(double near) async {
  final c = _ctx;
  if (_now == null || c == null) return;
  try {
    final close = near > .5;
    final v = _thunderN++ % 3;
    final key = 'thunder${close ? 'n' : 'f'}$v';
    final b = _bufs[key] ??= _buffer(c, roomThunderWav(seed: v, near: close));
    final s = c.createBufferSource()..buffer = b;
    final g = c.createGain();
    g.gain.value = .45 + near * .55;
    s.connect(g);
    g.connect(c.destination);
    s.start();
  } catch (_) {}
}

/// The WAV's samples as a sound buffer (16-bit mono after a 44-byte head).
web.AudioBuffer _buffer(web.AudioContext c, Uint8List wav) {
  final rate = ByteData.sublistView(wav).getUint32(24, Endian.little);
  final pcm = Int16List.sublistView(wav, 44);
  final f = Float32List(pcm.length);
  for (var i = 0; i < pcm.length; i++) {
    f[i] = pcm[i] / 32768;
  }
  final b = c.createBuffer(1, f.length, rate);
  b.copyToChannel(f.toJS, 0);
  return b;
}

Future<void> roomSoundStop() async {
  _now = null;
  try {
    _src?.stop();
  } catch (_) {}
  _src = null;
}
