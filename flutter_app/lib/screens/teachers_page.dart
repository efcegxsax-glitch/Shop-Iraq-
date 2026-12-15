import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/models.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'tube_page.dart';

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
  Set<String> hid = {};
  List<Map> hist = [];
  final chans = <String, _ChanPages>{};
  final ytQ = TextEditingController();
  int shown = 20;

  @override
  void dispose() {
    ytQ.dispose();
    super.dispose();
  }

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
    hid = await TubeStore.hidden();
    hist = await TubeStore.hist();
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
    if (_ytShown.isEmpty || ytBusy) return;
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
        'ids': _ytShown.map((c) => c.id).toList(),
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

  Channel? _ytOf(String id) {
    for (final c in yt) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<Channel> get _ytShown => [
    for (final c in yt)
      if (!hid.contains(c.id)) c,
  ];

  /// A teacher's whole channel, 100 a page, through the Worker (ytchan).
  Future<void> _loadChan(String id, {bool more = false}) async {
    final a = chans[id] ??= _ChanPages();
    if (a.busy || (a.pages > 0 && a.next.isEmpty && a.fail.isEmpty)) return;
    if (more && a.next.isEmpty) return;
    setState(() {
      a.busy = true;
      a.fail = '';
    });
    try {
      final j = await Auth.instance.workerCall({
        'mode': 'ytchan',
        'id': id,
        'cont': a.pages > 0 ? a.next : '',
      });
      final seen = {for (final x in a.list) x['v']};
      for (final x in (j['videos'] as List? ?? const [])) {
        if (x is Map &&
            _videoId.hasMatch('${x['v']}') &&
            !seen.contains(x['v'])) {
          a.list.add({
            'v': x['v'],
            't': x['t'],
            'c': id,
            'wt': x['w'],
            'at': x['a'],
            'p': x['p'] ?? 0,
          });
        }
      }
      a.next = '${j['next'] ?? ''}';
      a.pages++;
    } catch (e) {
      a.fail = Auth.instance.signedIn
          ? 'ما كدرت أجيب الفيديوهات القديمة'
          : 'سجّل دخولك';
    }
    if (!mounted) return;
    setState(() => a.busy = false);
    // searching: keep reading older pages until something matches
    if (ytQ.text.trim().isNotEmpty &&
        ytCh == id &&
        a.next.isNotEmpty &&
        a.pages < 8 &&
        a.fail.isEmpty &&
        _ytVisible().isEmpty) {
      _loadChan(id, more: true);
    }
  }

  List<Map> _ytVisible() {
    final q = ytQ.text.trim();
    final a = ytCh.isNotEmpty ? chans[ytCh] : null;
    final src = a != null && a.list.isNotEmpty
        ? [
            for (final x in a.list)
              {...x, ...?videos.where((f) => f['v'] == x['v']).firstOrNull},
          ]
        : ([...videos]..sort(
            (a, b) => ((b['p'] as num?) ?? 0).compareTo((a['p'] as num?) ?? 0),
          ));
    return [
      for (final x in src)
        if (_ytOf('${x['c']}') case final c?)
          if (!hid.contains(c.id) &&
              (ytCh.isEmpty || c.id == ytCh) &&
              (subject == 'all' || c.subject == subject) &&
              (q.isEmpty || '${x['t']} ${c.name}'.contains(q)))
            x,
    ];
  }

  Future<void> _play(Map x) async {
    if (!Auth.instance.signedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل دخولك حتى تشاهد وتحصل نقاط')),
      );
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    final c = _ytOf('${x['c']}');
    final next = [
      for (final y in videos)
        if (y['v'] != x['v'] && (c == null || y['c'] == c.id)) y,
    ].take(8).toList();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TubePlayerPage(
          v: '${x['v']}',
          title: '${x['t'] ?? 'فيديو'}',
          channel: c,
          views: (x['w'] as num?) ?? 0,
          next: next,
        ),
      ),
    );
    hist = await TubeStore.hist();
    if (mounted) setState(() {});
  }

  void _pickTeachers() {
    final q = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          void save() {
            TubeStore.setHidden(hid);
            set(() {});
            setState(() {});
          }

          final f = q.text.trim().toLowerCase();
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(c).size.height * .85,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  12 + MediaQuery.of(c).viewInsets.bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'اختيار أساتذتي',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'كل الأساتذة معلّم عليهم وتطلع محاضراتهم. شيل العلامة عن اللي ما تريده وينخفي، وارجع علّمه بأي وقت. أي أستاذ تضيفه الإدارة يطلع لك تلقائياً.',
                      style: TextStyle(color: AppColors.muted, height: 1.6),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: q,
                      onChanged: (_) => set(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'ابحث عن أستاذ...',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () {
                            hid.clear();
                            save();
                          },
                          child: const Text('اختيار الكل'),
                        ),
                        TextButton(
                          onPressed: () {
                            hid.addAll(yt.map((c) => c.id));
                            save();
                          },
                          child: const Text('مسح الكل'),
                        ),
                      ],
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final ch in yt)
                            if (f.isEmpty ||
                                '${ch.name} ${ch.subject}'
                                    .toLowerCase()
                                    .contains(f))
                              CheckboxListTile(
                                value: !hid.contains(ch.id),
                                secondary: _avatar(ch, r: 20),
                                title: Text(ch.name),
                                subtitle: ch.subject.isEmpty
                                    ? null
                                    : Text(ch.subject),
                                onChanged: (_) {
                                  hid.contains(ch.id)
                                      ? hid.remove(ch.id)
                                      : hid.add(ch.id);
                                  save();
                                },
                              ),
                        ],
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                      ),
                      onPressed: () => Navigator.pop(c),
                      child: const Text('تم'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).then((_) {
      if (hid.contains(ytCh)) ytCh = '';
      shown = 20;
      _fetchVideos();
      if (mounted) setState(() {});
    });
  }

  Widget _ytTab() {
    final shownCh = _ytShown;
    final list = _ytVisible();
    final a = ytCh.isNotEmpty ? chans[ytCh] : null;
    final sel = _ytOf(ytCh);
    final recent = ytCh.isEmpty && subject == 'all' && ytQ.text.trim().isEmpty
        ? [
            for (final h in hist)
              if ('${h['c'] ?? ''}'.isEmpty || !hid.contains(h['c'])) h,
          ].take(8).toList()
        : const <Map>[];
    return RefreshIndicator(
      onRefresh: _fetchVideos,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              controller: ytQ,
              onChanged: (_) {
                setState(() => shown = 20);
                final a = ytCh.isNotEmpty ? chans[ytCh] : null;
                if (a != null &&
                    a.next.isNotEmpty &&
                    !a.busy &&
                    _ytVisible().isEmpty) {
                  _loadChan(ytCh, more: true);
                }
              },
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'ابحث بعنوان المحاضرة أو اسم الأستاذ',
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _subjectChips(shownCh),
          if (yt.isEmpty)
            const EmptyState(
              icon: Icons.school_outlined,
              text: 'ما انضاف أي أستاذ بعد\nالإدارة تضيف قنوات المدرسين من لوحة التحكم، وتطلع هنا.',
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 8, 0),
              child: Row(
                children: [
                  const Text(
                    'الأساتذة',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _pickTeachers,
                    icon: const Icon(Icons.groups_outlined, size: 18),
                    label: Text(
                      hid.isEmpty
                          ? 'أساتذتي'
                          : 'أساتذتي (${shownCh.length} من ${yt.length})',
                    ),
                  ),
                ],
              ),
            ),
            _channelsRow(shownCh, ytCh, (id) {
              setState(() {
                ytCh = id;
                shown = 20;
              });
              if (id.isNotEmpty) _loadChan(id);
            }),
          ],
          if (recent.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 8, 4),
              child: Row(
                children: [
                  const Text(
                    'آخر ما شاهدته',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      await TubeStore.histClear();
                      hist = [];
                      setState(() {});
                    },
                    child: const Text('مسح'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 128,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  for (final h in recent)
                    GestureDetector(
                      onTap: () => _play(h),
                      child: Container(
                        width: 150,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 150,
                                height: 84,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    NetImage(
                                      'https://i.ytimg.com/vi/${h['v']}/mqdefault.jpg',
                                    ),
                                    Align(
                                      alignment:
                                          AlignmentDirectional.bottomStart,
                                      child: FractionallySizedBox(
                                        widthFactor:
                                            (((h['p'] as num?) ?? 0) /
                                                    math.max(
                                                      1,
                                                      (h['d'] as num?) ?? 1,
                                                    ))
                                                .clamp(0.0, 1.0)
                                                .toDouble(),
                                        child: Container(
                                          height: 4,
                                          color: const Color(0xFFEF4444),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${h['t'] ?? ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (sel != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      a == null
                          ? 'آخر فيديوهاته'
                          : a.busy
                          ? 'دا يحمّل كل فيديوهات القناة...'
                          : a.fail.isNotEmpty
                          ? a.fail
                          : a.list.isNotEmpty
                          ? '${a.list.length} فيديو محمّل${a.next.isNotEmpty ? ' ، والباقي بزر عرض المزيد' : ' ، هذا كل شي'}'
                          : 'آخر فيديوهاته',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  if (a != null && a.fail.isNotEmpty && !a.busy)
                    TextButton(
                      onPressed: () {
                        a.fail = '';
                        _loadChan(ytCh, more: a.pages > 0);
                      },
                      child: const Text('إعادة المحاولة'),
                    ),
                ],
              ),
            ),
            _openChannelButton(
              'قناة ${sel.name} على يوتيوب',
              'https://www.youtube.com/channel/${sel.id}',
            ),
          ],
          if (yt.isNotEmpty && shownCh.isEmpty)
            const EmptyState(
              icon: Icons.groups_outlined,
              text: 'أخفيت كل الأساتذة\nارجع علّم على اللي تريد تشوف محاضراتهم من "أساتذتي".',
            )
          else if (ytBusy && list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.green),
              ),
            )
          else if (ytErr.isNotEmpty && list.isEmpty)
            _message(ytErr, _fetchVideos)
          else if (list.isEmpty && yt.isNotEmpty && !(a?.busy ?? false))
            const EmptyState(icon: Icons.search_off, text: 'ما لكيت فيديوهات'),
          for (final x in list.take(shown)) _videoCard(x, _ytOf('${x['c']}')!),
          if (list.length > shown ||
              (a != null && (a.next.isNotEmpty || a.busy)))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton(
                onPressed: a != null && a.busy
                    ? null
                    : () {
                        setState(() => shown += 20);
                        if (a != null &&
                            a.next.isNotEmpty &&
                            shown > list.length - 5) {
                          _loadChan(ytCh, more: true);
                        }
                      },
                child: Text(a != null && a.busy ? 'دا يحمّل...' : 'عرض المزيد'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _videoCard(Map x, Channel c) {
    final v = '${x['v']}';
    final p = (x['p'] as num?)?.toInt() ?? 0;
    final w = (x['w'] as num?) ?? 0;
    final wt = '${x['wt'] ?? ''}', at = '${x['at'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _play(x),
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
                          if (w > 0) _views(w) else if (wt.isNotEmpty) wt,
                          if (p > 0)
                            timeAgo(DateTime.fromMillisecondsSinceEpoch(p))
                          else if (at.isNotEmpty)
                            at,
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

/// A teacher's whole channel as it is read, page by page.
class _ChanPages {
  final list = <Map>[];
  String next = '', fail = '';
  bool busy = false;
  int pages = 0;
}
