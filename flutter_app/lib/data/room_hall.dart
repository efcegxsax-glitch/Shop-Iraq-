import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'live.dart';
import 'points.dart';
import 'vent_filter.dart';

/// غرفتي's big room: friends study together at one long table in front of a
/// huge window. Each sees the others sitting there (studying, or resting),
/// and they can write to each other.
///
/// roomHalls/{hid} (hid: 6 digits)
///   meta    = {host, at}
///   members = {uid: {n: name, k: look, on: studying now, at}}
///   chat    = {id: {u: uid, n: name, m: the words, at}}
/// Each person writes only their own row and their own words; the host may
/// take someone out. Only the people inside read the chat. My room's number
/// is kept on the phone and at users/{uid}/roomHall.

const roomHallMax = 6;

/// A row older than this means the person has left (the app closed
/// without saying so).
const roomHallStale = 3 * 60000;
const roomHallKey = 'room_hall';
const roomMsgMax = 200;

/// The chat keeps this many words; older ones are cleared.
const roomChatKeep = 80;

/// A bubble stays over someone this long after they write.
const roomSayMs = 8000;

class HallMate {
  final String uid, name, look;
  final bool on;
  final int at;
  const HallMate({
    required this.uid,
    required this.name,
    required this.look,
    required this.on,
    required this.at,
  });

  /// In the room now (heard from lately).
  bool hereAt(int now) => now - at < roomHallStale;
  bool studyingAt(int now) => on && hereAt(now);
  String get short => name.split(RegExp(r'\s+')).first;
}

class HallMsg {
  final String id, uid, name, text;
  final int at;
  const HallMsg({
    required this.id,
    required this.uid,
    required this.name,
    required this.text,
    required this.at,
  });
}

int _n(Object? v) => v is num ? v.toInt() : 0;

/// The people of a room: the earliest comers first (so seats don't jump).
List<HallMate> hallMates(Map members) {
  final out = <HallMate>[];
  for (final e in members.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final n = '${v['n'] ?? ''}'.trim();
    out.add(
      HallMate(
        uid: '${e.key}',
        name: n.isEmpty ? 'طالب' : n,
        look: '${v['k'] ?? ''}',
        on: v['on'] == true,
        at: _n(v['at']),
      ),
    );
  }
  out.sort((a, b) => a.uid.compareTo(b.uid));
  return out;
}

/// The chat, oldest first.
List<HallMsg> hallChat(Map chat) {
  final out = <HallMsg>[];
  for (final e in chat.entries) {
    final v = e.value;
    if (v is! Map) continue;
    final m = '${v['m'] ?? ''}';
    if (m.isEmpty) continue;
    out.add(
      HallMsg(
        id: '${e.key}',
        uid: '${v['u'] ?? ''}',
        name: '${v['n'] ?? 'طالب'}',
        text: m,
        at: _n(v['at']),
      ),
    );
  }
  out.sort((a, b) => a.at != b.at ? a.at - b.at : a.id.compareTo(b.id));
  return out;
}

/// Why [text] can't be sent (null: it can).
String? hallCheck(String text) {
  final t = text.trim();
  if (t.isEmpty) return '';
  if (t.length > roomMsgMax) return 'الرسالة طويلة (أكثر شي $roomMsgMax حرف)';
  if (ventCheck(t).kind != null) return 'الرسالة بيها كلام مو زين، غيّرها';
  return null;
}

class RoomHall extends ChangeNotifier {
  RoomHall(this.hid, {Map? seed, this.clock, this.meUid})
    : _seeded = seed != null {
    if (seed != null) {
      meta = seed['meta'] is Map ? seed['meta'] as Map : {};
      _members(seed['members']);
      _chat(seed['chat']);
      loaded = true;
    }
  }

  final String hid;
  final bool _seeded;
  final String? meUid;
  final int Function()? clock;

  Map meta = {};
  Map members = {};
  List<HallMsg> chat = [];
  bool loaded = false;

  /// The room is gone (everyone left), or I was taken out of it.
  bool gone = false;

  /// Messages I haven't seen (the chat is closed).
  int unread = 0;
  bool chatOpen = false;

  /// The rows sent (tests read them).
  final sent = <Map<String, Object?>>[];

  LiveNode? _liveMembers, _liveChat;
  bool _wasInside = false;

  int get now => clock?.call() ?? Points.instance.now();
  String get me => meUid ?? Auth.instance.uid ?? '';
  bool get isHost => meta['host'] == me && me.isNotEmpty;
  bool get inside => members[me] is Map;
  List<HallMate> get mates => hallMates(members);

  /// Those here now, me first.
  List<HallMate> get here {
    final t = now;
    final l = mates.where((m) => m.uid == me || m.hereAt(t)).toList();
    l.sort((a, b) => a.uid == me ? -1 : (b.uid == me ? 1 : 0));
    return l;
  }

  int get studying => mates.where((m) => m.studyingAt(now)).length;

  /// What [uid] just said (for the bubble over them), if lately.
  String? sayOf(String uid) {
    for (final m in chat.reversed) {
      if (now - m.at > roomSayMs) return null;
      if (m.uid == uid) return m.text;
    }
    return null;
  }

  void start() {
    if (_seeded || _liveMembers != null) return;
    unawaited(_meta());
    final n = _liveMembers = LiveNode('roomHalls/$hid/members');
    n.addListener(() {
      if (!n.ready) return;
      _members(n.value);
      if (members.isEmpty || (_wasInside && !inside)) gone = true;
      if (inside) _wasInside = true;
      loaded = true;
      notifyListeners();
    });
    final c = _liveChat = LiveNode('roomHalls/$hid/chat');
    c.addListener(() {
      if (!c.ready) return;
      final before = chat.length;
      _chat(c.value);
      final fresh = chat.length - before;
      if (fresh > 0 && !chatOpen && before > 0) {
        unread += chat.skip(before).where((m) => m.uid != me).length;
      }
      notifyListeners();
    });
  }

  Future<void> _meta() async {
    try {
      final v = await Auth.instance.getAs('roomHalls/$hid/meta');
      if (v is Map) {
        meta = v;
        notifyListeners();
      }
    } catch (_) {}
  }

  void _members(Object? v) =>
      members = v is Map ? Map<Object?, Object?>.from(v) : {};

  void _chat(Object? v) => chat = v is Map ? hallChat(v) : [];

  void seenChat() {
    unread = 0;
    notifyListeners();
  }

  /// My row: my look and whether I study now.
  Future<void> beat({
    required String name,
    required String look,
    required bool on,
  }) async {
    final row = <String, Object?>{
      'n': _cut(name, 40, 'طالب'),
      'k': _cut(look, 12, ''),
      'on': on,
      'at': _seeded ? now : {'.sv': 'timestamp'},
    };
    sent.add(row);
    if (_seeded) {
      members[me] = {...row};
      notifyListeners();
      return;
    }
    if (!inside && _wasInside) return;
    await Auth.instance.putAs('roomHalls/$hid/members/$me', row);
  }

  /// I left the page: I'm no longer at the table (at once, not after
  /// [roomHallStale]).
  Future<void> away({required String name, required String look}) async {
    if (_seeded || !inside) return;
    await Auth.instance.putAs('roomHalls/$hid/members/$me', {
      'n': _cut(name, 40, 'طالب'),
      'k': _cut(look, 12, ''),
      'on': false,
      'at': 0,
    });
  }

  /// Writes [text] to the room; null when sent, or why not.
  Future<String?> send(String text, String name) async {
    final why = hallCheck(text);
    if (why != null) return why.isEmpty ? null : why;
    final t = text.trim();
    final id =
        '${now.toRadixString(36)}${me.length > 4 ? me.substring(0, 4) : me}';
    final msg = <String, Object?>{
      'u': me,
      'n': _cut(name, 40, 'طالب'),
      'm': t,
      'at': _seeded ? now : {'.sv': 'timestamp'},
    };
    if (_seeded) {
      chat = [
        ...chat,
        HallMsg(id: id, uid: me, name: '${msg['n']}', text: t, at: now),
      ];
      notifyListeners();
      return null;
    }
    final ok = await Auth.instance.putAs('roomHalls/$hid/chat/$id', msg);
    if (!ok) return 'ما وصلت الرسالة، حاول مرة ثانية';
    unawaited(_trim());
    return null;
  }

  /// Keeps the chat short: the host clears the oldest past [roomChatKeep],
  /// and anyone clears words older than a day.
  Future<void> _trim() async {
    final a = Auth.instance;
    final old = <HallMsg>[
      if (isHost && chat.length > roomChatKeep)
        ...chat.take(chat.length - roomChatKeep),
      ...chat.where((m) => now - m.at > 86400000),
    ];
    for (final m in old.toSet()) {
      await a.putAs('roomHalls/$hid/chat/${m.id}', null);
    }
  }

  /// The host takes someone out of the room.
  Future<void> remove(String uid) async {
    if (!isHost || uid == me) return;
    if (_seeded) {
      members.remove(uid);
      notifyListeners();
      return;
    }
    await Auth.instance.putAs('roomHalls/$hid/members/$uid', null);
  }

  /// Leaves the room (the last one out takes it away).
  Future<void> leave() async {
    final alone = mates.every((m) => m.uid == me);
    _liveMembers?.close();
    _liveChat?.close();
    if (!_seeded) {
      final a = Auth.instance;
      await a.putAs('roomHalls/$hid/members/$me', null);
      if (alone) await a.putAs('roomHalls/$hid', null);
    }
    await remember(null);
  }

  @override
  void dispose() {
    _liveMembers?.dispose();
    _liveChat?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- lobby

  /// My room's number, from the phone or the account.
  static Future<String?> mine() async {
    final p = await SharedPreferences.getInstance();
    final local = p.getString(roomHallKey);
    if (local != null && local.isNotEmpty) return local;
    final a = Auth.instance;
    if (!a.signedIn) return null;
    try {
      final v = await a.getAs('users/${a.uid}/roomHall');
      if (v is String && RegExp(r'^[0-9]{6}$').hasMatch(v)) {
        await p.setString(roomHallKey, v);
        return v;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> remember(String? hid) async {
    final p = await SharedPreferences.getInstance();
    hid == null
        ? await p.remove(roomHallKey)
        : await p.setString(roomHallKey, hid);
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        await a.putAs('users/${a.uid}/roomHall', hid);
      } catch (_) {}
    }
  }

  /// Makes a big room with me in it; its number, or null.
  static Future<String?> create(String name, String look) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return null;
    final rnd = Random();
    for (var i = 0; i < 4; i++) {
      final hid = '${100000 + rnd.nextInt(900000)}';
      final ok = await a.putAs('roomHalls/$hid', {
        'meta': {
          'host': uid,
          'at': {'.sv': 'timestamp'},
        },
        'members': {
          uid: {
            'n': _cut(name, 40, 'طالب'),
            'k': _cut(look, 12, ''),
            'on': false,
            'at': {'.sv': 'timestamp'},
          },
        },
      });
      if (ok) {
        await remember(hid);
        return hid;
      }
    }
    return null;
  }

  /// Comes into a friend's room; null when in, or why not.
  static Future<String?> join(String hid, String name, String look) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return 'سجّل دخولك أول';
    if (!RegExp(r'^[0-9]{6}$').hasMatch(hid)) return 'رقم الغرفة 6 أرقام';
    final Object? m;
    try {
      m = await a.getAs('roomHalls/$hid/members');
    } catch (_) {
      return 'تأكد من النت وحاول مرة ثانية';
    }
    if (m is! Map || m.isEmpty) return 'ما لكيت هذي الغرفة';
    if (m[uid] is! Map) {
      if (m.length >= roomHallMax) return 'الغرفة مليانة ($roomHallMax كراسي)';
      final ok = await a.putAs('roomHalls/$hid/members/$uid', {
        'n': _cut(name, 40, 'طالب'),
        'k': _cut(look, 12, ''),
        'on': false,
        'at': {'.sv': 'timestamp'},
      });
      if (!ok) return 'ما كدرت أدخل، حاول مرة ثانية';
    }
    await remember(hid);
    return null;
  }

  static String _cut(String s, int max, String empty) {
    final t = s.trim().isEmpty ? empty : s.trim();
    return t.length > max ? t.substring(0, max) : t;
  }
}
