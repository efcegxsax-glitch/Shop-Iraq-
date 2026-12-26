import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'auth.dart';
import 'rtdb.dart';
import 'sse/sse.dart';

/// Applies a Realtime Database stream event (put / patch at [path]) to
/// [root] and returns the new tree (website: what onValue sees).
Object? liveApply(Object? root, String event, String path, Object? data) {
  final parts = path.split('/').where((p) => p.isNotEmpty).toList();
  Object? setAt(Object? node, int i, Object? v) {
    if (i == parts.length) return v;
    final m = node is Map
        ? Map<String, dynamic>.from(node)
        : node is List
        ? {
            for (var k = 0; k < node.length; k++)
              if (node[k] != null) '$k': node[k],
          }
        : <String, dynamic>{};
    final child = setAt(m[parts[i]], i + 1, v);
    if (child == null) {
      m.remove(parts[i]);
    } else {
      m[parts[i]] = child;
    }
    return m.isEmpty ? null : m;
  }

  if (event == 'put') return setAt(root, 0, data);
  if (event == 'patch' && data is Map) {
    var r = root;
    for (final e in data.entries) {
      r = liveApply(r, 'put', '$path/${e.key}', e.value);
    }
    return r;
  }
  return root;
}

/// A node of the database kept up to date as it changes, through the REST
/// streaming API (one open connection, no polling), read as the signed-in
/// student. Reconnects by itself, with a fresh token, when it drops.
class LiveNode extends ChangeNotifier {
  LiveNode(this.path, {this.anyone = false}) {
    _open();
  }
  final String path;

  /// A public node: a guest (no token) still listens, without auth.
  final bool anyone;
  Object? value;
  bool ready = false;
  bool _closed = false;
  StreamSubscription? _sub;
  Timer? _retry, _renew;
  int _fails = 0;

  Future<void> _open() async {
    if (_closed) return;
    final t = await Auth.instance.token();
    if (_closed) return;
    if (t == null && !anyone) {
      _again();
      return;
    }
    _renew?.cancel();
    // the token lasts an hour: open again with a new one before it runs out
    _renew = Timer(const Duration(minutes: 50), _reopen);
    _sub = sseOpen('${Rtdb.baseUrl}/$path.json${t == null ? '' : '?auth=$t'}')
        .listen(
          (e) {
            final (ev, raw) = e;
            if (ev == 'put' || ev == 'patch') {
              try {
                final m = jsonDecode(raw);
                if (m is Map) {
                  value = liveApply(
                    value,
                    ev,
                    '${m['path'] ?? '/'}',
                    m['data'],
                  );
                  ready = true;
                  _fails = 0;
                  notifyListeners();
                }
              } catch (_) {}
            } else if (ev == 'cancel' || ev == 'auth_revoked') {
              _reopen();
            }
          },
          onError: (_) => _again(),
          onDone: _again,
        );
  }

  void _reopen() {
    _sub?.cancel();
    _sub = null;
    _open();
  }

  void _again() {
    if (_closed) return;
    _sub?.cancel();
    _sub = null;
    _retry?.cancel();
    _fails++;
    _retry = Timer(Duration(seconds: _fails > 5 ? 20 : 2 * _fails), _open);
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _renew?.cancel();
    _sub?.cancel();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}
