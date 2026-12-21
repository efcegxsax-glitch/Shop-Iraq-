import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'room_wav.dart';

web.AudioContext? _ctx;
web.AudioBufferSourceNode? _src;
String? _now;
var _thunderN = 0;
int _generation = 0;
double _bed = .7, _rumble = 1;
web.GainNode? _rainGain, _thunderGain;
final _bufs = <String, web.AudioBuffer>{};

/// Plays the loop of [kind] ('rain', 'storm', 'night', 'day') softly in the
/// browser.
Future<void> roomSoundPlay(
  String kind, {
  double volume = .7,
  double thunder = 1,
}) async {
  if (_now == kind && _bed == volume && _rumble == thunder) return;
  _bed = volume.clamp(0.0, 1.0);
  _rumble = thunder.clamp(0.0, 1.0);
  if (_now == kind) {
    _rainGain?.gain.value = _bed;
    _thunderGain?.gain.value = _rumble;
    return;
  }
  _stop();
  final generation = _generation;
  _now = kind;
  try {
    final c = _ctx ??= web.AudioContext();
    if (c.state == 'suspended') await c.resume().toDart;
    if (generation != _generation) return;
    final b = _bufs[kind] ??= _buffer(c, roomLoopWav(kind));
    final s = c.createBufferSource()
      ..buffer = b
      ..loop = true;
    final g = c.createGain();
    _rainGain = g;
    g.gain.value = _bed;
    final th = c.createGain();
    th.gain.value = _rumble;
    th.connect(c.destination);
    _thunderGain = th;
    s.connect(g);
    g.connect(c.destination);
    s.start();
    _src = s;
  } catch (_) {
    if (generation == _generation) _stop();
  }
}

/// One roll of thunder ([near] 0..1: louder, with its crack).
Future<void> roomThunder(double near) async {
  final c = _ctx;
  final master = _thunderGain;
  if (_now != 'storm' || c == null || master == null || _rumble == 0) return;
  try {
    final close = near > .5;
    final v = _thunderN++ % 3;
    final key = 'thunder${close ? 'n' : 'f'}$v';
    final b = _bufs[key] ??= _buffer(c, roomThunderWav(seed: v, near: close));
    final s = c.createBufferSource()..buffer = b;
    final g = c.createGain();
    g.gain.value = .45 + near * .55;
    s.connect(g);
    g.connect(master);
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

Future<void> roomSoundStop() async => _stop();

void _stop() {
  _generation++;
  _now = null;
  _thunderGain?.disconnect();
  _rainGain?.disconnect();
  _rainGain = _thunderGain = null;
  try {
    _src?.stop();
  } catch (_) {}
  _src = null;
}
