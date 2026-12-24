import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/mdr_voice.dart';
import '../data/mods.dart';
import '../widgets/common.dart';

// غرفة المشرفين (website js/modroom.js): a room for moderators only (the
// entry shows only to a moderator who is on, holds the "room" permission,
// while the admin's room switch is on). 8 mic seats, the people inside, and a
// chat under them; messages are deleted when the room empties. The room's
// manager (permission "roomAdmin") locks the room or a seat, mutes, silences,
// takes someone off a seat, or kicks them out for 5 minutes.
//
//   modRoom/seats/0..7      {u, n, at, m}
//   modRoom/members/{uid}   {n, at, s}
//   modRoom/chat/{id}       {u, n, tx, at}
//   modRoom/state/locked, lockSeat/{n}, muted/{uid}, silenced/{uid},
//   kicked/{uid} = time
//
// The voice: every phone inside talks to every other one over WebRTC
// (data/mdr_voice.dart); sitting on a seat turns the microphone on.

const mdrSeats = 8, mdrMax = 12, mdrStale = 90000;

/// A key that sorts by time (website newKey).
String mdrKey(int now) {
  final r = math.Random();
  final tail = List.generate(
    6,
    (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[r.nextInt(36)],
  ).join();
  return now.toRadixString(36) + tail;
}

/// Who is inside now: members heard from in the last 90 seconds.
List<String> mdrFresh(Map members, int now, {String? except}) => [
  for (final e in members.entries)
    if (e.key != except &&
        e.value is Map &&
        now - ((e.value as Map)['at'] is num ? (e.value as Map)['at'] : 0) <
            mdrStale)
      '${e.key}',
];

/// Why I may not come in, or null (website _mdrEnter).
String? mdrEnterBlock({
  required Map members,
  required Map state,
  required Object? kickedAt,
  required String uid,
  required bool roomAdmin,
  required int now,
}) {
  if (kickedAt is num && now - kickedAt < 300000) {
    return 'انطردت من الغرفة، انتظر 5 دقايق وارجع';
  }
  if (state['locked'] == true && members[uid] == null && !roomAdmin) {
    return 'الغرفة مقفولة من مشرف الغرفة';
  }
  if (mdrFresh(members, now, except: uid).length >= mdrMax - 1) {
    return 'الغرفة ممتلئة';
  }
  return null;
}

/// The chat in time order, the last 100.
List<Map> mdrChat(Object? v) {
  if (v is! Map) return [];
  final keys = v.keys.map((k) => '$k').toList()..sort();
  return [
    for (final k in keys.skip(math.max(0, keys.length - 100)))
      if (v[k] is Map) {...(v[k] as Map), 'id': k},
  ];
}

const _colors = [
  Color(0xFF16A34A),
  Color(0xFF0D9488),
  Color(0xFF2563EB),
  Color(0xFF7C3AED),
  Color(0xFFDB2777),
  Color(0xFFEA580C),
  Color(0xFFCA8A04),
  Color(0xFF0891B2),
];
Color mdrColor(String uid) {
  var h = 0;
  for (final c in uid.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return _colors[h % _colors.length];
}

class ModRoomPage extends StatefulWidget {
  const ModRoomPage({super.key});
  @override
  State<ModRoomPage> createState() => _ModRoomPageState();
}

class _ModRoomPageState extends State<ModRoomPage> {
  final a = Auth.instance;
  final input = TextEditingController();
  final scroll = ScrollController();
  String get uid => a.uid ?? '';
  String name = 'مشرف', stuNum = '';
  final sid = DateTime.now().millisecondsSinceEpoch;
  Map members = {}, seats = {}, state = {}, lockSeat = {};
  Map muted = {}, silenced = {};
  List<Map> chat = [];
  bool entered = false, joined = false, busy = true, gone = false;
  String? error;
  Timer? _poll, _beat;
  MdrVoice? voice;

  /// My seat (null: listening only), my own mute, and the speaker off.
  int? seat;
  bool myMuted = false, deaf = false;
  int _satAt = 0;

  bool get adm => ModStore.instance.can('roomAdmin');
  int get now => DateTime.now().millisecondsSinceEpoch;
  static const _sv = {'.sv': 'timestamp'};

  @override
  void initState() {
    super.initState();
    _enter();
  }

  void _toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _enter() async {
    if (!ModStore.instance.roomOk) {
      setState(() {
        busy = false;
        error = 'الغرفة مو متاحة لك هسه';
      });
      return;
    }
    try {
      final r = await Future.wait([
        a.getAs('modRoom/members'),
        a.getAs('modRoom/state'),
        a.getAs('modRoom/kicked/$uid'),
        a.getAs('users/$uid'),
      ]);
      final mem = r[0] is Map ? r[0] as Map : {};
      final st = r[1] is Map ? r[1] as Map : {};
      if (r[3] is Map) {
        final u = r[3] as Map;
        final n = '${u['fullName'] ?? ''}'.trim();
        if (n.isNotEmpty) name = n.length > 40 ? n.substring(0, 40) : n;
        stuNum = '${u['studentNumber'] ?? ''}';
      }
      final why = mdrEnterBlock(
        members: mem,
        state: st,
        kickedAt: r[2],
        uid: uid,
        roomAdmin: adm,
        now: now,
      );
      if (why != null) throw why;
      final fresh = mdrFresh(mem, now, except: uid);
      if (fresh.isEmpty) {
        // nobody else is here: whatever was left from before goes
        final sv = await a.getAs('modRoom/seats').catchError((_) => null);
        await a.patchAs('', {
          'modRoom/chat': null,
          if (sv is Map)
            for (final k in sv.keys)
              if (sv[k] is Map && (sv[k] as Map)['u'] != uid)
                'modRoom/seats/$k': null,
          for (final u in mem.keys)
            if (u != uid) 'modRoom/members/$u': null,
        });
      }
      final ok = await a.putAs('modRoom/members/$uid', {
        'n': name,
        'at': _sv,
        's': sid,
      });
      if (!ok) throw 'ما كدرت أدخل الغرفة، تأكد من النت';
      entered = true;
      voice = MdrVoice(uid, sid)..addListener(_repaint);
      unawaited(voice!.start().then((_) => _voiceSync()));
      _beat = Timer.periodic(const Duration(seconds: 25), (_) => _heartbeat());
      await _refresh();
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
      if (mounted) setState(() => busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = e is String ? e : 'ما كدرت أدخل الغرفة، تأكد من النت';
      });
    }
  }

  Future<void> _heartbeat() async {
    if (!entered) return;
    final mine = _mySeat;
    unawaited(
      a.patchAs('', {
        'modRoom/members/$uid/at': _sv,
        if (mine != null) 'modRoom/seats/$mine/at': _sv,
      }),
    );
    // a ghost (a phone that died without telling) is cleared by whoever sees it
    final t = now;
    for (final u in members.keys) {
      final m = members[u];
      if (u != uid && m is Map && t - ((m['at'] as num?) ?? 0) > mdrStale) {
        unawaited(a.putAs('modRoom/members/$u', null));
      }
    }
    for (final k in seats.keys) {
      final s = seats[k];
      if (s is Map &&
          s['u'] != uid &&
          t - ((s['at'] as num?) ?? 0) > mdrStale) {
        unawaited(a.putAs('modRoom/seats/$k', null));
      }
    }
  }

  String? get _mySeat {
    for (final k in seats.keys) {
      final s = seats[k];
      if (s is Map && s['u'] == uid) return '$k';
    }
    return null;
  }

  Future<void> _refresh() async {
    if (gone) return;
    try {
      final r = await Future.wait([
        a.getAs('modRoom/members'),
        a.getAs('modRoom/seats'),
        a.getAs('modRoom/chat'),
        a.getAs('modRoom/state'),
        a.getAs('modRoom/lockSeat'),
        a.getAs('modRoom/muted'),
        a.getAs('modRoom/silenced'),
        a.getAs('modRoom/cfg/on'),
      ]);
      if (!mounted || gone) return;
      if (r[7] != true) {
        _toast('الإدارة سكّرت الغرفة');
        _leave();
        return;
      }
      Map m(Object? v) => v is Map ? v : {};
      final mem = m(r[0]);
      if (joined && mem[uid] == null) {
        _toast('طلعوك من الغرفة');
        _leave();
        return;
      }
      final before = chat.length;
      setState(() {
        members = mem;
        joined = mem[uid] != null;
        seats = r[1] is List
            ? {
                for (var i = 0; i < (r[1] as List).length; i++)
                  if ((r[1] as List)[i] != null) '$i': (r[1] as List)[i],
              }
            : m(r[1]);
        chat = mdrChat(r[2]);
        state = m(r[3]);
        lockSeat = r[4] is List
            ? {
                for (var i = 0; i < (r[4] as List).length; i++)
                  if ((r[4] as List)[i] == true) '$i': true,
              }
            : m(r[4]);
        muted = m(r[5]);
        silenced = m(r[6]);
      });
      if (chat.length != before) _toBottom();
      _seatCheck();
      _voiceSync();
    } catch (e) {
      // the permission was taken away (or the switch turned off)
      final s = '$e';
      if ((s.contains(' 401') || s.contains(' 403')) && mounted && !gone) {
        _toast('الغرفة مو متاحة لك هسه');
        _leave();
      }
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  void _leave() {
    _teardown();
    if (mounted) Navigator.of(context).maybePop();
  }

  void _repaint() {
    if (mounted && !gone) setState(() {});
  }

  /// The voice follows who is inside, and whom this phone may play.
  void _voiceSync() {
    final v = voice;
    if (v == null || gone) return;
    v.members(members, mdrFresh(members, now));
    v.setHeard(
      deaf: deaf,
      off: {
        for (final e in muted.entries)
          if (e.value == true) '${e.key}',
        for (final e in silenced.entries)
          if (e.value == true) '${e.key}',
      },
    );
    v.setMuted(_meMuted);
  }

  bool get _meMuted => myMuted || muted[uid] == true;

  /// What the manager did to me: a silence or a removed seat takes my mic.
  void _seatCheck() {
    if (seat == null) return;
    final mine = seats['$seat'];
    if (silenced[uid] == true) {
      voice?.micOff();
      seat = null;
      _toast('مشرف الغرفة سكّتك');
    } else if ((mine is! Map || mine['u'] != uid) && now - _satAt > 6000) {
      voice?.micOff();
      seat = null;
      _toast('انشال مقعدك');
    }
  }

  /// Takes a mic seat (or moves to another one) and starts the microphone.
  Future<void> _sit(int n) async {
    if (seat == n || voice == null) return;
    if (silenced[uid] == true) {
      _toast('مشرف الغرفة سكّتك');
      return;
    }
    if (lockSeat['$n'] == true) {
      _toast('هذا المقعد مقفول');
      return;
    }
    final s = seats['$n'];
    if (s is Map && s['u'] != uid) {
      _toast('المقعد محجوز');
      return;
    }
    final on = await voice!.micOn(_meMuted);
    if (!on || gone) return;
    final old = seat;
    final ok = await a.patchAs('', {
      'modRoom/seats/$n': {'u': uid, 'n': name, 'at': _sv, 'm': myMuted},
      if (old != null) 'modRoom/seats/$old': null,
    });
    if (!ok) {
      if (seat == null) voice?.micOff();
      _toast('ما كدرت أجلس، المقعد انحجز أو انقفل');
      return;
    }
    seat = n;
    _satAt = now;
    seats = {
      ...seats,
      '$n': {'u': uid, 'n': name, 'at': now, 'm': myMuted},
    }..remove(old == null ? '-' : '$old');
    _repaint();
  }

  void _stand() {
    final n = seat;
    if (n == null) return;
    seat = null;
    voice?.micOff();
    final s = seats['$n'];
    if (s is Map && s['u'] == uid) {
      unawaited(a.putAs('modRoom/seats/$n', null).then((_) => _refresh()));
    }
    _repaint();
  }

  void _mute() {
    if (seat == null) {
      for (var i = 0; i < mdrSeats; i++) {
        if (seats['$i'] == null && lockSeat['$i'] != true) {
          _sit(i);
          return;
        }
      }
      _toast('كل المقاعد ممتلية');
      return;
    }
    if (muted[uid] == true) {
      _toast('مشرف الغرفة كتم مايكك');
      return;
    }
    myMuted = !myMuted;
    voice?.setMuted(_meMuted);
    unawaited(a.putAs('modRoom/seats/$seat/m', myMuted));
    _repaint();
  }

  void _deaf() {
    deaf = !deaf;
    _voiceSync();
    _repaint();
  }

  void _teardown() {
    if (gone) return;
    gone = true;
    _poll?.cancel();
    _beat?.cancel();
    voice?.close();
    voice?.removeListener(_repaint);
    if (!entered) return;
    final mine = _mySeat;
    final me = uid;
    unawaited(() async {
      await a.patchAs('', {
        'modRoom/members/$me': null,
        if (mine != null) 'modRoom/seats/$mine': null,
      });
      // the last one out clears the chat
      try {
        final v = await a.getAs('modRoom/members');
        if (mdrFresh(v is Map ? v : {}, now, except: me).isEmpty) {
          await a.putAs('modRoom/chat', null);
        }
      } catch (_) {}
    }());
  }

  @override
  void dispose() {
    _teardown();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final tx = input.text.trim();
    if (tx.isEmpty) return;
    input.clear();
    final ok = await a.putAs('modRoom/chat/${mdrKey(now)}', {
      'u': uid,
      'n': name,
      'tx': tx.length > 300 ? tx.substring(0, 300) : tx,
      'at': _sv,
    });
    if (!ok) {
      input.text = tx;
      _toast('ما انرسلت الرسالة');
    } else {
      unawaited(_refresh());
    }
  }

  String _nameOf(String u) {
    final m = members[u];
    if (m is Map && m['n'] != null) return '${m['n']}';
    for (final s in seats.values) {
      if (s is Map && s['u'] == u) return '${s['n'] ?? ''}';
    }
    return '';
  }

  Map<String, dynamic> _log(String k, Map<String, dynamic> extra) => {
    'auditLog/${now}_${mdrKey(0).substring(1, 5)}': {
      'at': _sv,
      'k': k,
      'by': {'t': 'mod', 'u': uid, 'n': name, 'num': stuNum},
      ...extra,
    },
  };

  /// The room manager's orders (website mdrAct).
  Future<void> _act(String kind, {String? who, int? n}) async {
    if (!adm) return;
    String? seatOf(String u) {
      for (final k in seats.keys) {
        final s = seats[k];
        if (s is Map && s['u'] == u) return '$k';
      }
      return null;
    }

    Map<String, dynamic> up;
    Map<String, dynamic> log = {};
    switch (kind) {
      case 'mute':
        final on = muted[who] != true;
        up = {'modRoom/muted/$who': on ? true : null};
        log = _log('roomMute', {'uid': who, 'name': _nameOf(who!), 'v': on});
      case 'silence':
        final on = silenced[who] != true, k = seatOf(who!);
        up = {
          'modRoom/silenced/$who': on ? true : null,
          if (on && k != null) 'modRoom/seats/$k': null,
        };
        log = _log('roomSilence', {'uid': who, 'name': _nameOf(who), 'v': on});
      case 'stand':
        final k = seatOf(who!);
        if (k == null) return;
        up = {'modRoom/seats/$k': null};
      case 'kick':
        final k = seatOf(who!);
        up = {
          'modRoom/members/$who': null,
          'modRoom/kicked/$who': _sv,
          if (k != null) 'modRoom/seats/$k': null,
        };
        log = _log('roomKick', {'uid': who, 'name': _nameOf(who)});
      case 'lockseat':
        final on = lockSeat['$n'] != true;
        up = {'modRoom/lockSeat/$n': on ? true : null};
        log = _log('seatLock', {'seat': n! + 1, 'v': on});
      case 'lockroom':
        final on = state['locked'] != true;
        up = {'modRoom/state/locked': on};
        log = _log('roomLock', {'v': on});
      default:
        return;
    }
    final ok = await a.patchAs('', up);
    if (!ok) {
      _toast('ما تنفذ الأمر، صلاحيتك مطفية أو انقطع النت');
      return;
    }
    if (log.isNotEmpty) unawaited(a.patchAs('', log));
    if (kind == 'lockroom') {
      _toast(
        state['locked'] != true
            ? 'انقفلت الغرفة، محد جديد يدخل'
            : 'انفتحت الغرفة',
      );
    }
    unawaited(_refresh());
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final t = now;
    final inside = mdrFresh(members, t);
    final talking = seats.values
        .where((s) => s is Map && t - ((s['at'] as num?) ?? 0) < mdrStale)
        .length;
    final locked = state['locked'] == true;
    return Scaffold(
      backgroundColor: const Color(0xFF14161F),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1C1F2B),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified_user, size: 18, color: AppColors.copper),
                SizedBox(width: 6),
                Text('غرفة المشرفين'),
              ],
            ),
            if (entered)
              Text(
                '${locked ? 'مقفولة • ' : ''}${inside.length} داخل الغرفة • '
                '$talking على المايك',
                style: const TextStyle(fontSize: 11.5, color: Colors.white60),
              ),
          ],
        ),
        actions: [
          if (entered && adm)
            IconButton(
              tooltip: locked ? 'افتح الغرفة' : 'اقفل الغرفة',
              onPressed: () => _act('lockroom'),
              icon: Icon(
                locked ? Icons.lock : Icons.lock_open,
                color: locked ? AppColors.copper : null,
              ),
            ),
          if (entered)
            TextButton.icon(
              onPressed: _membersSheet,
              icon: const Icon(Icons.group, color: Colors.white),
              label: Text(
                '${inside.length}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 15),
                ),
              ),
            )
          : Column(
              children: [
                _seatGrid(t),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock, size: 14, color: Colors.white54),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'هذي الغرفة لمشرفين أكـادمي السادس بس. الرسائل تنمسح '
                          'لمن تفرغ الغرفة.',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _chatList()),
                _bar(),
              ],
            ),
    );
  }

  Widget _seatGrid(int t) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
    child: GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: .82,
      children: [for (var n = 0; n < mdrSeats; n++) _seat(n, t)],
    ),
  );

  Widget _seat(int n, int t) {
    final s = seats['$n'];
    final live = s is Map && t - ((s['at'] as num?) ?? 0) < mdrStale * 2;
    final lockedSeat = lockSeat['$n'] == true;
    Widget circle;
    String label;
    if (!live) {
      circle = CircleAvatar(
        radius: 27,
        backgroundColor: Colors.white10,
        child: AkIcon(
          lockedSeat ? Icons.lock : Icons.mic_none,
          color: Colors.white38,
        ),
      );
      label = '${n + 1}';
    } else {
      final u = '${s['u']}';
      final me = u == uid;
      final isMuted = me ? _meMuted : (s['m'] == true || muted[u] == true);
      final nm = '${s['n'] ?? ''}'.trim();
      final talk =
          !isMuted &&
          silenced[u] != true &&
          (voice?.talking(u) ?? false) &&
          (!me || !_meMuted);
      circle = Stack(
        clipBehavior: Clip.none,
        children: [
          if (talk)
            Positioned(
              left: -4,
              top: -4,
              right: -4,
              bottom: -4,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.copperLight, width: 3),
                ),
              ),
            ),
          CircleAvatar(
            radius: 27,
            backgroundColor: mdrColor(u),
            child: Text(
              nm.isEmpty ? 'م' : nm.characters.first,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 20,
              ),
            ),
          ),
          if (isMuted)
            const Positioned(
              bottom: -2,
              left: -2,
              child: CircleAvatar(
                radius: 10,
                backgroundColor: AppColors.red,
                child: Icon(Icons.mic_off, size: 12, color: Colors.white),
              ),
            ),
        ],
      );
      label = me ? 'أنت' : nm;
    }
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _seatTap(n, live ? s : null),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          circle,
          const SizedBox(height: 5),
          FullText(
            label,
            maxLines: 1,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  void _sheet(List<Widget> children) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );

  Widget _opt(IconData ic, String t, VoidCallback f, {Color? color}) =>
      ListTile(
        leading: AkIcon(ic, color: color),
        title: Text(t, style: TextStyle(color: color)),
        onTap: () {
          Navigator.of(context).pop();
          f();
        },
      );

  void _seatTap(int n, Map? s) {
    final lockedSeat = lockSeat['$n'] == true;
    if (s == null) {
      _sheet([
        Text(
          'المقعد ${n + 1}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 6),
        if (lockedSeat)
          const Text(
            'هذا المقعد مقفول من مشرف الغرفة.',
            style: TextStyle(color: AppColors.muted),
          )
        else if (silenced[uid] == true)
          const Text(
            'مشرف الغرفة سكّتك، ما تكدر تتكلم هسه.',
            style: TextStyle(color: AppColors.muted),
          )
        else
          _opt(
            Icons.mic,
            seat != null ? 'انتقل لهذا المقعد وتكلم' : 'اجلس هنا وتكلم',
            () => _sit(n),
            color: AppColors.green,
          ),
        if (adm)
          _opt(
            lockedSeat ? Icons.lock_open : Icons.lock,
            lockedSeat ? 'افتح المقعد' : 'اقفل المقعد',
            () => _act('lockseat', n: n),
          ),
      ]);
      return;
    }
    final u = '${s['u']}';
    if (u == uid) {
      _sheet([
        Text(
          'مقعدك (${n + 1})',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        if (muted[uid] == true)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('مشرف الغرفة كتم مايكك.'),
          )
        else
          _opt(
            myMuted ? Icons.mic : Icons.mic_off,
            myMuted ? 'شغّل المايك' : 'اكتم المايك',
            _mute,
          ),
        _opt(Icons.logout, 'انزل من المقعد (أسمع بس)', () {
          if (seat == n) {
            _stand();
          } else {
            unawaited(
              a.putAs('modRoom/seats/$n', null).then((_) => _refresh()),
            );
          }
        }),
      ]);
      return;
    }
    _sheet([
      Text(
        '${s['n'] ?? ''}',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
      Text(
        'على المقعد ${n + 1}${(s['m'] == true || muted[u] == true) ? ' • مكتوم' : ''}',
        style: const TextStyle(color: AppColors.muted),
      ),
      if (adm) ...[
        _opt(
          muted[u] == true ? Icons.mic : Icons.mic_off,
          muted[u] == true ? 'فك الكتم عنه' : 'اكتم مايكه',
          () => _act('mute', who: u),
        ),
        _opt(
          Icons.volume_off,
          'سكّته (ينزل من المقعد وما يتكلم ولا يكتب)',
          () => _act('silence', who: u),
          color: AppColors.copper,
        ),
        _opt(
          Icons.vertical_align_bottom,
          'نزّله من المقعد',
          () => _act('stand', who: u),
        ),
        _opt(
          Icons.person_remove,
          'اطرده من الغرفة',
          () => _act('kick', who: u),
          color: AppColors.red,
        ),
      ] else
        const Padding(padding: EdgeInsets.all(8), child: Text('المقعد محجوز.')),
    ]);
  }

  void _membersSheet() {
    final t = now;
    final list = mdrFresh(members, t);
    _sheet([
      Text(
        'المتواجدون (${list.length})',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
      const SizedBox(height: 6),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final u in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: mdrColor(u),
                  child: Text(
                    _nameOf(u).trim().isEmpty
                        ? 'م'
                        : _nameOf(u).trim().characters.first,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                title: Text(
                  '${u == uid ? 'أنت' : _nameOf(u)}'
                  '${silenced[u] == true
                      ? ' (مسكّت)'
                      : muted[u] == true
                      ? ' (مكتوم)'
                      : ''}',
                ),
                trailing: adm && u != uid
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'كتم',
                            onPressed: () {
                              Navigator.pop(context);
                              _act('mute', who: u);
                            },
                            icon: AkIcon(
                              muted[u] == true ? Icons.mic : Icons.mic_off,
                            ),
                          ),
                          IconButton(
                            tooltip: 'إسكات',
                            onPressed: () {
                              Navigator.pop(context);
                              _act('silence', who: u);
                            },
                            icon: AkIcon(
                              silenced[u] == true
                                  ? Icons.volume_up
                                  : Icons.volume_off,
                            ),
                          ),
                          IconButton(
                            tooltip: 'طرد',
                            onPressed: () {
                              Navigator.pop(context);
                              _act('kick', who: u);
                            },
                            icon: const Icon(
                              Icons.person_remove,
                              color: AppColors.red,
                            ),
                          ),
                        ],
                      )
                    : null,
              ),
          ],
        ),
      ),
    ]);
  }

  Widget _chatList() => chat.isEmpty
      ? const Center(
          child: Text(
            'ابدأ النقاش، اكتب أول رسالة',
            style: TextStyle(color: Colors.white38),
          ),
        )
      : ListView.builder(
          controller: scroll,
          padding: const EdgeInsets.all(12),
          itemCount: chat.length,
          itemBuilder: (_, i) {
            final m = chat[i];
            final me = m['u'] == uid;
            return Align(
              alignment: me
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                constraints: const BoxConstraints(maxWidth: 300),
                decoration: BoxDecoration(
                  color: me ? AppColors.green : Colors.white12,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me ? 'أنت' : '${m['n'] ?? ''}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: me ? Colors.white70 : mdrColor('${m['u']}'),
                      ),
                    ),
                    Text(
                      '${m['tx'] ?? ''}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            );
          },
        );

  Widget _bar() {
    final sl = silenced[uid] == true;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        color: const Color(0xFF1C1F2B),
        child: Row(
          children: [
            IconButton(
              tooltip: seat == null
                  ? 'اجلس وتكلم'
                  : _meMuted
                  ? 'شغّل المايك'
                  : 'اكتم المايك',
              onPressed: _mute,
              style: IconButton.styleFrom(
                backgroundColor: seat == null
                    ? Colors.white10
                    : _meMuted
                    ? AppColors.red
                    : AppColors.green,
              ),
              icon: AkIcon(
                seat != null && _meMuted ? Icons.mic_off : Icons.mic,
                color: Colors.white,
              ),
            ),
            IconButton(
              tooltip: 'الصوت',
              onPressed: _deaf,
              style: IconButton.styleFrom(
                backgroundColor: deaf ? AppColors.red : Colors.white10,
              ),
              icon: AkIcon(
                deaf ? Icons.volume_off : Icons.volume_up,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: TextField(
                controller: input,
                enabled: !sl,
                maxLength: 300,
                style: const TextStyle(color: Colors.white),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: sl ? 'مشرف الغرفة سكّتك' : 'اكتب رسالة...',
                  hintStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: Colors.white10,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              onPressed: sl ? null : _send,
              icon: const AkIcon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}
