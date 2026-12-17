import 'package:flutter/services.dart';

/// The little sound when أبو الهمّة starts talking.
void mcChime() {
  try {
    SystemSound.play(SystemSoundType.click);
  } catch (_) {}
}
