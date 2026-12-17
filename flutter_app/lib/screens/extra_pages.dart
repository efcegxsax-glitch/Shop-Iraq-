import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'daily_pages.dart';

// The website's الاستطلاعات (polls/, pollVotes/), توأم المذاكرة (twinQueue/,
// twinOf/, twins/) and مزاد النقاط (auction/current, auctionBids/), same
// data and the same database rules.

num _n(Object? v) => v is num ? v : 0;
String _p2(int n) => '$n'.padLeft(2, '0');
String _day(DateTime d) => '${d.year}-${_p2(d.month)}-${_p2(d.day)}';
String _fmt(num n) => n.round().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);
final _idRx = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

void _toast(BuildContext context, String t) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t)));

AppBar _bar(String t) => AppBar(
  backgroundColor: AppColors.bg,
  foregroundColor: AppColors.green,
  title: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
);

Widget _sec(String t, [String? small]) => Padding(
  padding: const EdgeInsets.only(top: 16, bottom: 8),
  child: Row(
    children: [
      Expanded(
        child: Text(
          t,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
      ),
      if (small != null)
        Text(
          small,
          style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
    ],
  ),
);

// ============================ الاستطلاعات ============================

class Poll {
  final String id, q;
  final List<String> opts;
  final Map counts;
  final int createdAt, endsAt;
  final bool closed;
  Poll(
    this.id,
    this.q,
    this.opts,
    this.counts,
    this.createdAt,
    this.endsAt,
    this.closed,
  );

  bool open(int now) => !closed && (endsAt == 0 || endsAt > now);
  int count(int i) =>
      _n(counts['$i'] ?? (counts is List ? null : counts[i])).toInt();
  int get total =>
      [for (var i = 0; i < opts.length; i++) count(i)].fold(0, (a, b) => a + b);

  /// "باقي 3 يوم", "باقي 5 ساعة", "مفتوح", "انتهى".
  String status(int now) {
    if (!open(now)) return 'انتهى';
    final left = endsAt > 0
        ? math.max(0, ((endsAt - now) / 3600000).ceil())
        : 0;
    if (left == 0) return 'مفتوح';
    return left >= 24 ? 'باقي ${(left / 24).ceil()} يوم' : 'باقي $left ساعة';
  }
}

/// polls/ as the website reads it: valid ones, newest first.
List<Poll> pollsParse(Object? v) {
  final out = <Poll>[];
  final items = v is Map
      ? v.values
      : v is List
      ? v
      : const [];
  for (final p in items) {
    if (p is! Map || p['q'] is! String || p['opts'] is! List) continue;
    final opts = p['opts'] as List;
    final id = '${p['id'] ?? ''}';
    if (opts.length < 2 || !_idRx.hasMatch(id)) continue;
    final q = p['q'] as String;
    Map counts = {};
    if (p['counts'] is Map) {
      counts = p['counts'] as Map;
    } else if (p['counts'] is List) {
      counts = {for (final (i, c) in (p['counts'] as List).indexed) '$i': c};
    }
    out.add(
      Poll(
        id,
        q.length > 200 ? q.substring(0, 200) : q,
        [
          for (final o in opts.take(5))
            '$o'.length > 80 ? '$o'.substring(0, 80) : '$o',
        ],
        counts,
        _n(p['createdAt']).toInt(),
        _n(p['endsAt']).toInt(),
        p['closed'] == true,
      ),
    );
  }
  out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return out;
}

const pollVotesKey = 'isp_poll_votes';

class PollStore extends ChangeNotifier {
  PollStore._();
  static final instance = PollStore._();
  List<Poll> polls = [];
  Map<String, int> votes = {};
  bool loaded = false;
  String? just;

  Future<void> load({bool fresh = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = jsonDecode(p.getString(pollVotesKey) ?? '{}');
      if (v is Map) {
        votes = {
          for (final e in v.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
        };
      }
    } catch (_) {}
    try {
      polls = pollsParse(
        fresh
            ? await Rtdb.instance.getFresh('polls')
            : await Rtdb.instance.get('polls'),
      );
    } catch (_) {}
    loaded = true;
    notifyListeners();
  }

  Future<void> _save(String pid, int i) async {
    votes[pid] = i;
    just = pid;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(pollVotesKey, jsonEncode(votes));
  }

  /// One vote per account (or per phone for visitors), then the count.
  /// Returns a message for the student, or null when it went well.
  Future<String?> vote(Poll p, int i) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!p.open(now) || i < 0 || i >= p.opts.length) return null;
    if (votes.containsKey(p.id)) return null;
    final a = Auth.instance;
    final voter = a.signedIn ? a.uid! : 'd_${await a.deviceId()}';
    final path = 'pollVotes/${p.id}/$voter';
    try {
      final prev = await Rtdb.instance.getFresh(path);
      if (prev is num) {
        await _save(p.id, prev.toInt());
        return 'صوّتت قبل بهذا الاستطلاع';
      }
    } catch (_) {}
    final put = await a.transact(
      path,
      (cur) => cur == null ? i : null,
      guest: true,
    );
    if (put == null) return 'تعذر التصويت، حاول مرة ثانية';
    await _save(p.id, i);
    final c = await a.transact(
      'polls/${p.id}/counts/$i',
      (cur) => _n(cur) + 1,
      guest: true,
    );
    if (c is num) {
      p.counts['$i'] = c;
      notifyListeners();
    }
    return null;
  }
}

class PollCard extends StatelessWidget {
  final Poll p;
  final bool compact;
  const PollCard({super.key, required this.p, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final s = PollStore.instance;
    final now = DateTime.now().millisecondsSinceEpoch;
    final mine = s.votes[p.id];
    final open = p.open(now);
    final results = mine != null || !open;
    final total = p.total;
    final mx = [for (var i = 0; i < p.opts.length; i++) p.count(i)]
        .fold(0, math.max);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: open ? const Color(0xFFCFFAFE) : AppColors.chip,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.how_to_vote_outlined,
                      size: 14,
                      color: open ? const Color(0xFF0891B2) : AppColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'استطلاع · ${p.status(now)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: open ? const Color(0xFF0891B2) : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '$total صوت',
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            p.q,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < p.opts.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: results
                  ? _result(i, mine, total, mx)
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.text,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        final m = await s.vote(p, i);
                        if (m != null && context.mounted) _toast(context, m);
                      },
                      child: Text(p.opts[i]),
                    ),
            ),
          if (compact)
            TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const PollsPage())),
              child: Text(
                results
                    ? 'النتيجة تتحدث مباشرة · كل الاستطلاعات'
                    : 'كل الاستطلاعات',
              ),
            ),
        ],
      ),
    );
  }

  Widget _result(int i, int? mine, int total, int mx) {
    final c = p.count(i), pct = total > 0 ? (c * 100 / total).round() : 0;
    final me = i == mine, top = c == mx && c > 0;
    final col = me
        ? AppColors.green
        : top
        ? const Color(0xFF0891B2)
        : AppColors.muted;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          Positioned.fill(child: Container(color: AppColors.chip)),
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: pct / 100,
              child: Container(color: col.withValues(alpha: .18)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                if (me)
                  const Padding(
                    padding: EdgeInsetsDirectional.only(end: 4),
                    child: Icon(Icons.check, size: 15, color: AppColors.green),
                  ),
                Expanded(
                  child: Text(
                    p.opts[i],
                    style: TextStyle(
                      fontWeight: me || top ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(fontWeight: FontWeight.w900, color: col),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Home: the newest open poll not answered yet (or just answered, to see
/// the result). Hidden when the panel turned polls off.
class HomePollCard extends StatefulWidget {
  const HomePollCard({super.key});
  @override
  State<HomePollCard> createState() => _HomePollCardState();
}

class _HomePollCardState extends State<HomePollCard> {
  final s = PollStore.instance;
  @override
  void initState() {
    super.initState();
    s.addListener(_up);
    if (!s.loaded) s.load();
  }

  void _up() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_up);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppData.instance.features['poll'] == false) return const SizedBox();
    final now = DateTime.now().millisecondsSinceEpoch;
    final p = s.polls
        .where(
          (x) => x.open(now) && (!s.votes.containsKey(x.id) || s.just == x.id),
        )
        .firstOrNull;
    if (p == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: PollCard(p: p, compact: true),
    );
  }
}

class PollsPage extends StatefulWidget {
  const PollsPage({super.key});
  @override
  State<PollsPage> createState() => _PollsPageState();
}

class _PollsPageState extends State<PollsPage> {
  final s = PollStore.instance;
  Timer? _t;
  @override
  void initState() {
    super.initState();
    s.addListener(_up);
    s.load(fresh: true);
    _t = Timer.periodic(
      const Duration(seconds: 15),
      (_) => s.load(fresh: true),
    );
  }

  void _up() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _t?.cancel();
    s.removeListener(_up);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final open = s.polls.where((p) => p.open(now)).toList();
    final done = s.polls.where((p) => !p.open(now)).toList();
    return Scaffold(
      appBar: _bar('الاستطلاعات'),
      body: !s.loaded
          ? const Center(child: CircularProgressIndicator())
          : s.polls.isEmpty
          ? const EmptyState(
              icon: Icons.how_to_vote_outlined,
              text: 'ماكو استطلاعات بعد\nأول ما تنشر الإدارة استطلاع يطلعلك هنا وبالرئيسية',
            )
          : RefreshIndicator(
              onRefresh: () => s.load(fresh: true),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                children: [
                  if (open.isNotEmpty) ...[
                    _sec('مفتوحة', '${open.length}'),
                    for (final p in open) PollCard(p: p),
                  ],
                  if (done.isNotEmpty) ...[
                    _sec('منتهية', '${done.length}'),
                    for (final p in done) PollCard(p: p),
                  ],
                ],
              ),
            ),
    );
  }
}

// ============================ توأم المذاكرة ============================

const twinStages = [
  ('sixth-science', 'سادس علمي'),
  ('sixth-literary', 'سادس أدبي'),
  ('fifth-science', 'خامس علمي'),
  ('fifth-literary', 'خامس أدبي'),
  ('fourth', 'رابع إعدادي'),
  ('third-mid', 'ثالث متوسط'),
];
const twinCheers = [
  'كمّل يا بطل',
  'يلا نذاكر سوا',
  'خلصت جلستي، دورك هسه',
  'لا تستسلم هسه',
  'فخور بيك اليوم',
  'ارجع، أنتظرك',
];
const _twinNouns = [
  'صقر',
  'نجم',
  'قمر',
  'أسد',
  'نسر',
  'برق',
  'جبل',
  'سهم',
  'نهر',
  'فارس',
];
const _twinAdjs = [
  'الهادئ',
  'المثابر',
  'السريع',
  'الذكي',
  'الصامد',
  'المتألق',
  'الطموح',
  'الواثق',
  'الشجاع',
  'النشيط',
];

String twinNewAlias([math.Random? r]) {
  final g = r ?? math.Random();
  return '${_twinNouns[g.nextInt(_twinNouns.length)]} ${_twinAdjs[g.nextInt(_twinAdjs.length)]}';
}

/// Waiting students that can be my twin: not me, not taken, from the last
/// week, from another governorate; the longest waiting first.
List<String> twinCandidates(Map q, String me, String gov, int now) {
  final fresh = now - 7 * 864e5;
  final l = <String>[];
  q.forEach((u, v) {
    if (u == me || v is! Map || v['alias'] == null || v['claimedBy'] != null) {
      return;
    }
    if (_n(v['at']) <= fresh) return;
    if (gov.isNotEmpty && '${v['gov'] ?? ''}'.isNotEmpty && v['gov'] == gov) {
      return;
    }
    l.add('$u');
  });
  l.sort((a, b) => _n((q[a] as Map)['at']).compareTo(_n((q[b] as Map)['at'])));
  return l;
}

typedef TwinView = ({
  String alias,
  String gov,
  String otherUid,
  String otherAlias,
  String otherGov,
  int since,
  int streak,
  ({int p, int s}) me,
  ({int p, int s}) him,
  bool missed,
  List<({String n, bool a, bool b})> week,
  List<({int i, int at})> got,
});

/// What the paired page shows (website _twinPairedHtml).
TwinView twinView(Map d, String me, DateTime now) {
  final members = d['members'] is Map ? d['members'] as Map : {};
  final other = members.keys
      .map((k) => '$k')
      .firstWhere((u) => u != me, orElse: () => '');
  final mine = members[me] is Map ? members[me] as Map : {};
  final him = members[other] is Map ? members[other] as Map : {};
  final days = d['days'] is Map ? d['days'] as Map : {};
  ({int p, int s})? act(String k, String uid) {
    final v = uid.isEmpty || days[k] is! Map ? null : (days[k] as Map)[uid];
    return v is Map
        ? (p: _n(v['points']).toInt(), s: _n(v['sessions']).toInt())
        : null;
  }

  DateTime ago(int i) => DateTime(now.year, now.month, now.day - i, 12);
  final today = _day(now), yest = _day(ago(1));
  final created = _n(d['created']).toInt();
  var streak = 0;
  for (var i = 0; i < 400; i++) {
    final k = _day(ago(i));
    if (act(k, me) != null && act(k, other) != null) {
      streak++;
    } else if (i > 0) {
      break;
    }
  }
  const names = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
  final startYest = DateTime(
    now.year,
    now.month,
    now.day - 1,
  ).millisecondsSinceEpoch;
  final cheers = d['cheers'] is Map ? (d['cheers'] as Map).values : const [];
  final got = [
    for (final c in cheers)
      if (c is Map &&
          c['from'] == other &&
          c['i'] is num &&
          (c['i'] as num) >= 0 &&
          (c['i'] as num) < twinCheers.length)
        (i: (c['i'] as num).toInt(), at: _n(c['at']).toInt()),
  ]..sort((a, b) => b.at.compareTo(a.at));
  return (
    alias: '${mine['alias'] ?? ''}',
    gov: '${mine['gov'] ?? ''}',
    otherUid: other,
    otherAlias: '${him['alias'] ?? 'توأمك'}',
    otherGov: '${him['gov'] ?? ''}',
    since: math.max(
      1,
      ((now.millisecondsSinceEpoch - created) / 864e5).floor() + 1,
    ),
    streak: streak,
    me: act(today, me) ?? (p: 0, s: 0),
    him: act(today, other) ?? (p: 0, s: 0),
    missed: created < startYest && act(yest, other) == null,
    week: [
      for (var i = 6; i >= 0; i--)
        (
          n: i == 0 ? 'اليوم' : names[ago(i).weekday - 1],
          a: act(_day(ago(i)), me) != null,
          b: act(_day(ago(i)), other) != null,
        ),
    ],
    got: got.take(5).toList(),
  );
}

class TwinPage extends StatefulWidget {
  const TwinPage({super.key});
  @override
  State<TwinPage> createState() => _TwinPageState();
}

class _TwinPageState extends State<TwinPage> {
  String stage = 'sixth-science', alias = '';
  String? pid;
  Map? data;
  bool loading = true, searching = false, busy = false;
  Map user = {};
  Timer? _t;

  Auth get a => Auth.instance;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final p = await SharedPreferences.getInstance();
    if (!a.signedIn) {
      if (mounted) setState(() => loading = false);
      return;
    }
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map) user = u;
    } catch (_) {}
    final s = p.getString('isp_twin_stage') ?? '';
    stage = twinStages.any((x) => x.$1 == s)
        ? s
        : user['grade'] == 'literary'
        ? 'sixth-literary'
        : 'sixth-science';
    alias = p.getString('isp_twin_alias') ?? '';
    if (alias.isEmpty) {
      alias = twinNewAlias();
      await p.setString('isp_twin_alias', alias);
    }
    await _refresh();
    try {
      final q = await a.getAs('twinQueue/$stage/${a.uid}');
      searching = q is Map && q['alias'] != null && pid == null;
    } catch (_) {}
    if (mounted) setState(() => loading = false);
    _t = Timer.periodic(const Duration(seconds: 12), (_) => _refresh());
  }

  String get _gov {
    final g = normalizeGov('${user['governorate'] ?? ''}');
    return iraqGovernorates.contains(g) ? g : '';
  }

  Future<void> _refresh() async {
    try {
      final v = await a.getAs('twinOf/${a.uid}');
      final id = v is String ? v : null;
      Map? d;
      if (id != null) {
        final x = await a.getAs('twins/$id');
        d = x is Map ? x : null;
        if (d != null && d['ended'] != null) {
          await a.putAs('twinOf/${a.uid}', null);
          d = null;
          pid = null;
        } else {
          pid = id;
          searching = false;
          _cheerToast(d);
        }
      } else {
        pid = null;
      }
      data = d;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _cheerToast(Map? d) async {
    if (d == null || d['cheers'] is! Map) return;
    final p = await SharedPreferences.getInstance();
    final seen = p.getInt('isp_twin_seen') ?? 0;
    final got = [
      for (final c in (d['cheers'] as Map).values)
        if (c is Map &&
            c['from'] != a.uid &&
            _n(c['at']) > seen &&
            c['i'] is num &&
            (c['i'] as num) >= 0 &&
            (c['i'] as num) < twinCheers.length)
          c,
    ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
    if (got.isEmpty || !mounted) return;
    _toast(
      context,
      'توأمك بعثلك: ${twinCheers[(got.first['i'] as num).toInt()]}',
    );
    await p.setInt('isp_twin_seen', _n(got.first['at']).toInt());
  }

  Future<void> _find() async {
    if (pid != null || busy) return;
    setState(() => busy = true);
    final me = a.uid!, gov = _gov, qp = 'twinQueue/$stage/';
    try {
      final mineQ = await a.getAs('$qp$me');
      if (mineQ != null) {
        final lock = await a.transact(
          '$qp$me/claimedBy',
          (cur) => cur != null && cur != me ? null : me,
        );
        if (lock != me) {
          if (mounted) setState(() => busy = false);
          return;
        }
      }
      final q = await a.getAs('twinQueue/$stage');
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final u in twinCandidates(q is Map ? q : {}, me, gov, now)) {
        final got = await a.transact(
          '$qp$u/claimedBy',
          (cur) => cur != null ? null : me,
        );
        if (got != me) continue;
        final c = await a.getAs('$qp$u');
        final taken = await a.getAs('twinOf/$u');
        if (c is! Map || c['alias'] == null || taken != null) {
          await a.putAs('$qp$u', null);
          continue;
        }
        final id =
            'p${DateTime.now().millisecondsSinceEpoch}_${me.substring(0, math.min(6, me.length))}';
        final ca = '${c['alias']}';
        final ok = await a.patchAs('', {
          'twins/$id': {
            'stage': stage,
            'created': DateTime.now().millisecondsSinceEpoch,
            'members': {
              me: {'alias': alias, 'gov': gov},
              u: {
                'alias': ca.length > 30 ? ca.substring(0, 30) : ca,
                'gov': '${c['gov'] ?? ''}',
              },
            },
          },
          'twinOf/$me': id,
          'twinOf/$u': id,
          '$qp$u': null,
          '$qp$me': null,
        });
        if (!ok) continue;
        if (mounted) _toast(context, 'لكينالك توأم! تعرّف على $ca');
        await _refresh();
        if (mounted) setState(() => busy = false);
        return;
      }
      await a.putAs('$qp$me', {'alias': alias, 'gov': gov, 'at': now});
      searching = true;
    } catch (_) {
      if (mounted) _toast(context, 'تعذر البحث، حاول مرة ثانية');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _cancel() async {
    setState(() => searching = false);
    try {
      await a.putAs('twinQueue/$stage/${a.uid}', null);
    } catch (_) {}
  }

  Future<void> _end(TwinView v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنهي التوأمة؟'),
        content: const Text('يختفي تقدمكم المشترك وتكدر تدور على توأم جديد.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'أنهِ التوأمة',
              style: TextStyle(color: AppColors.red),
            ),
          ),
        ],
      ),
    );
    if (ok != true || pid == null) return;
    final done = await a.patchAs('', {
      'twins/$pid/ended': DateTime.now().millisecondsSinceEpoch,
      'twinOf/${a.uid}': null,
      if (v.otherUid.isNotEmpty) 'twinOf/${v.otherUid}': null,
    });
    if (!mounted) return;
    _toast(context, done ? 'انتهت التوأمة' : 'تعذر إنهاء التوأمة');
    if (done) {
      setState(() {
        pid = null;
        data = null;
      });
    }
  }

  Future<void> _cheer(int i) async {
    final p = await SharedPreferences.getInstance();
    final key = 'isp_twin_cheers_${_day(DateTime.now())}';
    final n = p.getInt(key) ?? 0;
    if (!mounted) return;
    if (n >= 5) return _toast(context, 'وصلت حد التشجيعات لليوم (5)');
    final now = DateTime.now().millisecondsSinceEpoch, me = a.uid!;
    final ok = await a.putAs(
      'twins/$pid/cheers/${now}_${me.substring(0, math.min(6, me.length))}',
      {'from': me, 'i': i, 'at': now},
    );
    if (!mounted) return;
    if (ok != false) {
      await p.setInt(key, n + 1);
      if (mounted) _toast(context, 'وصل تشجيعك لتوأمك');
    } else {
      _toast(context, 'تعذر الإرسال');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _bar('توأم المذاكرة'),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            children: pid != null && data != null
                ? _paired(twinView(data!, a.uid!, DateTime.now()))
                : _alone(),
          ),
  );

  Widget _hero() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
      ),
      borderRadius: BorderRadius.circular(20),
    ),
    child: const Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Colors.white24,
              child: Icon(Icons.person, color: Colors.white),
            ),
            SizedBox(
              width: 50,
              child: Divider(color: Colors.white70, thickness: 2),
            ),
            CircleAvatar(
              radius: 24,
              backgroundColor: Colors.white24,
              child: Icon(Icons.person, color: Colors.white),
            ),
          ],
        ),
        SizedBox(height: 8),
        Text(
          'توأم المذاكرة',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'نربطك بطالب بنفس مرحلتك من محافظة ثانية. تشوفون تقدم بعض كل يوم، وكل واحد يشجع الثاني.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 12.5),
        ),
      ],
    ),
  );

  List<Widget> _alone() {
    if (!a.signedIn) {
      return [
        _hero(),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const LoginPage())),
          icon: const Icon(Icons.login),
          label: const Text('سجّل دخولك حتى تلكه توأم'),
        ),
      ];
    }
    if (pid != null) {
      return [
        _hero(),
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: Text('جاري تحميل توأمك...')),
        ),
      ];
    }
    final label = twinStages.firstWhere((x) => x.$1 == stage).$2;
    Widget point(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(i, size: 18, color: const Color(0xFF7C3AED)),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5))),
        ],
      ),
    );
    return [
      _hero(),
      const SizedBox(height: 10),
      point(Icons.masks_outlined, 'أسماء مستعارة، بدون صور ولا أرقام'),
      point(
        Icons.verified_user_outlined,
        'ماكو رسائل مكتوبة، بس تشجيعات جاهزة',
      ),
      point(
        Icons.notifications_active_outlined,
        'إذا توأمك غاب يوم تنتبه، وتشجعه حتى يرجع',
      ),
      if (searching) ...[
        const SizedBox(height: 20),
        const Center(
          child: SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(color: Color(0xFF7C3AED)),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'دا ندورلك على توأم...',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        Text(
          'أول ما يدور طالب من $label بمحافظة ثانية تنربطون، وتلكه هنا.\nاسمك المستعار: $alias',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.6),
        ),
        TextButton(onPressed: _cancel, child: const Text('إلغاء البحث')),
      ] else ...[
        _sec('مرحلتك'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (k, l) in twinStages)
              ChoiceChip(
                label: Text(l),
                selected: k == stage,
                onSelected: (_) async {
                  setState(() => stage = k);
                  (await SharedPreferences.getInstance()).setString(
                    'isp_twin_stage',
                    k,
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: cardDecoration(radius: 14),
          child: Row(
            children: [
              const Text(
                'اسمك المستعار',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  alias,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF7C3AED),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'اسم ثاني',
                onPressed: () async {
                  final n = twinNewAlias();
                  setState(() => alias = n);
                  (await SharedPreferences.getInstance()).setString(
                    'isp_twin_alias',
                    n,
                  );
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF7C3AED),
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          onPressed: busy ? null : _find,
          icon: const Icon(Icons.search),
          label: Text(busy ? 'دا ندور...' : 'دوّر لي على توأم'),
        ),
      ],
    ];
  }

  List<Widget> _paired(TwinView v) {
    final diff = v.me.p - v.him.p;
    Widget who(String name, String sub) => Expanded(
      child: Column(
        children: [
          const CircleAvatar(
            radius: 24,
            backgroundColor: Colors.white24,
            child: Icon(Icons.person, color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            sub,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
    Widget col(String l, ({int p, int s}) x, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: cardDecoration(radius: 14),
        child: Column(
          children: [
            Text(
              l,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            Text(
              '${x.p}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: c,
              ),
            ),
            Text(
              'نقطة · ${x.s} جلسة',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF7C3AED), Color(0xFF4F46E5)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            who(
              v.alias.isEmpty ? alias : v.alias,
              'إنت${v.gov.isNotEmpty ? ' · ${v.gov}' : ''}',
            ),
            Column(
              children: [
                const Icon(Icons.favorite, color: Color(0xFFFDA4AF)),
                Text(
                  '${v.since} يوم سوا',
                  style: const TextStyle(color: Colors.white, fontSize: 11.5),
                ),
              ],
            ),
            who(
              v.otherAlias,
              'توأمك${v.otherGov.isNotEmpty ? ' · ${v.otherGov}' : ''}',
            ),
          ],
        ),
      ),
      if (v.missed)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            children: [
              Icon(Icons.notifications_active, color: Color(0xFFB45309)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'توأمك غاب البارحة\nابعثله تشجيع من تحت حتى يرجع يذاكر وياك',
                  style: TextStyle(color: Color(0xFF92400E), fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      _sec('اليوم'),
      Row(
        children: [
          col('إنت', v.me, AppColors.green),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('ضد', style: TextStyle(color: AppColors.muted)),
          ),
          col('توأمك', v.him, const Color(0xFF7C3AED)),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        diff > 0
            ? 'إنت متقدم اليوم بـ $diff نقطة، كمّل'
            : diff < 0
            ? 'توأمك متقدم عليك بـ ${-diff} نقطة، دورك هسه'
            : v.me.p > 0
            ? 'متعادلين اليوم'
            : 'محد بدى اليوم، كون إنت الأول',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      if (diff <= 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const FocusPage())),
            icon: const Icon(Icons.timer_outlined),
            label: const Text('ابدأ جلسة تركيز'),
          ),
        ),
      _sec('آخر 7 أيام', 'سلسلة سوا: ${v.streak} يوم'),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: cardDecoration(radius: 14),
        child: Row(
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إنت',
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
                SizedBox(height: 8),
                Text(
                  'توأمك',
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
                SizedBox(height: 18),
              ],
            ),
            for (final w in v.week)
              Expanded(
                child: Column(
                  children: [
                    for (final (on, c) in [
                      (w.a, AppColors.green),
                      (w.b, const Color(0xFF7C3AED)),
                    ])
                      Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: on ? c : AppColors.border,
                          shape: BoxShape.circle,
                        ),
                      ),
                    Text(
                      w.n,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: w.a && w.b ? AppColors.green : AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      _sec('شجّع توأمك', '5 تشجيعات باليوم'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, c) in twinCheers.indexed)
            ActionChip(label: Text(c), onPressed: () => _cheer(i)),
        ],
      ),
      if (v.got.isNotEmpty) ...[
        _sec('وصلك من توأمك'),
        for (final c in v.got)
          ListTile(
            dense: true,
            leading: const Icon(Icons.favorite, color: Color(0xFFF43F5E)),
            title: Text(
              twinCheers[c.i],
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: Text(
              timeAgo(DateTime.fromMillisecondsSinceEpoch(c.at)),
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ),
      ],
      const SizedBox(height: 16),
      TextButton(
        onPressed: () => _end(v),
        child: const Text(
          'إنهاء التوأمة',
          style: TextStyle(color: AppColors.red),
        ),
      ),
    ];
  }
}

// ============================ مزاد النقاط ============================

/// "Ali H." (website _auName).
String auName(Object? n) {
  final parts = '${n ?? 'طالب'}'.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return 'طالب';
  return parts.first +
      (parts.length > 1 ? ' ${parts[1].characters.first}.' : '');
}

typedef AuState = ({Map? a, Map bids, Map? top, int step, int minNext});

AuState auState(Map? a, Map? bids) {
  final b = bids ?? {};
  final t = b['top'];
  final top = t is Map && _n(t['amount']) > 0 ? t : null;
  final st = _n(a?['step']).floor();
  final step = math.max(1, st == 0 ? 10 : st);
  final mb = _n(a?['minBid']).floor();
  final minNext = top != null
      ? _n(top['amount']).toInt() + step
      : math.max(1, mb == 0 ? 1 : mb);
  return (a: a, bids: b, top: top, step: step, minNext: minNext);
}

String _left(int ms) {
  final s = math.max(0, ms ~/ 1000);
  final d = s ~/ 86400,
      h = (s % 86400) ~/ 3600,
      m = (s % 3600) ~/ 60,
      x = s % 60;
  if (d > 0) return '$d يوم $h ساعة';
  if (h > 0) return '$h:${_p2(m)}:${_p2(x)}';
  return '${_p2(m)}:${_p2(x)}';
}

class AuctionPage extends StatefulWidget {
  const AuctionPage({super.key});
  @override
  State<AuctionPage> createState() => _AuctionPageState();
}

class _AuctionPageState extends State<AuctionPage> {
  Map? cur;
  Map? bids;
  bool loading = true, busy = false;
  int amount = 0, myPts = 0;
  Map user = {};
  Timer? _poll, _clock;
  final _claiming = <String>{};

  Auth get a => Auth.instance;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && cur != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await Rtdb.instance.getFresh('auction/current');
      final ok =
          c is Map && c['id'] is String && _idRx.hasMatch(c['id'] as String);
      cur = ok ? c : null;
      bids = ok
          ? (await Rtdb.instance.getFresh('auctionBids/${c['id']}')) as Map?
          : null;
      if (a.signedIn) {
        final u = await a.getAs('users/${a.uid}');
        if (u is Map) {
          user = u;
          myPts = _n(u['points']).toInt();
        }
        _refunds();
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  /// Points left for me by whoever outbid me: I add them back myself,
  /// once each (the rules check the claim).
  void _refunds() {
    final id = cur?['id'];
    final r = bids?['refunds'];
    final mine = r is Map ? r[a.uid] : null;
    if (mine is! Map || id == null) return;
    if (mine['amount'] is num) {
      a.putAs('auctionBids/$id/refunds/${a.uid}', null);
      return;
    }
    mine.forEach((k, v) {
      final amt = v is Map ? _n(v['amount']).toInt() : 0;
      final key = '$id/$k';
      if (v is! Map || v['c'] == true || amt <= 0 || _claiming.contains(key)) {
        return;
      }
      _claiming.add(key);
      final path = 'auctionBids/$id/refunds/${a.uid}/$k';
      Points.instance
          .add(
            amt,
            claim: true,
            extra: {'$path/c': true, 'users/${a.uid}/pc': path},
          )
          .then((np) {
            if (np == null) return;
            addWalletTx(
              title: 'إرجاع مزايدة',
              amount: '+$amt نقطة',
              icon: 'undo-2',
              color: '#10B981',
            );
            if (mounted) _toast(context, 'أحد زايد أعلى منك، رجعتلك $amt نقطة');
            _load();
          });
    });
  }

  void _adjust(AuState s, int k) {
    final held = s.top != null && s.top!['uid'] == a.uid
        ? _n(s.top!['amount']).toInt()
        : 0;
    final max = myPts + held;
    var n = math.max(
      s.minNext,
      (amount == 0 ? s.minNext : amount) + k * s.step,
    );
    if (k > 0 && n > max && max >= s.minNext) n = max;
    setState(() => amount = n);
  }

  Future<void> _bid() async {
    if (!a.signedIn) {
      _toast(context, 'سجّل دخولك أول');
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const LoginPage()));
      return;
    }
    final s = auState(cur, bids);
    final c = s.a;
    final now = Points.instance.now();
    if (c == null || now >= _n(c['endsAt'])) {
      return _toast(context, 'المزاد منتهي');
    }
    if (busy) return;
    final amt = math.max(amount, s.minNext);
    if (amt < s.minNext) return _toast(context, 'أقل مزايدة ${s.minNext} نقطة');
    final me = a.uid!, id = c['id'] as String;
    final n = '${user['fullName'] ?? 'طالب'}';
    final name = n.length > 40 ? n.substring(0, 40) : n;
    setState(() => busy = true);
    String msg;
    try {
      Object? ok;
      for (var i = 0; i < 3 && ok == null; i++) {
        final t = await Rtdb.instance.getFresh('auctionBids/$id/top');
        final curAmt = t is Map && _n(t['amount']) > 0
            ? _n(t['amount']).toInt()
            : 0;
        if (curAmt > 0 && amt < curAmt + s.step) {
          ok = 'outbid';
          break;
        }
        final held = t is Map && t['uid'] == me ? curAmt : 0;
        final at = DateTime.now().millisecondsSinceEpoch;
        final extra = <String, dynamic>{
          'auctionBids/$id/top': {
            'uid': me,
            'name': name,
            'num': '${user['studentNumber'] ?? ''}',
            'amount': amt,
            'at': at,
          },
          if (curAmt > 0 && t is Map && t['uid'] != null && t['uid'] != me)
            'auctionBids/$id/refunds/${t['uid']}/$curAmt': {
              'amount': curAmt,
              'at': at,
            },
        };
        final left = await Points.instance.add(
          -(amt - held),
          reject: true,
          spend: 'a:$id:$amt',
          extra: extra,
        );
        if (left != null) {
          ok = amt - held;
          myPts = left;
          break;
        }
        final u = await a.getAs('users/$me/points');
        if (_n(u) < amt - held) ok = 'poor';
      }
      if (ok is int) {
        final at = DateTime.now().millisecondsSinceEpoch;
        unawaited(
          a
              .putAs(
                'auctionBids/$id/log/${at}_${me.substring(0, math.min(6, me.length))}',
                {'uid': me, 'name': name, 'amount': amt, 'at': at},
              )
              .catchError((_) => false),
        );
        if (_n(c['endsAt']) - Points.instance.now() < 120000) {
          unawaited(
            a.transact(
              'auction/current/endsAt',
              (v) => math.max(_n(v), Points.instance.now() + 120000),
            ),
          );
        }
        final title = '${c['title'] ?? ''}';
        unawaited(
          addWalletTx(
            title:
                'مزايدة: ${title.length > 40 ? title.substring(0, 40) : title}',
            amount: '-$ok نقطة',
            negative: true,
            icon: 'gavel',
            color: '#F59E0B',
          ),
        );
        msg = 'صرت الأعلى بـ $amt نقطة';
      } else if (ok == 'outbid') {
        msg = 'في واحد زايد قبلك، شوف السعر الجديد وحاول مرة ثانية';
      } else if (ok == 'poor') {
        msg = 'نقاطك ما تكفي لهاي المزايدة';
      } else {
        msg = 'تعذرت المزايدة، حاول مرة ثانية';
      }
    } catch (_) {
      msg = 'تعذرت المزايدة';
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      amount = 0;
    });
    _toast(context, msg);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = auState(cur, bids);
    final c = s.a;
    return Scaffold(
      appBar: _bar('مزاد النقاط'),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : c == null
          ? EmptyState(
              icon: Icons.gavel,
              text:
                  'ماكو مزاد هسه\nكل أسبوع تنعرض جائزة جديدة، جمّع نقاطك من جلسات التركيز وترقب المزاد الجاي.${a.signedIn ? '\nنقاطك هسه: ${_fmt(myPts)}' : ''}',
            )
          : RefreshIndicator(onRefresh: _load, child: _body(s, c)),
    );
  }

  Widget _body(AuState s, Map c) {
    final now = Points.instance.now();
    final ended = now >= _n(c['endsAt']);
    final top = s.top;
    final isMe = top != null && top['uid'] == a.uid;
    if (amount < s.minNext) amount = s.minNext;
    final logMap = s.bids['log'] is Map ? s.bids['log'] as Map : {};
    final log = [
      for (final b in logMap.values)
        if (b is Map && _n(b['amount']) > 0) b,
    ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
    const gold = Color(0xFFF59E0B);
    Widget rule(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(i, size: 17, color: AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: ended
                  ? const [Color(0xFF6B7280), Color(0xFF374151)]
                  : const [Color(0xFFF59E0B), Color(0xFFB45309)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.gavel, color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                  const Text(
                    'مزاد الأسبوع',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    ended
                        ? 'انتهى المزاد'
                        : 'ينتهي بعد ${_left(_n(c['endsAt']).toInt() - now)}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${c['title'] ?? ''}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if ('${c['desc'] ?? ''}'.isNotEmpty)
                Text(
                  '${c['desc']}',
                  style: const TextStyle(color: Colors.white70),
                ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      ended ? 'المزايدة الفائزة' : 'أعلى مزايدة',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      top != null ? '${_fmt(_n(top['amount']))} نقطة' : '-',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      top != null
                          ? (isMe ? 'إنت' : auName(top['name']))
                          : 'محد زايد بعد، البداية من ${s.minNext} نقطة',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (ended)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: cardDecoration(radius: 18),
            child: Column(
              children: [
                Icon(
                  top == null ? Icons.block : Icons.emoji_events,
                  size: 40,
                  color: isMe ? gold : AppColors.muted,
                ),
                const SizedBox(height: 6),
                Text(
                  top == null
                      ? 'انتهى المزاد بدون مزايدات'
                      : isMe
                      ? 'مبروك! فزت بالمزاد'
                      : 'الفائز: ${auName(top['name'])}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                Text(
                  top == null
                      ? 'ترقب المزاد الجاي'
                      : isMe
                      ? 'الإدارة راح تتواصل وياك حتى تستلم الجائزة'
                      : 'فاز بـ ${_fmt(_n(top['amount']))} نقطة. حظ أوفر بالمزاد الجاي',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(radius: 18),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text(
                      'نقاطك',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _fmt(myPts),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    const Spacer(),
                    if (isMe)
                      Text(
                        '+ ${_fmt(_n(top['amount']))} محجوزة بالمزاد',
                        style: const TextStyle(fontSize: 11.5, color: gold),
                      ),
                  ],
                ),
                if (isMe)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.workspace_premium, color: gold, size: 18),
                        SizedBox(width: 4),
                        Text(
                          'إنت الأعلى هسه',
                          style: TextStyle(
                            color: gold,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    IconButton.filledTonal(
                      onPressed: () => _adjust(s, -1),
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '$amount',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'أقل مزايدة ${s.minNext}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: () => _adjust(s, 1),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final k in const [1, 5, 10])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: OutlinedButton(
                          onPressed: () => _adjust(s, k),
                          child: Text('+${k * s.step}'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: busy ? null : _bid,
                    icon: const Icon(Icons.gavel),
                    label: Text(
                      'زايد بـ $amount نقطة',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'نقاطك تنحجز، وإذا أحد زايد أعلى منك ترجعلك كاملة.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
        if (log.isNotEmpty) ...[
          _sec('آخر المزايدات', '${logMap.length} مزايدة'),
          for (final b in log.take(8))
            ListTile(
              dense: true,
              leading: const Icon(Icons.gavel, color: gold),
              title: Text(
                b['uid'] == a.uid ? 'إنت' : auName(b['name']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                timeAgo(
                  DateTime.fromMillisecondsSinceEpoch(_n(b['at']).toInt()),
                ),
              ),
              trailing: Text(
                _fmt(_n(b['amount'])),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
        ],
        const SizedBox(height: 12),
        rule(
          Icons.lock_outline,
          'لما تزايد تنحجز نقاطك، وإذا أحد زايد أعلى منك ترجعلك كاملة',
        ),
        rule(
          Icons.schedule,
          'إذا انحطت مزايدة بآخر دقيقتين، ينمدد المزاد دقيقتين حتى محد يخطف بآخر ثانية',
        ),
        rule(
          Icons.emoji_events_outlined,
          'أعلى مزايد لما يخلص الوقت ياخذ الجائزة، ونقاطه تنصرف',
        ),
      ],
    );
  }
}
