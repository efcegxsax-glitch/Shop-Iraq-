import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:web/web.dart' as web;

const _script = 'qr/reader.js';

@JS('akQrImage')
external JSPromise<JSString> _read(JSString url);
@JS('akQrImage')
external JSAny? get _ready;

/// The camera's reader comes from our own site, not from a CDN.
void prepareQrReader() =>
    MobileScannerPlatform.instance.setBarcodeLibraryScriptUrl(_script);

Future<void>? _loading;
Future<void> _load() {
  if (_ready != null) return Future.value();
  return _loading ??= () async {
    final done = Completer<void>();
    final s = web.HTMLScriptElement()..src = _script;
    s.onload = ((JSAny _) => done.complete()).toJS;
    s.onerror = ((JSAny _) {
      s.remove();
      _loading = null;
      done.completeError(Exception('qr reader'));
    }).toJS;
    web.document.head!.appendChild(s);
    await done.future;
  }();
}

Future<List<String>> readQrImage(String path) async {
  await _load();
  final t = (await _read(path.toJS).toDart).toDart;
  return [for (final v in jsonDecode(t) as List) '$v'];
}
