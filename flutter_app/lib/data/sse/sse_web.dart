import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Server-sent events from [url] as (event, data) pairs (the browser's
/// EventSource). Cancelling the subscription closes the connection.
Stream<(String, String)> sseOpen(String url) {
  web.EventSource? es;
  late StreamController<(String, String)> out;
  out = StreamController<(String, String)>(
    onListen: () {
      es = web.EventSource(url);
      for (final name in [
        'put',
        'patch',
        'keep-alive',
        'cancel',
        'auth_revoked',
      ]) {
        es!.addEventListener(
          name,
          ((web.Event e) {
            final d = (e as web.MessageEvent).data;
            out.add((
              name,
              d.isA<JSString>() ? (d as JSString).toDart : 'null',
            ));
          }).toJS,
        );
      }
      es!.onerror = ((web.Event _) {
        // EventSource retries by itself; a closed one is reported
        if (es!.readyState == web.EventSource.CLOSED) {
          out.addError(Exception('sse closed'));
          out.close();
        }
      }).toJS;
    },
    onCancel: () => es?.close(),
  );
  return out.stream;
}
