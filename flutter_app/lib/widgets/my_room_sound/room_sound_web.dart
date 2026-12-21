import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'room_wav.dart';

web.AudioContext? _ctx;
web.AudioBufferSourceNode? _src;
String? _now;
final _bufs = <String, web.AudioBuffer>{};

/// Plays [rain] (else the night) on a soft loop in the browser.
Future<void> roomSoundPlay({required bool rain}) async {
  final want = rain ? 'rain' : 'night';
  if (_now == want) return;
  await roomSoundStop();
  _now = want;
  try {
    final c = _ctx ??= web.AudioContext();
    if (c.state == 'suspended') await c.resume().toDart;
    final b = _bufs[want] ??= _buffer(c, rain ? roomRainWav() : roomNightWav());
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
