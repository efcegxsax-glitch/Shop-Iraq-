import 'package:flutter/services.dart';

/// Plays notes (frequency Hz, start s, length s) — on the phone a system
/// sound and a buzz stand in for them.
void playTones(
  List<(double, double, double)> notes,
  double vol, {
  bool buzz = false,
}) {
  try {
    SystemSound.play(SystemSoundType.alert);
    if (buzz) HapticFeedback.heavyImpact();
  } catch (_) {}
}
