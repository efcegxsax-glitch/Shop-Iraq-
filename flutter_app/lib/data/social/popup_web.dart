import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('akSocial')
external JSPromise<JSString> _akSocial(JSString provider);

/// Firebase's pop-up for Google / Apple / Facebook (web/social.js).
Future<String> socialPopup(String provider) async {
  if (!globalContext.has('akSocial')) return '{"ok":false,"code":"ak/no-auth"}';
  final r = await _akSocial(provider.toJS).toDart;
  return r.toDart;
}
