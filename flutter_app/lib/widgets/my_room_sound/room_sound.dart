/// غرفتي's sound: rain on the window or a quiet night, looping softly
/// while the student studies. [roomSoundPlay] starts (or switches) it,
/// [roomSoundStop] ends it.
library;

export 'room_sound_io.dart' if (dart.library.js_interop) 'room_sound_web.dart';
