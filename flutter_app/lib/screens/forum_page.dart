// المنتدى (website: js/forum.js): the students' board as a question and
// answer feed. Posts are questions, discussions or tips; the asker marks the
// answer that solved it, answers get "helpful" votes, posts can be searched,
// sorted (newest, hot, unanswered), saved and filtered by subject, and older
// posts load on demand. Same data as the website: forumThreads/{id} and
// forumAnswers/{threadId}/{id}.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart' show timeAgo;
import '../data/rtdb.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import '../widgets/vip.dart';
import '../widgets/report_sheet.dart';
import 'account_pages.dart' show Avatar, LoginPage;
import 'chat_pages.dart' show ChatThreadPage, MyProfile, filterBadWords;

const fmSubjects = [
  ('all', 'الكل', Icons.grid_view_rounded, Color(0xFF475569)),
  ('arabic', 'العربي', Icons.translate_rounded, Color(0xFF0D9488)),
  ('english', 'الإنكليزي', Icons.public_rounded, Color(0xFF7C3AED)),
  ('math', 'الرياضيات', Icons.functions_rounded, Color(0xFF2563EB)),
  ('chemistry', 'الكيمياء', Icons.science_outlined, Color(0xFF16A34A)),
  ('physics', 'الفيزياء', Icons.bolt_rounded, Color(0xFFEA580C)),
  ('biology', 'الأحياء', Icons.biotech_outlined, Color(0xFFDB2777)),
  ('other', 'أخرى', Icons.category_outlined, Color(0xFF64748B)),
];
const fmKinds = {
  'q': ('سؤال', Icons.help_outline_rounded),
  'chat': ('نقاش', Icons.forum_outlined),
  'tip': ('نصيحة', Icons.lightbulb_outline_rounded),
};
const _tabs = [
  ('new', 'الأحدث'),
  ('hot', 'الرائج'),
  ('open', 'بلا إجابة'),
  ('saved', 'محفوظاتي'),
  ('mine', 'منشوراتي'),
];

(String, String, IconData, Color) fmSubj(Object? id) =>
    fmSubjects.firstWhere((x) => x.$1 == id, orElse: () => fmSubjects.last);
int fmLikes(Map o) => o['likes'] is Map ? (o['likes'] as Map).length : 0;
int _n(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);
int fmAnswers(Map t) => _n(t['answersCount']);

/// "Hot": helpful votes and answers, fading with age (website _fmScore).
double fmScore(Map t, int now) {
  final hours = math.max(0, (now - _n(t['id'])) / 3600000);
  return (fmLikes(t) * 2 + fmAnswers(t) * 3 + 1) / math.pow(hours + 2, 1.2);
}

/// Open questions: asked, no best answer, no answers.
bool fmOpenQ(Map t) =>
    t['kind'] == 'q' && t['best'] == null && fmAnswers(t) == 0;

/// The feed's rows for a tab, subject and search (website fmRender).
List<Map> fmFilter(
  List<Map> all, {
  String tab = 'new',
  String subj = 'all',
  String q = '',
  String? me,
  List<int> saved = const [],
  int? now,
}) {
  var rows = all;
  if (subj != 'all') rows = rows.where((t) => t['subject'] == subj).toList();
  final qq = q.trim().toLowerCase();
  if (qq.isNotEmpty) {
    rows = rows
        .where(
          (t) =>
              '${t['title'] ?? ''} ${t['body'] ?? ''} ${t['authorName'] ?? ''}'
                  .toLowerCase()
                  .contains(qq),
        )
        .toList();
  }
  switch (tab) {
    case 'open':
      rows = rows.where(fmOpenQ).toList();
    case 'mine':
      rows = rows.where((t) => me != null && t['authorUid'] == me).toList();
    case 'saved':
      rows = rows.where((t) => saved.contains(_n(t['id']))).toList();
    case 'hot':
      final t0 = now ?? DateTime.now().millisecondsSinceEpoch;
      rows = [...rows]
        ..sort((a, b) => fmScore(b, t0).compareTo(fmScore(a, t0)));
  }
  return rows;
}

/// Answers in order: the best first, then the most helpful, then oldest.
List<Map> fmSortAnswers(Map t, List<Map> ans) => [...ans]
  ..sort((a, b) {
    final ba = t['best'] == a['id'] ? 1 : 0, bb = t['best'] == b['id'] ? 1 : 0;
    if (ba != bb) return bb - ba;
    final l = fmLikes(b) - fmLikes(a);
    if (l != 0) return l;
    return _n(a['id']).compareTo(_n(b['id']));
  });

List<Map> _withIds(Object? v) {
  final out = <Map>[];
  if (v is Map) {
    v.forEach((k, e) {
      if (e is Map) {
        final m = Map<String, dynamic>.from(e);
        m['id'] = _n(m['id'] ?? k);
        if (m['id'] == 0) m['id'] = _n(k);
        out.add(m);
      }
    });
  }
  return out;
}

const _sv = {'.sv': 'timestamp'};

/// The board's shared state (the newest 40 and the older pages loaded).
class _Store {
  final latest = <Map>[], older = <Map>[];
  bool got = false, oldEnd = false, oldLoading = false;
  final ans = <int, List<Map>>{};

  List<Map> all() {
    final m = <int, Map>{};
    for (final t in latest) {
      m[_n(t['id'])] = t;
    }
    for (final t in older) {
      m.putIfAbsent(_n(t['id']), () => t);
    }
    return m.values.toList()
      ..sort((a, b) => _n(b['id']).compareTo(_n(a['id'])));
  }

  Map? byId(int id) {
    for (final t in all()) {
      if (_n(t['id']) == id) return t;
    }
    return null;
  }
}

class ForumPage extends StatefulWidget {
  const ForumPage({super.key, @visibleForTesting this.sample});

  /// Tests only: posts shown instead of the database's.
  final List<Map>? sample;
  @override
  State<ForumPage> createState() => _ForumPageState();
}

class _ForumPageState extends State<ForumPage> {
  final s = _Store();
  String tab = 'new', subj = 'all', q = '';
  List<int> saved = [];
  Timer? _poll, _qT;
  String? get me => Auth.instance.uid;

  @override
  void initState() {
    super.initState();
    _loadSaved();
    final sm = widget.sample;
    if (sm != null) {
      s.latest.addAll(sm);
      s.got = true;
      s.oldEnd = true;
      return;
    }
    _load(cachedFirst: true);
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _qT?.cancel();
    super.dispose();
  }

  static const _query = {'orderBy': '"\$key"', 'limitToLast': '40'};
  Future<void> _load({bool cachedFirst = false}) async {
    if (cachedFirst) {
      final c = await Rtdb.instance.cached('forumThreads', query: _query);
      if (c != null && mounted && !s.got) {
        setState(
          () => s.latest
            ..clear()
            ..addAll(_withIds(c)),
        );
      }
    }
    final v = await Rtdb.instance.get('forumThreads', query: _query);
    if (!mounted) return;
    setState(() {
      if (v != null) {
        s.latest
          ..clear()
          ..addAll(_withIds(v));
      }
      s.got = true;
    });
  }

  Future<void> _older() async {
    if (s.oldLoading || s.oldEnd) return;
    setState(() => s.oldLoading = true);
    final a = s.all();
    final min = a.isEmpty
        ? DateTime.now().millisecondsSinceEpoch
        : _n(a.last['id']);
    try {
      final v = await Auth.instance
          .getAs(
            'forumThreads',
            query: {
              'orderBy': '"\$key"',
              'endAt': '"${min - 1}"',
              'limitToLast': '30',
            },
          )
          .catchError(
            (_) => Rtdb.instance.get(
              'forumThreads',
              query: {
                'orderBy': '"\$key"',
                'endAt': '"${min - 1}"',
                'limitToLast': '30',
              },
            ),
          );
      final got = _withIds(v);
      s.older.addAll(got);
      if (got.length < 30) s.oldEnd = true;
    } catch (_) {
      _toast('ما كدرت أحمّل المنشورات الأقدم');
    }
    if (mounted) setState(() => s.oldLoading = false);
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  String get _savedKey => 'isp:fm:saved:${me ?? 'guest'}';
  Future<void> _loadSaved() async {
    final p = await SharedPreferences.getInstance();
    try {
      final l = jsonDecode(p.getString(_savedKey) ?? '[]') as List;
      if (mounted) setState(() => saved = [for (final x in l) _n(x)]);
    } catch (_) {}
  }

  Future<void> _save(int id) async {
    final had = saved.contains(id);
    setState(() => had ? saved.remove(id) : saved.insert(0, id));
    _toast(had ? 'انشالت من محفوظاتك' : 'انحفظ المنشور');
    final p = await SharedPreferences.getInstance();
    await p.setString(_savedKey, jsonEncode(saved.take(200).toList()));
  }

  bool _needLogin(String msg) {
    if (Auth.instance.signedIn) return false;
    _toast(msg);
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return true;
  }

  Future<void> _like(Map t, {String? path}) async {
    if (_needLogin('سجّل دخولك حتى تتفاعل')) return;
    final uid = me!;
    final likes = (t['likes'] is Map)
        ? Map<String, dynamic>.from(t['likes'] as Map)
        : <String, dynamic>{};
    final had = likes.containsKey(uid);
    had ? likes.remove(uid) : likes[uid] = true;
    setState(() => t['likes'] = likes);
    final ok = await Auth.instance.putAs(
      '${path ?? 'forumThreads/${t['id']}'}/likes/$uid',
      had ? null : true,
    );
    if (!ok && mounted) {
      had ? likes[uid] = true : likes.remove(uid);
      setState(() {});
      _toast('ما انحسبت، حاول مرة ثانية');
    }
  }

  void _openThread(Map t) => Navigator.of(context)
      .push(
        MaterialPageRoute(
          builder: (_) => _ThreadPage(
            store: s,
            id: _n(t['id']),
            saved: saved,
            onSave: _save,
            onLike: _like,
          ),
        ),
      )
      .then((_) {
        if (mounted) setState(() {});
      });

  Future<void> _compose() async {
    if (_needLogin('سجّل دخولك حتى تنشر')) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _Compose(subj: subj == 'all' ? null : subj),
    );
    if (ok == true) {
      setState(() {
        tab = 'new';
        subj = 'all';
      });
      _toast('اننشر منشورك');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = s.all();
    final rows = fmFilter(
      all,
      tab: tab,
      subj: subj,
      q: q,
      me: me,
      saved: saved,
    );
    final open = all.where(fmOpenQ).length,
        solved = all.where((t) => t['best'] != null).length;
    return Scaffold(
      backgroundColor: AppColors.bg,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _compose,
        backgroundColor: _gold,
        foregroundColor: _ink,
        icon: const AkIcon(Icons.edit_outlined),
        label: const Text(
          'اكتب',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 90),
          children: [
            _top(all.length, open, solved),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _list(rows),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _top(int total, int open, int solved) {
    final pad = MediaQuery.paddingOf(context).top;
    Widget stat(int v, String l, IconData ic) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .1),
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(16),
            topEnd: Radius.circular(16),
            bottomEnd: Radius.circular(16),
            bottomStart: Radius.circular(4),
          ),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AkIcon(ic, size: 15, color: _gold),
                const SizedBox(width: 4),
                Text(
                  '$v',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            Text(
              l,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.fromLTRB(8, pad + 6, 8, 0),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Bubbles())),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'رجوع',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'المنتدى',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'منتدى الطلاب',
                      style: TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 22,
                      ),
                    ),
                    const Text(
                      'اسأل، جاوب، وشارك اللي يفيد زملاءك',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        stat(total, 'منشور', Icons.forum_rounded),
                        const SizedBox(width: 6),
                        stat(open, 'بلا إجابة', Icons.help_outline_rounded),
                        const SizedBox(width: 6),
                        stat(solved, 'انحلّت', Icons.verified_rounded),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      maxLength: 60,
                      onChanged: (v) {
                        _qT?.cancel();
                        _qT = Timer(
                          const Duration(milliseconds: 200),
                          () => setState(() => q = v),
                        );
                      },
                      decoration: InputDecoration(
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        prefixIcon: const AkIcon(
                          Icons.search_rounded,
                          color: AppColors.green,
                        ),
                        hintText: 'دوّر بالمنشورات...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    for (final (k, l) in _tabs)
                      InkWell(
                        onTap: () => setState(() => tab = k),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: tab == k ? _gold : Colors.transparent,
                                width: 3,
                              ),
                            ),
                          ),
                          child: Text(
                            l,
                            style: TextStyle(
                              color: tab == k ? _gold : Colors.white70,
                              fontWeight: tab == k
                                  ? FontWeight.w900
                                  : FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _list(List<Map> rows) => [
    SizedBox(
      height: 84,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final x in fmSubjects)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => subj = x.$1),
              child: SizedBox(
                width: 66,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: subj == x.$1 ? x.$4 : x.$4.withValues(alpha: .1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: subj == x.$1 ? _gold : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: Icon(
                        x.$3,
                        size: 20,
                        color: subj == x.$1 ? Colors.white : x.$4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      x.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: subj == x.$1
                            ? FontWeight.w900
                            : FontWeight.w600,
                        color: subj == x.$1 ? _ink : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 4),
    if (!s.got && rows.isEmpty)
      const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      )
    else if (rows.isEmpty)
      Padding(
        padding: const EdgeInsets.only(top: 30),
        child: Column(
          children: [
            EmptyState(
              icon: Icons.forum_outlined,
              text: tab == 'saved'
                  ? 'ما محفوظ عندك شي بعد. اضغط علامة الحفظ بأي منشور.'
                  : tab == 'mine'
                  ? 'ما نشرت شي بعد.'
                  : q.isNotEmpty
                  ? 'ما لقيت منشور يطابق بحثك.'
                  : tab == 'open'
                  ? 'كل الأسئلة إلها إجابات. شاطر!'
                  : 'ماكو منشورات هنا بعد، كون أول واحد.',
            ),
            const SizedBox(height: 10),
            FilledButton(onPressed: _compose, child: const Text('اكتب منشور')),
          ],
        ),
      )
    else
      for (final t in rows)
        _PostCard(
          t: t,
          saved: saved.contains(_n(t['id'])),
          onOpen: () => _openThread(t),
          onLike: () => _like(t),
          onSave: () => _save(_n(t['id'])),
        ),
    if (!s.oldEnd && s.got)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton(
          onPressed: s.oldLoading ? null : _older,
          child: Text(s.oldLoading ? 'جاري التحميل...' : 'عرض منشورات أقدم'),
        ),
      ),
  ];
}

// ---------- pieces ----------

class _Who extends StatelessWidget {
  const _Who(this.o, {this.big = false});
  final Map o;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final g = '${o['authorGov'] ?? ''}';
    final id = _n(o['id']);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showAuthorSheet(context, o),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Avatar(
            src: '${o['authorAvatar'] ?? ''}',
            name: '${o['authorName'] ?? 'طالب'}',
            size: big ? 44 : 36,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${o['authorName'] ?? 'طالب'}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${id > 0 ? timeAgo(DateTime.fromMillisecondsSinceEpoch(id)) : ''}${g.isEmpty ? '' : ' - $g'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A student's small card: message them or report them.
Future<void> showAuthorSheet(BuildContext context, Map o) async {
  final uid = '${o['authorUid'] ?? ''}';
  final name = '${o['authorName'] ?? 'طالب'}';
  final me = Auth.instance.uid;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PhxAvatar(
            uid: uid,
            diameter: 72,
            size: 'md',
            room: true,
            child: Avatar(
              src: '${o['authorAvatar'] ?? ''}',
              name: name,
              size: 72,
            ),
          ),
          const SizedBox(height: 8),
          ModName(
            uid: uid,
            name: name,
            center: true,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          if ('${o['authorGov'] ?? ''}'.isNotEmpty)
            Text(
              '${o['authorGov']}',
              style: const TextStyle(color: AppColors.muted),
            ),
          const SizedBox(height: 14),
          if (uid.isNotEmpty && uid != me)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(c);
                      if (!Auth.instance.signedIn) {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const LoginPage()),
                        );
                        return;
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ChatThreadPage(
                            otherUid: uid,
                            otherName: name,
                            otherAvatar: '${o['authorAvatar'] ?? ''}',
                            otherStudentNumber:
                                '${o['authorStudentNumber'] ?? ''}',
                          ),
                        ),
                      );
                    },
                    icon: const AkIcon(Icons.chat_bubble_outline_rounded),
                    label: const Text('مراسلة'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    showReportSheet(context, type: 'user', targetUid: uid);
                  },
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('إبلاغ'),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.icon, this.text, this.color, {this.fill = false});
  final IconData icon;
  final String text;
  final Color color;
  final bool fill;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: fill ? .9 : .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(icon, size: 14, color: fill ? Colors.white : color),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: fill ? Colors.white : color,
          ),
        ),
      ],
    ),
  );
}

class _Act extends StatelessWidget {
  const _Act(this.icon, this.text, this.onTap, {this.on = false, this.color});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final bool on;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? (on ? AppColors.copper : AppColors.muted);
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: c,
        visualDensity: VisualDensity.compact,
      ),
      icon: AkIcon(icon, size: 18),
      label: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.t,
    required this.saved,
    required this.onOpen,
    required this.onLike,
    required this.onSave,
    this.full = false,
    this.extra = const [],
  });
  final Map t;
  final bool saved, full;
  final VoidCallback onOpen, onLike, onSave;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) {
    final sj = fmSubj(t['subject']);
    final kd = fmKinds[t['kind']] ?? fmKinds['chat']!;
    final n = fmAnswers(t), lk = fmLikes(t);
    final mine =
        t['likes'] is Map && (t['likes'] as Map).containsKey(Auth.instance.uid);
    final title = '${t['title'] ?? ''}', body = '${t['body'] ?? ''}';
    final img = '${t['imageUrl'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(22),
          topEnd: Radius.circular(22),
          bottomEnd: Radius.circular(22),
          bottomStart: Radius.circular(6),
        ),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x100E3522),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: BoxDecoration(
        borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(22),
          topEnd: Radius.circular(22),
          bottomEnd: Radius.circular(22),
          bottomStart: Radius.circular(6),
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .018, .018],
          colors: [sj.$4, sj.$4, sj.$4.withValues(alpha: 0)],
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: full ? null : onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: _Who(t, big: full)),
                    _Tag(kd.$2, kd.$1, AppColors.green),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _Tag(sj.$3, sj.$2, sj.$4),
                    if (t['best'] != null)
                      const _Tag(
                        Icons.verified_rounded,
                        'انحلّ',
                        Color(0xFF16A34A),
                        fill: true,
                      )
                    else if (t['kind'] == 'q' && n == 0)
                      const _Tag(
                        Icons.schedule_rounded,
                        'بانتظار إجابة',
                        Color(0xFFD97706),
                      ),
                  ],
                ),
                if (title.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: _ink,
                      ),
                    ),
                  ),
                if (body.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      body,
                      maxLines: full ? null : 4,
                      overflow: full ? null : TextOverflow.ellipsis,
                      style: const TextStyle(height: 1.5),
                    ),
                  ),
                if (img.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: full ? 520 : 240,
                        ),
                        child: NetImage(img, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Divider(height: 1, color: AppColors.border),
                Row(
                  children: [
                    Flexible(
                      child: _Act(
                        Icons.lightbulb_outline_rounded,
                        lk > 0 ? 'مفيد $lk' : 'مفيد',
                        onLike,
                        on: mine,
                      ),
                    ),
                    if (!full)
                      Flexible(
                        child: _Act(
                          Icons.chat_bubble_outline_rounded,
                          n > 0 ? '$n ${n == 1 ? 'إجابة' : 'إجابات'}' : 'جاوب',
                          onOpen,
                        ),
                      ),
                    const Spacer(),
                    ...extra,
                    IconButton(
                      onPressed: onSave,
                      tooltip: 'حفظ',
                      icon: AkIcon(
                        saved ? Icons.bookmark_rounded : Icons.bookmark_border,
                        color: saved ? AppColors.copper : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- one post ----------

class _ThreadPage extends StatefulWidget {
  const _ThreadPage({
    required this.store,
    required this.id,
    required this.saved,
    required this.onSave,
    required this.onLike,
  });
  final _Store store;
  final int id;
  final List<int> saved;
  final Future<void> Function(int) onSave;
  final Future<void> Function(Map, {String? path}) onLike;
  @override
  State<_ThreadPage> createState() => _ThreadPageState();
}

class _ThreadPageState extends State<_ThreadPage> {
  final input = TextEditingController();
  Timer? _poll;
  bool sending = false;
  _Store get s => widget.store;

  @override
  void initState() {
    super.initState();
    _loadAns();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _loadAns());
  }

  @override
  void dispose() {
    _poll?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> _loadAns() async {
    final v = await Rtdb.instance.get('forumAnswers/${widget.id}');
    if (!mounted) return;
    setState(() => s.ans[widget.id] = _withIds(v));
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _send() async {
    final body = input.text.trim();
    if (body.isEmpty) return;
    if (!Auth.instance.signedIn) {
      _toast('سجّل دخولك حتى تجاوب');
      return;
    }
    final f = filterBadWords(body);
    if (f.filtered) _toast('انحذفت كلمات مو لائقة من جوابك');
    setState(() => sending = true);
    final u = await MyProfile.get();
    final id = DateTime.now().millisecondsSinceEpoch, tid = widget.id;
    String cut(String x, int n) => x.length > n ? x.substring(0, n) : x;
    final payload = {
      'id': id,
      'body': cut(f.clean, 2000),
      'authorName': '${u['fullName'] ?? 'طالب'}',
      'authorAvatar': '${u['avatar'] ?? ''}',
      'authorStudentNumber': '${u['studentNumber'] ?? ''}',
      'authorGov': cut('${u['governorate'] ?? ''}', 30),
      'authorUid': Auth.instance.uid,
      'createdAt': _sv,
    };
    input.clear();
    final ok = await Auth.instance.putAs('forumAnswers/$tid/$id', payload);
    if (!mounted) return;
    setState(() => sending = false);
    if (!ok) {
      input.text = body;
      _toast('ما انرسل جوابك، حاول مرة ثانية');
      return;
    }
    unawaited(
      Auth.instance.transact(
        'forumThreads/$tid/answersCount',
        (c) => (c is num ? c : 0) + 1,
      ),
    );
    final t = s.byId(tid);
    if (t != null) t['answersCount'] = fmAnswers(t) + 1;
    await _loadAns();
  }

  Future<void> _best(Map t, Map a) async {
    final prev = t['best'], next = prev == a['id'] ? null : a['id'];
    setState(() => t['best'] = next);
    final ok = await Auth.instance.putAs('forumThreads/${t['id']}/best', next);
    if (!mounted) return;
    if (!ok) {
      setState(() => t['best'] = prev);
      _toast('ما كدرت أعتمدها، حاول مرة ثانية');
    } else {
      _toast(next != null ? 'تم اعتماد الإجابة كحل' : 'انلغى اعتماد الحل');
    }
  }

  Future<void> _delete(Map t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('تحذف منشورك؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await Auth.instance.putAs('forumThreads/${t['id']}', null);
    if (!mounted) return;
    if (!done) return _toast('ما كدرت أحذفه، حاول مرة ثانية');
    s.latest.removeWhere((x) => x['id'] == t['id']);
    s.older.removeWhere((x) => x['id'] == t['id']);
    _toast('انحذف منشورك');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = s.byId(widget.id);
    if (t == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.forum_outlined,
          text: 'المنشور انحذف',
        ),
      );
    }
    final me = Auth.instance.uid;
    final isMine = me != null && t['authorUid'] == me;
    final ans = fmSortAnswers(t, s.ans[widget.id] ?? const []);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: Text(fmKinds[t['kind']]?.$1 ?? 'منشور')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _PostCard(
                  t: t,
                  full: true,
                  saved: widget.saved.contains(widget.id),
                  onOpen: () {},
                  onLike: () async {
                    await widget.onLike(t);
                    if (mounted) setState(() {});
                  },
                  onSave: () async {
                    await widget.onSave(widget.id);
                    if (mounted) setState(() {});
                  },
                  extra: [
                    if (isMine)
                      IconButton(
                        onPressed: () => _delete(t),
                        tooltip: 'حذف',
                        icon: const AkIcon(
                          Icons.delete_outline_rounded,
                          color: AppColors.red,
                        ),
                      )
                    else
                      IconButton(
                        onPressed: () => showReportSheet(
                          context,
                          type: 'thread',
                          targetUid: '${t['authorUid'] ?? ''}',
                          ref: 'forumThreads/${t['id']}',
                          snippet: '${t['title'] ?? ''} ${t['body'] ?? ''}',
                        ),
                        tooltip: 'إبلاغ',
                        icon: const Icon(Icons.flag_outlined),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                  child: Text(
                    ans.isEmpty
                        ? 'الإجابات'
                        : '${ans.length} ${ans.length == 1 ? 'إجابة' : 'إجابات'}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (ans.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'ماكو إجابات بعد. كون أول واحد يجاوب.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                for (final a in ans) _answer(t, a, isMine),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        hintText: 'اكتب جوابك...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    onPressed: sending ? null : _send,
                    icon: const AkIcon(Icons.send_rounded),
                    tooltip: 'إرسال',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _answer(Map t, Map a, bool isMine) {
    final best = t['best'] != null && t['best'] == a['id'];
    final lk = fmLikes(a);
    final mine =
        a['likes'] is Map && (a['likes'] as Map).containsKey(Auth.instance.uid);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: best ? const Color(0xFFECFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: best ? const Color(0xFF22C55E) : AppColors.border,
          width: best ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (best)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: _Tag(
                Icons.verified_rounded,
                'الحل المعتمد',
                Color(0xFF16A34A),
                fill: true,
              ),
            ),
          _Who(a),
          const SizedBox(height: 6),
          Text('${a['body'] ?? ''}', style: const TextStyle(height: 1.5)),
          Row(
            children: [
              _Act(
                Icons.thumb_up_outlined,
                lk > 0 ? 'مفيدة $lk' : 'مفيدة',
                () async {
                  await widget.onLike(
                    a,
                    path: 'forumAnswers/${t['id']}/${a['id']}',
                  );
                  if (mounted) setState(() {});
                },
                on: mine,
              ),
              if (isMine && t['kind'] == 'q')
                _Act(
                  Icons.done_all_rounded,
                  best ? 'إلغاء الاعتماد' : 'هذا حلّ سؤالي',
                  () => _best(t, a),
                  color: const Color(0xFF16A34A),
                ),
              const Spacer(),
              if (a['authorUid'] != Auth.instance.uid)
                IconButton(
                  onPressed: () => showReportSheet(
                    context,
                    type: 'answer',
                    targetUid: '${a['authorUid'] ?? ''}',
                    ref: 'forumAnswers/${t['id']}/${a['id']}',
                    snippet: '${a['body'] ?? ''}',
                  ),
                  tooltip: 'إبلاغ',
                  icon: const Icon(Icons.flag_outlined, size: 20),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- writing a post ----------

class _Compose extends StatefulWidget {
  const _Compose({this.subj});
  final String? subj;
  @override
  State<_Compose> createState() => _ComposeState();
}

class _ComposeState extends State<_Compose> {
  String kind = 'q', subj = 'math', img = '';
  final title = TextEditingController(), body = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    subj = widget.subj ?? 'math';
    _loadDraft();
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    final p = await SharedPreferences.getInstance();
    try {
      final d = jsonDecode(p.getString('isp:fm:draft') ?? '{}') as Map;
      if (!mounted) return;
      setState(() {
        if (fmKinds.containsKey(d['kind'])) kind = d['kind'] as String;
        if (d['subj'] is String && widget.subj == null) {
          subj = d['subj'] as String;
        }
        title.text = '${d['title'] ?? ''}';
        body.text = '${d['body'] ?? ''}';
      });
    } catch (_) {}
  }

  Future<void> _draft() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'isp:fm:draft',
      jsonEncode({
        'kind': kind,
        'subj': subj,
        'title': title.text,
        'body': body.text,
      }),
    );
  }

  void _toast(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  /// Width 640, JPEG quality 88 (the website's compressForumImage).
  Future<void> _pick() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final src = im.decodeImage(await f.readAsBytes());
      if (src == null) return _toast('ما كدرت أقرا الصورة');
      final out = src.width > 640 ? im.copyResize(src, width: 640) : src;
      final flat = im.Image(width: out.width, height: out.height);
      im.fill(flat, color: im.ColorRgb8(255, 255, 255));
      im.compositeImage(flat, out);
      final url =
          'data:image/jpeg;base64,${base64Encode(im.encodeJpg(flat, quality: 88))}';
      if (url.length > 550000) return _toast('الصورة كبيرة، اختار صورة أصغر');
      setState(() => img = url);
    } catch (_) {
      _toast('ما كدرت أقرا الصورة');
    }
  }

  Future<void> _publish() async {
    final tt = title.text.trim(), bb = body.text.trim();
    if (tt.isEmpty && bb.isEmpty && img.isEmpty) {
      return _toast('اكتب شي أو أضف صورة');
    }
    if (kind == 'q' && tt.isEmpty && bb.length < 8) {
      return _toast('اكتب سؤالك بوضوح أكثر');
    }
    final ft = filterBadWords(tt), fb = filterBadWords(bb);
    if (ft.filtered || fb.filtered) _toast('انحذفت كلمات مو لائقة من منشورك');
    setState(() => busy = true);
    final u = await MyProfile.get();
    final id = DateTime.now().millisecondsSinceEpoch;
    String cut(String x, int n) => x.length > n ? x.substring(0, n) : x;
    final ok = await Auth.instance.putAs('forumThreads/$id', {
      'id': id,
      'kind': kind,
      'subject': subj,
      'title': cut(ft.clean, 150),
      'body': cut(fb.clean, 3000),
      'imageUrl': img,
      'authorName': '${u['fullName'] ?? 'طالب'}',
      'authorAvatar': '${u['avatar'] ?? ''}',
      'authorStudentNumber': '${u['studentNumber'] ?? ''}',
      'authorGov': cut('${u['governorate'] ?? ''}', 30),
      'authorUid': Auth.instance.uid,
      'answersCount': 0,
      'createdAt': _sv,
    });
    if (!mounted) return;
    if (!ok) {
      setState(() => busy = false);
      return _toast('ما انرسل المنشور، حاول مرة ثانية');
    }
    final p = await SharedPreferences.getInstance();
    await p.remove('isp:fm:draft');
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'منشور جديد',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: [
                for (final e in fmKinds.entries)
                  ChoiceChip(
                    avatar: Icon(e.value.$2, size: 16),
                    label: Text(e.value.$1),
                    selected: kind == e.key,
                    onSelected: (_) {
                      setState(() => kind = e.key);
                      _draft();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final x in fmSubjects.skip(1))
                  ChoiceChip(
                    label: Text(
                      x.$2,
                      style: TextStyle(
                        color: subj == x.$1 ? Colors.white : AppColors.text,
                      ),
                    ),
                    selected: subj == x.$1,
                    selectedColor: x.$4,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => subj = x.$1);
                      _draft();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: title,
              maxLength: 120,
              onChanged: (_) => _draft(),
              decoration: const InputDecoration(
                hintText: 'العنوان (مثلاً: شلون أحل هالمسألة؟)',
                border: OutlineInputBorder(),
              ),
            ),
            TextField(
              controller: body,
              maxLength: 2500,
              minLines: 4,
              maxLines: 8,
              onChanged: (_) => _draft(),
              decoration: const InputDecoration(
                hintText: 'اكتب تفاصيل أكثر...',
                border: OutlineInputBorder(),
              ),
            ),
            if (img.isNotEmpty)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 160,
                      width: double.infinity,
                      child: NetImage(img, fit: BoxFit.cover),
                    ),
                  ),
                  PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: IconButton.filled(
                      onPressed: () => setState(() => img = ''),
                      icon: const AkIcon(Icons.close_rounded),
                      tooltip: 'شيل الصورة',
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: const Text('أضف صورة'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: busy ? null : _publish,
                  child: Text(busy ? 'جاري النشر...' : 'نشر'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

class _Bubbles extends CustomPainter {
  const _Bubbles();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: .05);
    for (final (x, y, r) in const [
      (.08, .18, 38.0),
      (.9, .1, 26.0),
      (.78, .46, 48.0),
      (.2, .7, 22.0),
    ]) {
      final o = Offset(s.width * x, s.height * y);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: o, width: r * 2.2, height: r * 1.5),
          Radius.circular(r * .6),
        ),
        p,
      );
      c.drawPath(
        Path()
          ..moveTo(o.dx - r * .5, o.dy + r * .7)
          ..lineTo(o.dx - r * .8, o.dy + r * 1.05)
          ..lineTo(o.dx - r * .1, o.dy + r * .7),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
