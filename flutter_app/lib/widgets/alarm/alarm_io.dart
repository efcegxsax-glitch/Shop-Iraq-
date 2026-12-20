import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vibration/vibration.dart';

import 'alarm_wav.dart';

AudioPlayer? _player;
Timer? _buzz;
bool _on = false;

/// Starts the alarm: the beeps loud on the alarm volume (Android) or even
/// with the silent switch on (iPhone), and long strong vibrations.
Future<void> alarmStart() async {
  if (_on) return;
  _on = true;
  _vibrate();
  _buzz = Timer.periodic(
    const Duration(milliseconds: alarmRoundMs),
    (_) => _vibrate(),
  );
  try {
    final s = await AudioSession.instance;
    await s.configure(
      const AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.duckOthers,
        avAudioSessionMode: AVAudioSessionMode.defaultMode,
        androidAudioAttributes: AndroidAudioAttributes(
          contentType: AndroidAudioContentType.sonification,
          usage: AndroidAudioUsage.alarm,
        ),
        androidAudioFocusGainType:
            AndroidAudioFocusGainType.gainTransientMayDuck,
      ),
    );
    final f = File('${(await getTemporaryDirectory()).path}/isp_alarm.wav');
    if (!await f.exists()) await f.writeAsBytes(alarmWav(), flush: true);
    if (!_on) return;
    final p = _player ??= AudioPlayer();
    await p.setFilePath(f.path);
    await p.setLoopMode(LoopMode.one);
    await p.setVolume(1);
    if (!_on) return;
    unawaited(p.play());
  } catch (_) {
    // no sound: the vibration and the screen still tell
    SystemSound.play(SystemSoundType.alert);
  }
}

void _vibrate() {
  if (!_on) return;
  Vibration.vibrate(
    pattern: const [0, 650, 180, 650],
    intensities: const [0, 255, 0, 255],
  ).catchError((_) => HapticFeedback.vibrate());
}

/// Stops the alarm (nothing when it is not on).
Future<void> alarmStop() async {
  if (!_on) return;
  _on = false;
  _buzz?.cancel();
  _buzz = null;
  try {
    await Vibration.cancel();
  } catch (_) {}
  try {
    await _player?.stop();
  } catch (_) {}
}
