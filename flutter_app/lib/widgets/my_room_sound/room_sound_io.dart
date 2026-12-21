import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'room_wav.dart';

AudioPlayer? _player;
final _thunders = <AudioPlayer>[];
String? _now;
var _thunderN = 0;
int _generation = 0;
double _bed = .7, _rumble = 1;
final _peaks = <AudioPlayer, double>{};

Future<void> _session() async {
  final s = await AudioSession.instance;
  await s.configure(
    const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playback,
      avAudioSessionCategoryOptions:
          AVAudioSessionCategoryOptions.mixWithOthers,
      androidAudioAttributes: AndroidAudioAttributes(
        contentType: AndroidAudioContentType.music,
        usage: AndroidAudioUsage.media,
      ),
      androidWillPauseWhenDucked: false,
    ),
  );
}

Future<File> _file(String name, List<int> Function() make) async {
  final f = File('${(await getTemporaryDirectory()).path}/isp_room2_$name.wav');
  if (!await f.exists()) await f.writeAsBytes(make(), flush: true);
  return f;
}

/// Plays the loop of [kind] ('rain', 'storm', 'night', 'day') softly, mixed
/// with other sounds.
Future<void> roomSoundPlay(
  String kind, {
  double volume = .7,
  double thunder = 1,
}) async {
  if (_now == kind && _bed == volume && _rumble == thunder) return;
  _bed = volume.clamp(0.0, 1.0);
  _rumble = thunder.clamp(0.0, 1.0);
  if (_now == kind) {
    try {
      await _player?.setVolume(_bed);
      for (final p in _thunders.toList()) {
        await p.setVolume((_peaks[p] ?? 0.0) * _rumble);
      }
    } catch (_) {}
    return;
  }
  final generation = ++_generation;
  _now = kind;
  try {
    // Leaving a storm also silences any thunder still rolling.
    if (_thunders.isNotEmpty) {
      await Future.wait([for (final p in _thunders) p.stop()]);
      if (generation != _generation) return;
    }
    await _session();
    final f = await _file(kind, () => roomLoopWav(kind));
    if (generation != _generation) return;
    final p = _player ??= AudioPlayer();
    await p.setFilePath(f.path);
    await p.setLoopMode(LoopMode.one);
    await p.setVolume(_bed);
    if (generation != _generation) return;
    unawaited(p.play());
  } catch (_) {
    if (generation == _generation) _now = null;
  }
}

/// One roll of thunder ([near] 0..1: louder, with its crack).
Future<void> roomThunder(double near) async {
  if (_now != 'storm' || _rumble == 0) return;
  final generation = _generation;
  try {
    final close = near > .5;
    final v = _thunderN++ % 3;
    final f = await _file(
      'thunder${close ? 'n' : 'f'}$v',
      () => roomThunderWav(seed: v, near: close),
    );
    if (generation != _generation || _rumble == 0) return;
    // two players, so a roll can start while the last one fades
    if (_thunders.length < 2) _thunders.add(AudioPlayer());
    final p = _thunders[_thunderN % _thunders.length];
    await p.setFilePath(f.path);
    if (generation != _generation || _rumble == 0) return;
    _peaks[p] = .45 + near * .55;
    await p.setVolume(_peaks[p]! * _rumble);
    if (generation == _generation && _rumble > 0) unawaited(p.play());
  } catch (_) {}
}

Future<void> roomSoundStop() async {
  _now = null;
  _generation++;
  try {
    final bed = _player;
    await Future.wait([
      if (bed != null) bed.stop(),
      for (final p in _thunders) p.stop(),
    ]);
  } catch (_) {}
}
