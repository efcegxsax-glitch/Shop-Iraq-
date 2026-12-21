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
Future<void> roomSoundPlay(String kind) async {
  if (_now == kind) return;
  _now = kind;
  try {
    await _session();
    final f = await _file(kind, () => roomLoopWav(kind));
    if (_now != kind) return;
    final p = _player ??= AudioPlayer();
    await p.setFilePath(f.path);
    await p.setLoopMode(LoopMode.one);
    await p.setVolume(.7);
    if (_now != kind) return;
    unawaited(p.play());
  } catch (_) {
    _now = null;
  }
}

/// One roll of thunder ([near] 0..1: louder, with its crack).
Future<void> roomThunder(double near) async {
  if (_now == null) return;
  try {
    final close = near > .5;
    final v = _thunderN++ % 3;
    final f = await _file(
      'thunder${close ? 'n' : 'f'}$v',
      () => roomThunderWav(seed: v, near: close),
    );
    // two players, so a roll can start while the last one fades
    if (_thunders.length < 2) _thunders.add(AudioPlayer());
    final p = _thunders[_thunderN % _thunders.length];
    await p.setFilePath(f.path);
    await p.setVolume(.45 + near * .55);
    unawaited(p.play());
  } catch (_) {}
}

Future<void> roomSoundStop() async {
  _now = null;
  try {
    await _player?.stop();
    for (final p in _thunders) {
      await p.stop();
    }
  } catch (_) {}
}
