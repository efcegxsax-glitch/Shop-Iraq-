import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/models.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';

// The teachers' channels the admin picks in the panel, same data as the
// website: ytChannels/{key} = {id, n, a, s, o} and tgChannels/{key} =
// {u, n, a, s, o}. Videos and posts come through the same Worker
// (modes "ytfeed" and "tgfeed"), so the phone never talks to YouTube or
// Telegram for the lists; a copy is kept so the page opens at once.

class Channel {
  final String id; // YouTube channel id or Telegram user name
  final String name, avatar, subject;
  final int order;
  const Channel(this.id, this.name, this.avatar, this.subject, this.order);
}

final _ytId = RegExp(r'^UC[A-Za-z0-9_-]{22}$');
final _tgUser = RegExp(r'^[A-Za-z][A-Za-z0-9_]{3,31}$');
final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');

List<Channel> parseChannels(dynamic v, {required bool youtube}) {
  if (v is! Map) return [];
  final list = <Channel>[];
  v.forEach((k, c) {
    if (c is! Map) return;
    final id = '${youtube ? c['id'] ?? '' : c['u'] ?? ''}';
    if (!(youtube ? _ytId : _tgUser).hasMatch(id)) return;
    list.add(
      Channel(
        id,
        '${c['n'] ?? id}',
        '${c['a'] ?? ''}',
        '${c['s'] ?? ''}'.trim(),
        (c['o'] as num?)?.toInt() ?? 0,
      ),
    );
  });
  list.sort((a, b) => a.order.compareTo(b.order));
  return list;
}

String _views(num n) => n >= 1e6
    ? '${(n / 1e6).toStringAsFixed(1)} مليون مشاهدة'
    : n >= 1000
    ? '${(n / 1000).round()} ألف مشاهدة'
    : '$n مشاهدة';

class TeachersPage extends StatefulWidget {
  const TeachersPage({super.key});

  @override
  State<TeachersPage> createState() => _TeachersPageState();
}

class _TeachersPageState extends State<TeachersPage> {
  List<Channel> yt = [], tg = [];
  List<Map> videos = [], posts = [];
  bool ytBusy = false, tgBusy = false;
  String ytErr = '', tgErr = '';
  String subject = 'all';
  String ytCh = '', tgCh = '';
  final Set<String> openPosts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = Rtdb.instance;
    // cached copies first
    yt = parseChannels(await db.cached('ytChannels'), youtube: true);
    tg = parseChannels(await db.cached('tgChannels'), youtube: false);
    final p = await SharedPreferences.getInstance();
    try {
      videos = List<Map>.from(jsonDecode(p.getString('tube_feed') ?? '[]'));
      posts = List<Map>.from(jsonDecode(p.getString('tg_feed') ?? '[]'));
    } catch (_) {}
    if (mounted) setState(() {});
    final r = await Future.wait([db.get('ytChannels'), db.get('tgChannels')]);
    if (r[0] != null) yt = parseChannels(r[0], youtube: true);
    if (r[1] != null) tg = parseChannels(r[1], youtube: false);
    if (mounted) setState(() {});
    _fetchVideos();
    _fetchPosts();
  }

  Future<void> _fetchVideos() async {
    if (yt.isEmpty || ytBusy) return;
    if (!Auth.instance.signedIn) {
      setState(() => ytErr = 'سجّل دخولك حتى تشوف فيديوهات المدرسين');
      return;
    }
    setState(() {
      ytBusy = true;
      ytErr = '';
    });
    try {
      final j = await Auth.instance.workerCall({
        'mode': 'ytfeed',
        'ids': yt.map((c) => c.id).take(12).toList(),
      });
      videos = [
        for (final x in (j['videos'] as List? ?? const []))
          if (x is Map && _videoId.hasMatch('${x['v']}')) x,
      ];
      final p = await SharedPreferences.getInstance();
      await p.setString('tube_feed', jsonEncode(videos.take(80).toList()));
    } catch (_) {
      if (videos.isEmpty) {
        ytErr = 'ما كدرت أجيب الفيديوهات، تأكد من النت وجرّب مرة ثانية';
      }
    }
    if (mounted) setState(() => ytBusy = false);
  }

  Future<void> _fetchPosts() async {
    if (tg.isEmpty || tgBusy) return;
    if (!Auth.instance.signedIn) {
      setState(() => tgErr = 'سجّل دخولك حتى تشوف منشورات المدرسين');
      return;
    }
    setState(() {
      tgBusy = true;
      tgErr = '';
    });
    try {
      final j = await Auth.instance.workerCall({
        'mode': 'tgfeed',
        'names': tg.map((c) => c.id).take(12).toList(),
      });
      posts = [
        for (final x in (j['posts'] as List? ?? const []))
          if (x is Map && x['c'] != null && x['i'] is num)
            {
              'c': x['c'],
              'i': x['i'],
              'p': x['p'],
              't': '${x['t'] ?? ''}'.length > 700
                  ? '${x['t']}'.substring(0, 700)
                  : '${x['t'] ?? ''}',
              'im': (x['im'] as List? ?? const []).take(4).toList(),
              'd': (x['d'] as List? ?? const []).take(4).toList(),
              'vd': x['vd'] is Map ? {'th': x['vd']['th'] ?? ''} : null,
            },
      ];
      final p = await SharedPreferences.getInstance();
      await p.setString('tg_feed', jsonEncode(posts.take(80).toList()));
    } catch (_) {
      if (posts.isEmpty) {
        tgErr = 'ما كدرت أجيب المنشورات، تأكد من النت وجرّب مرة ثانية';
      }
    }
    if (mounted) setState(() => tgBusy = false);
  }

  List<String> _subjects(List<Channel> list) => <String>{
    for (final c in list)
      if (c.subject.isNotEmpty) c.subject,
  }.toList();

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.green,
        title: const Text(
          'قنوات المدرسين',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        bottom: const TabBar(
          labelColor: AppColors.green,
          indicatorColor: AppColors.copper,
          unselectedLabelColor: AppColors.muted,
          labelStyle: TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.w800,
          ),
          tabs: [
            Tab(icon: Icon(Icons.smart_display_outlined), text: 'يوتيوب'),
            Tab(icon: Icon(Icons.send_outlined), text: 'تلكرام'),
          ],
        ),
      ),
      body: TabBarView(children: [_ytTab(), _tgTab()]),
    ),
  );

  // ----- shared bits -----

  Widget _avatar(Channel c, {double r = 22}) {
    final letter = Center(
      child: Text(
        c.name.isEmpty ? '؟' : c.name.characters.first,
        style: TextStyle(
          color: AppColors.green,
          fontWeight: FontWeight.w800,
          fontSize: r * .8,
        ),
      ),
    );
    return CircleAvatar(
      radius: r,
      backgroundColor: AppColors.greenLight,
      child: ClipOval(
        child: SizedBox.square(
          dimension: r * 2,
          child: c.avatar.isEmpty
              ? letter
              : NetImage(c.avatar, fallbackWidget: letter),
        ),
      ),
    );
  }

  Widget _channelsRow(
    List<Channel> list,
    String sel,
    void Function(String) onSel,
  ) => SizedBox(
    height: 92,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        for (final c in list)
          if (subject == 'all' || c.subject == subject)
            GestureDetector(
              onTap: () => onSel(sel == c.id ? '' : c.id),
              child: Container(
                width: 76,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel == c.id
                              ? AppColors.copper
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: _avatar(c, r: 26),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, height: 1.2),
                    ),
                  ],
                ),
              ),
            ),
      ],
    ),
  );

  Widget _subjectChips(List<Channel> list) {
    final subs = _subjects(list);
    if (subs.length < 2) return const SizedBox.shrink();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        children: [
          for (final s in ['all', ...subs])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                label: Text(s == 'all' ? 'الكل' : s),
                selected: subject == s,
                onSelected: (_) => setState(() {
                  subject = s;
                  ytCh = '';
                  tgCh = '';
                }),
                selectedColor: AppColors.green,
                backgroundColor: AppColors.chip,
                showCheckmark: false,
                side: BorderSide.none,
                labelStyle: TextStyle(
                  fontFamily: 'Tajawal',
                  fontWeight: FontWeight.w700,
                  color: subject == s ? Colors.white : AppColors.text,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _message(String text, VoidCallback retry) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        const Icon(
          Icons.wifi_tethering_error,
          color: AppColors.muted,
          size: 40,
        ),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center),
        const SizedBox(height: 10),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          onPressed: Auth.instance.signedIn
              ? retry
              : () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const LoginPage()))
                    .then((_) => _load()),
          child: Text(Auth.instance.signedIn ? 'جرّب مرة ثانية' : 'سجّل دخولك'),
        ),
      ],
    ),
  );

  Widget _openChannelButton(String label, String url) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
    child: OutlinedButton.icon(
      onPressed: () => openLink(context, url, title: label),
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.green,
        side: const BorderSide(color: AppColors.border),
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  // ----- YouTube -----

  Widget _ytTab() {
    Channel? chOf(String id) {
      for (final c in yt) {
        if (c.id == id) return c;
      }
      return null;
    }

    final list =
        videos.where((x) {
          final c = chOf('${x['c']}');
          if (c == null) return false;
          if (ytCh.isNotEmpty) return c.id == ytCh;
          return subject == 'all' || c.subject == subject;
        }).toList()..sort(
          (a, b) => ((b['p'] as num?) ?? 0).compareTo((a['p'] as num?) ?? 0),
        );
    final sel = chOf(ytCh);
    return RefreshIndicator(
      onRefresh: _fetchVideos,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SizedBox(height: 6),
          _subjectChips(yt),
          if (yt.isEmpty)
            const EmptyState(
              icon: Icons.smart_display_outlined,
              text: 'ماكو قنوات بعد',
            )
          else
            _channelsRow(yt, ytCh, (id) => setState(() => ytCh = id)),
          if (sel != null)
            _openChannelButton(
              'قناة ${sel.name} على يوتيوب',
              'https://www.youtube.com/channel/${sel.id}',
            ),
          if (ytBusy && list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.green),
              ),
            ),
          if (ytErr.isNotEmpty && list.isEmpty) _message(ytErr, _fetchVideos),
          for (final x in list) _videoCard(x, chOf('${x['c']}')!),
        ],
      ),
    );
  }

  Widget _videoCard(Map x, Channel c) {
    final v = '${x['v']}';
    final p = (x['p'] as num?)?.toInt() ?? 0;
    final w = (x['w'] as num?) ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openLink(
          context,
          'https://www.youtube.com/watch?v=$v',
          title: '${x['t'] ?? 'فيديو'}',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetImage('https://i.ytimg.com/vi/$v/hqdefault.jpg'),
                    const Center(
                      child: CircleAvatar(
                        radius: 26,
                        backgroundColor: Colors.black54,
                        child: Icon(
                          Icons.play_arrow,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatar(c, r: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${x['t'] ?? ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        [
                          c.name,
                          if (w > 0) _views(w),
                          if (p > 0)
                            timeAgo(DateTime.fromMillisecondsSinceEpoch(p)),
                        ].join(' · '),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ----- Telegram -----

  Widget _tgTab() {
    Channel? chOf(String u) {
      for (final c in tg) {
        if (c.id.toLowerCase() == u.toLowerCase()) return c;
      }
      return null;
    }

    final list =
        posts.where((x) {
          final c = chOf('${x['c']}');
          if (c == null) return false;
          if (tgCh.isNotEmpty) return c.id == tgCh;
          return subject == 'all' || c.subject == subject;
        }).toList()..sort(
          (a, b) => ((b['p'] as num?) ?? 0).compareTo((a['p'] as num?) ?? 0),
        );
    final sel = chOf(tgCh);
    return RefreshIndicator(
      onRefresh: _fetchPosts,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SizedBox(height: 6),
          _subjectChips(tg),
          if (tg.isEmpty)
            const EmptyState(icon: Icons.send_outlined, text: 'ماكو قنوات بعد')
          else
            _channelsRow(tg, tgCh, (id) => setState(() => tgCh = id)),
          if (sel != null)
            _openChannelButton(
              'افتح ${sel.name} بالتلكرام',
              'https://t.me/${sel.id}',
            ),
          if (tgBusy && list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.green),
              ),
            ),
          if (tgErr.isNotEmpty && list.isEmpty) _message(tgErr, _fetchPosts),
          for (final x in list) _postCard(x, chOf('${x['c']}')!),
        ],
      ),
    );
  }

  Widget _postCard(Map x, Channel c) {
    final key = '${x['c']}/${x['i']}';
    final text = '${x['t'] ?? ''}';
    final long = text.length > 260 || '\n'.allMatches(text).length > 5;
    final open = openPosts.contains(key);
    final p = (x['p'] as num?)?.toInt() ?? 0;
    final imgs = [for (final u in (x['im'] as List? ?? const [])) '$u'];
    final files = [
      for (final d in (x['d'] as List? ?? const []))
        if (d is Map) d,
    ];
    final url = 'https://t.me/${x['c']}/${x['i']}';
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _avatar(c, r: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      [
                        if (c.subject.isNotEmpty) c.subject,
                        if (p > 0)
                          timeAgo(DateTime.fromMillisecondsSinceEpoch(p)),
                      ].join(' · '),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'افتح بالتلكرام',
                onPressed: () => openLink(context, url, title: c.name),
                icon: const Icon(
                  Icons.open_in_new,
                  size: 20,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              long && !open
                  ? '${text.substring(0, text.length.clamp(0, 260))}…'
                  : text,
              style: const TextStyle(height: 1.7),
            ),
            if (long)
              TextButton(
                onPressed: () => setState(
                  () => open ? openPosts.remove(key) : openPosts.add(key),
                ),
                child: Text(open ? 'أقل' : 'المزيد'),
              ),
          ],
          if (imgs.isNotEmpty) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: imgs.length == 1
                  ? NetImage(imgs.first)
                  : GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                      children: [for (final u in imgs) NetImage(u)],
                    ),
            ),
          ],
          if (x['vd'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: () => openLink(context, url, title: c.name),
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('شوف الفيديو بالتلكرام'),
              ),
            ),
          for (final d in files)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ListTile(
                tileColor: AppColors.chip,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(
                  Icons.insert_drive_file_outlined,
                  color: AppColors.copper,
                ),
                title: Text(
                  '${d['n'] ?? 'ملف'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: d['z'] == null
                    ? null
                    : Text('${d['z']}', textDirection: TextDirection.ltr),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => openLink(context, url, title: c.name),
              ),
            ),
        ],
      ),
    );
  }
}
