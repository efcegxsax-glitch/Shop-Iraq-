import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';

import 'dart:convert';

import '../data/stages.dart';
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
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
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
                          color: open
                              ? const Color(0xFF0891B2)
                              : AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'استطلاع · ${p.status(now)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: open
                                  ? const Color(0xFF0891B2)
                                  : AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
                    child: AkIcon(
                      Icons.check,
                      size: 15,
                      color: AppColors.green,
                    ),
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
  const PollsPage({super.key, this.offline = false});

  /// Tests: show the store as it is, no network / timer.
  @visibleForTesting
  final bool offline;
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
    if (widget.offline) return;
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
    const ink = Color(0xFF0E3522), gold = Color(0xFFE9C987);
    final pad = MediaQuery.paddingOf(context).top;
    final votes = s.polls.fold<int>(0, (a, p) => a + p.total);
    Widget sec(String t, int n, IconData ic, Color c) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: c.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: AkIcon(ic, size: 18, color: c),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 15.5,
                color: ink,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$n',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
    Widget stat(String v, String l) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: const TextStyle(
              color: gold,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            l,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
    final top = Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 12, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'رجوع',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              const Expanded(
                child: Text(
                  'الاستطلاعات',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const SizedBox(height: 96, child: CustomPaint(painter: _Ballot())),
          const SizedBox(height: 6),
          const Text(
            'صوتك يفرق',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (s.polls.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              margin: const EdgeInsetsDirectional.only(start: 4),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                children: [
                  stat('${open.length}', 'مفتوحة'),
                  stat('${done.length}', 'منتهية'),
                  stat('$votes', 'صوت'),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !s.loaded
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => s.load(fresh: true),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  top,
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (s.polls.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 30),
                                child: EmptyState(
                                  icon: Icons.how_to_vote_outlined,
                                  text: 'ماكو استطلاعات بعد\nأول ما تنشر الإدارة استطلاع يطلعلك هنا وبالرئيسية',
                                ),
                              ),
                            if (open.isNotEmpty) ...[
                              sec(
                                'مفتوحة',
                                open.length,
                                Icons.how_to_vote_rounded,
                                AppColors.green,
                              ),
                              for (final p in open) PollCard(p: p),
                            ],
                            if (done.isNotEmpty) ...[
                              sec(
                                'منتهية',
                                done.length,
                                Icons.lock_clock_outlined,
                                AppColors.copper,
                              ),
                              for (final p in done) PollCard(p: p),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Ballot extends CustomPainter {
  const _Ballot();

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, h = s.height;
    const gold = Color(0xFFE9C987);
    // paper going in
    final paper = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx + 6, h * .28), width: 34, height: 42),
      const Radius.circular(5),
    );
    c.save();
    c.translate(cx + 6, h * .28);
    c.rotate(-.18);
    c.translate(-(cx + 6), -h * .28);
    c.drawRRect(paper, Paint()..color = Colors.white);
    final tick = Paint()
      ..color = const Color(0xFF1C5B3A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    c.drawPath(
      Path()
        ..moveTo(cx - 3, h * .28)
        ..lineTo(cx + 4, h * .28 + 7)
        ..lineTo(cx + 15, h * .28 - 8),
      tick,
    );
    c.restore();
    // box
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 52, h * .45, 104, h * .55),
      const Radius.circular(12),
    );
    c.drawRRect(box, Paint()..color = gold);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 30, h * .45 + 8, 60, 6),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF0E3522),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 18, h * .72, 36, 14),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0x330E3522),
    );
    final dot = Paint()..color = Colors.white.withValues(alpha: .25);
    for (final (x, y) in const [(-.32, .2), (.3, .12), (-.26, .7), (.34, .6)]) {
      c.drawCircle(Offset(cx + s.width * x, h * y), 3, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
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
  const TwinPage({super.key, this.seed});

  /// Tests: the pair's data (null = no twin), no network / timer.
  @visibleForTesting
  final ({Map? data, String alias})? seed;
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
    final sd = widget.seed;
    if (sd != null) {
      alias = sd.alias;
      data = sd.data;
      pid = sd.data == null ? null : 'seed';
      loading = false;
      return;
    }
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
        : twinStageFor('${user['grade'] ?? ''}');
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

  static const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);
  static const _twin = AppColors.copper;

  @override
  Widget build(BuildContext context) {
    final v = !loading && pid != null && data != null && a.uid != null
        ? twinView(data!, a.uid!, DateTime.now())
        : null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                _top(v),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 26),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: v != null ? _paired(v) : _alone(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _face(String name, {bool me = false, double size = 62}) {
    final t = name.trim();
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: me
              ? const [_gold, Color(0xFFF5E2B8)]
              : const [AppColors.copper, Color(0xFFD98B57)],
        ),
        boxShadow: [
          BoxShadow(
            color: (me ? _gold : AppColors.copper).withValues(alpha: .45),
            blurRadius: 16,
          ),
        ],
      ),
      child: Container(
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle),
        child: t.isEmpty
            ? const AkIcon(Icons.person, color: Colors.white)
            : Text(
                t.characters.first,
                style: TextStyle(
                  color: me ? _gold : const Color(0xFFF2C29E),
                  fontSize: size * .36,
                  fontWeight: FontWeight.w900,
                ),
              ),
      ),
    );
  }

  Widget _top(TwinView? v) {
    final pad = MediaQuery.paddingOf(context).top;
    Widget who(String name, String sub, bool me) => Expanded(
      child: Column(
        children: [
          _face(name, me: me),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.fromLTRB(8, pad + 6, 8, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'رجوع',
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              const Expanded(
                child: Text(
                  'توأم المذاكرة',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (v != null)
                Container(
                  margin: const EdgeInsetsDirectional.only(end: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _gold.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _gold.withValues(alpha: .5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AkIcon(
                        Icons.local_fire_department_rounded,
                        size: 15,
                        color: _gold,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${v.streak}',
                        style: const TextStyle(
                          color: _gold,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 112,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _TwinBridge()),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: v == null
                      ? [
                          Expanded(
                            child: Center(child: _face(alias, me: true)),
                          ),
                          const SizedBox(width: 70),
                          Expanded(
                            child: Center(
                              child: Container(
                                width: 62,
                                height: 62,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: .08),
                                  border: Border.all(
                                    color: Colors.white38,
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  searching ? '...' : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ]
                      : [
                          who(
                            v.alias.isEmpty ? alias : v.alias,
                            'إنت${v.gov.isNotEmpty ? ' · ${v.gov}' : ''}',
                            true,
                          ),
                          SizedBox(
                            width: 76,
                            child: Column(
                              children: [
                                const SizedBox(height: 4),
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.favorite,
                                    color: Color(0xFFE11D48),
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${v.since} يوم سوا',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _gold,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          who(
                            v.otherAlias,
                            'توأمك${v.otherGov.isNotEmpty ? ' · ${v.otherGov}' : ''}',
                            false,
                          ),
                        ],
                ),
              ],
            ),
          ),
          if (v == null)
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 4, 14, 0),
              child: Text(
                'نربطك بطالب بنفس مرحلتك من محافظة ثانية. تشوفون تقدم بعض كل يوم، وكل واحد يشجع الثاني.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _h(IconData ic, String t, [String? small]) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 9),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.copperLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AkIcon(ic, size: 18, color: _twin),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: _ink,
            ),
          ),
        ),
        if (small != null)
          Flexible(
            child: Text(
              small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ),
      ],
    ),
  );

  Widget _goBtn(String t, IconData ic, VoidCallback? on) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: on,
      child: Ink(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: on == null
                ? const [AppColors.muted, AppColors.muted]
                : const [_ink, AppColors.green],
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AkIcon(ic, color: _gold),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                t,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 14.5,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _alone() {
    if (!a.signedIn) {
      return [
        const SizedBox(height: 8),
        _goBtn(
          'سجّل دخولك حتى تلكه توأم',
          Icons.login,
          () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const LoginPage())),
        ),
      ];
    }
    if (pid != null) {
      return [
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: Text('جاري تحميل توأمك...')),
        ),
      ];
    }
    final label = twinStages.firstWhere((x) => x.$1 == stage).$2;
    Widget point(IconData i, String t) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppColors.greenLight,
                shape: BoxShape.circle,
              ),
              child: AkIcon(i, size: 19, color: AppColors.green),
            ),
            const SizedBox(height: 6),
            Text(
              t,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, height: 1.35),
            ),
          ],
        ),
      ),
    );
    return [
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            point(Icons.masks_outlined, 'أسماء مستعارة، بدون صور ولا أرقام'),
            const SizedBox(width: 6),
            point(
              Icons.verified_user_outlined,
              'ماكو رسائل مكتوبة، بس تشجيعات جاهزة',
            ),
            const SizedBox(width: 6),
            point(
              Icons.notifications_active_outlined,
              'إذا توأمك غاب يوم تنتبه، وتشجعه حتى يرجع',
            ),
          ],
        ),
      ),
      if (searching) ...[
        const SizedBox(height: 24),
        const Center(
          child: SizedBox(
            width: 64,
            height: 64,
            child: CircularProgressIndicator(
              color: _twin,
              strokeWidth: 5,
              strokeCap: StrokeCap.round,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'دا ندورلك على توأم...',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: _ink,
          ),
        ),
        Text(
          'أول ما يدور طالب من $label بمحافظة ثانية تنربطون، وتلكه هنا.\nاسمك المستعار: $alias',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.6),
        ),
        TextButton(
          onPressed: _cancel,
          child: const Text(
            'إلغاء البحث',
            style: TextStyle(color: AppColors.red),
          ),
        ),
      ] else ...[
        _h(Icons.school_outlined, 'مرحلتك'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (k, l) in twinStages)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  setState(() => stage = k);
                  (await SharedPreferences.getInstance()).setString(
                    'isp_twin_stage',
                    k,
                  );
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: k == stage ? _ink : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: k == stage ? _ink : AppColors.border,
                    ),
                  ),
                  child: Text(
                    l,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: k == stage ? _gold : AppColors.text,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          decoration: BoxDecoration(
            color: AppColors.copperLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _twin.withValues(alpha: .3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.masks_rounded, color: _twin),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'اسمك المستعار',
                      style: TextStyle(color: AppColors.muted, fontSize: 11.5),
                    ),
                    Text(
                      alias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: _twin,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'اسم ثاني',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _twin,
                ),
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
        const SizedBox(height: 14),
        _goBtn(
          busy ? 'دا ندور...' : 'دوّر لي على توأم',
          Icons.search,
          busy ? null : _find,
        ),
      ],
    ];
  }

  List<Widget> _paired(TwinView v) {
    final diff = v.me.p - v.him.p;
    final mx = math.max(1, math.max(v.me.p, v.him.p));
    Widget col(String l, ({int p, int s}) x, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.withValues(alpha: .35), width: 1.5),
        ),
        child: Column(
          children: [
            Text(
              l,
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
            Text(
              '${x.p}',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: c,
              ),
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: x.p / mx,
                minHeight: 6,
                color: c,
                backgroundColor: c.withValues(alpha: .12),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'نقطة · ${x.s} جلسة',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
    return [
      if (v.missed)
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4DD),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _gold),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: _gold,
                  shape: BoxShape.circle,
                ),
                child: const AkIcon(Icons.notifications_active, color: _ink),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'توأمك غاب البارحة\nابعثله تشجيع من تحت حتى يرجع يذاكر وياك',
                  style: TextStyle(color: Color(0xFF7A4B12), fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      _h(Icons.today_rounded, 'اليوم'),
      Row(
        children: [
          col('إنت', v.me, AppColors.green),
          Container(
            width: 36,
            height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: _ink,
              shape: BoxShape.circle,
            ),
            child: const Text(
              'ضد',
              style: TextStyle(
                color: _gold,
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          col('توأمك', v.him, _twin),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        diff > 0
            ? 'إنت متقدم اليوم بـ $diff نقطة، كمّل'
            : diff < 0
            ? 'توأمك متقدم عليك بـ ${-diff} نقطة، دورك هسه'
            : v.me.p > 0
            ? 'متعادلين اليوم'
            : 'محد بدى اليوم، كون إنت الأول',
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.w800, color: _ink),
      ),
      if (diff <= 0)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _goBtn(
            'ابدأ جلسة تركيز',
            Icons.timer_outlined,
            () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const FocusPage())),
          ),
        ),
      _h(
        Icons.calendar_view_week_rounded,
        'آخر 7 أيام',
        'سلسلة سوا: ${v.streak} يوم',
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إنت',
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
                SizedBox(height: 10),
                Text(
                  'توأمك',
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
                SizedBox(height: 20),
              ],
            ),
            const SizedBox(width: 4),
            for (final w in v.week)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: w.a && w.b
                            ? _gold.withValues(alpha: .3)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          for (final (on, c) in [
                            (w.a, AppColors.green),
                            (w.b, _twin),
                          ])
                            Container(
                              width: 16,
                              height: 16,
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(
                                color: on ? c : AppColors.border,
                                shape: BoxShape.circle,
                              ),
                              child: on
                                  ? const AkIcon(
                                      Icons.check,
                                      size: 11,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      w.n,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: w.a && w.b ? AppColors.green : AppColors.muted,
                        fontWeight: w.a && w.b
                            ? FontWeight.w800
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      _h(Icons.volunteer_activism_rounded, 'شجّع توأمك', '5 تشجيعات باليوم'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, c) in twinCheers.indexed)
            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(4),
                ),
                side: BorderSide(color: _twin.withValues(alpha: .35)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _cheer(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    c,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      if (v.got.isNotEmpty) ...[
        _h(Icons.mark_email_unread_rounded, 'وصلك من توأمك'),
        for (final c in v.got)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.copperLight,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.favorite, color: Color(0xFFE11D48), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    twinCheers[c.i],
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  timeAgo(DateTime.fromMillisecondsSinceEpoch(c.at)),
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: 16),
      Center(
        child: TextButton.icon(
          onPressed: () => _end(v),
          icon: const Icon(Icons.link_off_rounded, color: AppColors.red),
          label: const Text(
            'إنهاء التوأمة',
            style: TextStyle(color: AppColors.red),
          ),
        ),
      ),
    ];
  }
}

class _TwinBridge extends CustomPainter {
  const _TwinBridge();

  @override
  void paint(Canvas c, Size s) {
    final y = 31.0, x1 = s.width * .25, x2 = s.width * .75;
    final path = Path()
      ..moveTo(x1, y)
      ..quadraticBezierTo(s.width / 2, y - 34, x2, y);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xAAE9C987);
    for (final m in path.computeMetrics()) {
      for (var d = 36.0; d < m.length - 36; d += 9) {
        c.drawPath(m.extractPath(d, d + 4.5), p);
      }
    }
    final dot = Paint()..color = const Color(0x22FFFFFF);
    for (var i = 0; i < 14; i++) {
      c.drawCircle(
        Offset(
          s.width * ((i * 37) % 100) / 100,
          s.height * ((i * 53) % 100) / 100,
        ),
        1.6,
        dot,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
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
  const AuctionPage({super.key, this.seed});

  /// Tests: the auction, its bids and my points, no network / timers.
  @visibleForTesting
  final ({Map? cur, Map? bids, int pts})? seed;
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
    final sd = widget.seed;
    if (sd != null) {
      cur = sd.cur;
      bids = sd.bids;
      myPts = sd.pts;
      loading = false;
      return;
    }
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
    if (widget.seed != null) return;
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
      backgroundColor: AppColors.bg,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : c == null
          ? ListView(
              padding: EdgeInsets.zero,
              children: [
                _head(null, s, false, null, false, 0),
                const SizedBox(height: 24),
                EmptyState(
                  icon: Icons.gavel,
                  text:
                      'ماكو مزاد هسه\nكل أسبوع تنعرض جائزة جديدة، جمّع نقاطك من جلسات التركيز وترقب المزاد الجاي.${a.signedIn ? '\nنقاطك هسه: ${_fmt(myPts)}' : ''}',
                ),
              ],
            )
          : RefreshIndicator(onRefresh: _load, child: _body(s, c)),
    );
  }

  static const _aInk = Color(0xFF0E3522), _aGold = Color(0xFFE9C987);

  Widget _head(Map? c, AuState s, bool ended, Map? top, bool isMe, int now) {
    final pad = MediaQuery.paddingOf(context).top;
    final left = c == null ? 0 : _n(c['endsAt']).toInt() - now;
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 14, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: ended
              ? const [Color(0xFF3A3A3A), Color(0xFF555555)]
              : const [_aInk, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          const PositionedDirectional(
            end: -6,
            top: 40,
            child: SizedBox(
              width: 96,
              height: 96,
              child: CustomPaint(painter: _Gavel()),
            ),
          ),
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
                      'مزاد النقاط',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              if (c != null) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8, end: 96),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _aGold.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.gavel, color: _aGold, size: 14),
                            SizedBox(width: 4),
                            Text(
                              'مزاد الأسبوع',
                              style: TextStyle(
                                color: _aGold,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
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
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  margin: const EdgeInsetsDirectional.only(start: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ended ? 'المزايدة الفائزة' : 'أعلى مزايدة',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                top != null
                                    ? '${_fmt(_n(top['amount']))} نقطة'
                                    : '-',
                                style: const TextStyle(
                                  color: _aGold,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                ),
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
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .25),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            AkIcon(
                              ended ? Icons.flag_rounded : Icons.timer_outlined,
                              color: _aGold,
                              size: 18,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ended ? 'انتهى المزاد' : 'ينتهي بعد',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                            if (!ended)
                              Text(
                                _left(left),
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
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
    const gold = AppColors.copper;
    Widget rule(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AkIcon(i, size: 17, color: AppColors.muted),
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
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _head(c, s, ended, top, isMe, now),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  if (ended)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: cardDecoration(radius: 18),
                      child: Column(
                        children: [
                          AkIcon(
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
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x120E3522),
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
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
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: gold,
                                  ),
                                ),
                            ],
                          ),
                          if (isMe)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AkIcon(
                                    Icons.workspace_premium,
                                    color: gold,
                                    size: 18,
                                  ),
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
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                  backgroundColor: AppColors.greenLight,
                                  foregroundColor: AppColors.green,
                                  minimumSize: const Size(46, 46),
                                ),
                                onPressed: () => _adjust(s, -1),
                                icon: const Icon(Icons.remove),
                              ),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text(
                                      '$amount',
                                      style: const TextStyle(
                                        color: _aInk,
                                        fontSize: 32,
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
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                  backgroundColor: _aInk,
                                  foregroundColor: _aGold,
                                  minimumSize: const Size(46, 46),
                                ),
                                onPressed: () => _adjust(s, 1),
                                icon: const AkIcon(Icons.add),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final k in const [1, 5, 10])
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.green,
                                        padding: EdgeInsets.zero,
                                      ),
                                      onPressed: () => _adjust(s, k),
                                      child: Text('+${k * s.step}'),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: _aGold,
                                foregroundColor: _aInk,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onPressed: busy ? null : _bid,
                              icon: const Icon(Icons.gavel),
                              label: Text(
                                'زايد بـ $amount نقطة',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'نقاطك تنحجز، وإذا أحد زايد أعلى منك ترجعلك كاملة.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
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
                            DateTime.fromMillisecondsSinceEpoch(
                              _n(b['at']).toInt(),
                            ),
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
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Gavel extends CustomPainter {
  const _Gavel();

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    const gold = Color(0xFFE9C987), deep = Color(0xFFC9A257);
    c.drawCircle(
      Offset(w * .5, h * .5),
      w * .48,
      Paint()..color = gold.withValues(alpha: .1),
    );
    c.save();
    c.translate(w * .5, h * .45);
    c.rotate(-.6);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w * .5, height: h * .22),
        const Radius.circular(6),
      ),
      Paint()..color = gold,
    );
    c.drawRect(
      Rect.fromCenter(center: Offset.zero, width: w * .08, height: h * .24),
      Paint()..color = deep,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * .04, h * .1, w * .08, h * .42),
        const Radius.circular(4),
      ),
      Paint()..color = deep,
    );
    c.restore();
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .1, h * .82, w * .5, h * .1),
        const Radius.circular(4),
      ),
      Paint()..color = gold.withValues(alpha: .7),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
