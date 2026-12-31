import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/stages.dart';
import '../data/auth.dart';
import '../data/honor_store.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../data/mods.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import '../widgets/vip.dart';
import 'account_pages.dart';
import 'forum_page.dart';
import 'popularity_board.dart';
import '../widgets/gold_seal.dart';

// المتقدمون, laid out like the website (renderLeaderboard): the week's
// prizes, the hero with the stage tabs and the podium, "where am I", the
// season's champion, search + sort, then the rest of the ranking.

num _n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

/// 1 طالب واحد · 2 طالبين · 3-10 طلاب · 11+ طالب (website: arCount)
String lbCount(int n) => n == 1
    ? 'طالب واحد'
    : n == 2
    ? 'طالبين'
    : n >= 3 && n <= 10
    ? '$n طلاب'
    : '$n طالب';

String lbFmtMin(num m) {
  final mm = math.max(0, m.round());
  final h = mm ~/ 60, r = mm % 60;
  return h > 0 ? '$h س${r > 0 ? ' $r د' : ''}' : '$r د';
}

String lbSeason(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

class LbEntry {
  final String uid, name, avatar, grade;
  final num points, change;
  final Map wm, sm;
  num v = 0;
  int rank = 0;
  LbEntry(
    this.uid,
    this.name,
    this.avatar,
    this.grade,
    this.points,
    this.change,
    this.wm,
    this.sm,
  );
}

class LeaderboardPage extends StatefulWidget {
  /// Test data instead of the live list.
  final Map? sample;

  /// Test data for the الشعبية tab, and the tab to open on.
  final Map<String, int>? samplePop;
  final bool popular;

  /// In the bottom bar: no back bar on top.
  final bool inTab;
  const LeaderboardPage({
    super.key,
    this.sample,
    this.samplePop,
    this.popular = false,
    this.inTab = false,
  });

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

const _medals = [
  [Color(0xFFFDE68A), Color(0xFFF59E0B)],
  [Color(0xFFE2E8F0), Color(0xFF94A3B8)],
  [Color(0xFFFDBA74), Color(0xFFB45309)],
];

class _LeaderboardPageState extends State<LeaderboardPage> {
  List<LbEntry> _all = [];
  Map _verified = {};
  Map? _prizeLast;
  Map _prizeMine = {};
  bool _loading = true, _failed = false;
  String _stage = 'all';
  late bool _pop = widget.popular; // the الشعبية tab
  String _sort = 'points'; // points | improvement | hours
  String _period = 'all'; // all | season | week (hours only)
  String _q = '';
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = widget.sample != null
          ? [widget.sample, null, null]
          : await Future.wait([
              Rtdb.instance.get('leaderboard'),
              Rtdb.instance.get('verified').catchError((_) => null),
              Rtdb.instance
                  .get(
                    'weeklyPrizes',
                    query: {'orderBy': '"\$key"', 'limitToLast': '1'},
                  )
                  .catchError((_) => null),
            ]);
      final d = r[0];
      final list = <LbEntry>[];
      if (d is Map) {
        d.forEach((k, v) {
          if (v is! Map) return;
          final nm = '${v['name'] ?? ''}';
          HonorStore.instance.observe('$k', _n(v['points']).toInt());
          list.add(
            LbEntry(
              '$k',
              nm.isEmpty ? 'طالب' : nm,
              '${v['avatar'] ?? ''}',
              '${v['grade'] ?? 'scientific'}',
              _n(v['points']),
              _n(v['weeklyChange']),
              v['wm'] is Map ? v['wm'] as Map : const {},
              v['sm'] is Map ? v['sm'] as Map : const {},
            ),
          );
        });
      }
      Map? last;
      if (r[2] is Map && (r[2] as Map).isNotEmpty) {
        final v = (r[2] as Map).values.first;
        if (v is Map && v['winners'] is List) last = v;
      }
      Map mine = {};
      final a = Auth.instance;
      if (a.signedIn && widget.sample == null) {
        try {
          final m = await a.getAs('prizeClaims/${a.uid}');
          if (m is Map) mine = m;
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _all = list;
        _verified = r[1] is Map ? r[1] as Map : {};
        _prizeLast = last;
        _prizeMine = mine;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = _all.isEmpty;
        });
      }
    }
  }

  bool _isVerified(String uid) {
    final v = _verified[uid];
    if (v == null || v == false) return false;
    if (v is Map && v['until'] is num) {
      return (v['until'] as num) > DateTime.now().millisecondsSinceEpoch;
    }
    return true;
  }

  String get _weekKey {
    final n = DateTime.now();
    final d = DateTime(n.year, n.month, n.day);
    final back = (d.weekday % 7 + 1) % 7; // Sat=0 ... Fri=6
    return dateKey(d.subtract(Duration(days: back)));
  }

  /// Ranked within the stage, by points or by study minutes.
  List<LbEntry> get _ranked {
    final list = _stage == 'all'
        ? List.of(_all)
        : _all.where((e) => e.grade == _stage).toList();
    final wk = _weekKey, sn = lbSeason(DateTime.now());
    for (final e in list) {
      e.v = _sort != 'hours'
          ? e.points
          : _period == 'week'
          ? _n(e.wm[wk])
          : _period == 'season'
          ? _n(e.sm[sn])
          : e.sm.values.fold<num>(0, (a, x) => a + _n(x));
    }
    list.sort((a, b) {
      final c = b.v.compareTo(a.v);
      if (c != 0) return c;
      final p = b.points.compareTo(a.points);
      return p != 0 ? p : a.name.compareTo(b.name);
    });
    for (var i = 0; i < list.length; i++) {
      list[i].rank = i + 1;
    }
    return list;
  }

  String _fmt(LbEntry e) =>
      _sort == 'hours' ? lbFmtMin(e.v) : '${arabicNumber(e.points)} نقطة';

  void _open(LbEntry e) => showAuthorSheet(context, {
    'authorUid': e.uid,
    'authorName': e.name,
    'authorAvatar': e.avatar,
    'grade': e.grade,
  });

  Future<void> _claim(String wk) async {
    final a = Auth.instance;
    final p = _prizeMine[wk];
    if (!a.signedIn || p is! Map || p['c'] == true) return;
    final path = 'prizeClaims/${a.uid}/$wk', pts = _n(p['pts']).round();
    final np = await Points.instance.add(
      pts,
      claim: true,
      extra: {'$path/c': true, 'users/${a.uid}/pc': path},
    );
    if (!mounted) return;
    if (np == null) {
      appMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('تعذر استلام الجائزة، حاول مرة ثانية')),
      );
      return;
    }
    addWalletTx(
      title: 'جائزة الأسبوع',
      amount: '+$pts نقطة',
      icon: 'trophy',
      color: '#F59E0B',
    );
    appMessengerKey.currentState?.showSnackBar(
      SnackBar(content: Text('مبروك! انضافت ${arabicNumber(pts)} نقطة لحسابك')),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final ranked = _ranked;
    final myUid = Auth.instance.uid;
    var shown = _q.isEmpty
        ? List.of(ranked)
        : ranked.where((e) => e.name.contains(_q)).toList();
    if (_sort == 'improvement') {
      shown.sort((a, b) {
        final c = b.change.compareTo(a.change);
        return c != 0 ? c : a.rank.compareTo(b.rank);
      });
    }
    // the podium already shows the top 3 in the default view
    if (_q.isEmpty && _sort != 'improvement') {
      shown = shown.where((e) => e.rank > 3).toList();
    }
    final leader = ranked.isEmpty ? 1 : math.max(1, ranked.first.v);
    final listTitle = _q.isNotEmpty
        ? 'نتائج البحث'
        : _sort == 'improvement'
        ? 'الأكثر تحسناً هذا الأسبوع'
        : _sort == 'hours'
        ? (_period == 'all'
              ? 'الأكثر دراسة من البداية'
              : _period == 'season'
              ? 'الأكثر دراسة هذا الموسم'
              : 'الأكثر دراسة هذا الأسبوع')
        : 'باقي الترتيب';

    return Scaffold(
      appBar: widget.inTab ? null : AppBar(),
      body: SafeArea(
        bottom: false,
        top: widget.inTab,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: RefreshIndicator(
              color: AppColors.green,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                children: [
                  const Text(
                    'الأوائل',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'أوائل الطلاب بالنقاط وساعات الدراسة — نافس زملاءك',
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                  const SizedBox(height: 14),
                  _modeSwitch(),
                  const SizedBox(height: 14),
                  if (_pop)
                    PopularityBoard(
                      people: _all,
                      onOpen: _open,
                      sampleScores: widget.samplePop,
                    )
                  else ...[
                    _prizeBox(),
                    _hero(ranked, myUid),
                    const SizedBox(height: 12),
                    _meCard(ranked, myUid),
                    _champion(),
                    const SizedBox(height: 12),
                    _tools(),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            listTitle,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          lbCount(ranked.length),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_loading)
                      for (var i = 0; i < 4; i++)
                        Container(
                          height: 64,
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: AppColors.chip,
                            borderRadius: BorderRadius.circular(18),
                          ),
                        )
                    else if (_failed)
                      _state(
                        Icons.wifi_off_rounded,
                        'تعذر تحميل الترتيب، تحقق من اتصالك',
                        'إعادة المحاولة',
                        () {
                          setState(() => _loading = true);
                          _load();
                        },
                      )
                    else if (_q.isNotEmpty && shown.isEmpty)
                      _state(
                        Icons.search_off_rounded,
                        'ما لقينا طالب بهذا الاسم',
                        'مسح البحث',
                        () => setState(() {
                          _search.clear();
                          _q = '';
                        }),
                      )
                    else if (shown.isEmpty)
                      _state(
                        Icons.groups_rounded,
                        ranked.isNotEmpty
                            ? 'كل الطلاب ظاهرين بالمنصة فوق'
                            : 'ما كو طلاب بعد',
                        null,
                        null,
                      )
                    else
                      for (final e in shown.take(100))
                        _row(e, leader, e.uid == myUid),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ----- الترتيب | الشعبية -----
  Widget _modeSwitch() {
    Widget tab(bool pop, IconData icon, String label) {
      final on = _pop == pop;
      final c = pop ? rose : AppColors.green;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            if (_pop == pop) return;
            HapticFeedback.selectionClick();
            setState(() => _pop = pop);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: on ? c : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              boxShadow: on
                  ? [
                      BoxShadow(
                        color: c.withValues(alpha: .3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AkIcon(
                  icon,
                  size: 19,
                  color: on ? Colors.white : AppColors.muted,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: on ? Colors.white : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.chip,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          tab(false, Icons.leaderboard_rounded, 'الترتيب'),
          tab(true, Icons.local_florist_rounded, 'الشعبية'),
        ],
      ),
    );
  }

  Widget _state(IconData ic, String t, String? btn, VoidCallback? on) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            AkIcon(ic, size: 40, color: AppColors.muted),
            const SizedBox(height: 8),
            Text(t, style: const TextStyle(color: AppColors.muted)),
            if (btn != null) TextButton(onPressed: on, child: Text(btn)),
          ],
        ),
      );

  // ----- جوائز الأسبوع -----
  Widget _prizeBox() {
    final open =
        _prizeMine.keys
            .where((wk) => _prizeMine[wk] is Map && _prizeMine[wk]['c'] != true)
            .map((k) => '$k')
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final last = _prizeLast;
    if (last == null && open.isEmpty) return const SizedBox.shrink();
    const rank = ['الأول', 'الثاني', 'الثالث'];
    final winners = last == null
        ? const []
        : (last['winners'] as List).whereType<Map>().take(3).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              AkIcon(Icons.emoji_events_rounded, color: Color(0xFFF59E0B)),
              SizedBox(width: 6),
              Text(
                'جوائز الأسبوع',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final wk in open)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE08E0B),
                ),
                onPressed: () => _claim(wk),
                child: Text(
                  'فزت بالمركز ${rank[(_n(_prizeMine[wk]['rank']).toInt().clamp(1, 3)) - 1]} - استلم ${arabicNumber(_n(_prizeMine[wk]['pts']))} نقطة',
                ),
              ),
            ),
          if (last != null) ...[
            Text(
              'فائزو الأسبوع (يبدأ ${last['wk'] ?? ''})',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final w in winners)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 58,
                      child: Text(
                        rank[(_n(w['rank']).toInt().clamp(1, 3)) - 1],
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Expanded(child: Text('${w['n'] ?? ''}')),
                    Text(
                      '${arabicNumber(_n(w['pts']))} نقطة',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  // ----- stage tabs + podium, in one white card -----
  Widget _hero(List<LbEntry> ranked, String? myUid) {
    int count(String g) =>
        g == 'all' ? _all.length : _all.where((e) => e.grade == g).length;
    final top = ranked.take(3).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      decoration: cardDecoration(radius: 26),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // a segmented control, like iOS
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.chip,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                for (final (g, l) in [
                  ('all', 'الكل'),
                  ('scientific', 'علمي'),
                  ('literary', 'أدبي'),
                ])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _stage = g),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: _stage == g
                              ? AppColors.card
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: _stage == g
                              ? const [
                                  BoxShadow(
                                    color: Color(0x14000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                l,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _stage == g
                                      ? AppColors.green
                                      : AppColors.muted,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: _stage == g
                                      ? AppColors.greenLight
                                      : AppColors.border,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${count(g)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: _stage == g
                                        ? AppColors.green
                                        : AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (top.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 30, 10, 40),
              child: Text(
                'ما كو طلاب بالترتيب بعد — اكسب نقاط وكن الأول!',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            // visual order: 2nd · 1st · 3rd (RTL: the first child is on the right)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final i in [1, 0, 2])
                  Expanded(
                    child: i < top.length
                        ? _podiumCol(top[i], top[i].uid == myUid)
                        : const SizedBox(),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _podiumCol(LbEntry e, bool me) {
    final r = e.rank;
    final avatar = r == 1 ? 74.0 : 60.0;
    final stepH = r == 1 ? 78.0 : (r == 2 ? 58.0 : 44.0);
    final m = _medals[r - 1];
    final tint = m.last;
    return GestureDetector(
      onTap: () => _open(e),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (r == 1)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .14),
                shape: BoxShape.circle,
              ),
              child: AkIcon(
                Icons.workspace_premium_rounded,
                color: tint,
                size: 20,
              ),
            ),
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: m),
                  boxShadow: [
                    BoxShadow(
                      color: tint.withValues(alpha: .3),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: AppColors.card,
                    shape: BoxShape.circle,
                  ),
                  child: PhxAvatar(
                    uid: e.uid,
                    diameter: avatar - 10,
                    size: 'pd',
                    child: Avatar(
                      uid: e.uid,
                      src: e.avatar,
                      name: e.name,
                      size: avatar - 10,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -8,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: m),
                    border: Border.all(color: AppColors.card, width: 2),
                  ),
                  child: Text(
                    '$r',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: ModName(
              uid: e.uid,
              name: me ? '${e.name} (أنت)' : e.name,
              textAlign: TextAlign.center,
              center: true,
              tag: true,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                height: 1.2,
              ),
              trailing: [
                if (_isVerified(e.uid) && !ModStore.instance.isPremium(e.uid))
                  const Icon(
                    Icons.verified_rounded,
                    color: Color(0xFF0095F6),
                    size: 15,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          GoldPoints(
            uid: _sort == 'hours' ? '' : e.uid,
            child: FullText(
              _fmt(e),
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: stepH,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  tint.withValues(alpha: .22),
                  tint.withValues(alpha: .06),
                ],
              ),
            ),
            child: Text(
              '$r',
              style: TextStyle(
                color: tint,
                fontSize: r == 1 ? 32 : 24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ----- ترتيبك: the same green card as the account card on المزيد -----
  Widget _meCard(List<LbEntry> ranked, String? myUid) {
    Widget card({
      required String rank,
      required String title,
      required String line,
      double? pct,
      Widget? action,
    }) => Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF2A7A50), AppColors.greenDark],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PositionedDirectional(end: -30, top: -40, child: _bubble(120, .07)),
          PositionedDirectional(end: 70, bottom: -50, child: _bubble(80, .05)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .3),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'ترتيبك',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .8),
                          fontSize: 10.5,
                        ),
                      ),
                      FullText(
                        rank,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        line,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .8),
                          fontSize: 12,
                        ),
                      ),
                      if (pct != null) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 6,
                            color: const Color(0xFFFBBF24),
                            backgroundColor: Colors.white.withValues(
                              alpha: .18,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
    if (!Auth.instance.signedIn) {
      return card(
        rank: '؟',
        title: 'سجّل دخولك وشوف ترتيبك',
        line: 'اكسب نقاط من المذاكرة والتحديات اليومية',
        action: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.green,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          ),
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const LoginPage())),
          child: const Text('دخول'),
        ),
      );
    }
    final i = ranked.indexWhere((e) => e.uid == myUid);
    if (i < 0) return const SizedBox.shrink();
    final me = ranked[i];
    final ahead = i > 0 ? ranked[i - 1] : null;
    if (ahead == null) {
      return card(
        rank: '#${me.rank}',
        title: '${_fmt(me)} · من ${lbCount(ranked.length)}',
        line: 'أنت بالمركز الأول — حافظ على صدارتك',
        pct: 1,
      );
    }
    final gap = math.max<num>(1, ahead.v - me.v + 1);
    return card(
      rank: '#${me.rank}',
      title: '${_fmt(me)} · من ${lbCount(ranked.length)}',
      line: _sort == 'hours'
          ? 'باقي ${lbFmtMin(gap)} وتتجاوز ${ahead.name}'
          : 'باقي ${arabicNumber(gap)} نقطة وتتجاوز ${ahead.name}',
      pct: ahead.v > 0 ? (me.v / ahead.v).clamp(.04, 1).toDouble() : 1,
    );
  }

  static Widget _bubble(double d, double a) => Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: a),
    ),
  );

  // ----- بطل الموسم -----
  Widget _champion() {
    final now = DateTime.now();
    final curKey = lbSeason(now);
    final prevKey = lbSeason(DateTime(now.year, now.month - 1, 1));
    (LbEntry, num)? best(String key) {
      final xs =
          [
            for (final e in _all)
              if (_n(e.sm[key]) > 0) (e, _n(e.sm[key])),
          ]..sort((a, b) {
            final c = b.$2.compareTo(a.$2);
            return c != 0 ? c : a.$1.name.compareTo(b.$1.name);
          });
      return xs.isEmpty ? null : xs.first;
    }

    final prev = best(prevKey), cur = best(curKey);
    if (prev == null && cur == null) return const SizedBox.shrink();
    String season(String key) => iraqiMonths[int.parse(key.substring(5)) - 1];
    Widget row((LbEntry, num) x, String label, String key) => InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _open(x.$1),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            PhxAvatar(
              uid: x.$1.uid,
              diameter: 40,
              child: Avatar(
                uid: x.$1.uid,
                src: x.$1.avatar,
                name: x.$1.name,
                size: 40,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$label ${season(key)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                  ModName(
                    uid: x.$1.uid,
                    name: x.$1.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            Text(
              lbFmtMin(x.$2),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Color(0xFFB45309),
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const AkIcon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFFD97706),
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بطل الموسم',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'أكثر ساعات دراسة بالشهر',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (prev != null)
            row(prev, 'بطل موسم', prevKey)
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'أول بطل يتوج بنهاية هذا الشهر',
                style: TextStyle(color: AppColors.muted),
              ),
            ),
          if (cur != null) row(cur, 'المتصدر الآن بموسم', curKey),
        ],
      ),
    );
  }

  // ----- search + sort -----
  Widget _tools() {
    Widget chip(String label, bool on, VoidCallback tap) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 6, bottom: 6),
      child: GestureDetector(
        onTap: tap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: on ? AppColors.green : AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? AppColors.green : AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: on ? Colors.white : AppColors.text,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: InputDecoration(
            hintText: 'ابحث عن اسم طالب...',
            prefixIcon: const AkIcon(Icons.search_rounded),
            filled: true,
            fillColor: AppColors.card,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: AppColors.green, width: 1.6),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          children: [
            chip(
              'الأعلى نقاطاً',
              _sort == 'points',
              () => setState(() => _sort = 'points'),
            ),
            chip(
              'الأكثر تحسناً هذا الأسبوع',
              _sort == 'improvement',
              () => setState(() => _sort = 'improvement'),
            ),
            chip(
              'ساعات الدراسة',
              _sort == 'hours',
              () => setState(() => _sort = 'hours'),
            ),
          ],
        ),
        if (_sort == 'hours')
          Wrap(
            children: [
              for (final (p, l) in [
                ('all', 'الكل'),
                ('season', 'هذا الموسم'),
                ('week', 'هذا الأسبوع'),
              ])
                chip(l, _period == p, () => setState(() => _period = p)),
            ],
          ),
      ],
    );
  }

  // ----- a row of the ranking -----
  Widget _row(LbEntry e, num leader, bool me) {
    final top = e.rank <= 3;
    final pct = (e.v / leader).clamp(.03, 1).toDouble();
    final hours = _sort == 'hours';
    final chg = e.change;
    final chgColor = chg > 0
        ? const Color(0xFF16A34A)
        : chg < 0
        ? const Color(0xFFDC2626)
        : AppColors.muted;
    final chgTxt = hours
        ? '${arabicNumber(e.points)} نقطة'
        : chg > 0
        ? '▲ ${arabicNumber(chg)}'
        : chg < 0
        ? '▼ ${arabicNumber(chg.abs())}'
        : '—';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: me ? AppColors.green.withValues(alpha: .08) : AppColors.card,
        borderRadius: BorderRadius.circular(18),
        // no clipping: a moderator's phoenix frame reaches out of the card
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _open(e),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: me ? AppColors.green : const Color(0x0F2A2622),
                width: me ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: top
                        ? _medals[e.rank - 1].last.withValues(alpha: .15)
                        : AppColors.chip,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: FullText(
                    '${e.rank}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      color: top ? _medals[e.rank - 1].last : AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                PhxAvatar(
                  uid: e.uid,
                  diameter: 42,
                  child: Avatar(
                    uid: e.uid,
                    src: e.avatar,
                    name: e.name,
                    size: 42,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ModName(
                        uid: e.uid,
                        name: me ? '${e.name} (أنت)' : e.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                        trailing: [
                          if (_isVerified(e.uid) &&
                              !ModStore.instance.isPremium(e.uid))
                            const Icon(
                              Icons.verified_rounded,
                              color: Color(0xFF0095F6),
                              size: 15,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            height: 20,
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            decoration: BoxDecoration(
                              color: AppColors.chip,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Center(
                              widthFactor: 1,
                              child: Text(
                                gradeShort(e.grade),
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          ModTagIf(uid: e.uid),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 4,
                          color: top
                              ? _medals[e.rank - 1].last
                              : AppColors.green,
                          backgroundColor: AppColors.chip,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GoldPoints(
                      uid: hours ? '' : e.uid,
                      child: Text(
                        hours ? lbFmtMin(e.v) : arabicNumber(e.points),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    if (!hours)
                      const Text(
                        'نقطة',
                        style: TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                    Text(
                      chgTxt,
                      style: TextStyle(
                        fontSize: 11,
                        color: hours ? AppColors.muted : chgColor,
                        fontWeight: FontWeight.w700,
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
