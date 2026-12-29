import 'package:academy_app/data/reminders.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('server pushes pop down: their channel has the highest importance', () {
    // tutor-worker's PUSH_LOOK names this id (existing_android_channel_id)
    expect(Reminders.alertChannel.id, 'akadmy_alerts');
    expect(Reminders.alertChannel.importance, Importance.max);
    expect(Reminders.alertChannel.playSound, isTrue);
    expect(Reminders.alertChannel.enableVibration, isTrue);
  });
}
