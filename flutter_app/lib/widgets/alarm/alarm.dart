/// A loud alarm with strong vibration that repeats until stopped: for a
/// question the student must not miss (شجرتي's "لسه تدرس؟").
/// [alarmStart] begins it (again: nothing), [alarmStop] ends it.
library;

export 'alarm_io.dart' if (dart.library.js_interop) 'alarm_web.dart';
