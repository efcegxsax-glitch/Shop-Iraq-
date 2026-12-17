import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth.dart';
import '../data/models.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chan_request.dart';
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
  final tgQ = TextEditingController();
  int shown = 20, tgShownN = 12;
  Set<String> tgHid = {};
  Map<String, int> tgSeen = {};
  List<String> tgFailed = [];
  final tgMore = <String, _TgMore>{};

  @override
  void dispose() {
    _tgMarkSeen();
    tgQ.dispose();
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
      tgHid = {
        for (final x in jsonDecode(p.getString('isp_tg_hide') ?? '[]') as List)
          '$x'.toLowerCase(),
      };
      final seen = jsonDecode(p.getString('isp_tg_seen') ?? '{}');
      if (seen is Map) {
        tgSeen = {
          for (final e in seen.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
        };
      }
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

  /// A post kept small on the phone (website slim()).
  static Map tgSlim(Map x) {
    final t = '${x['t'] ?? ''}';
    final vd = x['vd'], vo = x['vo'];
    return {
      'c': x['c'],
      'i': x['i'],
      'p': x['p'],
      'w': x['w'],
      't': t.length > 700 ? t.substring(0, 700) : t,
      'im': (x['im'] as List? ?? const []).take(4).toList(),
      'd': (x['d'] as List? ?? const []).take(4).toList(),
      'vd': vd is Map
          ? {'th': vd['th'] ?? '', 'du': vd['du'] ?? '', 'u': vd['u'] ?? ''}
          : null,
      'vo': vo is Map ? {'u': vo['u'] ?? '', 'du': vo['du'] ?? ''} : null,
    };
  }

  List<Channel> get _tgShown => [
    for (final c in tg)
      if (!tgHid.contains(c.id.toLowerCase())) c,
  ];

  Future<void> _fetchPosts({bool force = false}) async {
    final names = _tgShown.map((c) => c.id).toList();
    if (names.isEmpty || tgBusy) return;
    if (!Auth.instance.signedIn) {
      setState(() => tgErr = 'سجّل دخولك حتى تشوف منشورات المدرسين');
      return;
    }
    final p = await SharedPreferences.getInstance();
    final sig = names.join(',').toLowerCase();
    if (!force &&
        p.getString('tg_feed_sig') == sig &&
        DateTime.now().millisecondsSinceEpoch - (p.getInt('tg_feed_at') ?? 0) <
            5 * 60000 &&
        posts.isNotEmpty) {
      return;
    }
    setState(() {
      tgBusy = true;
      tgErr = '';
    });
    try {
      final j = await Auth.instance.workerCall({
        'mode': 'tgfeed',
        'names': names.take(12).toList(),
      });
      posts = [
        for (final x in (j['posts'] as List? ?? const []))
          if (x is Map && x['c'] != null && x['i'] is num) tgSlim(x),
      ];
      tgFailed = [for (final u in (j['fail'] as List? ?? const [])) '$u'];
      await p.setString('tg_feed', jsonEncode(posts.take(80).toList()));
      await p.setString('tg_feed_sig', sig);
      await p.setInt('tg_feed_at', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      if (posts.isEmpty) {
        tgErr = 'ما كدرت أجيب المنشورات، تأكد من النت وجرّب مرة ثانية';
      }
    }
    if (mounted) setState(() => tgBusy = false);
  }

  /// Older posts of one channel, a page at a time (Worker "tgchan").
  Future<void> _tgOlder(String u) async {
    final m = tgMore.putIfAbsent(u.toLowerCase(), _TgMore.new);
    if (m.busy || m.done) return;
    setState(() {
      m.busy = true;
      m.fail = false;
    });
    try {
      var before = m.next;
      if (before < 0) {
        final own = [
          for (final x in posts)
            if ('${x['c']}'.toLowerCase() == u.toLowerCase())
              (x['i'] as num).toInt(),
        ];
        before = own.isEmpty ? 0 : own.reduce(math.min);
      }
      final j = await Auth.instance.workerCall({
        'mode': 'tgchan',
        'u': u,
        'before': before,
      });
      final seen = {
        for (final x in [...posts, ...m.list])
          if ('${x['c']}'.toLowerCase() == u.toLowerCase()) x['i'],
      };
      final got = j['posts'] as List? ?? const [];
      for (final x in got) {
        if (x is Map && x['i'] is num && !seen.contains(x['i'])) {
          m.list.add(tgSlim(x));
        }
      }
      m.next = (j['next'] as num?)?.toInt() ?? 0;
      if (got.isEmpty || m.next == 0) m.done = true;
    } catch (_) {
      m.fail = true;
    }
    if (mounted) setState(() => m.busy = false);
  }

  /// What the student saw stops being "new" next time (isp_tg_seen).
  Future<void> _tgMarkSeen() async {
    final p = await SharedPreferences.getInstance();
    for (final x in posts) {
      final k = '${x['c']}'.toLowerCase();
      final t = (x['p'] as num?)?.toInt() ?? 0;
      if (t > (tgSeen[k] ?? 0)) tgSeen[k] = t;
    }
    await p.setString('isp_tg_seen', jsonEncode(tgSeen));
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
        actions: [
          Builder(
            builder: (c) => IconButton(
              tooltip: 'اطلب إضافة قناة أستاذك',
              onPressed: () => showChanRequest(
                c,
                DefaultTabController.of(c).index == 1 ? 'tg' : 'yt',
              ),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ),
        ],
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

  Channel? _tgOf(String u) {
    for (final c in tg) {
      if (c.id.toLowerCase() == u.toLowerCase()) return c;
    }
    return null;
  }

  List<Map> _tgVisible() {
    final m = tgCh.isNotEmpty ? tgMore[tgCh.toLowerCase()] : null;
    final q = tgQ.text.trim();
    return [...posts, ...?m?.list].where((x) {
      final c = _tgOf('${x['c']}');
      if (c == null || tgHid.contains(c.id.toLowerCase())) return false;
      if (tgCh.isNotEmpty && c.id.toLowerCase() != tgCh.toLowerCase()) {
        return false;
      }
      if (subject != 'all' && c.subject != subject) return false;
      if (q.isNotEmpty) {
        final files = [
          for (final d in (x['d'] as List? ?? const []))
            if (d is Map) '${d['n'] ?? ''}',
        ].join(' ');
        if (!'${x['t'] ?? ''} $files ${c.name}'.contains(q)) return false;
      }
      return true;
    }).toList()..sort(
      (a, b) => ((b['p'] as num?) ?? 0).compareTo((a['p'] as num?) ?? 0),
    );
  }

  void _tgPick() {
    final q = TextEditingController();
    Future<void> save() async {
      final p = await SharedPreferences.getInstance();
      await p.setString('isp_tg_hide', jsonEncode(tgHid.toList()));
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final f = q.text.trim().toLowerCase();
          void flip(Set<String> Function() fn) {
            fn();
            save();
            set(() {});
            setState(() {});
          }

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
                      'كل الأساتذة معلّم عليهم وتطلع منشوراتهم. شيل العلامة عن اللي ما تريده وينخفي، وارجع علّمه بأي وقت. أي أستاذ تضيفه الإدارة يطلع لك تلقائياً.',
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
                          onPressed: () => flip(() => tgHid..clear()),
                          child: const Text('اختيار الكل'),
                        ),
                        TextButton(
                          onPressed: () => flip(
                            () =>
                                tgHid
                                  ..addAll(tg.map((c) => c.id.toLowerCase())),
                          ),
                          child: const Text('مسح الكل'),
                        ),
                      ],
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final ch in tg)
                            if (f.isEmpty ||
                                '${ch.name} ${ch.subject} ${ch.id}'
                                    .toLowerCase()
                                    .contains(f))
                              CheckboxListTile(
                                value: !tgHid.contains(ch.id.toLowerCase()),
                                secondary: _avatar(ch, r: 20),
                                title: Text(ch.name),
                                subtitle: ch.subject.isEmpty
                                    ? null
                                    : Text(ch.subject),
                                onChanged: (_) => flip(() {
                                  final k = ch.id.toLowerCase();
                                  tgHid.contains(k)
                                      ? tgHid.remove(k)
                                      : tgHid.add(k);
                                  return tgHid;
                                }),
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
      if (tgHid.contains(tgCh.toLowerCase())) tgCh = '';
      tgShownN = 12;
      _fetchPosts();
      if (mounted) setState(() {});
    });
  }

  Widget _tgTab() {
    final shownCh = _tgShown;
    final list = _tgVisible();
    final sel = _tgOf(tgCh);
    final m = tgCh.isNotEmpty ? tgMore[tgCh.toLowerCase()] : null;
    final failed = [for (final u in tgFailed) _tgOf(u)?.name ?? u];
    Widget? more;
    if (list.length > tgShownN) {
      more = TextButton(
        onPressed: () => setState(() => tgShownN += 12),
        child: const Text('عرض المزيد'),
      );
    } else if (tgCh.isNotEmpty) {
      more = m != null && m.busy
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'دا يحمّل المنشورات القديمة...',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            )
          : m != null && m.done
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'هذا كل المنشورات',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            )
          : TextButton(
              onPressed: () => _tgOlder(tgCh),
              child: Text(
                m != null && m.fail
                    ? 'تعذر التحميل، أعد المحاولة'
                    : 'منشورات أقدم',
              ),
            );
    }
    return RefreshIndicator(
      onRefresh: () => _fetchPosts(force: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              controller: tgQ,
              onChanged: (_) => setState(() => tgShownN = 12),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'ابحث بالمنشورات والملفات',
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
          if (tg.isEmpty)
            const EmptyState(
              icon: Icons.send_outlined,
              text: 'ما انضافت أي قناة بعد\nالإدارة تضيف قنوات تلكرام من لوحة التحكم، أو اطلب إضافة قناة أستاذك من تحت.',
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 8, 0),
              child: Row(
                children: [
                  const Text(
                    'القنوات',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _tgPick,
                    icon: const Icon(Icons.groups_outlined, size: 18),
                    label: Text(
                      tgHid.isEmpty
                          ? 'أساتذتي'
                          : 'أساتذتي (${shownCh.length} من ${tg.length})',
                    ),
                  ),
                ],
              ),
            ),
            _channelsRow(shownCh, tgCh, (id) {
              setState(() {
                tgCh = id;
                tgShownN = 12;
              });
              if (id.isNotEmpty) _tgOlder(id);
            }),
          ],
          if (sel != null)
            _openChannelButton(
              'افتح ${sel.name} بالتلكرام',
              'https://t.me/${sel.id}',
            ),
          if (failed.isNotEmpty && tgCh.isEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'ما انقرأت منشورات: ${failed.join('، ')} (يمكن القناة مو عامة)',
                style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
              ),
            ),
          if (tg.isNotEmpty && shownCh.isEmpty)
            EmptyState(
              icon: Icons.groups_outlined,
              text:
                  'أخفيت كل الأساتذة\nارجع علّم على اللي تريد تشوف منشوراتهم.',
            )
          else if (tgBusy && list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.green),
              ),
            )
          else if (tgErr.isNotEmpty && posts.isEmpty)
            _message(tgErr, () => _fetchPosts(force: true))
          else if (list.isEmpty && tg.isNotEmpty && !(m?.busy ?? false))
            EmptyState(
              icon: Icons.search_off,
              text: posts.isNotEmpty
                  ? 'ما لكيت منشورات'
                  : 'ما كدرت أقرأ منشورات هذه القنوات',
            ),
          for (final x in list.take(tgShownN))
            _postCard(x, _tgOf('${x['c']}')!),
          ?more,
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: OutlinedButton.icon(
              onPressed: () => showChanRequest(context, 'tg'),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('اطلب إضافة قناة أستاذك'),
            ),
          ),
        ],
      ),
    );
  }

  void _tgImage(String u) => showDialog(
    context: context,
    builder: (c) => GestureDetector(
      onTap: () => Navigator.pop(c),
      child: Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Center(child: NetImage(u, fit: BoxFit.contain)),
            ),
            Positioned(
              top: 30,
              left: 10,
              child: IconButton(
                onPressed: () => Navigator.pop(c),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _postCard(Map x, Channel c) {
    final key = '${x['c']}/${x['i']}';
    final text = '${x['t'] ?? ''}';
    final long = text.length > 260 || '\n'.allMatches(text).length > 5;
    final open = openPosts.contains(key);
    final p = (x['p'] as num?)?.toInt() ?? 0;
    final w = (x['w'] as num?) ?? 0;
    final fresh = p > (tgSeen[c.id.toLowerCase()] ?? 0);
    final imgs = [
      for (final u in (x['im'] as List? ?? const []))
        if ('$u'.startsWith('https://')) '$u',
    ];
    final files = [
      for (final d in (x['d'] as List? ?? const []))
        if (d is Map) d,
    ];
    final vd = x['vd'] is Map ? x['vd'] as Map : null;
    final vo = x['vo'] is Map ? x['vo'] as Map : null;
    final url = 'https://t.me/${x['c']}/${x['i']}';
    String ok(Object? u) => '$u'.startsWith('https://') ? '$u' : '';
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
                        if (w > 0) _views(w),
                      ].join(' · '),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (fresh)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.copper,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'جديد',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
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
                  ? GestureDetector(
                      onTap: () => _tgImage(imgs.first),
                      child: NetImage(imgs.first),
                    )
                  : GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                      children: [
                        for (final u in imgs)
                          GestureDetector(
                            onTap: () => _tgImage(u),
                            child: NetImage(u, fit: BoxFit.cover),
                          ),
                      ],
                    ),
            ),
          ],
          if (vd != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GestureDetector(
                // plays from Telegram's servers; nothing is kept on the phone
                onTap: () => openLink(
                  context,
                  ok(vd['u']).isNotEmpty ? ok(vd['u']) : url,
                  title: c.name,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ok(vd['th']).isNotEmpty
                            ? NetImage(ok(vd['th']), fit: BoxFit.cover)
                            : Container(color: Colors.black87),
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
                        if ('${vd['du'] ?? ''}'.isNotEmpty)
                          Positioned(
                            bottom: 6,
                            left: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              color: Colors.black54,
                              child: Text(
                                '${vd['du']}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (vo != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ListTile(
                tileColor: AppColors.chip,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(Icons.mic, color: AppColors.copper),
                title: Text(
                  'رسالة صوتية${'${vo['du'] ?? ''}'.isNotEmpty ? ' ${vo['du']}' : ''}',
                ),
                subtitle: Text(
                  ok(vo['u']).isNotEmpty ? 'اضغط حتى تسمعها' : 'تنفتح بتلكرام',
                ),
                trailing: const Icon(Icons.play_circle_outline),
                onTap: () => openLink(
                  context,
                  ok(vo['u']).isNotEmpty ? ok(vo['u']) : url,
                  title: c.name,
                ),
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
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => openLink(context, url, title: c.name),
              icon: const Icon(Icons.send, size: 16),
              label: const Text('افتح بتلكرام'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Older posts of one Telegram channel (website MORE[u]).
class _TgMore {
  final list = <Map>[];
  int next = -1;
  bool busy = false, fail = false, done = false;
}

/// A teacher's whole channel as it is read, page by page.
class _ChanPages {
  final list = <Map>[];
  String next = '', fail = '';
  bool busy = false;
  int pages = 0;
}
