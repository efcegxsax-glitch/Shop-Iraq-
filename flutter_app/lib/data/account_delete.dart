import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'flight_math.dart';

// حذف حسابي, the same as the website's deleteAccount (js/app.js): once the
// owner is confirmed (Auth.confirmOwner), everything kept under the account
// is removed, the phone is freed for a new account, and the sign-in account
// itself is deleted. Messages already sent stay with the person they were
// sent to, like any messaging app (privacy.html). prizeClaims, bannedUsers
// and ventBan stay: they are the admin's records.

/// The account's own nodes, {path}{uid}: the website's list, plus studyLog.
const ownedPaths = [
  'pub/', 'leaderboard/', 'presence/', 'studyRoom/', 'focusLive/', //
  'studentMap/', 'userNewsState/', 'userTasks/', 'userActivity/', 'tokens/',
  'walletTransactions/', 'chatClearedAt/', 'userCards/', 'blockedUsers/',
  'friends/', 'userChats/', 'ideaMine/', 'shopMine/', 'twinOf/', 'stores/',
  'complaints/', 'complaintLast/', 'ideaLast/', 'userMoney/', 'pushPrefs/',
  'userNewsReact/', 'hall/', 'chatNow/', 'npref/', 'sentFriendRequests/',
  'duelMatch/', 'rmMe/', 'ventLast/', 'ventLastR/', 'chanReq/',
  'chanReqLast/', 'noteBackup/', 'studyLog/',
];

/// Every path the deletion removes, in order (the other side of friends
/// and chats, the public flight records, the account's own nodes, then
/// users/{uid} and the phone's link).
List<String> deletePaths({
  required String uid,
  Map? user,
  Map? friends,
  Map? chats,
  Map? flightActive,
  Map? flightHistory,
  String? deviceId,
}) {
  final out = <String>[
    for (final o in (friends ?? const {}).keys) 'friends/$o/$uid',
    for (final o in (chats ?? const {}).keys) 'userChats/$o/$uid',
  ];
  // shared flights: the map cells first (the rules check the owner record)
  void flight(String id, Object? r) {
    if (r is! Map || r['sh'] != true) return;
    double n(String k) => r[k] is num ? (r[k] as num).toDouble() : 0;
    for (final c in cellsForPath((n('oa'), n('oo')), (n('da'), n('do')), 12)) {
      out.add('flightGrid/$c/$id');
    }
    out.add('flightOwners/$id');
  }

  if (flightActive != null) flight('${flightActive['f']}', flightActive);
  for (final e in (flightHistory ?? const {}).entries) {
    flight('${e.key}', e.value);
  }
  out.addAll(['flightActive/$uid', 'flightHistory/$uid', 'flightLast/$uid']);
  out.addAll([for (final p in ownedPaths) '$p$uid']);
  final sn = '${user?['studentNumber'] ?? ''}';
  if (RegExp(r'^[0-9]{1,12}$').hasMatch(sn)) out.add('numIndex/$sn');
  final pk = Auth.phoneKey('${user?['phone'] ?? ''}');
  if (pk.isNotEmpty) out.add('phoneIndex/$pk');
  out.add('users/$uid');
  if (deviceId != null && deviceId.isNotEmpty) {
    out.add('deviceOwners/$deviceId');
  }
  return out;
}

/// After [Auth.confirmOwner]: removes the account's records and the
/// sign-in account. Null when it is gone, otherwise the message to show.
Future<String?> deleteMyAccount() async {
  final a = Auth.instance;
  final uid = a.uid;
  if (uid == null) return 'سجّل دخول أول';
  Future<Map?> read(String p) async {
    try {
      final v = await a.getAs(p);
      return v is Map ? v : null;
    } catch (_) {
      return null;
    }
  }

  final got = await Future.wait([
    read('users/$uid'),
    read('friends/$uid'),
    read('userChats/$uid'),
    read('flightActive/$uid'),
    read('flightHistory/$uid'),
  ]);
  final paths = deletePaths(
    uid: uid,
    user: got[0],
    friends: got[1],
    chats: got[2],
    flightActive: got[3],
    flightHistory: got[4],
    deviceId: await a.deviceId(),
  );
  final users = 'users/$uid', dev = paths.last.startsWith('deviceOwners/');
  // the other side and the flights in order, the rest together, users last
  final first = paths.takeWhile((p) => !ownedPaths.any((o) => p == '$o$uid'));
  for (final p in first) {
    await a.putAs(p, null);
  }
  await Future.wait([
    for (final p in paths.skip(first.length))
      if (p != users && !p.startsWith('deviceOwners/')) a.putAs(p, null),
  ]);
  await a.putAs(users, null);
  // the ranks and badges are the server's to remove; it does so by itself
  // later if this doesn't reach it
  try {
    await a.workerPost({'mode': 'honors'});
  } catch (_) {}
  if (dev) await a.putAs(paths.last, null);
  if (!await a.deleteSignIn()) return 'ما كدرت أحذف الحساب، جرب مرة ثانية';
  // what this phone kept for the account
  try {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().toList()) {
      if (k.contains(uid) || k == 'isp_fl_active' || k == 'isp_slog_open') {
        await p.remove(k);
      }
    }
  } catch (_) {}
  return null;
}
