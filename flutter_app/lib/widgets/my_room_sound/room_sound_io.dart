import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'room_wav.dart';

AudioPlayer? _player;
String? _now;

/// Plays [rain] (else the night) on a soft loop, mixed with other sounds.
Future<void> roomSoundPlay({required bool rain}) async {
  final want = rain ? 'rain' : 'night';
  if (_now == want) return;
  _now = want;
  try {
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
    final f = File(
      '${(await getTemporaryDirectory()).path}/isp_room_$want.wav',
    );
    if (!await f.exists()) {
      await f.writeAsBytes(rain ? roomRainWav() : roomNightWav(), flush: true);
    }
    if (_now != want) return;
    final p = _player ??= AudioPlayer();
    await p.setFilePath(f.path);
    await p.setLoopMode(LoopMode.one);
    await p.setVolume(.7);
    if (_now != want) return;
    unawaited(p.play());
  } catch (_) {
    _now = null;
  }
}

Future<void> roomSoundStop() async {
  _now = null;
  try {
    await _player?.stop();
  } catch (_) {}
}
