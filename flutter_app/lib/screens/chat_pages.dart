import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/push.dart';
import '../data/auth.dart';
import '../data/calls.dart';
import '../data/models.dart';
import '../data/mods.dart';
import '../widgets/common.dart';
import '../widgets/marks.dart';
import 'student_profile.dart';
import '../widgets/mascot.dart';
import 'account_pages.dart';
import 'chat_media.dart';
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
  const ChatListPage({super.key, @visibleForTesting this.seed});

  /// Tests only: the conversations instead of the database.
  final List<Map>? seed;

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  static const _gold = Color(0xFFE9C987);
  List<Map> _chats = [];
  bool _loading = true;
  String? _error;
  Timer? _poll;
  String _q = '';
  int _f = 0; // 0 all, 1 unread, 2 pinned
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.seed != null) {
      _chats = _sorted(widget.seed!);
      _loading = false;
      return;
    }
    _load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  static List<Map> _sorted(List<Map> list) {
    int at(Map e) => (e['lastAt'] as num?)?.toInt() ?? 0;
    return [...list]..sort((a, b) {
      final p = (b['pinned'] == true ? 1 : 0) - (a['pinned'] == true ? 1 : 0);
      return p != 0 ? p : at(b).compareTo(at(a));
    });
  }

  Future<void> _load() async {
    if (widget.seed != null) return;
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
      if (!mounted) return;
      setState(() {
        _chats = _sorted(list);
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

  String _nameOf(Map c) =>
      '${c['otherName'] ?? ''}'.isEmpty ? 'طالب' : '${c['otherName']}';

  @override
  Widget build(BuildContext context) {
    final unread = _chats.where((c) => c['unread'] == true).length;
    final pinned = _chats.where((c) => c['pinned'] == true).length;
    final q = _q.trim().toLowerCase();
    final shown = _chats.where((c) {
      if (_f == 1 && c['unread'] != true) return false;
      if (_f == 2 && c['pinned'] != true) return false;
      if (q.isEmpty) return true;
      return '${_nameOf(c)} ${c['lastMessage'] ?? ''}'.toLowerCase().contains(
        q,
      );
    }).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'محادثة جديدة',
        backgroundColor: AppColors.copper,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const FriendsPage())),
        icon: const AkIcon(Icons.edit_square),
        label: const Text(
          'رسالة جديدة',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          _top(unread, pinned),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: RefreshIndicator(
                  color: AppColors.green,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
                    children: [
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.green,
                            ),
                          ),
                        )
                      else if (_error != null && _chats.isEmpty)
                        EmptyState(icon: Icons.wifi_off_rounded, text: _error!)
                      else if (_chats.isEmpty)
                        _empty(
                          Icons.forum_outlined,
                          'ما عندك محادثات بعد\nتكدر تراسل أصدقائك من الموقع أو من هنا',
                        )
                      else if (shown.isEmpty)
                        _empty(
                          Icons.search_off_rounded,
                          q.isNotEmpty
                              ? 'ماكو محادثة بهذا الاسم'
                              : _f == 1
                              ? 'قريت كل رسائلك'
                              : 'ما ثبتت أي محادثة بعد',
                        )
                      else
                        for (var i = 0; i < shown.length; i++) ...[
                          if (_f == 0 &&
                              q.isEmpty &&
                              pinned > 0 &&
                              (i == 0 ||
                                  (shown[i - 1]['pinned'] == true &&
                                      shown[i]['pinned'] != true)))
                            _label(
                              shown[i]['pinned'] == true
                                  ? 'المثبتة'
                                  : 'كل المحادثات',
                            ),
                          _chatRow(shown[i]),
                        ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.copper,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          t,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 13,
            color: AppColors.muted,
          ),
        ),
      ],
    ),
  );

  Widget _empty(IconData ic, String t) => Padding(
    padding: const EdgeInsets.only(top: 40),
    child: Column(
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.greenLight.withValues(alpha: .8),
            border: Border.all(color: AppColors.card, width: 8),
          ),
          child: AkIcon(ic, size: 50, color: AppColors.green),
        ),
        const SizedBox(height: 14),
        Text(
          t,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.6),
        ),
      ],
    ),
  );

  Widget _top(int unread, int pinned) {
    final canPop = Navigator.of(context).canPop();
    Widget seg(int i, String t, int n) {
      final on = _f == i;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _f = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: on ? _gold : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    t,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: on
                          ? AppColors.greenDark
                          : Colors.white.withValues(alpha: .85),
                    ),
                  ),
                ),
                if (n > 0) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: on
                          ? AppColors.greenDark
                          : Colors.white.withValues(alpha: .2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$n',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: on ? _gold : Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -20,
            end: -30,
            child: AkIcon(
              Icons.forum_rounded,
              size: 160,
              color: Colors.white.withValues(alpha: .05),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (canPop) ...[
                        Material(
                          color: Colors.white.withValues(alpha: .12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: IconButton(
                            tooltip: 'رجوع',
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  color: _gold,
                                  size: 12,
                                ),
                                SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'محادثاتك الخاصة',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _gold,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Text(
                              'الرسائل',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              unread > 0
                                  ? 'عندك $unread ${unread == 1 ? 'رسالة جديدة' : 'رسائل جديدة'}'
                                  : 'كل رسائلك مقروءة',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .72),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _q = v),
                    style: const TextStyle(color: Colors.white),
                    cursorColor: _gold,
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: .12),
                      hintText: 'دوّر على صديق أو رسالة',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: .6),
                      ),
                      prefixIcon: AkIcon(
                        Icons.search_rounded,
                        color: Colors.white.withValues(alpha: .8),
                      ),
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'امسح',
                              onPressed: () => setState(() {
                                _search.clear();
                                _q = '';
                              }),
                              icon: const AkIcon(
                                Icons.close_rounded,
                                color: Colors.white,
                              ),
                            ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        seg(0, 'الكل', _chats.length),
                        seg(1, 'غير مقروءة', unread),
                        seg(2, 'المثبتة', pinned),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A banned friend's chat goes from my list once I opened it.
  void _dropBanned(String other) {
    if (!ModStore.instance.isBanned(other)) return;
    setState(() => _chats.removeWhere((x) => '${x['otherUid']}' == other));
    unawaited(
      Auth.instance
          .putAs('userChats/${Auth.instance.uid}/$other', null)
          .then((_) => _load()),
    );
  }

  Widget _chatRow(Map c) {
    final other = '${c['otherUid']}';
    final name = _nameOf(c);
    final unread = c['unread'] == true;
    final at = (c['lastAt'] as num?)?.toInt() ?? 0;
    final last = '${c['lastMessage'] ?? ''}';
    final kind = last.startsWith('مكالمة')
        ? Icons.call_rounded
        : last == 'صورة'
        ? Icons.image_outlined
        : last == 'رسالة صوتية'
        ? Icons.mic_rounded
        : last.startsWith('ملف')
        ? Icons.insert_drive_file_outlined
        : last == 'دعوة لغرفة دراسة'
        ? Icons.groups_outlined
        : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: unread ? _gold : AppColors.border,
          width: unread ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: unread
                ? _gold.withValues(alpha: .25)
                : const Color(0x0D000000),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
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
            if (!mounted) return;
            if (ModStore.instance.isBanned(other)) {
              _dropBanned(other);
            } else {
              _load();
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: unread
                        ? const LinearGradient(
                            colors: [_gold, AppColors.copper],
                          )
                        : null,
                    color: unread ? null : AppColors.border,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.card,
                    ),
                    child: StudentAvatar(
                      uid: other,
                      name: name,
                      avatar: '${c['otherAvatar'] ?? ''}',
                      size: 48,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (c['pinned'] == true)
                            const Padding(
                              padding: EdgeInsetsDirectional.only(end: 4),
                              child: Icon(
                                Icons.push_pin_rounded,
                                size: 14,
                                color: AppColors.copper,
                              ),
                            ),
                          Expanded(
                            child: MarkedName(
                              uid: other,
                              name: name,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: unread
                                    ? FontWeight.w900
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            at > 0
                                ? timeAgo(
                                    DateTime.fromMillisecondsSinceEpoch(at),
                                  )
                                : '',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: unread
                                  ? FontWeight.w800
                                  : FontWeight.w400,
                              color: unread
                                  ? AppColors.copper
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (kind != null)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 4),
                              child: Icon(
                                kind,
                                size: 15,
                                color: unread
                                    ? AppColors.green
                                    : AppColors.muted,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: unread
                                    ? AppColors.text
                                    : AppColors.muted,
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (c['muted'] == true)
                            const Padding(
                              padding: EdgeInsetsDirectional.only(start: 4),
                              child: AkIcon(
                                Icons.volume_off_rounded,
                                size: 15,
                                color: AppColors.muted,
                              ),
                            ),
                          if (unread)
                            Container(
                              margin: const EdgeInsetsDirectional.only(
                                start: 6,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.green,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'جديد',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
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
    @visibleForTesting this.seed,
  });

  /// Tests only: the messages instead of the database.
  final List<Map>? seed;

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
  bool get _banned => ModStore.instance.isBanned(widget.otherUid);
  bool _loaded = false;
  int _lastId = 0;
  Timer? _poll;

  // a voice message being recorded (the bar replaces the text box)
  ChatRecorder? _rec;
  Timer? _recT;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    // this friend's messages need no phone notification while the chat is open
    Push.instance.chatOpen = widget.otherUid;
    // the mic shows while the text box is empty, the send button once there is text
    _input.addListener(() {
      final t = _input.text.trim().isNotEmpty;
      if (t != _hasText) setState(() => _hasText = t);
    });
    final sd = widget.seed;
    if (sd != null) {
      for (final m in sd) {
        final id = (m['id'] as num).toInt();
        _server[id] = _Msg(id, m);
      }
      _readAt = sd.isEmpty ? 0 : (sd.last['id'] as num).toInt();
      _loaded = true;
      return;
    }
    _start();
  }

  @override
  void dispose() {
    if (Push.instance.chatOpen == widget.otherUid) {
      Push.instance.chatOpen = null;
    }
    _poll?.cancel();
    _recT?.cancel();
    _rec?.cancel();
    _rec?.dispose();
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
    await _sendMsg({'text': text});
  }

  /// A message of any kind (the website's send): text, or a voice / file /
  /// image with its fields.
  Future<void> _sendMsg(Map<String, dynamic> body) async {
    if (_blockedByOther) {
      _toast('لا يمكنك مراسلة هذا المستخدم');
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = _lastId = now > _lastId ? now : _lastId + 1;
    final payload = {
      'id': id,
      'from': _me,
      'to': widget.otherUid,
      'createdAt': id,
      ...body,
    };
    setState(() => _outbox[id] = _Msg(id, payload, 'sending'));
    _toBottom();
    await _write(id);
  }

  // ---------- pictures, PDF files and voice messages ----------

  void _attach() => showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_outlined, color: AppColors.green),
            title: const Text('صورة من المعرض'),
            onTap: () {
              Navigator.pop(c);
              _sendImage(ImageSource.gallery);
            },
          ),
          if (!kIsWeb)
            ListTile(
              leading: const AkIcon(
                Icons.photo_camera_outlined,
                color: AppColors.green,
              ),
              title: const Text('صوّر بالكاميرا'),
              onTap: () {
                Navigator.pop(c);
                _sendImage(ImageSource.camera);
              },
            ),
          ListTile(
            leading: const Icon(
              Icons.picture_as_pdf_outlined,
              color: AppColors.copper,
            ),
            title: const Text('ملف PDF'),
            subtitle: const Text('لحد 5 ميغا'),
            onTap: () {
              Navigator.pop(c);
              _sendPdf();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  Future<void> _sendImage(ImageSource from) async {
    final x = await ImagePicker().pickImage(source: from);
    if (x == null || !mounted) return;
    _toast('جاري تجهيز الصورة...');
    final r = await chatPrepImage(await x.readAsBytes());
    if (!mounted) return;
    if (r == null) return _toast('تعذرت معالجة الصورة');
    await _sendMsg({'type': 'image', 'imageUrl': r.url, 'w': r.w, 'h': r.h});
  }

  Future<void> _sendPdf() async {
    final l = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (l.isEmpty || !mounted) return;
    final f = l.first;
    if (!f.name.toLowerCase().endsWith('.pdf')) {
      return _toast('نوع الملف غير مدعوم، صور أو PDF فقط');
    }
    final bytes = await f.xFile.readAsBytes();
    if (!mounted) return;
    if (bytes.length > chatMaxPdfBytes) {
      return _toast('حجم الملف يجب ألا يتجاوز 5MB');
    }
    final name = f.name.length > 80 ? f.name.substring(0, 80) : f.name;
    await _sendMsg({
      'type': 'file',
      'fileUrl': 'data:application/pdf;base64,${base64Encode(bytes)}',
      'fileName': name,
      'fileSize': bytes.length,
    });
  }

  Future<void> _recStart() async {
    if (_blockedByOther) return _toast('لا يمكنك مراسلة هذا المستخدم');
    final r = _rec ??= ChatRecorder();
    try {
      if (!await r.start()) {
        return _toast('اسمح للتطبيق باستخدام المايكروفون ثم اضغط مرة ثانية');
      }
    } catch (_) {
      return _toast('تعذر الوصول للمايكروفون — تحقق من الأذونات');
    }
    if (!mounted) return;
    setState(() {});
    _recT = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!mounted) return;
      if (r.seconds >= chatMaxVoiceSecs) {
        _recStop(true);
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _recStop(bool send) async {
    final r = _rec;
    _recT?.cancel();
    if (r == null || !r.on) return;
    if (!send) {
      await r.cancel();
      if (mounted) setState(() {});
      return;
    }
    final v = await r.stop();
    if (!mounted) return;
    setState(() {});
    if (v == null) return _toast('الرسالة الصوتية قصيرة جداً');
    if (v.url.length > chatMaxVoiceChars) {
      return _toast('التسجيل طويل جداً، حاول رسالة أقصر');
    }
    await _sendMsg({'type': 'voice', 'audioUrl': v.url, 'duration': v.secs});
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

  static const _gold = Color(0xFFE9C987);

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    return McChatGuard(
      onLeave: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            _header(),
            Expanded(
              child: Stack(
                children: [
                  const Positioned.fill(child: CustomPaint(painter: _ChatBg())),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: !_loaded
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: AppColors.green,
                              ),
                            )
                          : list.isEmpty
                          ? _hello()
                          : ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                12,
                                12,
                                12,
                              ),
                              itemCount: list.length,
                              itemBuilder: (_, i) => _bubble(
                                list[i],
                                i == 0 || !_sameDay(list[i - 1].id, list[i].id),
                                i < list.length - 1 &&
                                    list[i + 1].from == list[i].from &&
                                    _sameDay(list[i].id, list[i + 1].id),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: _banned || _blockedByOther
                    ? SafeArea(
                        top: false,
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.all(12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.alertBg,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.block_rounded,
                                color: AppColors.red,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _banned
                                      ? 'هذا الحساب باند. راح تنشال المحادثة من قائمتك'
                                      : 'هذا المستخدم قيّد التواصل معك',
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _composer(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() => Container(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
      ),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
      boxShadow: [
        BoxShadow(
          color: AppColors.greenDark.withValues(alpha: .25),
          blurRadius: 14,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 10, 12),
        child: Row(
          children: [
            IconButton(
              tooltip: 'رجوع',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [_gold, AppColors.copper]),
              ),
              child: StudentAvatar(
                uid: widget.otherUid,
                name: widget.otherName,
                avatar: widget.otherAvatar,
                size: 42,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => openStudent(
                      context,
                      uid: widget.otherUid,
                      name: widget.otherName,
                      avatar: widget.otherAvatar,
                    ),
                    child: MarkedName(
                      uid: widget.otherUid,
                      name: widget.otherName,
                      fit: true,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.lock_rounded, size: 11, color: _gold),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          widget.otherStudentNumber.isNotEmpty
                              ? 'رقم الطالب ${widget.otherStudentNumber}'
                              : 'محادثة خاصة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .72),
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!_banned && !_blockedByOther)
              Material(
                color: _gold,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IconButton(
                  tooltip: 'مكالمة صوتية',
                  onPressed: () => Calls.instance.call(
                    widget.otherUid,
                    widget.otherName,
                    widget.otherAvatar,
                  ),
                  icon: const Icon(
                    Icons.call_rounded,
                    color: AppColors.greenDark,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _hello() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [_gold, AppColors.copper]),
            ),
            child: BanPic(
              uid: widget.otherUid,
              size: 84,
              child: Avatar(
                uid: widget.otherUid,
                src: widget.otherAvatar,
                name: widget.otherName,
                size: 84,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.otherName,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
          const SizedBox(height: 4),
          const Text(
            'ابدأ المحادثة بسلام',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ],
      ),
    ),
  );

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

  Widget _bubble(_Msg m, bool dayHeader, bool nextSame) {
    final mine = m.from == _me;
    final type = '${m.raw['type'] ?? 'text'}';
    final text = type == 'text' ? '${m.raw['text'] ?? ''}' : _preview(m.raw);
    final rep = m.raw['rep'];
    final at = (m.raw['createdAt'] as num?)?.toInt() ?? m.id;
    final fg = mine ? Colors.white : AppColors.text;
    final sub = mine ? Colors.white.withValues(alpha: .7) : AppColors.muted;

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
        color: read ? _gold : Colors.white70,
      );
    }

    const r = Radius.circular(20), tail = Radius.circular(6);
    return Column(
      children: [
        if (dayHeader)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const Expanded(child: Divider(color: AppColors.border)),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    _dayLabel(at),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: AppColors.border)),
              ],
            ),
          ),
        Align(
          alignment: mine
              ? AlignmentDirectional.centerStart
              : AlignmentDirectional.centerEnd,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .78 > 420
                  ? 420
                  : MediaQuery.sizeOf(context).width * .78,
            ),
            margin: EdgeInsets.only(bottom: nextSame ? 3 : 10),
            padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
            decoration: BoxDecoration(
              gradient: mine
                  ? const LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [Color(0xFF2A7A50), AppColors.green],
                    )
                  : null,
              color: mine ? null : AppColors.card,
              borderRadius: BorderRadiusDirectional.only(
                topStart: r,
                topEnd: r,
                bottomStart: mine && !nextSame ? tail : r,
                bottomEnd: !mine && !nextSame ? tail : r,
              ),
              boxShadow: [
                BoxShadow(
                  color: mine
                      ? AppColors.green.withValues(alpha: .25)
                      : const Color(0x12000000),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (rep is Map)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                    decoration: BoxDecoration(
                      color: (mine ? Colors.white : AppColors.green).withValues(
                        alpha: .1,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: const BorderDirectional(
                        start: BorderSide(color: _gold, width: 3),
                      ),
                    ),
                    child: Text(
                      '${rep['x'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: sub),
                    ),
                  ),
                if (type == 'image' && '${m.raw['imageUrl'] ?? ''}'.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 220,
                      height: 160,
                      child: NetImage('${m.raw['imageUrl']}'),
                    ),
                  )
                else if (type == 'voice')
                  ChatVoice(
                    url: '${m.raw['audioUrl'] ?? ''}',
                    seconds: (m.raw['duration'] as num?)?.round() ?? 0,
                    mine: mine,
                  )
                else if (type == 'file')
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final err = await chatOpenFile(m.raw);
                      if (err != null && mounted) _toast(err);
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          margin: const EdgeInsetsDirectional.only(end: 9),
                          decoration: BoxDecoration(
                            color: mine
                                ? Colors.white.withValues(alpha: .16)
                                : AppColors.copperLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.picture_as_pdf_outlined,
                            color: mine ? _gold : AppColors.copper,
                          ),
                        ),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${m.raw['fileName'] ?? 'ملف'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${(((m.raw['fileSize'] as num?) ?? 0) / 1024 / 1024).toStringAsFixed(1)} MB · اضغط للفتح',
                                style: TextStyle(fontSize: 11, color: sub),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (type != 'text')
                        Container(
                          margin: const EdgeInsetsDirectional.only(end: 8),
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: mine
                                ? Colors.white.withValues(alpha: .16)
                                : AppColors.copperLight,
                          ),
                          child: AkIcon(
                            switch (type) {
                              'voice' => Icons.mic,
                              'file' => Icons.insert_drive_file_outlined,
                              'call' => Icons.call,
                              'room' => Icons.groups_outlined,
                              _ => Icons.attachment,
                            },
                            size: 17,
                            color: mine ? _gold : AppColors.copper,
                          ),
                        ),
                      Flexible(
                        child: SelectableText(
                          text,
                          style: TextStyle(
                            color: fg,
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
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => yrJoin(context, '${m.raw['rid']}'),
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('ادخل الغرفة'),
                    ),
                  ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _clock(at),
                      style: TextStyle(fontSize: 10.5, color: sub),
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
    child: Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_rec?.on == true) ...[
              IconButton(
                tooltip: 'إلغاء',
                onPressed: () => _recStop(false),
                icon: const AkIcon(Icons.delete_outline, color: AppColors.red),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.fiber_manual_record,
                        color: AppColors.red,
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        chatClock(_rec!.seconds),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 8),
                      const Flexible(
                        child: Text(
                          'جاري التسجيل…',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              IconButton(
                tooltip: 'إرفاق صورة أو ملف',
                onPressed: _attach,
                icon: const AkIcon(Icons.attach_file, color: AppColors.muted),
              ),
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 5,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    hintText: 'اكتب رسالة...',
                    filled: false,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 4),
            Material(
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF2A7A50), AppColors.greenDark],
                  ),
                ),
                child: IconButton(
                  tooltip: _rec?.on == true
                      ? 'أرسل التسجيل'
                      : (_hasText ? 'أرسل' : 'سجّل رسالة صوتية'),
                  onPressed: _rec?.on == true
                      ? () => _recStop(true)
                      : (_hasText ? _sendText : _recStart),
                  icon: AkIcon(
                    _rec?.on == true || _hasText
                        ? Icons.send_rounded
                        : Icons.mic_rounded,
                    color: _gold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ChatBg extends CustomPainter {
  const _ChatBg();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = AppColors.green.withValues(alpha: .045);
    for (var y = 12.0; y < s.height; y += 28) {
      final off = ((y / 28).floor().isEven) ? 0.0 : 14.0;
      for (var x = 12.0 + off; x < s.width; x += 28) {
        c.drawCircle(Offset(x, y), 1.8, p);
      }
    }
  }

  @override
  bool shouldRepaint(_ChatBg old) => false;
}
