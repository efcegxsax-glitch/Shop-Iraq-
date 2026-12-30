import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_data.dart';
import 'auth.dart';
import 'crash_report.dart';
import 'models.dart' show normalizeGov;
import 'push.dart';

// What the panel's statistics count, like the website (js/app.js pingDevice):
//  - devices/{id}: one record for this phone, no name and no number,
//  - stats/daily/{day}/opens: +1 a day for each phone,
//  - stats/sec/{day}/{section}: +1 the first time a signed-in student opens
//    the section that day. Only a number: not who opened it.

class Usage with WidgetsBindingObserver {
  Usage._();
  static final instance = Usage._();

  static const _plusOne = {
    '.sv': {'increment': 1},
  };

  /// Tests and development don't count, unless a test asks for it.
  @visibleForTesting
  static bool on = !kDebugMode;

  int _pinged = 0;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    // a few seconds later, when the governorate and the permission are known
    Timer(const Duration(seconds: 8), ping);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // left open for hours and used again: the phone is still active
    final now = DateTime.now().millisecondsSinceEpoch;
    if (state == AppLifecycleState.resumed && now - _pinged > 6 * 3600000) {
      if (_pinged > 0) unawaited(ping());
    }
  }

  static String _app() => switch (defaultTargetPlatform) {
    _ when kIsWeb => 'web',
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => 'other',
  };

  Future<void> ping() async {
    if (!on) return;
    final now = DateTime.now();
    _pinged = now.millisecondsSinceEpoch;
    try {
      final p = await SharedPreferences.getInstance();
      var id = p.getString('isp_device_id') ?? '';
      if (!RegExp(r'^[a-z0-9]{8,32}$').hasMatch(id)) {
        final r = math.Random();
        id =
            [for (var i = 0; i < 8; i++) r.nextInt(36).toRadixString(36)]
                .join() +
            _pinged.toRadixString(36);
        await p.setString('isp_device_id', id);
      }
      final a = Push.instance.allowed;
      await Auth.instance.patchOpen('devices/$id', {
        'gov': pushGovCodes[normalizeGov(AppData.instance.governorate)] ?? '',
        'last': _pinged,
        'installed': !kIsWeb,
        'push': a == null
            ? 'default'
            : a
            ? 'granted'
            : 'denied',
        'app': _app(),
        'member': Auth.instance.signedIn ? 1 : 0,
      });
      final day = CrashReport.day(now);
      if (p.getString('isp_ping_day') != day &&
          await Auth.instance.patchOpen('stats/daily/$day', {
            'opens': _plusOne,
          })) {
        await p.setString('isp_ping_day', day);
      }
    } catch (_) {
      // only numbers for the panel: never in the student's way
    }
  }

  final _sending = <String>{};

  /// A section was opened. Counted once a day for each student and section.
  Future<void> section(String title) async {
    if (!on || !Auth.instance.signedIn) return;
    if (title.isEmpty || RegExp(r'[.#$\[\]/]').hasMatch(title)) return;
    final day = CrashReport.day(DateTime.now());
    final mark = '$day|${Auth.instance.uid}';
    if (!_sending.add('$mark|$title')) return;
    try {
      final p = await SharedPreferences.getInstance();
      List<String> seen() {
        final l = p.getStringList('isp_sec_day') ?? const [];
        return l.isNotEmpty && l.first == mark ? l : [mark];
      }

      if (seen().contains(title)) return;
      if (await Auth.instance.patchAs('stats/sec/$day', {title: _plusOne})) {
        await p.setStringList('isp_sec_day', [...seen(), title]);
      }
    } catch (_) {
    } finally {
      _sending.remove('$mark|$title');
    }
  }
}
