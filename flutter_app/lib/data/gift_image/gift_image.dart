/// The QR codes of a picture from the gallery. On a phone the system's own
/// reader looks at it, in the browser web/qr/reader.js; it never leaves the
/// device either way.
library;

export 'gift_image_io.dart' if (dart.library.js_interop) 'gift_image_web.dart';
