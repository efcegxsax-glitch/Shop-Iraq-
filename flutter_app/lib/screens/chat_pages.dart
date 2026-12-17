import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/calls.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import 'account_pages.dart';
import 'ytroom_page.dart' show yrJoin;
import 'friends_page.dart';

// Private chats, the same database layout as the website (js/chat.js):
// privateChats/{chat}/{messages, deletedFor, readReceipts, cleared},
// userChats/{uid}/{other}. chat id = the two uids sorted, joined with "_".

String chatIdOf(String a, String b) => ([a, b]..sort()).join('_');

const _kindLabel = {
  'image': 'صورة',
  'voice': 'رسالة صوتية',
  'file': 'ملف',
  'call': 'مكالمة صوتية',
  'room': 'دعوة لغرفة دراسة',
};

/// Same word list and word-boundary rule as the website's filterBadWords
const _badWords = [
  'كلب', 'حمار', 'غبي', 'احمق', 'أحمق', 'خرا', 'خره', 'قحبة', 'قحبه', 'عاهرة',
  'عاهره', 'كس', 'كسم', 'طيز', 'زبي', 'زبك', 'نيك', 'ناك', 'منيك', 'شرموط',
  'شرموطة', 'شرموطه', 'لوطي', 'خول', 'متناك', 'ابن كلب', 'ابن الكلب', 'يلعن',
  'لعنة', 'وسخ', 'زفت', 'حقير', 'تافه', 'خنيث', 'عرص', 'منيوك', 'fuck', 'shit',
  'bitch', 'asshole', 'dick', 'pussy', 'porn', 'whore', 'slut', 'cunt', //
];

({String clean, bool filtered}) filterBadWords(String text) {
  var result = text;
  var filtered = false;
  const letter = r'؀-ۿݐ-ݿa-zA-Z0-9';
  for (final w in _badWords) {
    final re = RegExp(
      '(^|[^$letter])(${RegExp.escape(w)})(?![$letter])',
      caseSensitive: false,
    );
    result = result.replaceAllMapped(re, (m) {
      filtered = true;
      return '${m[1]}${'*' * m[2]!.length}';
    });
  }
  return (clean: result, filtered: filtered);
}

String _preview(Map m) {
  final t = '${m['type'] ?? 'text'}';
  if (t == 'text') {
    final s = '${m['text'] ?? ''}';
    return s.length > 120 ? s.substring(0, 120) : s;
  }
  if (t == 'file') return 'ملف: ${m['fileName'] ?? 'PDF'}';
  if (t == 'call') {
    final st = '${m['st'] ?? ''}';
    final dur = (m['dur'] as num?)?.toInt() ?? 0;
    return st == 'done'
        ? 'مكالمة صوتية ${callClock(dur)}'
        : const {
                'no': 'مكالمة مرفوضة',
                'busy': 'مكالمة (مشغول)',
                'cancel': 'مكالمة ملغية',
              }[st] ??
              'مكالمة فائتة';
  }
  return _kindLabel[t] ?? 'مرفق';
}

String _clock(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${arabicDigits(h)}:${arabicDigits(d.minute.toString().padLeft(2, '0'))} ${d.hour < 12 ? 'ص' : 'م'}';
}

String liteImg(String v) =>
    v.startsWith('data:image') && v.length > 9000 ? '' : v;

/// The signed-in student's own name/photo/number, needed when sending
class MyProfile {
  static Map? _cache;
  static String? _for;
  static Future<Map> get() async {
    final uid = Auth.instance.uid;
    if (_cache != null && _for == uid) return _cache!;
    final u = await Auth.instance.readMine('users/$uid');
    _cache = u is Map ? u : const {};
    _for = uid;
    return _cache!;
  }
}

// ---------------------------------------------------------------------------
// Conversations list
// ---------------------------------------------------------------------------

class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  List<Map> _chats = [];
  bool _loading = true;
  String? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await Auth.instance.getAs('userChats/${Auth.instance.uid}');
      final list = <Map>[];
      if (v is Map) {
        v.forEach((k, e) {
          if (e is Map && e['otherUid'] != null && e['lastAt'] != null) {
            list.add(e);
          }
        });
      }
      int at(Map e) => (e['lastAt'] as num?)?.toInt() ?? 0;
      list.sort((a, b) {
        final p = (b['pinned'] == true ? 1 : 0) - (a['pinned'] == true ? 1 : 0);
        return p != 0 ? p : at(b).compareTo(at(a));
      });
      if (!mounted) return;
      setState(() {
        _chats = list;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل المحادثات، تحقق من النت';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'الرسائل',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'محادثة جديدة',
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const FriendsPage())),
            icon: const Icon(Icons.edit_square),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            color: AppColors.green,
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.green),
                    ),
                  )
                else if (_error != null && _chats.isEmpty)
                  EmptyState(icon: Icons.wifi_off_rounded, text: _error!)
                else if (_chats.isEmpty)
                  const EmptyState(
                    icon: Icons.chat_bubble_outline,
                    text: 'ما عندك محادثات بعد\nتكدر تراسل أصدقائك من الموقع أو من هنا',
                  )
                else
                  for (final c in _chats) _chatRow(c),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chatRow(Map c) {
    final name = '${c['otherName'] ?? ''}'.isEmpty
        ? 'طالب'
        : '${c['otherName']}';
    final unread = c['unread'] == true;
    final at = (c['lastAt'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: cardDecoration(radius: 16),
      child: ListTile(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatThreadPage(
                otherUid: '${c['otherUid']}',
                otherName: name,
                otherAvatar: '${c['otherAvatar'] ?? ''}',
                otherStudentNumber: '${c['otherStudentNumber'] ?? ''}',
              ),
            ),
          );
          _load();
        },
        leading: Avatar(src: '${c['otherAvatar'] ?? ''}', name: name),
        title: Row(
          children: [
            if (c['pinned'] == true)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.push_pin, size: 14, color: AppColors.muted),
              ),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: unread ? FontWeight.w800 : FontWeight.w700,
                ),
              ),
            ),
            Text(
              at > 0 ? timeAgo(DateTime.fromMillisecondsSinceEpoch(at)) : '',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
        subtitle: Row(
          children: [
            Expanded(
              child: Text(
                '${c['lastMessage'] ?? ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: unread ? AppColors.text : AppColors.muted,
                  fontWeight: unread ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
            if (unread)
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.copper,
                  shape: BoxShape.circle,
                ),
              ),
            if (c['muted'] == true)
              const Icon(Icons.volume_off, size: 14, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// One conversation
// ---------------------------------------------------------------------------

class _Msg {
  final int id;
  final Map raw;
  String state; // '' (on the server) | sending | failed
  _Msg(this.id, this.raw, [this.state = '']);
  String get from => '${raw['from'] ?? ''}';
}

class ChatThreadPage extends StatefulWidget {
  final String otherUid;
  final String otherName;
  final String otherAvatar;
  final String otherStudentNumber;
  const ChatThreadPage({
    super.key,
    required this.otherUid,
    required this.otherName,
    required this.otherAvatar,
    this.otherStudentNumber = '',
  });

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final String _me = Auth.instance.uid!;
  late final String _chat = chatIdOf(_me, widget.otherUid);

  final Map<int, _Msg> _server = {};
  final Map<int, _Msg> _outbox = {};
  Map _deletedFor = {};
  int _clearAt = 0;
  int _readAt = 0;
  bool _blockedByOther = false;
  bool _loaded = false;
  int _lastId = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final a = Auth.instance;
    final r = await Future.wait([
      a.getAs('chatClearedAt/$_me/${widget.otherUid}').catchError((_) => null),
      a.getAs('privateChats/$_chat/cleared/$_me').catchError((_) => null),
      a.getAs('blockedUsers/${widget.otherUid}/$_me').catchError((_) => null),
    ]);
    _clearAt = [
      (r[0] as num?)?.toInt() ?? 0,
      (r[1] as num?)?.toInt() ?? 0,
    ].reduce((x, y) => x > y ? x : y);
    _blockedByOther = r[2] != null;
    await _refresh(first: true);
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  Future<void> _refresh({bool first = false}) async {
    final a = Auth.instance;
    try {
      final r = await Future.wait([
        a.getAs(
          'privateChats/$_chat/messages',
          query: {'orderBy': '"\$key"', 'limitToLast': '60'},
        ),
        a.getAs('privateChats/$_chat/deletedFor/$_me').catchError((_) => null),
        a
            .getAs('privateChats/$_chat/readReceipts/${widget.otherUid}')
            .catchError((_) => null),
      ]);
      final msgs = r[0];
      final before = _server.length;
      final lastBefore = _server.isEmpty
          ? 0
          : _server.keys.reduce((x, y) => x > y ? x : y);
      _server.clear();
      if (msgs is Map) {
        msgs.forEach((k, v) {
          final id = int.tryParse('$k');
          if (id != null && v is Map) _server[id] = _Msg(id, v);
        });
      }
      // a message that reached the server is no longer pending
      _outbox.removeWhere((id, _) => _server.containsKey(id));
      _deletedFor = r[1] is Map ? r[1] as Map : {};
      _readAt = (r[2] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      final lastNow = _server.isEmpty
          ? 0
          : _server.keys.reduce((x, y) => x > y ? x : y);
      setState(() => _loaded = true);
      if (first || _server.length != before || lastNow != lastBefore) {
        _markRead();
        _toBottom();
      }
    } catch (_) {
      if (mounted && !_loaded) setState(() => _loaded = true);
    }
  }

  List<_Msg> get _visible {
    final all = <int, _Msg>{..._server, ..._outbox};
    final list = all.values.where((m) {
      final at = (m.raw['createdAt'] as num?)?.toInt() ?? m.id;
      return (_clearAt == 0 || at > _clearAt) && _deletedFor['${m.id}'] != true;
    }).toList()..sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _markRead() async {
    final a = Auth.instance;
    final last = _visible.isEmpty ? null : _visible.last;
    if (last == null || last.from == _me) return;
    // only an existing conversation gets its flag changed
    final entry = await a
        .getAs('userChats/$_me/${widget.otherUid}/unread')
        .catchError((_) => null);
    if (entry == true) {
      await a.patchAs('userChats/$_me/${widget.otherUid}', {'unread': false});
    }
    await a.putAs(
      'privateChats/$_chat/readReceipts/$_me',
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> _sendText() async {
    final raw = _input.text.trim();
    if (raw.isEmpty) return;
    if (_blockedByOther) {
      _toast('لا يمكنك مراسلة هذا المستخدم');
      return;
    }
    final f = filterBadWords(raw);
    if (f.filtered) _toast('تم حذف كلمات غير لائقة من رسالتك');
    _input.clear();
    final text = f.clean.length > 4000 ? f.clean.substring(0, 4000) : f.clean;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = _lastId = now > _lastId ? now : _lastId + 1;
    final payload = {
      'id': id,
      'from': _me,
      'to': widget.otherUid,
      'createdAt': id,
      'text': text,
    };
    setState(() => _outbox[id] = _Msg(id, payload, 'sending'));
    _toBottom();
    await _write(id);
  }

  Future<void> _write(int id) async {
    final o = _outbox[id];
    if (o == null) return;
    setState(() => o.state = 'sending');
    final me = await MyProfile.get();
    final pv = _preview(o.raw);
    final other = widget.otherUid;
    final mine = <String, dynamic>{
      'otherUid': other,
      'lastMessage': pv,
      'lastAt': id,
      'unread': false,
      if (widget.otherName.isNotEmpty && widget.otherName != 'طالب')
        'otherName': widget.otherName,
      if (liteImg(widget.otherAvatar).isNotEmpty)
        'otherAvatar': liteImg(widget.otherAvatar),
      if (widget.otherStudentNumber.isNotEmpty)
        'otherStudentNumber': widget.otherStudentNumber,
    };
    final theirs = <String, dynamic>{
      'otherUid': _me,
      'otherName': '${me['fullName'] ?? ''}'.isEmpty
          ? 'طالب'
          : '${me['fullName']}',
      'otherAvatar': liteImg('${me['avatar'] ?? ''}'),
      'otherStudentNumber': '${me['studentNumber'] ?? ''}',
      'lastMessage': pv,
      'lastAt': id,
      'unread': true,
    };
    final u = <String, dynamic>{'privateChats/$_chat/messages/$id': o.raw};
    mine.forEach((k, v) => u['userChats/$_me/$other/$k'] = v);
    theirs.forEach((k, v) => u['userChats/$other/$_me/$k'] = v);
    final ok = await Auth.instance.patchAs('', u);
    if (!mounted) return;
    if (ok) {
      Auth.instance.notifyPush('msg', other, id);
      _refresh();
    } else {
      setState(() => o.state = 'failed');
    }
  }

  void _toast(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    return McChatGuard(
      onLeave: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.green,
          titleSpacing: 0,
          title: Row(
            children: [
              Avatar(src: widget.otherAvatar, name: widget.otherName, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.otherName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (!_blockedByOther)
              IconButton(
                tooltip: 'مكالمة صوتية',
                onPressed: () => Calls.instance.call(
                  widget.otherUid,
                  widget.otherName,
                  widget.otherAvatar,
                ),
                icon: const Icon(Icons.call_outlined),
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Expanded(
                  child: !_loaded
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.green,
                          ),
                        )
                      : list.isEmpty
                      ? const EmptyState(
                          icon: Icons.waving_hand_outlined,
                          text: 'ابدأ المحادثة بسلام 👋',
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                          itemCount: list.length,
                          itemBuilder: (_, i) => _bubble(
                            list[i],
                            i == 0 || !_sameDay(list[i - 1].id, list[i].id),
                          ),
                        ),
                ),
                if (_blockedByOther)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    color: AppColors.alertBg,
                    child: const Text(
                      'هذا المستخدم قيّد التواصل معك',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  _composer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _sameDay(int a, int b) {
    final x = DateTime.fromMillisecondsSinceEpoch(a);
    final y = DateTime.fromMillisecondsSinceEpoch(b);
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  String _dayLabel(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final n = DateTime.now();
    if (_sameDay(ms, n.millisecondsSinceEpoch)) return 'اليوم';
    if (_sameDay(
      ms,
      n.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
    )) {
      return 'أمس';
    }
    if (n.difference(d).inDays < 6) return arabicDays[d.weekday]!;
    return '${arabicDigits(d.day)}/${arabicDigits(d.month)}/${arabicDigits(d.year)}';
  }

  Widget _bubble(_Msg m, bool dayHeader) {
    final mine = m.from == _me;
    final type = '${m.raw['type'] ?? 'text'}';
    final text = type == 'text' ? '${m.raw['text'] ?? ''}' : _preview(m.raw);
    final rep = m.raw['rep'];
    final at = (m.raw['createdAt'] as num?)?.toInt() ?? m.id;

    Widget status() {
      if (!mine) return const SizedBox.shrink();
      if (m.state == 'sending') {
        return const Icon(Icons.schedule, size: 13, color: Colors.white70);
      }
      if (m.state == 'failed') {
        return GestureDetector(
          onTap: () => _write(m.id),
          child: const Icon(
            Icons.error_outline,
            size: 15,
            color: Color(0xFFFFD2C4),
          ),
        );
      }
      final read = _readAt >= m.id;
      return Icon(
        read ? Icons.done_all : Icons.done,
        size: 14,
        color: read ? const Color(0xFF9FE3FF) : Colors.white70,
      );
    }

    return Column(
      children: [
        if (dayHeader)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.chip,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _dayLabel(at),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          ),
        Align(
          alignment: mine
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            decoration: BoxDecoration(
              color: mine ? AppColors.green : AppColors.card,
              border: mine ? null : Border.all(color: AppColors.border),
              borderRadius: BorderRadiusDirectional.only(
                topStart: const Radius.circular(16),
                topEnd: const Radius.circular(16),
                bottomStart: Radius.circular(mine ? 4 : 16),
                bottomEnd: Radius.circular(mine ? 16 : 4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (rep is Map)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: (mine ? Colors.white : AppColors.green).withValues(
                        alpha: .12,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${rep['x'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: mine ? Colors.white70 : AppColors.muted,
                      ),
                    ),
                  ),
                if (type == 'image' && '${m.raw['imageUrl'] ?? ''}'.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 220,
                      height: 160,
                      child: NetImage('${m.raw['imageUrl']}'),
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (type != 'text')
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: Icon(
                            switch (type) {
                              'voice' => Icons.mic,
                              'file' => Icons.insert_drive_file_outlined,
                              'call' => Icons.call,
                              'room' => Icons.groups_outlined,
                              _ => Icons.attachment,
                            },
                            size: 18,
                            color: mine ? Colors.white : AppColors.copper,
                          ),
                        ),
                      Flexible(
                        child: SelectableText(
                          text,
                          style: TextStyle(
                            color: mine ? Colors.white : AppColors.text,
                            fontSize: 15,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                if (type == 'room' &&
                    !mine &&
                    '${m.raw['rid'] ?? ''}'.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => yrJoin(context, '${m.raw['rid']}'),
                    icon: const Icon(Icons.login, size: 18),
                    label: const Text('ادخل الغرفة'),
                  )
                else if (type == 'voice' || type == 'file' || type == 'room')
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'افتحها من الموقع',
                      style: TextStyle(
                        fontSize: 11,
                        color: mine ? Colors.white60 : AppColors.muted,
                      ),
                    ),
                  ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _clock(at),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: mine ? Colors.white70 : AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 4),
                    status(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _composer() => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: 'اكتب رسالة...',
                filled: true,
                fillColor: AppColors.bg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            onPressed: _sendText,
            style: IconButton.styleFrom(backgroundColor: AppColors.green),
            icon: const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ],
      ),
    ),
  );
}
