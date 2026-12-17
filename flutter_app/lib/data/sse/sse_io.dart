import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Server-sent events from [url] as (event, data) pairs (phones: a streamed
/// HTTP request). Cancelling the subscription closes the connection.
Stream<(String, String)> sseOpen(String url) {
  late StreamController<(String, String)> out;
  http.Client? client;
  StreamSubscription? sub;
  out = StreamController<(String, String)>(
    onListen: () async {
      client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(url))
          ..headers['Accept'] = 'text/event-stream';
        final res = await client!.send(req);
        if (res.statusCode != 200) {
          out.addError(Exception('sse ${res.statusCode}'));
          await out.close();
          return;
        }
        var ev = '';
        final data = StringBuffer();
        sub = res.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) {
                if (line.startsWith('event:')) {
                  ev = line.substring(6).trim();
                } else if (line.startsWith('data:')) {
                  if (data.isNotEmpty) data.write('\n');
                  data.write(line.substring(5).trim());
                } else if (line.isEmpty && ev.isNotEmpty) {
                  out.add((ev, data.toString()));
                  ev = '';
                  data.clear();
                }
              },
              onError: (e) => out.addError(e),
              onDone: () => out.close(),
            );
      } catch (e) {
        out.addError(e);
        await out.close();
      }
    },
    onCancel: () async {
      await sub?.cancel();
      client?.close();
    },
  );
  return out.stream;
}
