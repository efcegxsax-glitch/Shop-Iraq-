import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart' show timeAgo;
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart';

// Friends, the same database layout and writes as the website:
// friends/{uid}/{other}, friendRequests/{to}/{from},
// sentFriendRequests/{from}/{to}, blockedUsers/{uid}/{other},
// numIndex/{studentNumber} -> uid, pub/{uid} = {n, s, g}.

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key, @visibleForTesting this.seed});

  /// Test/preview data: {friends, incoming, sent, blocked, results, tab}.
  /// With it nothing is read from the database.
  final Map? seed;

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _a = Auth.instance;
  late final String _me = _a.uid ?? '';

  List<Map> _friends = [];
  List<Map> _incoming = [];
  List<Map> _sent = [];
  List<Map> _blocked = [];
  bool _loading = true;
  Timer? _poll;

  final _search = TextEditingController();
  List<Map>? _results;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    final sd = widget.seed;
    if (sd != null) {
      List<Map> l(String k) => [
        for (final e in (sd[k] as List? ?? [])) e as Map,
      ];
      _friends = l('friends');
      _incoming = l('incoming');
      _sent = l('sent');
      _blocked = l('blocked');
      if (sd['results'] != null) _results = l('results');
      _tab = (sd['tab'] as int?) ?? 0;
      _pages = PageController(initialPage: _tab);
      _loading = false;
      return;
    }
    _load();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    _filter.dispose();
    _pages.dispose();
    super.dispose();
  }

  List<Map> _list(dynamic v, {String? idKey}) {
    final out = <Map>[];
    if (v is Map) {
      v.forEach((k, e) {
        if (e is Map) out.add({...e, ?idKey: '$k'});
      });
    }
    return out;
  }

  Future<void> _load() async {
    if (widget.seed != null) return;
    Future<dynamic> g(String p) => _a.getAs(p).catchError((_) => null);
    final r = await Future.wait([
      g('friends/$_me'),
      g('friendRequests/$_me'),
      g('sentFriendRequests/$_me'),
      g('blockedUsers/$_me'),
    ]);
    if (!mounted) return;
    int t(Map m, String k) => (m[k] as num?)?.toInt() ?? 0;
    setState(() {
      _blocked = _list(r[3], idKey: 'uid');
      final blockedIds = {for (final b in _blocked) b['uid']};
      _friends = _list(r[0], idKey: 'uid')
        ..sort((a, b) => t(b, 'since').compareTo(t(a, 'since')));
      _incoming =
          _list(
              r[1],
              idKey: 'fromUid',
            ).where((e) => !blockedIds.contains(e['fromUid'])).toList()
            ..sort((a, b) => t(b, 'createdAt').compareTo(t(a, 'createdAt')));
      _sent = _list(r[2], idKey: 'uid')
        ..sort((a, b) => t(b, 'createdAt').compareTo(t(a, 'createdAt')));
      _loading = false;
    });
  }

  String _status(String uid) {
    if (_blocked.any((b) => b['uid'] == uid)) return 'blocked';
    if (_friends.any((f) => f['uid'] == uid)) return 'friends';
    if (_incoming.any((r) => r['fromUid'] == uid)) return 'incoming';
    if (_sent.any((s) => s['uid'] == uid)) return 'sent';
    return 'none';
  }

  void _toast(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  Future<bool> _confirm(String title, String text, String ok) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('لا'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.red),
              child: Text(ok),
            ),
          ],
        ),
      ) ??
      false;

  // ----- actions (same writes as the website) -----

  Future<void> _sendRequest(Map s) async {
    final uid = '${s['uid']}';
    if (uid == _me) return _toast('ما تكدر تضيف نفسك');
    if (_status(uid) == 'blocked') return _toast('هذا المستخدم محظور من طرفك');
    final blockedMe = await _a
        .getAs('blockedUsers/$uid/$_me')
        .catchError((_) => null);
    if (blockedMe != null) {
      return _toast('لا يمكن إرسال طلب صداقة لهذا المستخدم');
    }
    final me = await MyProfile.get();
    final now = DateTime.now().millisecondsSinceEpoch;
    final ok = await _a.putAs('friendRequests/$uid/$_me', {
      'fromUid': _me,
      'fromName': '${me['fullName'] ?? ''}'.isEmpty
          ? 'طالب'
          : '${me['fullName']}',
      'fromAvatar': liteImg('${me['avatar'] ?? ''}'),
      'fromStudentNumber': '${me['studentNumber'] ?? ''}',
      'createdAt': now,
    });
    if (!ok) return _toast('تعذر إرسال الطلب');
    await _a.putAs('sentFriendRequests/$_me/$uid', {
      'toUid': uid,
      'toName': '${s['name'] ?? ''}'.isEmpty ? 'طالب' : '${s['name']}',
      'toAvatar': '${s['avatar'] ?? ''}',
      'toStudentNumber': '${s['studentNumber'] ?? ''}',
      'createdAt': now,
    });
    _toast('تم إرسال طلب الصداقة');
    _load();
  }

  Future<void> _cancelRequest(String uid) async {
    final r = await Future.wait([
      _a.putAs('friendRequests/$uid/$_me', null),
      _a.putAs('sentFriendRequests/$_me/$uid', null),
    ]);
    _toast(r.every((x) => x) ? 'تم إلغاء الطلب' : 'تعذر إلغاء الطلب');
    _load();
  }

  Future<void> _accept(Map req) async {
    final from = '${req['fromUid']}';
    final me = await MyProfile.get();
    final now = DateTime.now().millisecondsSinceEpoch;
    final r = await Future.wait([
      _a.putAs('friends/$_me/$from', {
        'uid': from,
        'name': '${req['fromName'] ?? ''}'.isEmpty
            ? 'طالب'
            : '${req['fromName']}',
        'avatar': '${req['fromAvatar'] ?? ''}',
        'studentNumber': '${req['fromStudentNumber'] ?? ''}',
        'since': now,
      }),
      _a.putAs('friends/$from/$_me', {
        'uid': _me,
        'name': '${me['fullName'] ?? ''}'.isEmpty
            ? 'طالب'
            : '${me['fullName']}',
        'avatar': liteImg('${me['avatar'] ?? ''}'),
        'studentNumber': '${me['studentNumber'] ?? ''}',
        'since': now,
      }),
      _a.putAs('friendRequests/$_me/$from', null),
      _a.putAs('sentFriendRequests/$from/$_me', null),
    ]);
    _toast(r.every((x) => x) ? 'صرتوا أصدقاء' : 'تعذر قبول الطلب');
    _load();
  }

  Future<void> _reject(String from) async {
    await Future.wait([
      _a.putAs('friendRequests/$_me/$from', null),
      _a.putAs('sentFriendRequests/$from/$_me', null),
    ]);
    _load();
  }

  Future<void> _remove(Map f) async {
    if (!await _confirm(
      'تلغي الصداقة؟',
      'ما يبقى بقائمة أصدقائك، وتكدرون ترجعون أصدقاء بطلب جديد.',
      'ألغِ الصداقة',
    )) {
      return;
    }
    final uid = '${f['uid']}';
    final r = await Future.wait([
      _a.putAs('friends/$_me/$uid', null),
      _a.putAs('friends/$uid/$_me', null),
    ]);
    _toast(r.every((x) => x) ? 'تم إلغاء الصداقة' : 'تعذر إلغاء الصداقة');
    _load();
  }

  Future<void> _block(Map f) async {
    final uid = '${f['uid']}';
    final name = '${f['name'] ?? ''}'.isEmpty ? 'هذا الطالب' : '${f['name']}';
    if (!await _confirm(
      'تحظر $name؟',
      'الحظر يلغي الصداقة ويمنعه من مراسلتك.',
      'احظر',
    )) {
      return;
    }
    final r = await Future.wait([
      _a.putAs('blockedUsers/$_me/$uid', {
        'uid': uid,
        'name': name,
        'avatar': '${f['avatar'] ?? ''}',
        'blockedAt': DateTime.now().millisecondsSinceEpoch,
      }),
      _a.putAs('friends/$_me/$uid', null),
      _a.putAs('friends/$uid/$_me', null),
      _a.putAs('friendRequests/$_me/$uid', null),
      _a.putAs('friendRequests/$uid/$_me', null),
      _a.putAs('sentFriendRequests/$_me/$uid', null),
      _a.putAs('sentFriendRequests/$uid/$_me', null),
    ]);
    _toast(r.first ? 'تم حظر المستخدم' : 'تعذر تنفيذ الحظر');
    _load();
  }

  Future<void> _unblock(String uid) async {
    final ok = await _a.putAs('blockedUsers/$_me/$uid', null);
    _toast(ok ? 'تم رفع الحظر' : 'تعذر رفع الحظر');
    _load();
  }

  void _openChat(Map f) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ChatThreadPage(
        otherUid: '${f['uid']}',
        otherName: '${f['name'] ?? 'طالب'}',
        otherAvatar: '${f['avatar'] ?? ''}',
        otherStudentNumber: '${f['studentNumber'] ?? ''}',
      ),
    ),
  );

  // ----- search: 5 digits = student number, otherwise a name -----

  Future<Map> _pubData(String uid, Map p) async {
    final lb = await Auth.instance
        .getAs('leaderboard/$uid')
        .catchError((_) => null);
    return {
      'uid': uid,
      'name': '${p['n'] ?? ''}'.isEmpty ? 'طالب' : '${p['n']}',
      'studentNumber': '${p['s'] ?? ''}',
      'governorate': '${p['g'] ?? ''}',
      'avatar': lb is Map ? '${lb['avatar'] ?? ''}' : '',
    };
  }

  Future<void> _doSearch() async {
    final q = _search.text.trim();
    if (q.isEmpty) return;
    setState(() => _searching = true);
    var found = <Map>[];
    try {
      if (RegExp(r'^\d{5}$').hasMatch(q)) {
        final uid = await _a.getAs('numIndex/$q');
        if (uid is String) {
          final p = await _a.getAs('pub/$uid');
          if (p is Map) found = [await _pubData(uid, p)];
        }
      } else {
        final all = await _a.getAs('pub');
        if (all is Map) {
          final ql = q.toLowerCase();
          final uids = all.keys
              .where(
                (k) =>
                    all[k] is Map &&
                    '${(all[k] as Map)['n'] ?? ''}'.toLowerCase().contains(ql),
              )
              .take(15)
              .toList();
          found = await Future.wait([
            for (final u in uids) _pubData('$u', all[u] as Map),
          ]);
        }
      }
    } catch (_) {}
    found = found.where((m) => m['uid'] != _me).toList();
    if (!mounted) return;
    setState(() {
      _results = found;
      _searching = false;
    });
  }

  // ----- UI -----

  static const _gold = Color(0xFFE9C987);

  int _tab = 0;
  late PageController _pages = PageController();
  final _filter = TextEditingController();
  String _fq = '';
  bool _showBlocked = false;

  void _go(int i) {
    setState(() => _tab = i);
    _pages.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  String _nm(Map p, String k) =>
      '${p[k] ?? ''}'.trim().isEmpty ? 'طالب' : '${p[k]}'.trim();

  String _when(Map p, String k) {
    final t = (p[k] as num?)?.toInt() ?? 0;
    if (t <= 0) return '';
    return timeAgo(DateTime.fromMillisecondsSinceEpoch(t));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _top(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.green,
                        ),
                      )
                    : PageView(
                        controller: _pages,
                        onPageChanged: (i) => setState(() => _tab = i),
                        children: [_friendsTab(), _requestsTab(), _addTab()],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Light header + a tab dock of three icon cards.
  Widget _top() {
    final canPop = Navigator.of(context).canPop();
    Widget seg(int i, IconData ic, String t, int badge) {
      final on = _tab == i;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _go(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
              decoration: BoxDecoration(
                gradient: on
                    ? const LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [AppColors.green, AppColors.greenDark],
                      )
                    : null,
                color: on ? null : AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: on ? Colors.transparent : AppColors.border,
                ),
                boxShadow: on
                    ? const [
                        BoxShadow(
                          color: Color(0x331C5B3A),
                          blurRadius: 12,
                          offset: Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AkIcon(ic, size: 19, color: on ? _gold : AppColors.green),
                      if (badge > 0)
                        PositionedDirectional(
                          top: -7,
                          start: -9,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.copper,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: on ? AppColors.green : AppColors.card,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              '$badge',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FullText(
                      t,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: on ? Colors.white : AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Column(
              children: [
                Row(
                  children: [
                    if (canPop) ...[
                      Material(
                        color: AppColors.card,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        child: IconButton(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: AppColors.green,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'دائرتك الدراسية',
                            style: TextStyle(
                              color: AppColors.copper,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'الأصدقاء',
                            style: TextStyle(
                              color: AppColors.green,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    seg(0, Icons.diversity_3_rounded, 'أصدقائي', 0),
                    seg(
                      1,
                      Icons.mark_email_unread_rounded,
                      'الطلبات',
                      _incoming.length,
                    ),
                    seg(2, Icons.person_add_alt_1_rounded, 'إضافة', 0),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // A gold-rimmed avatar.
  Widget _ava(
    Map p,
    String key,
    String name,
    double size, {
    Color ring = _gold,
  }) => Container(
    padding: const EdgeInsets.all(2.5),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [ring, ring == _gold ? AppColors.copper : ring],
      ),
    ),
    child: Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.card,
      ),
      child: Avatar(src: '${p[key] ?? ''}', name: name, size: size),
    ),
  );

  Widget _head(String t, {int? n, Widget? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
    child: Row(
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: const BoxDecoration(
            color: AppColors.copper,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: AppColors.text,
            ),
          ),
        ),
        if (n != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.chip,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$n',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: AppColors.muted,
              ),
            ),
          ),
        ],
        const Spacer(),
        ?trailing,
      ],
    ),
  );

  Widget _soft(IconData ic, String t, {String? action, VoidCallback? onTap}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.greenLight,
              ),
              child: AkIcon(ic, color: AppColors.green, size: 30),
            ),
            const SizedBox(height: 10),
            Text(
              t,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.6),
            ),
            if (action != null) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  textStyle: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text(action),
              ),
            ],
          ],
        ),
      );

  // ----- tab 1: friends -----

  Widget _circleCard() {
    final n = _friends.length;
    final shown = _friends.take(4).toList();
    const av = 40.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0F3523), AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: Color(0x331C5B3A),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _Orbit())),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FullText(
                            n == 0
                                ? 'دائرتك بعدها فارغة'
                                : 'عندك $n ${n == 1
                                      ? 'صديق'
                                      : n == 2
                                      ? 'صديقين'
                                      : n <= 10
                                      ? 'أصدقاء'
                                      : 'صديق'}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'ادرسوا سوه، تراسلوا، وتنافسوا على النقاط',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .72),
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (shown.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width:
                            av +
                            (shown.length - 1) * av * .58 +
                            (n > 4 ? av * .58 : 0) +
                            6,
                        height: av + 6,
                        child: Stack(
                          children: [
                            for (var i = 0; i < shown.length; i++)
                              PositionedDirectional(
                                end: i * av * .58,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _gold,
                                  ),
                                  child: Avatar(
                                    src: '${shown[i]['avatar'] ?? ''}',
                                    name: _nm(shown[i], 'name'),
                                    size: av,
                                  ),
                                ),
                              ),
                            if (n > 4)
                              PositionedDirectional(
                                end: shown.length * av * .58,
                                child: Container(
                                  width: av + 4,
                                  height: av + 4,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.copper,
                                    border: Border.all(color: _gold, width: 2),
                                  ),
                                  child: Text(
                                    '+${n - 4}',
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _stat('$n', 'صديق', () => _go(0)),
                    const SizedBox(width: 8),
                    _stat(
                      '${_incoming.length}',
                      'طلب جديد',
                      () => _go(1),
                      hot: _incoming.isNotEmpty,
                    ),
                    const SizedBox(width: 8),
                    _stat('${_sent.length}', 'بانتظار الرد', () => _go(1)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String v, String l, VoidCallback onTap, {bool hot = false}) =>
      Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            decoration: BoxDecoration(
              color: hot
                  ? _gold.withValues(alpha: .18)
                  : Colors.white.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hot
                    ? _gold.withValues(alpha: .6)
                    : Colors.white.withValues(alpha: .12),
              ),
            ),
            child: Column(
              children: [
                Text(
                  v,
                  style: const TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    height: 1.1,
                  ),
                ),
                FullText(
                  l,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .8),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _friendsTab() {
    final q = _fq.trim().toLowerCase();
    final list = q.isEmpty
        ? _friends
        : _friends
              .where(
                (f) =>
                    _nm(f, 'name').toLowerCase().contains(q) ||
                    '${f['studentNumber'] ?? ''}'.contains(q),
              )
              .toList();
    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
        children: [
          _circleCard(),
          if (_friends.isEmpty)
            _soft(
              Icons.people_outline,
              'ما عندك أصدقاء بعد\nضيفهم من تبويب "إضافة" برقم الطالب أو الاسم',
              action: 'ضيف أول صديق',
              onTap: () => _go(2),
            )
          else ...[
            _head('أصدقائي', n: _friends.length),
            if (_friends.length >= 6)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: _filter,
                  onChanged: (v) => setState(() => _fq = v),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.card,
                    hintText: 'دوّر بأصدقائك',
                    prefixIcon: const AkIcon(Icons.search_rounded),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
            if (list.isEmpty)
              _soft(Icons.search_off_rounded, 'ماكو صديق بهذا الاسم')
            else
              LayoutBuilder(
                builder: (c, box) {
                  const gap = 10.0;
                  final cols = box.maxWidth >= 520 ? 3 : 2;
                  final w = (box.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final f in list)
                        SizedBox(width: w, child: _friendCard(f)),
                    ],
                  );
                },
              ),
          ],
          if (_blocked.isNotEmpty) ...[
            const SizedBox(height: 18),
            _head(
              'المحظورون',
              n: _blocked.length,
              trailing: TextButton.icon(
                onPressed: () => setState(() => _showBlocked = !_showBlocked),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.muted,
                  visualDensity: VisualDensity.compact,
                ),
                icon: Icon(
                  _showBlocked
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
                label: Text(_showBlocked ? 'اخفِ' : 'اعرض'),
              ),
            ),
            if (_showBlocked)
              for (final b in _blocked) _blockedRow(b),
          ],
        ],
      ),
    );
  }

  Widget _friendCard(Map f) {
    final name = _nm(f, 'name');
    final num = '${f['studentNumber'] ?? ''}';
    final since = _when(f, 'since');
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A2A2622),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Container(
                height: 44,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: [AppColors.greenLight, Color(0xFFF3EBDD)],
                  ),
                ),
              ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: PopupMenuButton<String>(
                  tooltip: 'خيارات',
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.green,
                  ),
                  onSelected: (v) => v == 'remove' ? _remove(f) : _block(f),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('إلغاء الصداقة'),
                    ),
                    PopupMenuItem(value: 'block', child: Text('حظر')),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _ava(f, 'avatar', name, 56),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              children: [
                FullText(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                FullText(
                  num.isEmpty ? 'طالب بالأكاديمية' : 'رقم الطالب $num',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
                if (since.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.copperLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: FullText(
                      'صرتوا أصدقاء $since',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.copper,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: Tooltip(
                    message: 'دردشة',
                    child: FilledButton.icon(
                      onPressed: () => _openChat(f),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'Tajawal',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      icon: const AkIcon(
                        Icons.chat_bubble_rounded,
                        size: 16,
                        color: _gold,
                      ),
                      label: const Text('راسله'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _blockedRow(Map b) {
    final name = _nm(b, 'name');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.chip,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              .33, .33, .33, 0, 0, //
              .33, .33, .33, 0, 0, //
              .33, .33, .33, 0, 0, //
              0, 0, 0, 1, 0,
            ]),
            child: Avatar(src: '${b['avatar'] ?? ''}', name: name, size: 40),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FullText(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted,
                  ),
                ),
                const Row(
                  children: [
                    Icon(Icons.block_rounded, size: 12, color: AppColors.red),
                    SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        'محظور',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: AppColors.red),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: () => _unblock('${b['uid']}'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.green,
              visualDensity: VisualDensity.compact,
              side: const BorderSide(color: AppColors.green),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('رفع الحظر'),
          ),
        ],
      ),
    );
  }

  // ----- tab 2: requests -----

  Widget _requestsTab() => RefreshIndicator(
    color: AppColors.green,
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
      children: [
        _head('طلبات وصلتك', n: _incoming.length),
        if (_incoming.isEmpty)
          _soft(Icons.mark_email_read_outlined, 'ماكو طلبات جديدة')
        else
          for (final r in _incoming) _incomingCard(r),
        const SizedBox(height: 10),
        _head('طلبات دزيتها', n: _sent.length),
        if (_sent.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text('ماكو', style: TextStyle(color: AppColors.muted)),
          )
        else
          for (final s in _sent) _sentRow(s),
      ],
    ),
  );

  Widget _incomingCard(Map r) {
    final name = _nm(r, 'fromName');
    final num = '${r['fromStudentNumber'] ?? ''}';
    final when = _when(r, 'createdAt');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _gold.withValues(alpha: .9), width: 1.3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14B4622D),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                _ava(r, 'fromAvatar', name, 50),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FullText(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15.5,
                          color: AppColors.text,
                        ),
                      ),
                      if (num.isNotEmpty)
                        Text(
                          'رقم: $num',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(
                            Icons.waving_hand_rounded,
                            size: 13,
                            color: AppColors.copper,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              when.isEmpty
                                  ? 'يريد يصير صديقك'
                                  : 'يريد يصير صديقك · $when',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.copper,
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
          Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            decoration: const BoxDecoration(
              color: Color(0xFFFBF7EF),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(23)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    onPressed: () => _accept(r),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    icon: const AkIcon(Icons.check_rounded, size: 18),
                    label: const Text('قبول'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    onPressed: () => _reject('${r['fromUid']}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.muted,
                      side: const BorderSide(color: AppColors.border),
                      backgroundColor: AppColors.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('رفض'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sentRow(Map s) {
    final name = _nm(s, 'toName');
    final num = '${s['toStudentNumber'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Avatar(src: '${s['toAvatar'] ?? ''}', name: name, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FullText(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Row(
                  children: [
                    const Icon(
                      Icons.hourglass_top_rounded,
                      size: 12,
                      color: AppColors.copper,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        num.isEmpty ? 'بانتظار الرد' : 'بانتظار الرد · $num',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _cancelRequest('${s['uid']}'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.red,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(
                fontFamily: 'Tajawal',
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
  }

  // ----- tab 3: add -----

  Widget _addTab() => ListView(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
    children: [
      Container(
        padding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [Color(0xFF0F3523), AppColors.greenDark],
          ),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.travel_explore_rounded, color: _gold, size: 20),
                SizedBox(width: 6),
                Expanded(
                  child: FullText(
                    'لاگي صديقك',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'اكتب رقم الطالب (5 أرقام) حتى توصله بالضبط، أو دوّر بالاسم',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .7),
                fontSize: 12,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 4),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onSubmitted: (_) => _doSearch(),
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'رقم الطالب (5 أرقام) أو الاسم',
                        prefixIcon: AkIcon(Icons.search),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: _searching ? null : _doSearch,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.copper,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('بحث'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _tip(Icons.pin_rounded, 'رقم الطالب أدق'),
                _tip(Icons.lock_rounded, 'الطلب يوصله وهو يقرر'),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (_searching)
        const Padding(
          padding: EdgeInsets.all(30),
          child: Center(
            child: CircularProgressIndicator(color: AppColors.green),
          ),
        )
      else if (_results != null && _results!.isEmpty)
        _soft(Icons.person_search_outlined, 'ما لقينا أي طالب مطابق')
      else if (_results != null) ...[
        _head('نتائج البحث', n: _results!.length),
        for (final m in _results!) _resultRow(m),
      ] else
        _soft(
          Icons.qr_code_2_rounded,
          'رقمك كطالب تلگاه بصفحة حسابك\nدزه لصديقك حتى يضيفك بسرعة',
        ),
    ],
  );

  Widget _tip(IconData ic, String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(ic, size: 13, color: _gold),
        const SizedBox(width: 4),
        Text(
          t,
          style: TextStyle(
            color: Colors.white.withValues(alpha: .85),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _pill(
    String label,
    VoidCallback? onTap, {
    IconData? icon,
    Color bg = AppColors.green,
    Color fg = Colors.white,
  }) => FilledButton.icon(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontWeight: FontWeight.w800,
        fontSize: 13,
      ),
    ),
    icon: Icon(icon ?? Icons.person_add_alt_1_rounded, size: 16),
    label: Text(label),
  );

  Widget _resultRow(Map m) {
    final uid = '${m['uid']}';
    final st = _status(uid);
    final name = _nm(m, 'name');
    final num = '${m['studentNumber'] ?? ''}';
    final gov = '${m['governorate'] ?? ''}';
    final Widget action = switch (st) {
      'friends' => IconButton(
        tooltip: 'دردشة',
        onPressed: () => _openChat(m),
        style: IconButton.styleFrom(backgroundColor: AppColors.greenLight),
        icon: const AkIcon(Icons.chat_bubble_rounded, color: AppColors.green),
      ),
      'sent' => _pill(
        'إلغاء الطلب',
        () => _cancelRequest(uid),
        icon: Icons.hourglass_top_rounded,
        bg: AppColors.chip,
        fg: AppColors.muted,
      ),
      'incoming' => _pill(
        'قبول',
        () => _accept(_incoming.firstWhere((r) => r['fromUid'] == uid)),
        icon: Icons.check_rounded,
      ),
      'blocked' => const Text(
        'محظور',
        style: TextStyle(color: AppColors.red, fontWeight: FontWeight.w800),
      ),
      _ => _pill('إضافة', () => _sendRequest(m), bg: AppColors.copper),
    };
    final tag = switch (st) {
      'friends' => 'صديقك',
      'sent' => 'دزيتله طلب',
      'incoming' => 'دزلك طلب',
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          _ava(
            m,
            'avatar',
            name,
            46,
            ring: st == 'friends' ? _gold : AppColors.border,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FullText(
                  name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  [
                    if (num.isNotEmpty) 'رقم: $num',
                    if (gov.isNotEmpty) gov,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                if (tag != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.copper,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          action,
        ],
      ),
    );
  }
}

// Faint gold orbit rings on the circle card.
class _Orbit extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFE9C987).withValues(alpha: .12);
    final c = Offset(size.width * .1, size.height * 1.05);
    for (final r in [60.0, 110.0, 160.0]) {
      canvas.drawCircle(c, r, p);
    }
    canvas.drawCircle(
      Offset(size.width * .1 + 110 * .7071, size.height * 1.05 - 110 * .7071),
      3,
      Paint()..color = const Color(0xFFE9C987).withValues(alpha: .5),
    );
  }

  @override
  bool shouldRepaint(_Orbit old) => false;
}
