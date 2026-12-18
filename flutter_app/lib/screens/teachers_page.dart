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

const _ytRed = Color(0xFFE5322D);
const _tgBlue = Color(0xFF2AABEE);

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
  int tab = 0; // 0 YouTube, 1 Telegram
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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      toolbarHeight: 48,
    ),
    body: IndexedStack(index: tab, children: [_ytTab(), _tgTab()]),
  );

  // ----- shared bits -----

  static Widget _bub(double d, double a) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: a),
    ),
  );

  /// Big title, the green card and the YouTube / Telegram switch: the top
  /// of both lists, so it scrolls away with them.
  Widget _head() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'قنوات المدرسين',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'محاضرات وملفات أساتذتك من يوتيوب وتلكرام بمكان واحد',
          style: TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 14),
        _heroCard(),
        const SizedBox(height: 14),
        _segment(),
      ],
    ),
  );

  Widget _heroCard() {
    Widget stat(int n, String l) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            FullText(
              '$n',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w900,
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
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF2A7A50), AppColors.greenDark],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x331C5B3A),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PositionedDirectional(end: -30, top: -40, child: _bub(130, .07)),
          PositionedDirectional(start: 40, bottom: -60, child: _bub(100, .05)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .16),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .25),
                        ),
                      ),
                      child: const Icon(
                        Icons.cast_for_education_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ادرس ويا أفضل الأساتذة',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'كل محاضرة أو ملف ينزل بقنواتهم يوصلك هنا',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    stat(yt.length, 'قناة يوتيوب'),
                    stat(tg.length, 'قناة تلكرام'),
                    stat(hist.length, 'شاهدتها'),
                  ],
                ),
                const SizedBox(height: 12),
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        showChanRequest(context, tab == 1 ? 'tg' : 'yt'),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 11,
                        horizontal: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_circle_rounded,
                            color: AppColors.green,
                            size: 20,
                          ),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'اطلب إضافة قناة أستاذك',
                              style: TextStyle(
                                color: AppColors.green,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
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

  /// YouTube / Telegram, a segmented control like iOS.
  Widget _segment() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.chip,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        for (final (i, l, ic, col, n) in [
          (0, 'يوتيوب', Icons.smart_display_rounded, _ytRed, _ytShown.length),
          (1, 'تلكرام', Icons.send_rounded, _tgBlue, _tgShown.length),
        ])
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => tab = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: tab == i ? AppColors.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: tab == i
                      ? const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(ic, size: 20, color: tab == i ? col : AppColors.muted),
                    const SizedBox(width: 6),
                    Text(
                      l,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: tab == i ? AppColors.text : AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: tab == i
                            ? col.withValues(alpha: .12)
                            : AppColors.border,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$n',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: tab == i ? col : AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _searchField(
    TextEditingController ctl,
    String hint,
    void Function() onChanged,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
    child: TextField(
      controller: ctl,
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.card,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.green, width: 1.6),
        ),
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: ctl.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'امسح',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  ctl.clear();
                  onChanged();
                },
              ),
      ),
    ),
  );

  /// A section title: tinted icon square, title, count and an action.
  Widget _title(
    IconData icon,
    Color color,
    String text, {
    String? count,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: color, size: 19),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 6),
          Text(
            count,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const Spacer(),
        ?trailing,
      ],
    ),
  );

  Widget _pill(
    String label,
    IconData? icon,
    VoidCallback? onTap, {
    Color color = AppColors.green,
  }) => Material(
    color: color.withValues(alpha: .1),
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _moreBtn(String label, VoidCallback? onTap) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
    child: FilledButton.tonal(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.greenLight,
        foregroundColor: AppColors.green,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontWeight: FontWeight.w800,
        ),
      ),
      child: Text(label),
    ),
  );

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

  /// The avatar inside a coloured ring (YouTube red / Telegram blue).
  Widget _ringed(Channel c, Color accent, {double r = 20, bool on = true}) =>
      Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: on
              ? LinearGradient(
                  colors: [accent, accent.withValues(alpha: .45)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                )
              : null,
          color: on ? null : AppColors.border,
        ),
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
          child: _avatar(c, r: r),
        ),
      );

  Widget _channelsRow(
    List<Channel> list,
    String sel,
    Color accent,
    void Function(String) onSel,
  ) => SizedBox(
    height: 128,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      children: [
        for (final c in list)
          if (subject == 'all' || c.subject == subject)
            GestureDetector(
              onTap: () => onSel(sel == c.id ? '' : c.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 88,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                decoration: BoxDecoration(
                  color: sel == c.id
                      ? accent.withValues(alpha: .08)
                      : AppColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: sel == c.id ? accent : const Color(0x0F2A2622),
                    width: sel == c.id ? 1.6 : 1,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A2A2622),
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _ringed(c, accent, r: 24, on: sel == c.id),
                    const SizedBox(height: 6),
                    Expanded(
                      child: FullText(
                        c.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in ['all', ...subs])
            GestureDetector(
              onTap: () => setState(() {
                subject = s;
                ytCh = '';
                tgCh = '';
              }),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: subject == s ? AppColors.green : AppColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: subject == s ? AppColors.green : AppColors.border,
                  ),
                  boxShadow: subject == s
                      ? const [
                          BoxShadow(
                            color: Color(0x401C5B3A),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  s == 'all' ? 'الكل' : s,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: subject == s ? Colors.white : AppColors.text,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _message(String text, VoidCallback retry) => Container(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
    decoration: cardDecoration(radius: 22),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.greenLight,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Auth.instance.signedIn
                ? Icons.wifi_off_rounded
                : Icons.lock_outline_rounded,
            color: AppColors.green,
            size: 30,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
          ),
          onPressed: Auth.instance.signedIn
              ? retry
              : () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const LoginPage()))
                    .then((_) => _load()),
          icon: Icon(
            Auth.instance.signedIn
                ? Icons.refresh_rounded
                : Icons.login_rounded,
            size: 20,
          ),
          label: Text(Auth.instance.signedIn ? 'جرّب مرة ثانية' : 'سجّل دخولك'),
        ),
      ],
    ),
  );

  /// The picked teacher: avatar, a line about what is loaded, and a button
  /// to the channel itself.
  Widget _selCard(
    Channel c,
    Color accent,
    String line,
    String openLabel,
    String url, {
    Widget? extra,
    required VoidCallback onClose,
  }) => Container(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    padding: const EdgeInsets.all(12),
    decoration: cardDecoration(radius: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _ringed(c, accent, r: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [if (c.subject.isNotEmpty) c.subject, line].join(' · '),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'كل الأساتذة',
              onPressed: onClose,
              style: IconButton.styleFrom(backgroundColor: AppColors.chip),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => openLink(context, url, title: openLabel),
                style: FilledButton.styleFrom(
                  backgroundColor: accent.withValues(alpha: .1),
                  foregroundColor: accent,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  textStyle: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(openLabel),
              ),
            ),
            if (extra != null) ...[const SizedBox(width: 8), extra],
          ],
        ),
      ],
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
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          _head(),
          _searchField(ytQ, 'ابحث بعنوان المحاضرة أو اسم الأستاذ', () {
            setState(() => shown = 20);
            final a = ytCh.isNotEmpty ? chans[ytCh] : null;
            if (a != null &&
                a.next.isNotEmpty &&
                !a.busy &&
                _ytVisible().isEmpty) {
              _loadChan(ytCh, more: true);
            }
          }),
          _subjectChips(shownCh),
          if (yt.isEmpty)
            const EmptyState(
              icon: Icons.school_outlined,
              text: 'ما انضاف أي أستاذ بعد\nالإدارة تضيف قنوات المدرسين من لوحة التحكم، وتطلع هنا.',
            )
          else ...[
            _title(
              Icons.school_rounded,
              AppColors.green,
              'الأساتذة',
              count:
                  '${shownCh.where((c) => subject == 'all' || c.subject == subject).length}',
              trailing: _pill(
                hid.isEmpty
                    ? 'أساتذتي'
                    : 'أساتذتي (${shownCh.length} من ${yt.length})',
                Icons.tune_rounded,
                _pickTeachers,
              ),
            ),
            _channelsRow(shownCh, ytCh, _ytRed, (id) {
              setState(() {
                ytCh = id;
                shown = 20;
              });
              if (id.isNotEmpty) _loadChan(id);
            }),
          ],
          if (recent.isNotEmpty) ...[
            _title(
              Icons.history_rounded,
              const Color(0xFFE58A1F),
              'آخر ما شاهدته',
              trailing: _pill('مسح', Icons.delete_outline_rounded, () async {
                await TubeStore.histClear();
                hist = [];
                setState(() {});
              }, color: AppColors.muted),
            ),
            SizedBox(
              height: 162,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                children: [
                  for (final h in recent)
                    GestureDetector(
                      onTap: () => _play(h),
                      child: Container(
                        width: 168,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: cardDecoration(radius: 18),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 94,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  NetImage(
                                    'https://i.ytimg.com/vi/${h['v']}/mqdefault.jpg',
                                  ),
                                  Center(
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: const BoxDecoration(
                                        color: Color(0xE6FFFFFF),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        color: _ytRed,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                  Align(
                                    alignment: AlignmentDirectional.bottomStart,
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
                                        color: _ytRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  7,
                                  10,
                                  6,
                                ),
                                child: FullText(
                                  '${h['t'] ?? ''}',
                                  maxLines: 2,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.3,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (sel != null)
            _selCard(
              sel,
              _ytRed,
              a == null
                  ? 'آخر فيديوهاته'
                  : a.busy
                  ? 'دا يحمّل كل فيديوهات القناة...'
                  : a.fail.isNotEmpty
                  ? a.fail
                  : a.list.isNotEmpty
                  ? '${a.list.length} فيديو محمّل${a.next.isNotEmpty ? ' ، والباقي بزر عرض المزيد' : ' ، هذا كل شي'}'
                  : 'آخر فيديوهاته',
              'قناته على يوتيوب',
              'https://www.youtube.com/channel/${sel.id}',
              onClose: () => setState(() {
                ytCh = '';
                shown = 20;
              }),
              extra: a != null && a.fail.isNotEmpty && !a.busy
                  ? IconButton.filledTonal(
                      tooltip: 'إعادة المحاولة',
                      onPressed: () {
                        a.fail = '';
                        _loadChan(ytCh, more: a.pages > 0);
                      },
                      icon: const Icon(Icons.refresh_rounded),
                    )
                  : null,
            ),
          if (yt.isNotEmpty && shownCh.isNotEmpty)
            _title(
              Icons.smart_display_rounded,
              _ytRed,
              sel == null ? 'أحدث المحاضرات' : 'محاضرات ${sel.name}',
              count: list.isEmpty ? null : '${list.length}',
            ),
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
            _moreBtn(
              a != null && a.busy ? 'دا يحمّل...' : 'عرض المزيد',
              a != null && a.busy
                  ? null
                  : () {
                      setState(() => shown += 20);
                      if (a != null &&
                          a.next.isNotEmpty &&
                          shown > list.length - 5) {
                        _loadChan(ytCh, more: true);
                      }
                    },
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
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      decoration: cardDecoration(radius: 22),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _play(x),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetImage('https://i.ytimg.com/vi/$v/hqdefault.jpg'),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0x66000000)],
                          stops: [.55, 1],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          color: Color(0xEEFFFFFF),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Color(0x40000000), blurRadius: 14),
                          ],
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: _ytRed,
                          size: 38,
                        ),
                      ),
                    ),
                    if (c.subject.isNotEmpty)
                      PositionedDirectional(
                        top: 10,
                        start: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xEBFFFFFF),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            c.subject,
                            style: const TextStyle(
                              color: AppColors.green,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ringed(c, _ytRed, r: 17),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${x['t'] ?? ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 4),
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
              ),
            ],
          ),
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
    Widget note(String t) => Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        t,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted),
      ),
    );
    if (list.length > tgShownN) {
      more = _moreBtn('عرض المزيد', () => setState(() => tgShownN += 12));
    } else if (tgCh.isNotEmpty) {
      more = m != null && m.busy
          ? note('دا يحمّل المنشورات القديمة...')
          : m != null && m.done
          ? note('هذا كل المنشورات')
          : _moreBtn(
              m != null && m.fail
                  ? 'تعذر التحميل، أعد المحاولة'
                  : 'منشورات أقدم',
              () => _tgOlder(tgCh),
            );
    }
    return RefreshIndicator(
      onRefresh: () => _fetchPosts(force: true),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          _head(),
          _searchField(
            tgQ,
            'ابحث بالمنشورات والملفات',
            () => setState(() => tgShownN = 12),
          ),
          _subjectChips(shownCh),
          if (tg.isEmpty)
            const EmptyState(
              icon: Icons.send_outlined,
              text: 'ما انضافت أي قناة بعد\nالإدارة تضيف قنوات تلكرام من لوحة التحكم، أو اطلب إضافة قناة أستاذك من فوك.',
            )
          else ...[
            _title(
              Icons.campaign_rounded,
              _tgBlue,
              'القنوات',
              count:
                  '${shownCh.where((c) => subject == 'all' || c.subject == subject).length}',
              trailing: _pill(
                tgHid.isEmpty
                    ? 'أساتذتي'
                    : 'أساتذتي (${shownCh.length} من ${tg.length})',
                Icons.tune_rounded,
                _tgPick,
              ),
            ),
            _channelsRow(shownCh, tgCh, _tgBlue, (id) {
              setState(() {
                tgCh = id;
                tgShownN = 12;
              });
              if (id.isNotEmpty) _tgOlder(id);
            }),
          ],
          if (sel != null)
            _selCard(
              sel,
              _tgBlue,
              'منشوراته وملفاته',
              'افتحها بالتلكرام',
              'https://t.me/${sel.id}',
              onClose: () => setState(() {
                tgCh = '';
                tgShownN = 12;
              }),
            ),
          if (failed.isNotEmpty && tgCh.isEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: Color(0xFF92400E),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ما انقرأت منشورات: ${failed.join('، ')} (يمكن القناة مو عامة)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF92400E),
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (tg.isNotEmpty && shownCh.isNotEmpty)
            _title(
              Icons.forum_rounded,
              _tgBlue,
              sel == null ? 'آخر المنشورات' : 'منشورات ${sel.name}',
              count: list.isEmpty ? null : '${list.length}',
            ),
          if (tg.isNotEmpty && shownCh.isEmpty)
            const EmptyState(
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

  Widget _fileTile(
    IconData icon,
    Color color,
    String title,
    Widget? sub,
    IconData trailing,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Material(
      color: AppColors.chip,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    if (sub != null)
                      DefaultTextStyle.merge(
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                        ),
                        child: sub,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(trailing, size: 20, color: AppColors.muted),
            ],
          ),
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
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ringed(c, _tgBlue, r: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                      ),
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
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFD2793E), AppColors.copper],
                    ),
                    borderRadius: BorderRadius.circular(20),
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
            const SizedBox(height: 10),
            SelectableText(
              long && !open
                  ? '${text.substring(0, text.length.clamp(0, 260))}…'
                  : text,
              style: const TextStyle(height: 1.7, fontSize: 14),
            ),
            if (long)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _pill(
                  open ? 'أقل' : 'المزيد',
                  open
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  () => setState(
                    () => open ? openPosts.remove(key) : openPosts.add(key),
                  ),
                  color: AppColors.muted,
                ),
              ),
          ],
          if (imgs.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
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
              padding: const EdgeInsets.only(top: 10),
              child: GestureDetector(
                // plays from Telegram's servers; nothing is kept on the phone
                onTap: () => openLink(
                  context,
                  ok(vd['u']).isNotEmpty ? ok(vd['u']) : url,
                  title: c.name,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ok(vd['th']).isNotEmpty
                            ? NetImage(ok(vd['th']), fit: BoxFit.cover)
                            : Container(color: Colors.black87),
                        Center(
                          child: Container(
                            width: 54,
                            height: 54,
                            decoration: const BoxDecoration(
                              color: Color(0xEEFFFFFF),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: _tgBlue,
                              size: 36,
                            ),
                          ),
                        ),
                        if ('${vd['du'] ?? ''}'.isNotEmpty)
                          Positioned(
                            bottom: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${vd['du']}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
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
            _fileTile(
              Icons.mic_rounded,
              const Color(0xFF8B5CF6),
              'رسالة صوتية${'${vo['du'] ?? ''}'.isNotEmpty ? ' ${vo['du']}' : ''}',
              Text(
                ok(vo['u']).isNotEmpty ? 'اضغط حتى تسمعها' : 'تنفتح بتلكرام',
              ),
              Icons.play_circle_rounded,
              () => openLink(
                context,
                ok(vo['u']).isNotEmpty ? ok(vo['u']) : url,
                title: c.name,
              ),
            ),
          for (final d in files)
            _fileTile(
              Icons.description_rounded,
              AppColors.copper,
              '${d['n'] ?? 'ملف'}',
              d['z'] == null
                  ? null
                  : Text('${d['z']}', textDirection: TextDirection.ltr),
              Icons.open_in_new_rounded,
              () => openLink(context, url, title: c.name),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => openLink(context, url, title: c.name),
              style: TextButton.styleFrom(foregroundColor: _tgBlue),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text(
                'افتح بتلكرام',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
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
