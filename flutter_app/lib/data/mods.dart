import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'auth.dart';

/// The moderators (mods/{uid} = {on, p:{pubNews, delNews, delVent, room,
/// roomAdmin…}, fx}) and the admin's mod-room switch (modRoom/cfg/on), both
/// set from the admin panel (website: listenForMods, isMod, modCan, hasPhx,
/// modRoomOk). Only signed-in students may read them, so they are fetched
/// with the account's token: on sign-in and every 2 minutes.
class ModStore extends ChangeNotifier {
  ModStore._();
  static final instance = ModStore._();

  Map mods = {};
  bool roomOn = false;

  /// The panel's marks everyone sees (marks/{uid} = {b: banned until (0 =
  /// for good), c: true = a cheater}).
  Map marks = {};

  /// Premium subscribers (premium/{uid} = {at, until?}): the gold seal by
  /// their names. premCfg/f/badge = false hides the seal for everyone.
  Map prem = {};
  bool premBadge = true;
  Timer? _t;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    Auth.instance.addListener(_authChanged);
    _authChanged();
  }

  String? _lastUid;
  void _authChanged() {
    final u = Auth.instance.uid;
    if (u == _lastUid) return;
    _lastUid = u;
    _t?.cancel();
    if (u == null) {
      apply(null, false);
      return;
    }
    refresh();
    _t = Timer.periodic(const Duration(minutes: 2), (_) => refresh());
  }

  Future<void> refresh() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final r = await Future.wait([
        a.getAs('mods'),
        a.getAs('modRoom/cfg/on'),
        a.getAs('marks').catchError((_) => null),
        a.getAs('premium').catchError((_) => null),
        a.getAs('premCfg/f/badge').catchError((_) => null),
      ]);
      apply(r[0], r[1] == true, marks: r[2], prem: r[3], badge: r[4] != false);
    } catch (_) {}
  }

  /// Sets what was read (also for tests).
  void apply(
    Object? m,
    bool on, {
    Object? marks,
    Object? prem,
    bool badge = true,
  }) {
    this.marks = marks is Map ? marks : {};
    this.prem = prem is Map ? prem : {};
    premBadge = badge;
    mods = m is Map ? m : {};
    roomOn = on;
    notifyListeners();
  }

  bool isMod(String? uid) {
    final m = uid == null ? null : mods[uid];
    return m is Map && m['on'] == true;
  }

  /// Banned now: «باند» beside the name and the BAN picture for the photo.
  bool isBanned(String? uid) {
    final m = uid == null ? null : marks[uid];
    final b = m is Map ? m['b'] : null;
    return b is num && (b <= 0 || b > DateTime.now().millisecondsSinceEpoch);
  }

  /// Marked «غشاش» from the panel.
  bool isCheat(String? uid) {
    final m = uid == null ? null : marks[uid];
    return m is Map && m['c'] == true;
  }

  /// Has Premium now: a record with `until` still ahead, or one without
  /// `until` (given for good from the panel). Same as premActiveOf.
  bool isPremium(String? uid) {
    if (!premBadge || uid == null) return false;
    final p = prem[uid];
    if (p is! Map) return false;
    final u = p['until'];
    if (u is num) return u > DateTime.now().millisecondsSinceEpoch;
    return p['at'] is num;
  }

  /// Has Premium now, whether or not the panel shows the gold seal.
  bool isPremiumNow(String? uid) {
    final p = uid == null ? null : prem[uid];
    if (p is! Map) return false;
    final u = p['until'];
    if (u is num) return u > DateTime.now().millisecondsSinceEpoch;
    return p['at'] is num;
  }

  /// The phoenix frame: every moderator unless the panel turned it off.
  bool hasPhx(String? uid) => isMod(uid) && (mods[uid] as Map)['fx'] != false;

  /// May I (the signed-in moderator) do [perm]?
  bool can(String perm) {
    final uid = Auth.instance.uid;
    if (!isMod(uid)) return false;
    final p = (mods[uid] as Map)['p'];
    return p is Map && p[perm] == true;
  }

  /// غرفة المشرفين is open to me: the admin's switch is on and I hold the
  /// room permission.
  bool get roomOk => roomOn && can('room');
}
