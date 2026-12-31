import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/mods.dart';
import '../data/popularity.dart';
import '../data/stages.dart';
import '../widgets/common.dart';
import '../widgets/phoenix.dart';
import '../widgets/vip.dart';
import 'account_pages.dart';
import 'leaderboard_page.dart' show LbEntry;

const rose = Color(0xFFE0485F);
const _roseDark = Color(0xFFB8304A);
const _roseLight = Color(0xFFFDE7EB);

/// The "الشعبية" tab of the leaderboard: today's roses, who gave me some,
/// and everyone ranked by the roses they got.
class PopularityBoard extends StatefulWidget {
  /// Names, photos and years, from the leaderboard already loaded.
  final List<LbEntry> people;
  final void Function(LbEntry e) onOpen;

  /// For tests: shown instead of loading, and gifts don't leave the phone.
  final Map<String, int>? sampleScores;
  final Map? sampleMine;
  const PopularityBoard({
    super.key,
    required this.people,
    required this.onOpen,
    this.sampleScores,
    this.sampleMine,
  });

  @override
  State<PopularityBoard> createState() => _PopularityBoardState();
}

class _PopularityBoardState extends State<PopularityBoard> {
  Map<String, int> _scores = {};
  Map? _mine;
  List<({String uid, int at})> _givers = const [];
  bool _loading = true;
  String _busy = '';
  Timer? _tick;

  bool get _sample => widget.sampleScores != null;

  @override
  void initState() {
    super.initState();
    _load();
    // the "renews in" line counts down
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_sample) {
      setState(() {
        _scores = Map.of(widget.sampleScores!);
        _mine = widget.sampleMine ?? {};
        _loading = false;
      });
      return;
    }
    final p = Popularity.instance;
    try {
      final r = await Future.wait<Object?>([p.scores(), p.mine(), p.givers()]);
      if (!mounted) return;
      setState(() {
        _scores = r[0] as Map<String, int>;
        _mine = r[1] as Map?;
        _givers = r[2] as List<({String uid, int at})>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _left => Popularity.leftFrom(_mine);

  LbEntry? _person(String uid) {
    for (final e in widget.people) {
      if (e.uid == uid) return e;
    }
    return null;
  }

  /// Everyone with at least one rose, best first.
  List<(LbEntry, int)> get _ranked {
    final list = <(LbEntry, int)>[];
    _scores.forEach((uid, s) {
      final e = _person(uid);
      if (e != null) list.add((e, s));
    });
    list.sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      return c != 0 ? c : a.$1.name.compareTo(b.$1.name);
    });
    return list;
  }

  void _note(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _give(LbEntry e) async {
    if (_busy.isNotEmpty) return;
    if (!Auth.instance.signedIn && !_sample) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const LoginPage()));
      if (mounted) _load();
      return;
    }
    if (_left <= 0) {
      _note('خلصت ورودك اليوم، ترجع تتجدد باچر');
      return;
    }
    setState(() => _busy = e.uid);
    HapticFeedback.lightImpact();
    final ({String? error, int score, Map give}) r;
    if (_sample) {
      final m = _mine ?? {};
      final same = m['d'] == Popularity.today();
      r = (
        error: null,
        score: (_scores[e.uid] ?? 0) + 1,
        give: {
          'd': Popularity.today(),
          'n': (same ? (m['n'] as num).toInt() : 0) + 1,
          't': e.uid,
        },
      );
    } else {
      r = await Popularity.instance.give(e.uid);
    }
    if (!mounted) return;
    setState(() {
      _busy = '';
      if (r.error == null) {
        _scores[e.uid] = r.score;
        _mine = r.give;
      } else if (r.give.isNotEmpty) {
        _mine = r.give;
      }
    });
    if (r.error != null) {
      _note(r.error!);
      return;
    }
    HapticFeedback.mediumImpact();
    _note(
      _left > 0
          ? 'وصلت وردتك لـ ${e.name.split(' ').first}، باقيلك ${arabicNumber(_left)}'
          : 'وصلت وردتك لـ ${e.name.split(' ').first}، خلصت ورود اليوم',
    );
  }

  @override
  Widget build(BuildContext context) {
    final ranked = _ranked;
    final myUid = Auth.instance.uid;
    var myRank = 0, myScore = 0;
    for (var i = 0; i < ranked.length; i++) {
      if (ranked[i].$1.uid == myUid) {
        myRank = i + 1;
        myScore = ranked[i].$2;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _roses(myScore, myRank),
        if (_givers.isNotEmpty) ...[const SizedBox(height: 12), _giversRow()],
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'صدارة الشعبية',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              '${arabicNumber(ranked.length)} طالب',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'اضغط الوردة يم أي طالب حتى ترفع شعبيته',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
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
        else if (ranked.isEmpty)
          _empty()
        else ...[
          if (ranked.length >= 3) _podium(ranked.take(3).toList(), myUid),
          for (
            var i = ranked.length >= 3 ? 3 : 0;
            i < ranked.length && i < 100;
            i++
          )
            _row(ranked[i].$1, ranked[i].$2, i + 1, ranked[i].$1.uid == myUid),
        ],
        const SizedBox(height: 18),
        _others(myUid),
      ],
    );
  }

  // ----- today's roses -----
  Widget _roses(int myScore, int myRank) {
    final left = _left;
    final until = Popularity.nextDay().difference(DateTime.now());
    final h = until.inHours, m = until.inMinutes % 60;
    final renew = h > 0
        ? 'تتجدد بعد ${arabicNumber(h)} ساعة و${arabicNumber(m)} دقيقة'
        : 'تتجدد بعد ${arabicNumber(m)} دقيقة';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFEF6A7E), rose, _roseDark],
        ),
        boxShadow: [
          BoxShadow(
            color: rose.withValues(alpha: .3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ورودك اليوم',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      left > 0
                          ? 'باقيلك ${arabicNumber(left)} من ${arabicNumber(Popularity.daily)}، اهديها لأصدقائك'
                          : 'دزيت كل ورود اليوم، $renew',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .85),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    FullText(
                      arabicNumber(myScore),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      myRank > 0
                          ? 'شعبيتك · #${arabicNumber(myRank)}'
                          : 'شعبيتك',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < Popularity.daily; i++)
                  AnimatedScale(
                    duration: const Duration(milliseconds: 250),
                    scale: i < left ? 1 : .8,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 250),
                      opacity: i < left ? 1 : .35,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < left
                              ? Colors.white
                              : Colors.white.withValues(alpha: .25),
                        ),
                        child: Icon(
                          Icons.local_florist_rounded,
                          color: i < left ? rose : Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (left > 0) ...[
            const SizedBox(height: 8),
            Text(
              renew,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .8),
                fontSize: 11.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ----- who gave me roses -----
  Widget _giversRow() {
    final seen = <String>{};
    final people = <LbEntry>[];
    for (final g in _givers) {
      final e = _person(g.uid);
      if (e != null && seen.add(g.uid)) people.add(e);
    }
    if (people.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: cardDecoration(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.favorite_rounded, color: rose, size: 18),
              const SizedBox(width: 6),
              Text(
                'آخر من أهداك ورد (${arabicNumber(_givers.length)})',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 70,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: people.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final e = people[i];
                return GestureDetector(
                  onTap: () => widget.onOpen(e),
                  child: SizedBox(
                    width: 56,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _roseLight,
                          ),
                          child: PhxAvatar(
                            uid: e.uid,
                            diameter: 44,
                            child: Avatar(
                              uid: e.uid,
                              src: e.avatar,
                              name: e.name,
                              size: 44,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          e.name.split(' ').first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ----- top three -----
  Widget _podium(List<(LbEntry, int)> top, String? myUid) {
    Widget one((LbEntry, int) x, int place, double lift) {
      final e = x.$1;
      final c = place == 1
          ? const Color(0xFFF59E0B)
          : place == 2
          ? const Color(0xFF94A3B8)
          : const Color(0xFFB45309);
      return Expanded(
        child: GestureDetector(
          onTap: () => widget.onOpen(e),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (place == 1)
                const AkIcon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFFF59E0B),
                  size: 26,
                ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(shape: BoxShape.circle, color: c),
                child: PhxAvatar(
                  uid: e.uid,
                  diameter: place == 1 ? 66 : 54,
                  child: Avatar(
                    uid: e.uid,
                    src: e.avatar,
                    name: e.name,
                    size: place == 1 ? 66 : 54,
                  ),
                ),
              ),
              // the phoenix frame reaches under the photo: the name moves down
              ListenableBuilder(
                listenable: ModStore.instance,
                builder: (context, _) => SizedBox(
                  height: ModStore.instance.hasPhx(e.uid)
                      ? (place == 1 ? 66 : 54) * .3 + 4
                      : 6,
                ),
              ),
              ModName(
                uid: e.uid,
                name: e.name.split(' ').take(2).join(' '),
                maxLines: 1,
                center: true,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _roseLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_florist_rounded,
                      color: rose,
                      size: 14,
                    ),
                    const SizedBox(width: 3),
                    FullText(
                      arabicNumber(x.$2),
                      style: const TextStyle(
                        color: _roseDark,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (e.uid != myUid) _giveButton(e, small: true),
              SizedBox(height: lift),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      decoration: cardDecoration(radius: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [one(top[1], 2, 8), one(top[0], 1, 20), one(top[2], 3, 0)],
      ),
    );
  }

  Widget _giveButton(LbEntry e, {bool small = false}) {
    final busy = _busy == e.uid;
    final can = _left > 0;
    return Material(
      key: ValueKey('give-${e.uid}${small ? '-top' : ''}'),
      color: can ? rose : AppColors.chip,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: busy ? null : () => _give(e),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: small ? 10 : 12,
            vertical: small ? 5 : 7,
          ),
          child: busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_florist_rounded,
                      color: can ? Colors.white : AppColors.muted,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'أهدِ',
                      style: TextStyle(
                        color: can ? Colors.white : AppColors.muted,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _row(LbEntry e, int score, int rank, bool me) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: me ? _roseLight : AppColors.card,
      borderRadius: BorderRadius.circular(18),
      // no clipping: a moderator's phoenix frame reaches out of the card
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => widget.onOpen(e),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: me ? rose : const Color(0x0F2A2622),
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
                  color: AppColors.chip,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: FullText(
                  rank > 0 ? arabicNumber(rank) : '–',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    color: AppColors.muted,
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
                      maxLines: 1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.local_florist_rounded,
                          color: rose,
                          size: 14,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            '${arabicNumber(score)} · ${gradeShort(e.grade)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!me) ...[const SizedBox(width: 6), _giveButton(e)],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _empty() => Container(
    padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
    decoration: cardDecoration(radius: 20),
    child: const Column(
      children: [
        Icon(Icons.local_florist_rounded, color: rose, size: 40),
        SizedBox(height: 8),
        Text(
          'ماكو أحد عنده شعبية بعد',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 4),
        Text(
          'كون أول واحد يدز وردة، اختار أي طالب من تحت',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
      ],
    ),
  );

  // ----- students with no roses yet, so the first rose has somewhere to go -----
  Widget _others(String? myUid) {
    final have = _scores.keys.toSet();
    final rest =
        widget.people
            .where((e) => !have.contains(e.uid) && e.uid != myUid)
            .toList()
          ..sort((a, b) => b.points.compareTo(a.points));
    if (rest.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'طلاب ينتظرون أول وردة',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        for (final e in rest.take(20)) _row(e, 0, 0, false),
      ],
    );
  }
}
