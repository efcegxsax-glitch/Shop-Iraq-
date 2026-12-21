/// غرفتي's sound: rain, a storm (and its thunder), a quiet night or day, looping softly
/// while the student studies. [roomSoundPlay] starts (or switches) it,
/// [roomSoundStop] ends it.
library;

export 'room_sound_io.dart' if (dart.library.js_interop) 'room_sound_web.dart';
