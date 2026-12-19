import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/common.dart';
import 'auth.dart';
import 'rtdb.dart';

/// A ban the admin panel set: on the account (bannedUsers/{uid}) and on the
/// phones it used (bannedDevices/{id}). [until] is when a timed ban ends
/// (ms since epoch); 0 = until the panel lifts it.
class BanInfo {
  final String reason;
  final int until;
  const BanInfo(this.reason, [this.until = 0]);

  bool get timed => until > 0;

  /// Time left at [now]; zero once it ended (or for a ban for good).
  Duration left(DateTime now) => timed
      ? Duration(milliseconds: max(0, until - now.millisecondsSinceEpoch))
      : Duration.zero;
}

/// Watches for bans while the app is open: at start (a saved ban shows at once,
/// even offline), when the app comes back, and every minute. A ban on the
/// signed-in account signs it out; the red screen ([BanLayer]) covers the app
/// until a timed ban runs out or the panel lifts it.
class BanWatch extends ChangeNotifier with WidgetsBindingObserver {
  BanWatch._();
  static final instance = BanWatch._();

  static const _key = 'isp_ban';

  BanInfo? ban;
  Timer? _poll;
  bool _started = false;

  /// Is this database record a ban that is on now?
  static bool isOn(Object? v, [int? now]) {
    if (v is! Map) return false;
    final u = v['until'];
    final until = u is num ? u.toInt() : 0;
    return until <= 0 || until > (now ?? DateTime.now().millisecondsSinceEpoch);
  }

  static BanInfo infoOf(Object? v) {
    final m = v is Map ? v : const {};
    final u = m['until'];
    return BanInfo('${m['reason'] ?? ''}', u is num ? u.toInt() : 0);
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_key);
      if (s != null) {
        final j = jsonDecode(s);
        final saved = BanInfo(
          '${j['r'] ?? ''}',
          (j['u'] as num?)?.toInt() ?? 0,
        );
        if (!saved.timed ||
            saved.until > DateTime.now().millisecondsSinceEpoch) {
          ban = saved;
          notifyListeners();
        } else {
          await p.remove(_key);
        }
      }
    } catch (_) {}
    await check();
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  /// Ask the server again. Offline: whatever is shown stays.
  Future<void> check() async {
    final a = Auth.instance;
    try {
      final id = await a.deviceId();
      final r = await http
          .get(Uri.parse('${Rtdb.baseUrl}/bannedDevices/$id.json'))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final dev = jsonDecode(utf8.decode(r.bodyBytes));
      Object? acc;
      if (a.signedIn) acc = await a.getAs('bannedUsers/${a.uid}');
      if (isOn(acc)) {
        await show(infoOf(acc));
      } else if (isOn(dev)) {
        await show(infoOf(dev));
      } else if (ban != null) {
        await release();
      }
    } catch (_) {}
  }

  /// Show the red screen, save it for the next start, and sign out.
  Future<void> show(BanInfo b) async {
    final first = ban == null;
    ban = b;
    notifyListeners();
    // whatever page was open goes, so nothing waits behind the screen
    if (first) appNavigatorKey.currentState?.popUntil((r) => r.isFirst);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _key,
        jsonEncode({'r': b.reason, if (b.timed) 'u': b.until}),
      );
    } catch (_) {}
    if (Auth.instance.signedIn) await Auth.instance.signOut();
  }

  /// The ban ended (its time ran out, or the panel lifted it).
  Future<void> release() async {
    ban = null;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }

  @visibleForTesting
  void debugSet(BanInfo? b) {
    ban = b;
    notifyListeners();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}
