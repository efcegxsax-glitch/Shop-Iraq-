import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'timer_page.dart';

/// التحديات (js/chal.js): study challenges with real prizes. The admin
/// posts them (chal); the student joins (chalJoin), the progress is counted
/// from the study minutes of each day (userActivity/{uid}/{day}: minutes or
/// cm, whichever is larger), and once the goal is reached the student asks
/// for the prize (chalClaim) with an address and a phone number. Winners
/// show on a live ticker (chalWins).

const _day = 86400000;

const chalThemes = {
  'fire': [Color(0xFFF97316), Color(0xFFDC2626)],
  'ocean': [Color(0xFF0EA5E9), Color(0xFF4F46E5)],
  'grape': [Color(0xFFA855F7), Color(0xFFDB2777)],
  'mint': [Color(0xFF10B981), Color(0xFF0D9488)],
  'sun': [Color(0xFFF59E0B), Color(0xFFEA580C)],
};

List<Color> chalTheme(Map c) =>
    chalThemes[c['c']] ??
    chalThemes[c['k'] == 'hours'
        ? 'ocean'
        : c['k'] == 'days'
        ? 'mint'
        : 'fire']!;

const chalStatus = {
  'new': ('وصل طلبك، ننتظر نراجع دراستك', Icons.hourglass_top, 'wait'),
  'approved': ('مبروك! انقبل طلبك وراح نتواصل وياك', Icons.verified, 'ok'),
  'sent': ('جائزتك بالطريق إلك', Icons.local_shipping_outlined, 'ok'),
  'done': ('وصلتك الجائزة، بالعافية', Icons.card_giftcard, 'ok'),
  'rejected': ('انرفض الطلب', Icons.cancel_outlined, 'no'),
};

num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

String _dayW(num n) => n == 1
    ? 'يوم واحد'
    : n == 2
    ? 'يومين'
    : n <= 10
    ? '$n أيام'
    : '$n يوم';

String chalMinW(int m) => m % 60 == 0
    ? (m == 60
          ? 'ساعة'
          : m == 120
          ? 'ساعتين'
          : '${m ~/ 60} ساعات')
    : '$m دقيقة';

/// The goal in one plain sentence.
String chalGoal(Map c) {
  final n = _n(c['n']).toInt(),
      m = math.max(1, _n(c['m']).toInt() == 0 ? 30 : _n(c['m']).toInt());
  if (c['k'] == 'hours') {
    return 'ادرس ${n == 1
        ? 'ساعة'
        : n == 2
        ? 'ساعتين'
        : n <= 10
        ? '$n ساعات'
        : '$n ساعة'} بالتطبيق';
  }
  if (c['k'] == 'days') {
    return 'ادرس ${_dayW(n)}، كل يوم ${chalMinW(m)} (مو لازم ورا بعض)';
  }
  return 'ادرس ${_dayW(n)} ورا بعض، كل يوم ${chalMinW(m)}';
}

String chalLeft(Object? e, int now) {
  final ms = _n(e) - now;
  if (ms <= 0) return '';
  final d = ms ~/ _day, h = (ms % _day) ~/ 3600000;
  return d >= 2
      ? 'باقي $d أيام'
      : d == 1
      ? 'باقي يوم و$h ساعة'
      : h >= 1
      ? 'باقي $h ساعة'
      : 'باقي دقايق';
}

/// An Iraqi mobile number as 07XXXXXXXXX, or '' (website: phoneOf).
String chalPhone(String v) {
  var d = v
      .replaceAllMapped(
        RegExp('[٠-٩]'),
        (m) => '${'٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!)}',
      )
      .replaceAllMapped(
        RegExp('[۰-۹]'),
        (m) => '${'۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!)}',
      )
      .replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00964')) {
    d = d.substring(5);
  } else if (d.startsWith('964')) {
    d = d.substring(3);
  }
  if (d.length == 10 && d[0] == '7') d = '0$d';
  return RegExp(r'^07\d{9}$').hasMatch(d) ? d : '';
}

class ChalProg {
  final bool done, lost, joined;
  final int val, goal, pct, m, todayMin;
  final List<String> dots;
  final String lostDay;
  const ChalProg({
    required this.done,
    required this.val,
    required this.goal,
    required this.pct,
    required this.m,
    required this.todayMin,
    required this.dots,
    required this.lost,
    required this.lostDay,
    required this.joined,
  });
}

DateTime _start(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return DateTime(d.year, d.month, d.day);
}

/// The progress of one challenge (website: _chProg), counted from the later
/// of the challenge's start and the day the student joined, up to today
/// (or its end). streak: days in a row with at least m minutes (a missed day
/// before today loses it; a missed first day is forgiven); days: how many
/// such days; hours: all the minutes.
ChalProg chalProg(Map c, Map act, Map? mine, int now) {
  final hours = c['k'] == 'hours';
  final m = hours ? 1 : math.max(1, _n(c['m']) == 0 ? 30 : _n(c['m']).toInt());
  final goal = hours ? _n(c['n']).toInt() * 60 : _n(c['n']).toInt();
  final from = _start(
    math.max(_n(c['s']).toInt(), mine != null ? _n(mine['at']).toInt() : now),
  );
  final today = _start(now);
  final e = _n(c['e']).toInt();
  final endDay = e > 0 && _start(e).isBefore(today) ? _start(e) : today;
  final days = <({String k, int min})>[];
  for (
    var d = from;
    !d.isAfter(endDay) && days.length < 400;
    d = DateTime(d.year, d.month, d.day + 1)
  ) {
    final k = dayKey(d);
    final a = act[k];
    final min = a is Map
        ? math.max(0, math.max(_n(a['minutes']), _n(a['cm']))).toInt()
        : 0;
    days.add((k: k, min: min));
  }
  final todayK = dayKey(today);
  final todayMin = days.isNotEmpty && days.last.k == todayK ? days.last.min : 0;
  var val = 0, lost = false;
  var lostDay = '';
  if (hours) {
    val = days.fold(0, (a, d) => a + d.min);
  } else if (c['k'] == 'days') {
    val = days.where((d) => d.min >= m).length;
  } else {
    final i0 = days.length > 1 && days[0].min < m && days[0].k != todayK
        ? 1
        : 0;
    for (var i = i0; i < days.length && val < goal; i++) {
      final d = days[i];
      if (d.min >= m) {
        val++;
      } else if (d.k != todayK) {
        lost = true;
        lostDay = d.k;
        break;
      }
    }
  }
  final done = goal > 0 && val >= goal;
  if (done) {
    lost = false;
    val = math.max(val, goal);
  }
  final dots = <String>[];
  if (!hours && !lost) {
    for (var i = 0; i < goal && i < 400; i++) {
      dots.add(
        done || i < val
            ? 'on'
            : i == val && todayMin < m
            ? 'now'
            : 'off',
      );
    }
  }
  return ChalProg(
    done: done,
    val: val,
    goal: goal,
    pct: goal == 0 ? 0 : (val / goal * 100).round().clamp(0, 100),
    m: m,
    todayMin: todayMin,
    dots: dots,
    lost: lost,
    lostDay: lostDay,
    joined: mine != null,
  );
}

String chalValText(Map c, ChalProg p) {
  if (c['k'] == 'hours') {
    final h = p.val ~/ 60, mm = p.val % 60;
    return '${h > 0 ? '$h ساعة' : ''}${h > 0 && mm > 0 ? ' و' : ''}${mm > 0 || h == 0 ? '$mm دقيقة' : ''} من ${c['n']} ساعة';
  }
  return '${p.val} من ${c['n']}${c['k'] == 'streak' ? ' أيام ورا بعض' : ' أيام'}';
}

/// A prize picture: a data: URL (jpeg/png/webp) or an https link.
Widget? chalImage(Object? u, {BoxFit fit = BoxFit.cover}) {
  final s = '${u ?? ''}';
  final m = RegExp(r'^data:image/(jpeg|png|webp);base64,([A-Za-z0-9+/=]+)$')
      .firstMatch(s);
  if (m != null) {
    try {
      final b = base64Decode(m[2]!);
      return Image.memory(b, fit: fit, gaplessPlayback: true);
    } catch (_) {
      return null;
    }
  }
  if (RegExp(r'''^https://[^\s"'<>]+$''').hasMatch(s)) {
    return Image.network(s, fit: fit);
  }
  return null;
}

String _first(Object? n) {
  final s = '${n ?? ''}'.trim();
  final f = (s.isEmpty ? 'طالب' : s).split(RegExp(r'\s+')).first;
  return f.length > 20 ? f.substring(0, 20) : f;
}

/// Everything the page shows, shared by the list and a challenge's page.
class ChalStore extends ChangeNotifier {
  List<Map> list = [];
  List<Map> wins = [];
  Map joins = {}, act = {};
  final Map<String, Map?> claims = {};
  bool loaded = false;
  String gov = '', name = '', phone = '';
  Timer? _t;

  void start() {
    load();
    _t = Timer.periodic(const Duration(seconds: 45), (_) => load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final v = await Rtdb.instance.get('chal');
      list =
          [
            if (v is Map)
              for (final e in v.entries)
                if (e.value is Map &&
                    '${(e.value as Map)['t'] ?? ''}'.isNotEmpty &&
                    (e.value as Map)['h'] != true &&
                    const [
                      'streak',
                      'days',
                      'hours',
                    ].contains((e.value as Map)['k']))
                  {...e.value as Map, 'id': e.key},
          ]..sort((a, b) {
            final o = _n(a['o']).compareTo(_n(b['o']));
            return o != 0 ? o : _n(b['at']).compareTo(_n(a['at']));
          });
    } catch (_) {}
    loaded = true;
    notifyListeners();
    try {
      final w = await Rtdb.instance.get(
        'chalWins',
        query: {'orderBy': '"\$key"', 'limitToLast': '40'},
      );
      wins = [
        if (w is Map)
          for (final x in w.values)
            if (x is Map && x['n'] != null) x,
      ]..sort((a, b) => _n(b['at']).compareTo(_n(a['at'])));
    } catch (_) {}
    final a = Auth.instance;
    if (a.signedIn) {
      try {
        final r = await Future.wait([
          a.getAs('chalJoin'),
          a.getAs('userActivity/${a.uid}'),
          a.getAs('users/${a.uid}'),
          for (final c in list)
            a.getAs('chalClaim/${c['id']}/${a.uid}').catchError((_) => null),
        ]);
        joins = r[0] is Map ? r[0] as Map : {};
        act = r[1] is Map ? r[1] as Map : {};
        final u = r[2] is Map ? r[2] as Map : {};
        gov = '${u['governorate'] ?? ''}';
        name = '${u['fullName'] ?? ''}';
        phone = '${u['phone'] ?? ''}';
        for (var i = 0; i < list.length; i++) {
          final cl = r[3 + i];
          claims['${list[i]['id']}'] = cl is Map ? cl : null;
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Map? mine(String id) {
    final a = Auth.instance;
    final j = joins[id];
    final m = a.signedIn && j is Map ? j[a.uid] : null;
    return m is Map ? m : null;
  }

  ({int joined, int won}) count(String id) {
    final j = joins[id];
    if (j is! Map) return (joined: 0, won: 0);
    return (
      joined: j.length,
      won: j.values.where((x) => x is Map && x['w'] == true).length,
    );
  }

  int get _now => Points.instance.now();
  bool over(Map c) => _n(c['e']) > 0 && _n(c['e']) <= _now;
  bool soon(Map c) => _n(c['s']) > _now;
  bool out(Map c) => _n(c['q']) > 0 && count('${c['id']}').won >= _n(c['q']);
  ChalProg prog(Map c) => chalProg(c, act, mine('${c['id']}'), _now);

  Future<bool> join(String id) async {
    final a = Auth.instance;
    final rec = <String, dynamic>{
      'at': {'.sv': 'timestamp'},
      if (iraqGovernorates.contains(normalizeGov(gov))) 'g': normalizeGov(gov),
    };
    final ok = await a.putAs('chalJoin/$id/${a.uid}', rec);
    if (ok) {
      final j = Map.of(joins[id] is Map ? joins[id] as Map : {});
      j[a.uid] = {'at': _now, ...rec..remove('at')};
      joins = {...joins, id: j};
      notifyListeners();
      unawaited(load());
    }
    return ok;
  }

  Future<bool> leave(String id) async {
    final a = Auth.instance;
    final ok = await a.putAs('chalJoin/$id/${a.uid}', null);
    if (ok) {
      final j = Map.of(joins[id] is Map ? joins[id] as Map : {})..remove(a.uid);
      joins = {...joins, id: j};
      notifyListeners();
    }
    return ok;
  }

  Future<bool> claim(
    Map c, {
    required String gov,
    required String dist,
    required String near,
    required String phone,
  }) async {
    final a = Auth.instance, id = '${c['id']}', m = mine(id);
    final p = prog(c);
    if (m == null || !p.done) return false;
    final n = name.isEmpty ? 'طالب' : name;
    final ok = await a.patchAs('', {
      'chalClaim/$id/${a.uid}': {
        'at': {'.sv': 'timestamp'},
        'n': n.length > 60 ? n.substring(0, 60) : n,
        'phone': phone,
        'gov': gov,
        'dist': dist.length > 60 ? dist.substring(0, 60) : dist,
        'near': near.length > 150 ? near.substring(0, 150) : near,
        'st': 'new',
        'v': p.val,
      },
      'chalJoin/$id/${a.uid}': {
        'at': _n(m['at']),
        'w': true,
        if (m['g'] != null) 'g': m['g'],
      },
    });
    if (ok) {
      claims[id] = {
        'st': 'new',
        'gov': gov,
        'dist': dist,
        'near': near,
        'phone': phone,
      };
      unawaited(load());
    }
    return ok;
  }

  Future<bool> unclaim(String id) async {
    final a = Auth.instance, m = mine(id);
    final ok = await a.patchAs('', {
      'chalClaim/$id/${a.uid}': null,
      'chalJoin/$id/${a.uid}': {
        'at': _n(m?['at']),
        if (m?['g'] != null) 'g': m!['g'],
      },
    });
    if (ok) {
      claims[id] = null;
      unawaited(load());
    }
    return ok;
  }
}

void _toast(BuildContext context, String s) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

Future<bool> _ask(
  BuildContext context,
  String title, {
  String? text,
  required String ok,
  String cancel = 'لا',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: text == null ? null : Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(ok),
          ),
        ],
      ),
    ) ==
    true;

Future<void> _join(BuildContext context, ChalStore s, Map c) async {
  if (!Auth.instance.signedIn) {
    _toast(context, 'سجّل دخولك حتى تنضم');
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const LoginPage()));
    return;
  }
  final id = '${c['id']}';
  if (s.over(c) || s.soon(c) || s.mine(id) != null) return;
  if (await s.join(id)) {
    HapticFeedback.mediumImpact();
    if (context.mounted) _toast(context, 'انضميت للتحدي! يلا نبدي 💪');
  } else if (context.mounted) {
    _toast(context, 'ما كدرنا نضمك، تأكد من النت وحاول');
  }
}

Future<void> _restart(BuildContext context, ChalStore s, Map c) async {
  if (!await _ask(
    context,
    'تبدي التحدي من جديد؟',
    text: 'العداد يرجع صفر ويبدي من اليوم.',
    ok: 'ابدأ',
  )) {
    return;
  }
  if (await s.leave('${c['id']}') && context.mounted) {
    await _join(context, s, c);
  } else if (context.mounted) {
    _toast(context, 'ما صار، حاول مرة ثانية');
  }
}

class ChalPage extends StatefulWidget {
  const ChalPage({super.key, this.store});

  /// Tests: a ready store, not loaded or timed.
  @visibleForTesting
  final ChalStore? store;
  @override
  State<ChalPage> createState() => _ChalPageState();
}

class _ChalPageState extends State<ChalPage> {
  late final ChalStore s = widget.store ?? ChalStore();

  @override
  void initState() {
    super.initState();
    if (widget.store == null) s.start();
  }

  @override
  void dispose() {
    if (widget.store == null) s.dispose();
    super.dispose();
  }

  static const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

  Widget _top(int live, int past) {
    final pad = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 14, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          const PositionedDirectional(
            end: 0,
            top: 46,
            child: SizedBox(
              width: 110,
              height: 110,
              child: CustomPaint(painter: _Trophy()),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                      'التحديات',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, end: 118),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'اربح جوائز بالدراسة',
                      style: TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 21,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'انضم لتحدي، ادرس بالتطبيق، والجائزة توصلك لباب البيت مجاناً.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (n, l, ic) in [
                          (live, 'شغالة', Icons.local_fire_department_rounded),
                          (past, 'خلصت', Icons.flag_rounded),
                        ])
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AkIcon(ic, size: 14, color: _gold),
                                const SizedBox(width: 4),
                                Text(
                                  '$n $l',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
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
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        if (!s.loaded) {
          return const Center(child: CircularProgressIndicator());
        }
        final live = s.list.where((c) => !s.over(c)).toList();
        final past = s.list.where(s.over).toList();
        final mineDone = live
            .where(
              (c) =>
                  s.mine('${c['id']}') != null &&
                  s.claims['${c['id']}'] == null &&
                  s.prog(c).done,
            )
            .length;
        return RefreshIndicator(
          onRefresh: s.load,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 30),
            children: [
              _top(live.length, past.length),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 660),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (s.wins.isNotEmpty) WinnersTicker(wins: s.wins),
                        if (!Auth.instance.signedIn) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context)
                                .push(
                                  MaterialPageRoute(
                                    builder: (_) => const LoginPage(),
                                  ),
                                )
                                .then((_) => s.load()),
                            icon: const Icon(Icons.login),
                            label: const Text('سجّل دخولك حتى تنضم'),
                          ),
                        ],
                        if (mineDone > 0) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF4DD),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: _gold, width: 1.5),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.celebration,
                                  color: AppColors.copper,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'كملت ${mineDone == 1 ? 'تحدي' : '$mineDone تحديات'}! افتحه واستلم جائزتك',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        if (live.isEmpty)
                          const EmptyState(
                            icon: Icons.hourglass_empty,
                            text: 'ماكو تحدي هسه\nأول ما ننزل تحدي جديد راح تشوفه هنا.',
                          )
                        else
                          for (final c in live) _ChalCard(s: s, c: c),
                        if (past.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.fromLTRB(2, 16, 2, 10),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.flag_rounded,
                                  size: 18,
                                  color: AppColors.muted,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'تحديات خلصت',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final c in past.take(6)) _ChalCard(s: s, c: c),
                        ],
                        const SizedBox(height: 8),
                        Material(
                          color: AppColors.card,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          child: const ExpansionTile(
                            leading: Icon(
                              Icons.info_outline,
                              color: AppColors.copper,
                            ),
                            shape: Border(),
                            collapsedShape: Border(),
                            title: Text(
                              'شلون تشتغل؟',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                            expandedCrossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text('1. اضغط "انضم" على التحدي.'),
                              SizedBox(height: 4),
                              Text(
                                '2. ادرس بالتطبيق (المؤقت، الشجرة...) والدقائق تنحسب وحدها.',
                              ),
                              SizedBox(height: 4),
                              Text(
                                '3. من تكمّل يطلع زر "استلم جائزتك"، نراجع دراستك ونوصلها إلك.',
                              ),
                            ],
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
      },
    ),
  );
}

/// The winners' ticker: a live, endless line of who reached a goal.
class WinnersTicker extends StatefulWidget {
  final List<Map> wins;
  const WinnersTicker({super.key, required this.wins});
  @override
  State<WinnersTicker> createState() => _WinnersTickerState();
}

class _WinnersTickerState extends State<WinnersTicker>
    with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  )..repeat();

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.wins.take(20).toList();
    final label = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFFB4622D),
        borderRadius: BorderRadiusDirectional.horizontal(
          start: Radius.circular(14),
        ),
      ),
      child: const Row(
        children: [
          Icon(Icons.auto_awesome, color: Colors.white, size: 16),
          SizedBox(width: 4),
          Text(
            'الفائزين',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
    Widget body;
    if (w.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: FullText(
          'أول فائز راح يطلع اسمه هنا... يمكن انت؟',
          maxLines: 1,
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
      );
    } else {
      final row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final x in w) ...[
            const AkIcon(
              Icons.emoji_events,
              size: 16,
              color: Color(0xFFB4622D),
            ),
            const SizedBox(width: 4),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: _first(x['n']),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (x['g'] != null) TextSpan(text: ' من ${x['g']}'),
                  TextSpan(text: ' حقق «${x['t']}» وفاز بـ '),
                  TextSpan(
                    text: '${x['p']}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 13),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('✦', style: TextStyle(color: AppColors.muted)),
            ),
          ],
        ],
      );
      body = ClipRect(
        child: LayoutBuilder(
          builder: (c, box) => AnimatedBuilder(
            animation: a,
            builder: (_, child) => OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              maxWidth: double.infinity,
              child: FractionalTranslation(
                // RTL text flows to the left; the line moves to the right
                translation: Offset(a.value / 2, 0),
                child: child,
              ),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [row, row]),
          ),
        ),
      );
    }
    return Container(
      height: 40,
      decoration: cardDecoration(radius: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label,
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _ChalCard extends StatelessWidget {
  final ChalStore s;
  final Map c;
  const _ChalCard({required this.s, required this.c});

  @override
  Widget build(BuildContext context) {
    final id = '${c['id']}', th = chalTheme(c), p = s.prog(c);
    final over = s.over(c), soon = s.soon(c), out = s.out(c);
    final cl = s.claims[id];
    final cnt = s.count(id), rest = math.max(0, _n(c['q']).toInt() - cnt.won);
    final now = Points.instance.now();
    final tag = over
        ? 'خلص'
        : soon
        ? 'يبدي ${DateTime.fromMillisecondsSinceEpoch(_n(c['s']).toInt()).day}/${DateTime.fromMillisecondsSinceEpoch(_n(c['s']).toInt()).month}'
        : c['e'] != null
        ? chalLeft(c['e'], now)
        : '';
    Widget? act;
    if (cl != null) {
      act = _StatusLine(cl);
    } else if (p.joined && p.lost && !over) {
      act = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '💔 خسرت التحدي: فاتك يوم بدون دراسة',
            style: TextStyle(color: AppColors.red, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          OutlinedButton(
            onPressed: () => _restart(context, s, c),
            child: const Text('ابدأ من جديد'),
          ),
        ],
      );
    } else if (p.joined && p.done && !over) {
      act = FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: th[1]),
        onPressed: () => _open(context, claim: true),
        icon: const AkIcon(Icons.card_giftcard),
        label: const Text('استلم جائزتك'),
      );
    } else if (p.joined) {
      act = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: p.pct / 100,
              minHeight: 8,
              color: th[0],
              backgroundColor: AppColors.chip,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'تقدمك: ${chalValText(c, p)}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      );
    } else if (!over) {
      act = FilledButton(
        style: FilledButton.styleFrom(backgroundColor: th[1]),
        onPressed: out || soon ? null : () => _join(context, s, c),
        child: Text(
          out
              ? 'خلصت الجوائز'
              : soon
              ? 'قريباً'
              : 'انضم للتحدي',
        ),
      );
    }
    final pic = chalImage(c['img']);
    return Opacity(
      opacity: over ? .6 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: p.done && p.joined ? th[0] : AppColors.border,
            width: p.done && p.joined ? 2 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x120E3522),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 170,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: th,
                        ),
                      ),
                      child:
                          pic ??
                          const AkIcon(
                            Icons.card_giftcard,
                            color: Colors.white,
                            size: 64,
                          ),
                    ),
                    if (tag.isNotEmpty)
                      PositionedDirectional(
                        top: 10,
                        start: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: over ? Colors.grey : Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!over && !soon)
                                const Padding(
                                  padding: EdgeInsetsDirectional.only(end: 4),
                                  child: Icon(
                                    Icons.schedule,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              Text(
                                tag,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF4DD),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AkIcon(
                                Icons.card_giftcard,
                                size: 13,
                                color: AppColors.copper,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'الجائزة',
                                style: TextStyle(
                                  color: AppColors.copper,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${c['p']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Color(0xFF0E3522),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.track_changes, size: 16, color: th[0]),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            chalGoal(c),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    if (act != null) ...[const SizedBox(height: 10), act],
                    if (_n(c['q']) > 0 && !over && cl == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          rest > 0
                              ? '${rest == 1 ? 'باقي جائزة وحدة بس' : 'باقي $rest جوائز'}، الأسرع ياخذها'
                              : 'خلصت الجوائز',
                          style: TextStyle(
                            fontSize: 12,
                            color: th[1],
                            fontWeight: FontWeight.w700,
                          ),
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

  void _open(BuildContext context, {bool claim = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChalDetail(s: s, id: '${c['id']}', claim: claim),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  final Map cl;
  const _StatusLine(this.cl);
  @override
  Widget build(BuildContext context) {
    final st = chalStatus[cl['st']] ?? chalStatus['new']!;
    final c = st.$3 == 'ok'
        ? const Color(0xFF16A34A)
        : st.$3 == 'no'
        ? AppColors.red
        : const Color(0xFFD97706);
    return Row(
      children: [
        Icon(st.$2, color: c, size: 18),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            st.$1,
            style: TextStyle(color: c, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

// ===== one challenge =====

class ChalDetail extends StatefulWidget {
  final ChalStore s;
  final String id;
  final bool claim;
  const ChalDetail({
    super.key,
    required this.s,
    required this.id,
    this.claim = false,
  });
  @override
  State<ChalDetail> createState() => _ChalDetailState();
}

class _ChalDetailState extends State<ChalDetail> {
  late bool form = widget.claim;
  bool sent = false, busy = false;
  String gov = '';
  final dist = TextEditingController(),
      near = TextEditingController(),
      phone = TextEditingController();

  ChalStore get s => widget.s;

  @override
  void initState() {
    super.initState();
    _addr();
  }

  @override
  void dispose() {
    dist.dispose();
    near.dispose();
    phone.dispose();
    super.dispose();
  }

  // the last address the student typed (shared with the shop, as on the website)
  Future<void> _addr() async {
    final p = await SharedPreferences.getInstance();
    Map d = {};
    try {
      final v = jsonDecode(p.getString('iniAddr') ?? '{}');
      if (v is Map) d = v;
    } catch (_) {}
    setState(() {
      final g = '${d['gov'] ?? s.gov}';
      gov = iraqGovernorates.contains(g) ? g : '';
      dist.text = '${d['dist'] ?? ''}';
      near.text = '${d['near'] ?? ''}';
      phone.text = '${d['phone'] ?? s.phone}';
    });
  }

  Future<void> _send(Map c) async {
    final ph = chalPhone(phone.text);
    if (gov.isEmpty) return _toast(context, 'اختار محافظتك');
    if (dist.text.trim().length < 2) return _toast(context, 'اكتب القضاء');
    if (near.text.trim().length < 3) {
      return _toast(context, 'اكتب أقرب نقطة دالة');
    }
    if (ph.isEmpty) {
      return _toast(context, 'رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'iniAddr',
      jsonEncode({
        'gov': gov,
        'dist': dist.text.trim(),
        'near': near.text.trim(),
        'phone': ph,
      }),
    );
    setState(() => busy = true);
    final ok = await s.claim(
      c,
      gov: gov,
      dist: dist.text.trim(),
      near: near.text.trim(),
      phone: ph,
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok) {
        sent = true;
        form = false;
      }
    });
    if (ok) {
      HapticFeedback.heavyImpact();
    } else {
      _toast(context, 'ما وصل الطلب، تأكد من النت وحاول مرة ثانية');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) {
      final c = s.list.where((x) => '${x['id']}' == widget.id).firstOrNull;
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.green,
          title: Text(
            form ? 'وين نوصلك الجائزة؟' : 'التحدي',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: c == null
            ? const EmptyState(icon: Icons.flag, text: 'هذا التحدي انشال')
            : sent
            ? _yay(c)
            : form
            ? _form(c)
            : _detail(c),
      );
    },
  );

  Widget _yay(Map c) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AkIcon(Icons.emoji_events, size: 80, color: Color(0xFFF59E0B)),
          const SizedBox(height: 10),
          const Text(
            'مبروك يا بطل! 🎉',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            'وصل طلب جائزتك ${c['p']}. راح نراجع دراستك ونتواصل وياك على رقمك.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => setState(() => sent = false),
            child: const Text('تمام'),
          ),
        ],
      ),
    ),
  );

  Widget _form(Map c) {
    final th = chalTheme(c);
    InputDecoration dec(String label, IconData ic, String hint) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: AkIcon(ic),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: th),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const AkIcon(Icons.emoji_events, color: Colors.white, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c['p']}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'جائزة «${c['t']}»',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: gov.isEmpty ? null : gov,
          decoration: dec('المحافظة', Icons.map_outlined, 'اختار محافظتك'),
          items: [
            for (final g in iraqGovernorates)
              DropdownMenuItem(value: g, child: Text(g)),
          ],
          onChanged: (v) => setState(() => gov = v ?? ''),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: dist,
          maxLength: 60,
          decoration: dec(
            'القضاء',
            Icons.location_city,
            'مثلاً: الكرخ، الزبير',
          ),
        ),
        TextField(
          controller: near,
          maxLength: 150,
          decoration: dec(
            'أقرب نقطة دالة',
            Icons.place_outlined,
            'مثلاً: قرب جامع الرحمن',
          ),
        ),
        TextField(
          controller: phone,
          maxLength: 20,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: dec('رقم الهاتف', Icons.phone, '07XX XXX XXXX'),
        ),
        const Row(
          children: [
            Icon(Icons.shield_outlined, size: 16, color: AppColors.muted),
            SizedBox(width: 4),
            Expanded(
              child: Text(
                'معلوماتك تشوفها الإدارة بس حتى توصلك الجائزة.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: th[1],
            minimumSize: const Size.fromHeight(50),
          ),
          onPressed: busy ? null : () => _send(c),
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const AkIcon(Icons.send),
          label: Text(busy ? 'جاي يرسل...' : 'أرسل الطلب'),
        ),
      ],
    );
  }

  Widget _detail(Map c) {
    final id = '${c['id']}', th = chalTheme(c), p = s.prog(c);
    final cnt = s.count(id), cl = s.claims[id];
    final over = s.over(c), soon = s.soon(c), out = s.out(c);
    final now = Points.instance.now();
    final signed = Auth.instance.signedIn;
    Widget main;
    if (!signed) {
      main = FilledButton.icon(
        onPressed: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const LoginPage()))
                .then((_) => s.load()),
        icon: const Icon(Icons.login),
        label: const Text('سجّل دخولك حتى تنضم'),
      );
    } else if (cl != null) {
      main = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: cardDecoration(radius: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatusLine(cl),
                if (cl['msg'] != null) ...[
                  const SizedBox(height: 4),
                  Text('${cl['msg']}'),
                ],
                const SizedBox(height: 4),
                Text(
                  '${cl['gov'] ?? ''} · ${cl['dist'] ?? ''} · ${cl['phone'] ?? ''}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (cl['st'] == 'new')
            TextButton(
              onPressed: () async {
                if (!await _ask(
                  context,
                  'تلغي طلب الجائزة؟',
                  ok: 'الغيه',
                  cancel: 'خليه',
                )) {
                  return;
                }
                if (!await s.unclaim(id) && mounted) {
                  _toast(context, 'ما صار، حاول مرة ثانية');
                }
              },
              child: const Text('ألغي الطلب'),
            ),
        ],
      );
    } else if (p.joined && p.lost && !over) {
      final d = DateTime.tryParse(p.lostDay);
      main = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFDECEC),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'خسرت التحدي: يوم ${d == null ? p.lostDay : '${arabicDays[d.weekday]} ${d.day} ${iraqiMonths[d.month - 1]}'} ما درست ${chalMinW(p.m)}. بالتحدي هذا لازم تدرس كل يوم بدون ما يفوتك يوم.',
              style: const TextStyle(color: AppColors.red),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _restart(context, s, c),
            icon: const AkIcon(Icons.restart_alt),
            label: const Text('ابدأ من جديد من اليوم'),
          ),
        ],
      );
    } else if (p.joined && p.done) {
      main = FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: th[1]),
        onPressed: () {
          if (s.out(c)) {
            _toast(context, 'خلصت الجوائز، الأسرع فاز 😔');
            return;
          }
          setState(() => form = true);
        },
        icon: const AkIcon(Icons.card_giftcard),
        label: const Text('استلم جائزتك'),
      );
    } else if (p.joined && !over) {
      main = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: th[1]),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const TimerPage())),
            icon: const AkIcon(Icons.play_arrow),
            label: const Text('ابدأ الدراسة هسه'),
          ),
          TextButton(
            onPressed: () async {
              if (!await _ask(
                context,
                'تنسحب من التحدي؟',
                text: 'تقدمك يبقى محسوب من دراستك، بس تطلع من المشاركين.',
                ok: 'انسحب',
                cancel: 'لا، أكمل',
              )) {
                return;
              }
              if (await s.leave(id)) {
                if (mounted) {
                  _toast(context, 'انسحبت من التحدي');
                  Navigator.of(context).pop();
                }
              } else if (mounted) {
                _toast(context, 'ما صار، حاول مرة ثانية');
              }
            },
            child: const Text('انسحب من التحدي'),
          ),
        ],
      );
    } else if (!p.joined && !over) {
      main = FilledButton(
        style: FilledButton.styleFrom(backgroundColor: th[1]),
        onPressed: out || soon ? null : () => _join(context, s, c),
        child: Text(
          out
              ? 'خلصت الجوائز'
              : soon
              ? 'يبدي قريباً'
              : 'انضم للتحدي',
        ),
      );
    } else {
      main = Container(
        padding: const EdgeInsets.all(12),
        decoration: cardDecoration(radius: 14),
        child: Text(
          'التحدي خلص · ${cnt.won} فازوا من ${cnt.joined} مشارك',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
    }
    final pic = chalImage(c['img'], fit: BoxFit.contain);
    final rest = math.max(0, _n(c['q']).toInt() - cnt.won);
    final e = _n(c['e']).toInt();
    final ed = DateTime.fromMillisecondsSinceEpoch(e);
    final info = <(IconData, String)>[
      if (e > 0)
        (
          Icons.schedule,
          over
              ? 'خلص التحدي'
              : 'ينتهي ${arabicDays[ed.weekday]} ${ed.day} ${iraqiMonths[ed.month - 1]} (${chalLeft(e, now)})',
        ),
      if (_n(c['q']) > 0)
        (
          Icons.card_giftcard,
          rest > 0
              ? 'باقي $rest من ${_n(c['q']).toInt()} جوائز، الأسرع ياخذها'
              : 'خلصت الجوائز',
        ),
      if (cnt.joined > 0)
        (
          Icons.groups_outlined,
          '${cnt.joined} طالب مشارك${cnt.won > 0 ? '، ${cnt.won} وصلوا للهدف' : ''}',
        ),
      if (c['k'] == 'streak')
        (
          Icons.warning_amber,
          'إذا فاتك يوم ما درست بيه ${chalMinW(_n(c['m']) == 0 ? 30 : _n(c['m']).toInt())}، تخسر التحدي.',
        ),
      (
        Icons.timer_outlined,
        'كل المؤقتات تنحسب وتنجمع: المؤقت، الشجرة، وباقي مؤقتات الموقع. حتى لو وكفت المؤقت بالنص، الدقايق اللي درستها تنحسب.',
      ),
      (Icons.verified_user_outlined, 'نراجع سجل دراستك قبل ما نرسل الجائزة.'),
    ];
    final todayPct = (p.todayMin / p.m * 100).round().clamp(0, 100);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: th,
            ),
          ),
          child:
              pic ??
              const AkIcon(Icons.card_giftcard, color: Colors.white, size: 80),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الجائزة',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              Text(
                '${c['p']}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.track_changes, size: 18, color: th[0]),
                  const SizedBox(width: 4),
                  Expanded(child: Text(chalGoal(c))),
                ],
              ),
              if (p.joined && !p.lost) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: p.pct / 100,
                            strokeWidth: 10,
                            color: p.done ? const Color(0xFF16A34A) : th[0],
                            backgroundColor: AppColors.chip,
                            strokeCap: StrokeCap.round,
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${p.pct}%',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 24,
                                  ),
                                ),
                                Text(
                                  p.done ? 'كملت!' : 'تقدمك',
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
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            chalValText(c, p),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (c['k'] != 'hours' && !p.done) ...[
                            const SizedBox(height: 6),
                            Text(
                              'اليوم: ${p.todayMin} من ${p.m} دقيقة',
                              style: const TextStyle(fontSize: 12),
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: todayPct / 100,
                                minHeight: 6,
                                color: th[0],
                                backgroundColor: AppColors.chip,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              p.todayMin >= p.m
                                  ? '✅ يوم اليوم انحسب، كمّل باچر'
                                  : 'باقي ${p.m - p.todayMin} دقيقة حتى ينحسب اليوم',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                          if (c['k'] == 'hours' && !p.done)
                            Text(
                              'باقي ${((p.goal - p.val) / 60).ceil()} ساعة تقريباً',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (p.dots.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < p.dots.length && i < 60; i++)
                        Tooltip(
                          message: p.dots[i] == 'now'
                              ? 'اليوم'
                              : 'يوم ${i + 1}',
                          child: CircleAvatar(
                            radius: 14,
                            backgroundColor: p.dots[i] == 'on'
                                ? th[0]
                                : p.dots[i] == 'now'
                                ? th[0].withValues(alpha: .25)
                                : AppColors.chip,
                            child: Text(
                              p.dots[i] == 'on' ? '✓' : '${i + 1}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: p.dots[i] == 'on'
                                    ? Colors.white
                                    : AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      if (p.dots.length > 60)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '+${p.dots.length - 60} يوم',
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: 16),
              main,
              const SizedBox(height: 16),
              for (final x in info)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(x.$1, size: 18, color: AppColors.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(x.$2, style: const TextStyle(fontSize: 13)),
                      ),
                    ],
                  ),
                ),
              if (c['d'] != null && '${c['d']}'.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: cardDecoration(radius: 14),
                  child: Text('${c['d']}'),
                ),
              if (c['t'] != null && c['t'] != c['p'])
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    '${c['t']}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Trophy extends CustomPainter {
  const _Trophy();

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    const gold = Color(0xFFE9C987), deep = Color(0xFFC9A257);
    c.drawCircle(
      Offset(w / 2, h * .42),
      w * .5,
      Paint()
        ..shader =
            RadialGradient(
              colors: [gold.withValues(alpha: .35), gold.withValues(alpha: 0)],
            ).createShader(
              Rect.fromCircle(center: Offset(w / 2, h * .42), radius: w * .5),
            ),
    );
    final handle = Paint()
      ..color = deep
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    c.drawArc(
      Rect.fromCenter(center: Offset(w * .3, h * .36), width: 30, height: 34),
      1.4,
      3.4,
      false,
      handle,
    );
    c.drawArc(
      Rect.fromCenter(center: Offset(w * .7, h * .36), width: 30, height: 34),
      -1.65,
      3.4,
      false,
      handle,
    );
    final cup = Path()
      ..moveTo(w * .28, h * .18)
      ..lineTo(w * .72, h * .18)
      ..quadraticBezierTo(w * .72, h * .6, w / 2, h * .62)
      ..quadraticBezierTo(w * .28, h * .6, w * .28, h * .18)
      ..close();
    c.drawPath(cup, Paint()..color = gold);
    c.drawRect(
      Rect.fromLTWH(w * .46, h * .6, w * .08, h * .14),
      Paint()..color = deep,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .32, h * .74, w * .36, h * .1),
        const Radius.circular(4),
      ),
      Paint()..color = gold,
    );
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 10.0 : 4.5, a = -math.pi / 2 + i * math.pi / 5;
      final o = Offset(w / 2 + r * math.cos(a), h * .36 + r * math.sin(a));
      i == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
    }
    c.drawPath(star..close(), Paint()..color = const Color(0xFF0E3522));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
