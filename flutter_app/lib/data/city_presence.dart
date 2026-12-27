import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'auth.dart';
import 'rtdb.dart';

/// The existing per-account focus node is public. Publish just an expiring
/// lease; never a name, city, location, subject, invitation or device ID.
const cityLeaseMs = 90000;
int cityCount(Object? raw, int now) {
  if (raw is! Map) return 0;
  return raw.values
      .where(
        (v) =>
            v is Map &&
            v['t'] == 'lights' &&
            v['until'] is num &&
            v['until'] > now &&
            v['until'] <= now + cityLeaseMs + 30000,
      )
      .length;
}

Object? cityLease(
  Object? current,
  String token,
  int now,
  bool studying,
  int left,
) {
  final own =
      current is Map && current['t'] == 'lights' && current['lease'] == token;
  if (!studying || left <= 0) return own ? Auth.txDelete : null;
  if (!own &&
      current is Map &&
      current['until'] is num &&
      current['until'] > now) {
    return null;
  }
  return {'t': 'lights', 'lease': token, 'until': now + min(cityLeaseMs, left)};
}

class CityPresence {
  final String? owner = Auth.instance.uid;
  final token = Random.secure().nextInt(1 << 30).toRadixString(36);
  bool _closed = false;
  int _until = 0;
  Future<void> _queue = Future.value();

  /// Submitting a newer intent during a slow request cannot put the old
  /// session back online. Never delete another timer's lease.
  Future<void> publish(int until) {
    _until = until;
    if (owner == null) return Future.value();
    return _queue = _queue.then((_) async {
      if (Auth.instance.uid != owner) return;
      try {
        await Auth.instance.transact('focusLive/$owner', (current) {
          final t = DateTime.now().millisecondsSinceEpoch;
          return cityLease(
            current,
            token,
            t,
            !_closed && _until > t,
            _until - t,
          );
        }, tries: 2);
      } catch (_) {}
    });
  }

  Future<int?> read() async {
    try {
      final r = await http
          .get(Uri.parse('${Rtdb.baseUrl}/focusLive.json'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200 || _closed) return null;
      return cityCount(
        jsonDecode(r.body),
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _closed = true;
    if (_until != 0) unawaited(publish(0));
  }
}
