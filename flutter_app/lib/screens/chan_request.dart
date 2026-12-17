import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../widgets/common.dart';
import 'account_pages.dart';

// "اطلب إضافة قناة أستاذك" (website js/tgroom.js chReqOpen): the student
// sends a teacher's channel link, the admin approves it in the panel.
// chanReq/{uid}/{id} = {uid, k: tg|yt, l, st: new, at, n, s}; one request
// every 2 minutes (chanReqLast/{uid}), the rules check both.

/// A pasted link or @name -> the public channel's user name ('' if not).
String tgName(String x) {
  var s = x.trim().replaceFirst(RegExp(r'^@'), '');
  s = s.replaceFirst(
    RegExp(
      r'^(https?://)?(www\.)?(t\.me|telegram\.me|telegram\.dog)/',
      caseSensitive: false,
    ),
    '',
  );
  s = s.replaceFirst(RegExp(r'^s/', caseSensitive: false), '');
  if (RegExp(r'^(\+|joinchat)', caseSensitive: false).hasMatch(s)) return '';
  s = s.split(RegExp(r'[/?#]')).first;
  return RegExp(r'^[A-Za-z][A-Za-z0-9_]{3,31}$').hasMatch(s) ? s : '';
}

bool ytLinkOk(String x) {
  final t = x.trim();
  return RegExp(
        r'^(https?://)?((www|m)\.)?(youtube\.com|youtu\.be)/\S{2,}$',
        caseSensitive: false,
      ).hasMatch(t) ||
      RegExp(r'^@[\w.-]{3,}$').hasMatch(t);
}

/// What goes to the panel, or null when the link is not right.
Map<String, dynamic>? chanReqBody(
  String kind,
  String link,
  String uid,
  Map user,
) {
  final ok = kind == 'tg' ? tgName(link).isNotEmpty : ytLinkOk(link);
  if (!ok) return null;
  String cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
  final l = kind == 'tg' ? 'https://t.me/${tgName(link)}' : link.trim();
  return {
    'uid': uid,
    'k': kind,
    'l': cut(l, 150),
    'st': 'new',
    'at': {'.sv': 'timestamp'},
    'n': cut('${user['fullName'] ?? 'طالب'}'.split(' ').first, 30),
    's': cut('${user['studentNumber'] ?? ''}', 12),
  };
}

Future<void> showChanRequest(BuildContext context, String kind) async {
  final a = Auth.instance;
  if (!a.signedIn) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('سجّل دخولك حتى تطلب إضافة قناة')),
    );
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return;
  }
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => _ReqSheet(kind: kind),
  );
}

class _ReqSheet extends StatefulWidget {
  final String kind;
  const _ReqSheet({required this.kind});
  @override
  State<_ReqSheet> createState() => _ReqSheetState();
}

class _ReqSheetState extends State<_ReqSheet> {
  final _in = TextEditingController();
  List<Map> mine = [];
  bool busy = false;

  bool get tg => widget.kind == 'tg';

  @override
  void initState() {
    super.initState();
    _mine();
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  Future<void> _mine() async {
    final a = Auth.instance;
    try {
      final v = await a.getAs('chanReq/${a.uid}');
      if (v is! Map) return;
      final rows =
          [
            for (final r in v.values)
              if (r is Map && r['k'] == widget.kind) r,
          ]..sort(
            (x, y) =>
                ((y['at'] as num?) ?? 0).compareTo((x['at'] as num?) ?? 0),
          );
      if (mounted) setState(() => mine = rows.take(5).toList());
    } catch (_) {}
  }

  void _toast(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _send() async {
    final a = Auth.instance;
    Map user = {};
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map) user = u;
    } catch (_) {}
    final o = chanReqBody(widget.kind, _in.text, a.uid!, user);
    if (o == null) {
      return _toast(
        tg
            ? 'الرابط مو صحيح، لازم رابط قناة عامة مثل t.me/اسم_القناة'
            : 'الرابط مو صحيح، الصق رابط القناة أو @اسمها',
      );
    }
    setState(() => busy = true);
    final r = math.Random();
    final id =
        DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
        List.generate(4, (_) => r.nextInt(36).toRadixString(36)).join();
    final code = await a.patchCode('', {
      'chanReq/${a.uid}/$id': o,
      'chanReqLast/${a.uid}': {'.sv': 'timestamp'},
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (code == 200) {
      _in.clear();
      _toast('وصل طلبك للإدارة، تشوف الرد بنفس الشاشة');
      _mine();
    } else {
      _toast(
        code == 401 || code == 403
            ? 'ما انرسل. تكدر ترسل طلب كل دقيقتين'
            : 'ما انرسل، تأكد من النت',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const st = {
      'new': ('بانتظار الإدارة', Color(0xFFB45309)),
      'ok': ('انقبلت', Color(0xFF16A34A)),
      'no': ('انرفضت', Color(0xFFDC2626)),
    };
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'طلب إضافة ${tg ? 'قناة تلكرام' : 'قناة يوتيوب'}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              'الصق رابط قناة أستاذك وترسله للإدارة. إذا انقبلت تنضاف للصفحة وتوصل منشوراتها لكل الطلاب.${tg ? ' لازم القناة تكون عامة.' : ''}',
              style: const TextStyle(color: AppColors.muted, height: 1.6),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _in,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                hintText: tg
                    ? 'https://t.me/اسم_القناة'
                    : 'https://youtube.com/@اسم_القناة',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              onPressed: busy ? null : _send,
              icon: const Icon(Icons.send),
              label: const Text('أرسل الطلب'),
            ),
            if (mine.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                'طلباتي',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              for (final r in mine)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${r['l'] ?? ''}',
                          textDirection: TextDirection.ltr,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        (st[r['st']] ?? st['new']!).$1 +
                            (r['st'] == 'no' && '${r['r'] ?? ''}'.isNotEmpty
                                ? ' . ${r['r']}'
                                : ''),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: (st[r['st']] ?? st['new']!).$2,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
