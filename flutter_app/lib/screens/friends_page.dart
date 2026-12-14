import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart';

// Friends, the same database layout and writes as the website:
// friends/{uid}/{other}, friendRequests/{to}/{from},
// sentFriendRequests/{from}/{to}, blockedUsers/{uid}/{other},
// numIndex/{studentNumber} -> uid, pub/{uid} = {n, s, g}.

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage> {
  final _a = Auth.instance;
  late final String _me = _a.uid!;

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
    _load();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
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

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.green,
          title: const Text(
            'الأصدقاء',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          bottom: TabBar(
            labelColor: AppColors.green,
            indicatorColor: AppColors.copper,
            labelStyle: const TextStyle(
              fontFamily: 'Tajawal',
              fontWeight: FontWeight.w800,
            ),
            tabs: [
              Tab(text: 'أصدقائي (${_friends.length})'),
              Tab(
                text:
                    'الطلبات${_incoming.isEmpty ? '' : ' (${_incoming.length})'}',
              ),
              const Tab(text: 'إضافة'),
            ],
          ),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.green),
                  )
                : TabBarView(
                    children: [_friendsTab(), _requestsTab(), _addTab()],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _person(
    Map p, {
    required String idKey,
    required String nameKey,
    required String avatarKey,
    String numKey = 'studentNumber',
    required List<Widget> actions,
  }) {
    final name = '${p[nameKey] ?? ''}'.isEmpty ? 'طالب' : '${p[nameKey]}';
    final num = '${p[numKey] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: cardDecoration(radius: 16),
      child: Row(
        children: [
          Avatar(src: '${p[avatarKey] ?? ''}', name: name),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (num.isNotEmpty)
                  Text(
                    'رقم: $num',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }

  Widget _btn(String label, VoidCallback onTap, {bool primary = true}) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 6),
        child: primary
            ? FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(label),
              )
            : OutlinedButton(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.muted,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(label),
              ),
      );

  Widget _friendsTab() => RefreshIndicator(
    color: AppColors.green,
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_friends.isEmpty)
          const EmptyState(
            icon: Icons.people_outline,
            text: 'ما عندك أصدقاء بعد\nضيفهم من تبويب "إضافة" برقم الطالب أو الاسم',
          )
        else
          for (final f in _friends)
            _person(
              f,
              idKey: 'uid',
              nameKey: 'name',
              avatarKey: 'avatar',
              actions: [
                IconButton(
                  tooltip: 'دردشة',
                  onPressed: () => _openChat(f),
                  icon: const Icon(
                    Icons.chat_bubble_outline,
                    color: AppColors.green,
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'remove' ? _remove(f) : _block(f),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('إلغاء الصداقة'),
                    ),
                    PopupMenuItem(value: 'block', child: Text('حظر')),
                  ],
                ),
              ],
            ),
        if (_blocked.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(
              'المحظورون',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          for (final b in _blocked)
            _person(
              b,
              idKey: 'uid',
              nameKey: 'name',
              avatarKey: 'avatar',
              actions: [
                _btn(
                  'رفع الحظر',
                  () => _unblock('${b['uid']}'),
                  primary: false,
                ),
              ],
            ),
        ],
      ],
    ),
  );

  Widget _requestsTab() => RefreshIndicator(
    color: AppColors.green,
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            'طلبات وصلتك',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        if (_incoming.isEmpty)
          const EmptyState(
            icon: Icons.mark_email_read_outlined,
            text: 'ماكو طلبات جديدة',
          )
        else
          for (final r in _incoming)
            _person(
              r,
              idKey: 'fromUid',
              nameKey: 'fromName',
              avatarKey: 'fromAvatar',
              numKey: 'fromStudentNumber',
              actions: [
                _btn('قبول', () => _accept(r)),
                _btn('رفض', () => _reject('${r['fromUid']}'), primary: false),
              ],
            ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(
            'طلبات دزيتها',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        if (_sent.isEmpty)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('ماكو', style: TextStyle(color: AppColors.muted)),
          )
        else
          for (final s in _sent)
            _person(
              s,
              idKey: 'uid',
              nameKey: 'toName',
              avatarKey: 'toAvatar',
              numKey: 'toStudentNumber',
              actions: [
                _btn(
                  'إلغاء',
                  () => _cancelRequest('${s['uid']}'),
                  primary: false,
                ),
              ],
            ),
      ],
    ),
  );

  Widget _addTab() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _search,
              onSubmitted: (_) => _doSearch(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'رقم الطالب (5 أرقام) أو الاسم',
                filled: true,
                fillColor: AppColors.card,
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _searching ? null : _doSearch,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            ),
            child: const Text('بحث'),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_searching)
        const Padding(
          padding: EdgeInsets.all(30),
          child: Center(
            child: CircularProgressIndicator(color: AppColors.green),
          ),
        )
      else if (_results != null && _results!.isEmpty)
        const EmptyState(
          icon: Icons.person_search_outlined,
          text: 'ما لقينا أي طالب مطابق',
        )
      else if (_results != null)
        for (final m in _results!) _resultRow(m),
    ],
  );

  Widget _resultRow(Map m) {
    final uid = '${m['uid']}';
    final st = _status(uid);
    final List<Widget> actions = switch (st) {
      'friends' => [
        IconButton(
          onPressed: () => _openChat(m),
          icon: const Icon(Icons.chat_bubble_outline, color: AppColors.green),
        ),
      ],
      'sent' => [
        _btn('إلغاء الطلب', () => _cancelRequest(uid), primary: false),
      ],
      'incoming' => [
        _btn(
          'قبول',
          () => _accept(_incoming.firstWhere((r) => r['fromUid'] == uid)),
        ),
      ],
      'blocked' => [
        const Text('محظور', style: TextStyle(color: AppColors.red)),
      ],
      _ => [_btn('إضافة', () => _sendRequest(m))],
    };
    return _person(
      m,
      idKey: 'uid',
      nameKey: 'name',
      avatarKey: 'avatar',
      actions: actions,
    );
  }
}
