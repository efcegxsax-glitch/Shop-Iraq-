import 'dart:async';

import 'package:flutter/foundation.dart';

import '../widgets/common.dart' show appVersion;
import 'auth.dart';

// The app's errors go where the website's go (js/app.js _reportError):
// errors/{day}_{hash}, one record per distinct error per day with a counter,
// so the panel's «أخطاء التطبيق عند الطلاب» shows what breaks before anyone
// complains. A record holds the error, where it happened, the version and
// the kind of phone, never a name or anything the student wrote.

class CrashReport {
  CrashReport._();

  /// At most this many records a run, like the website.
  static const maxPerRun = 12;
  static int _sent = 0;
  static final _keys = <String>{};

  /// Errors that say nothing about the app: no internet, a slow network.
  static final noise = RegExp(
    r'SocketException|ClientException|TimeoutException|HandshakeException|'
    r'Connection (closed|reset|refused)|Failed host lookup|Network is unreachable|'
    r'XMLHttpRequest error|Failed to fetch|NetworkError|AbortError',
  );

  /// The day part of the key, like the website's (local date, yyyy-mm-dd).
  static String day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// The website's hash (31-based, 32 bits) in base 36.
  static String hash(String s) {
    var h = 0;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0xFFFFFFFF;
    }
    return h.toRadixString(36);
  }

  /// The first line of the stack that is the app's own code:
  /// (file, line, column), or empty.
  static (String, int, int) where(String stack) {
    final m = RegExp(
      r'(package:academy_app/[^\s:)]+|lib/[^\s:)]+\.dart)[: ](\d+)(?::(\d+))?',
    ).firstMatch(stack);
    if (m == null) return ('', 0, 0);
    return (
      m.group(1)!.replaceFirst('package:academy_app/', 'lib/'),
      int.tryParse(m.group(2) ?? '') ?? 0,
      int.tryParse(m.group(3) ?? '') ?? 0,
    );
  }

  static String device() => switch (defaultTargetPlatform) {
    _ when kIsWeb => 'متصفح · تطبيق الويب',
    TargetPlatform.android => 'Android · تطبيق',
    TargetPlatform.iOS => 'iPhone · تطبيق',
    _ => 'جهاز آخر · تطبيق',
  };

  /// The record for [msg] (null when it is noise or already sent this run).
  @visibleForTesting
  static ({String key, Map<String, Object> rec})? build(
    Object error,
    StackTrace? stack,
    DateTime now,
  ) {
    final msg = '$error'.trim();
    if (msg.isEmpty || noise.hasMatch(msg)) return null;
    final m = msg.length > 300 ? msg.substring(0, 300) : msg;
    final st = '${stack ?? ''}';
    final (src, line, col) = where(st);
    final key = '${day(now)}_${hash('$m|$src|$line')}';
    final file = src.split('/').last.replaceFirst('.dart', '');
    return (
      key: key,
      rec: {
        'msg': m,
        'src': src.length > 120 ? src.substring(0, 120) : src,
        'line': line,
        'col': col,
        'stack': st.length > 1200 ? st.substring(0, 1200) : st,
        'view': file.length > 40 ? file.substring(0, 40) : file,
        'dev': device(),
        'ver': appVersion,
      },
    );
  }

  /// Sends one error; never throws, never waits the caller.
  static void report(Object error, StackTrace? stack) {
    if (kDebugMode) return; // tests and development stay out of the panel
    try {
      if (_sent >= maxPerRun) return;
      final b = build(error, stack, DateTime.now());
      if (b == null || !_keys.add(b.key)) return;
      _sent++;
      unawaited(
        Auth.instance
            .transact('errors/${b.key}', (cur) {
              final now = DateTime.now().millisecondsSinceEpoch;
              final c = cur is Map
                  ? Map<String, Object?>.from(cur)
                  : <String, Object?>{...b.rec, 'first': now, 'n': 0};
              return {
                ...c,
                'n': ((c['n'] as num?) ?? 0) + 1,
                'last': now,
                'dev': b.rec['dev'],
                'ver': b.rec['ver'],
              };
            }, guest: true)
            .catchError((_) => null),
      );
    } catch (_) {
      // reporting must never break the app
    }
  }

  /// Catches the framework's errors and the ones nothing else caught.
  static void install() {
    final prev = FlutterError.onError;
    FlutterError.onError = (d) {
      prev?.call(d);
      report(d.exception, d.stack);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      report(e, s);
      return true;
    };
  }
}
