import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/duel_bank.dart';
import '../data/mistakes.dart';
import '../data/points.dart';
import '../data/honor_store.dart';
import '../data/qbank.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show MyProfile;
import '../widgets/mascot.dart';

/// تحدي مباشر (js/duel.js): a live head-to-head quiz. Two students see the
/// same 7 questions at the same moment (12 seconds each, the faster the
/// right answer the more points), a tug-of-war bar shows who leads, and the
/// winner gets a few points. Opponents: a friend (invite or room code), a
/// student searching at the same time (quick match), or the computer.
///
/// The host puts the questions in duelRooms/{rid}; both write only their own
/// answers (p/{uid}/ans/{k} = {i, t}) and every phone works out the scores
/// from the same data and the server clock. duelQueue/{subj}/{uid},
/// duelMatch/{uid}, duelInv/{uid}/{rid}. Stats on the phone: isp:dl:v1.

const dlQn = 7, dlQms = 12000, dlRev = 3200, dlIntro = 4500;
const dlOptColors = [
  Color(0xFFEF4444),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFF22C55E),
];
const dlOptIcons = [
  Icons.change_history,
  Icons.diamond,
  Icons.circle,
  Icons.square,
];
const dlBots = [
  'سجاد (حاسوب)',
  'زهراء (حاسوب)',
  'حسن (حاسوب)',
  'مريم (حاسوب)',
  'كرار (حاسوب)',
  'نور (حاسوب)',
];
const dlSubjIcons = {
  'mix': Icons.shuffle,
  'phys': Icons.science_outlined,
  'chem': Icons.biotech_outlined,
  'math': Icons.functions,
  'bio': Icons.eco_outlined,
  'arab': Icons.menu_book_outlined,
  'eng': Icons.translate,
  'isl': Icons.nights_stay_outlined,
  'gen': Icons.public,
};

final _rnd = math.Random();

String dlSubjName(String id) => id == 'mix'
    ? 'منوّع'
    : duelSubjects.where((s) => s.$1 == id).firstOrNull?.$2 ?? 'منوّع';

class DlQ {
  final String q, s;
  final List<String> o;
  final int c;
  const DlQ(this.q, this.o, this.c, this.s);
  Map toJson() => {'q': q, 'o': o, 'c': c, 's': s};
  static DlQ? from(Object? v) {
    if (v is! Map || v['o'] is! List) return null;
    final o = [for (final x in v['o'] as List) '$x'];
    if (o.length != 4) return null;
    return DlQ(
      '${v['q'] ?? ''}',
      o,
      (v['c'] as num?)?.toInt() ?? 0,
      '${v['s'] ?? ''}',
    );
  }
}

typedef DlAns = ({int i, int t});

/// 7 shuffled questions with shuffled answers (website: buildQs).
List<DlQ> dlBuildQs(String subj, [math.Random? r]) {
  final g = r ?? _rnd;
  // the panel's additions, changes and hidden ones are in [QBank]
  List<(String, List<String>)> of(bool Function(String) want) => [
    for (final s in duelSubjects)
      if (want(s.$1))
        for (final q in QBank.instance.of(s.$1)) (s.$2, q),
  ]..shuffle(g);
  final pool = of((id) => subj == 'mix' || id == subj);
  // a match is always 7: too many hidden in one subject, the rest are mixed
  if (pool.length < dlQn) pool.addAll(of((id) => id != subj));
  return [
    for (final x in pool.take(dlQn))
      () {
        final opts = [for (var i = 1; i < x.$2.length; i++) (x.$2[i], i == 1)]
          ..shuffle(g);
        return DlQ(
          x.$2[0],
          [for (final o in opts) o.$1],
          opts.indexWhere((o) => o.$2),
          x.$1,
        );
      }(),
  ];
}

/// 100 for a right answer plus up to 100 for speed.
int dlPts(DlAns? a, int c) => a != null && a.i == c
    ? 100 + math.max(0, ((dlQms - a.t) / dlQms * 100).round())
    : 0;

/// The match's timeline from the shared start and both players' answers.
class DlClock {
  final int startAt;
  final List<DlQ> qs;
  final DlAns? Function(String uid, int k) ans;
  final String me, opp;
  DlClock(this.startAt, this.qs, this.ans, this.me, this.opp);

  /// Both answered: the reveal starts at the slower answer.
  int bothAns(int k) {
    final x = ans(me, k), y = ans(opp, k);
    return x != null && y != null ? math.min(dlQms, math.max(x.t, y.t)) : 0;
  }

  int qEnd(int k) => bothAns(k) > 0 ? bothAns(k) : dlQms;
  int durOf(int k) => bothAns(k) > 0 ? bothAns(k) + 2200 : dlQms + dlRev;

  ({String ph, int k, int o, int left}) phaseAt(int t) {
    if (t < startAt) return (ph: 'intro', k: -1, o: 0, left: startAt - t);
    var acc = startAt;
    for (var k = 0; k < dlQn; k++) {
      final d = durOf(k);
      if (t < acc + d) {
        final o = t - acc;
        return o < qEnd(k)
            ? (ph: 'q', k: k, o: o, left: dlQms - o)
            : (ph: 'rev', k: k, o: o, left: acc + d - t);
      }
      acc += d;
    }
    return (ph: 'end', k: dlQn - 1, o: 0, left: 0);
  }

  int doneCount(int t) {
    if (t < startAt) return 0;
    var acc = startAt, n = 0;
    for (var k = 0; k < dlQn; k++) {
      acc += durOf(k);
      if (t >= acc) {
        n++;
      } else {
        break;
      }
    }
    return n;
  }

  int score(String uid, int upto) {
    var s = 0;
    for (var j = 0; j <= upto && j < qs.length; j++) {
      s += dlPts(ans(uid, j), qs[j].c);
    }
    return s;
  }
}

/// The reward (website: finish): a bot win 3 (15 a day), a friend or a
/// stranger: win 10, draw 5, loss 2 (60 a day), once per room.
int dlReward(String mode, String res, int dayPts) {
  final base = mode == 'bot'
      ? (res == 'win' ? 3 : 0)
      : res == 'win'
      ? 10
      : res == 'draw'
      ? 5
      : 2;
  final cap = mode == 'bot' ? 15 : 60;
  return base > 0 && dayPts < cap ? math.min(base, cap - dayPts) : 0;
}

String _today() {
  final d = DateTime.now();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${p(d.month)}-${p(d.day)}';
}

String dlNewRid([math.Random? r]) {
  const a = 'abcdefghjkmnpqrstuvwxyz23456789';
  final g = r ?? _rnd;
  return List.generate(6, (_) => a[g.nextInt(a.length)]).join();
}

Map<int, DlAns> _ansOf(Object? v) {
  final out = <int, DlAns>{};
  void put(Object? k, Object? x) {
    final i = int.tryParse('$k');
    if (i == null || x is! Map || x['i'] is! num || x['t'] is! num) return;
    out[i] = (i: (x['i'] as num).toInt(), t: (x['t'] as num).toInt());
  }

  if (v is List) {
    for (var i = 0; i < v.length; i++) {
      put(i, v[i]);
    }
  } else if (v is Map) {
    v.forEach(put);
  }
  return out;
}

class _Match {
  final String mode; // room | bot
  final bool host;
  final String rid, subj, myName;
  List<DlQ> qs;
  ({String uid, String name})? opp;
  final mine = <int, DlAns>{};
  final bot = <int, DlAns>{};
  List<DlAns> botPlan = const [];
  int startAt = 0;
  bool started = false, finished = false, starting = false;
  Map room = const {};
  final shown = <int>{};
  _Match(this.mode, this.host, this.rid, this.subj, this.myName, this.qs);
}

class DuelPage extends StatefulWidget {
  /// A room to join right away (an invite or a link).
  final String? rid;
  const DuelPage({super.key, this.rid});
  @override
  State<DuelPage> createState() => _DuelPageState();
}

class _DuelPageState extends State<DuelPage> with McHold<DuelPage> {
  @override
  String get mcHold => 'busy';

  // stats on the phone
  Map st = {};
  String sel = 'mix', screen = 'lobby', notice = '', searchLabel = '';
  bool searchBot = false;
  List<Map> invites = [];
  _Match? m;
  String? queue; // the subject while searching
  final _timers = <Timer>[];
  Timer? _frame, _poll;
  Map? result;
  String myName = 'طالب';
  String lastKey = '';

  String get me => Auth.instance.uid ?? '';
  int get now => Points.instance.now();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _end(false);
    super.dispose();
  }

  Future<void> _init() async {
    unawaited(QBank.instance.refresh());
    final p = await SharedPreferences.getInstance();
    try {
      final o = jsonDecode(p.getString('isp:dl:v1') ?? 'null');
      if (o is Map && o['v'] == 1) st = Map.of(o);
    } catch (_) {}
    if (st.isEmpty) {
      st = {
        'v': 1,
        'w': 0,
        'l': 0,
        'd': 0,
        'streak': 0,
        'best': 0,
        'mute': false,
      };
    }
    if (st['day'] is! Map || st['day']['d'] != _today()) {
      st['day'] = {'d': _today(), 'pts': 0};
    }
    if (st['paid'] is! List) st['paid'] = [];
    if (Auth.instance.signedIn) {
      Points.instance.syncClock();
      try {
        final u = await MyProfile.get();
        final n = '${u['fullName'] ?? ''}'.trim();
        myName = (n.isEmpty ? 'طالب' : n).characters.take(40).toString();
      } catch (_) {}
      _loadInvites();
    }
    if (mounted) setState(() {});
    if (widget.rid != null) _joinRoom(widget.rid!);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('isp:dl:v1', jsonEncode(st));
  }

  int _i(String k) => (st[k] as num?)?.toInt() ?? 0;

  Future<void> _loadInvites() async {
    try {
      final v = await Auth.instance.getAs('duelInv/$me');
      final t = DateTime.now().millisecondsSinceEpoch;
      invites = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map &&
                t - ((e.value as Map)['at'] as num? ?? 0) < 10 * 60000)
              {...e.value as Map, 'rid': '${e.key}'},
      ];
      if (mounted) setState(() {});
    } catch (_) {}
  }

  bool _needLogin() {
    if (Auth.instance.signedIn) return false;
    _toast('سجّل دخولك حتى تتحدى');
    return true;
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  // ---------- clean up ----------

  void _stopSearch() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    final q = queue;
    if (q != null && me.isNotEmpty) {
      Auth.instance.putAs('duelQueue/$q/$me', null);
      Auth.instance.putAs('duelMatch/$me', null);
    }
    queue = null;
  }

  void _end(bool keepRoom) {
    _frame?.cancel();
    _frame = null;
    _poll?.cancel();
    _poll = null;
    _stopSearch();
    final x = m;
    if (x != null && !keepRoom && x.mode == 'room' && me.isNotEmpty) {
      if (x.started && !x.finished) {
        Auth.instance.putAs(
          'duelRooms/${x.rid}/p/$me/left',
          DateTime.now().millisecondsSinceEpoch,
        );
      } else if (x.host && !x.started) {
        Auth.instance.putAs('duelRooms/${x.rid}', null);
      }
    }
    m = null;
  }

  void _lobby([String note = '']) {
    _end(false);
    setState(() {
      screen = 'lobby';
      notice = note;
    });
    _loadInvites();
  }

  // ---------- opponents ----------

  Future<String?> _makeRoom(String subj, {String? invite}) async {
    final rid = dlNewRid(), qs = dlBuildQs(subj);
    final x = _Match('room', true, rid, subj, myName, qs);
    m = x;
    final ok = await Auth.instance.putAs('duelRooms/$rid', {
      'host': me,
      'hn': myName,
      'subj': subj,
      'n': dlQn,
      'at': DateTime.now().millisecondsSinceEpoch,
      'qs': [for (final q in qs) q.toJson()],
    });
    if (!ok) {
      m = null;
      return null;
    }
    if (invite != null) await _sendInvite(invite, rid, subj);
    _listen();
    return rid;
  }

  Future<bool> _sendInvite(String uid, String rid, String subj) =>
      Auth.instance.putAs('duelInv/$uid/$rid', {
        'from': me,
        'fn': myName,
        'subj': subj,
        'at': DateTime.now().millisecondsSinceEpoch,
      });

  Future<void> _joinRoom(String raw) async {
    if (_needLogin()) return;
    final rid = raw.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9]{6}$').hasMatch(rid)) {
      return _toast('الرمز غير صحيح');
    }
    setState(() {
      screen = 'search';
      searchLabel = 'نجهّز التحدي...';
      searchBot = false;
    });
    Map? room;
    try {
      final v = await Auth.instance.getAs('duelRooms/$rid');
      if (v is Map) room = v;
    } catch (_) {}
    if (!mounted) return;
    if (room == null ||
        room['startAt'] != null ||
        (room['guest'] != null && room['guest'] != me) ||
        room['host'] == me ||
        DateTime.now().millisecondsSinceEpoch - ((room['at'] as num?) ?? 0) >
            15 * 60000) {
      return _lobby('التحدي غير موجود أو بدأ أو امتلأ');
    }
    final x = _Match('room', false, rid, '${room['subj']}', myName, const [])
      ..opp = (uid: '${room['host']}', name: '${room['hn'] ?? 'خصم'}');
    m = x;
    final ok = await Auth.instance.patchAs('duelRooms/$rid', {
      'guest': me,
      'gn': myName,
    });
    if (!ok) return _lobby('ما كدرنا ندخل التحدي');
    Auth.instance.putAs('duelInv/$me/$rid', null);
    _listen();
    _timers.add(
      Timer(const Duration(seconds: 25), () {
        if (m == x && !x.started) _lobby('المضيف ما بدأ التحدي');
      }),
    );
  }

  void _listen() {
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(milliseconds: 600),
      (_) => _pollRoom(),
    );
    _pollRoom();
  }

  bool _polling = false;
  Future<void> _pollRoom() async {
    final x = m;
    if (x == null || x.mode != 'room' || _polling) return;
    _polling = true;
    try {
      final v = await Auth.instance.getAs('duelRooms/${x.rid}');
      if (m != x || !mounted) return;
      if (v is! Map) {
        if (x.started && !x.finished) {
          _finish('left');
        } else if (!x.finished) {
          _lobby('انتهى التحدي');
        }
        return;
      }
      x.room = v;
      if (x.qs.isEmpty) {
        final raw = v['qs'];
        x.qs = [
          for (final q
              in raw is List
                  ? raw
                  : raw is Map
                  ? (raw.keys.toList()..sort(
                          (a, b) => int.parse('$a').compareTo(int.parse('$b')),
                        ))
                        .map((k) => raw[k])
                  : const [])
            ?DlQ.from(q),
        ];
      }
      if (x.host && v['guest'] != null && x.opp == null) {
        x.opp = (uid: '${v['guest']}', name: '${v['gn'] ?? 'خصم'}');
      }
      if (x.host && x.opp != null && v['startAt'] == null && !x.starting) {
        x.starting = true;
        Auth.instance.putAs('duelRooms/${x.rid}/startAt', now + dlIntro).then((
          ok,
        ) {
          if (!ok) x.starting = false;
        });
      }
      if (v['startAt'] is num && !x.started && x.opp != null) {
        x.startAt = (v['startAt'] as num).toInt();
        for (final t in _timers) {
          t.cancel();
        }
        _timers.clear();
        queue = null;
        _startMatch();
      }
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  void _startBot() {
    _end(false);
    final qs = dlBuildQs(sel);
    final skill = .5 + _rnd.nextDouble() * .3;
    final x = _Match('bot', true, 'bot', sel, myName, qs)
      ..opp = (uid: 'bot', name: dlBots[_rnd.nextInt(dlBots.length)])
      ..startAt = now + 3500;
    x.botPlan = [
      for (final q in qs)
        () {
          final right = _rnd.nextDouble() < skill;
          final wrongs = [0, 1, 2, 3].where((i) => i != q.c).toList();
          return (
            i: right ? q.c : wrongs[_rnd.nextInt(wrongs.length)],
            t: (2200 + _rnd.nextDouble() * 6800).round(),
          );
        }(),
    ];
    m = x;
    _startMatch();
  }

  /// Quick match: both write themselves in the queue; the one with the
  /// smaller id claims the other.
  Future<void> _quick() async {
    if (_needLogin()) return;
    _end(false);
    final subj = sel, path = 'duelQueue/$subj/$me';
    queue = subj;
    setState(() {
      screen = 'search';
      searchLabel = 'نبحث عن منافس...';
      searchBot = false;
    });
    Future<void> stamp() => Auth.instance.putAs(path, {'n': myName, 'at': now});
    await stamp();
    _timers.add(Timer.periodic(const Duration(seconds: 25), (_) => stamp()));
    var claiming = false;
    _timers.add(
      Timer.periodic(const Duration(milliseconds: 1500), (_) async {
        if (queue != subj) return;
        try {
          final rid = await Auth.instance.getAs('duelMatch/$me');
          if (queue == subj &&
              rid is String &&
              RegExp(r'^[a-z0-9]{6}$').hasMatch(rid)) {
            _stopSearch();
            _joinRoom(rid);
            return;
          }
          if (claiming) return;
          final v = await Auth.instance.getAs('duelQueue/$subj');
          if (queue != subj || v is! Map) return;
          final cands = [
            for (final e in v.entries)
              if ('${e.key}'.compareTo(me) > 0 &&
                  e.value is Map &&
                  now - (((e.value as Map)['at'] as num?) ?? 0) < 60000)
                '${e.key}',
          ];
          if (cands.isEmpty) return;
          claiming = true;
          final other = cands.first;
          final r = await Auth.instance.transact(
            'duelQueue/$subj/$other',
            (cur) => cur == null ? null : Auth.txDelete,
          );
          if (r == Auth.txDelete && queue == subj) {
            _stopSearch();
            if (mounted) setState(() => searchLabel = 'لكينا منافس!');
            final rid = await _makeRoom(subj);
            if (rid != null) {
              await Auth.instance.putAs('duelMatch/$other', rid);
            } else {
              _lobby('ما كدرنا ننشئ التحدي');
            }
          } else {
            claiming = false;
          }
        } catch (_) {
          claiming = false;
        }
      }),
    );
    _timers.add(
      Timer(const Duration(seconds: 18), () {
        if (mounted && queue == subj) setState(() => searchBot = true);
      }),
    );
  }

  Future<void> _friend({bool fromWait = false}) async {
    if (_needLogin()) return;
    if (m == null || !m!.host || m!.mode != 'room') {
      _end(false);
      final rid = await _makeRoom(sel);
      if (rid == null) {
        _toast('ما كدرنا ننشئ التحدي');
        return _lobby();
      }
      setState(() => screen = 'wait');
    }
    List<Map> fr = [];
    try {
      final v = await Auth.instance.getAs('friends/$me');
      fr = [
        if (v is Map)
          for (final e in v.entries)
            {if (e.value is Map) ...e.value as Map, 'uid': e.key},
      ];
    } catch (_) {}
    if (!mounted) return;
    final sent = <String>{};
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          children: [
            Text(
              fromWait ? 'ادعُ من أصدقائك' : 'تحدَّ صديقك',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            if (fr.isEmpty)
              const Text(
                'ماكو أصدقاء بعد. ضيف أصدقاء من صفحة الأصدقاء، أو دز رمز التحدي.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            for (final f in fr)
              ListTile(
                leading: _av('${f['name'] ?? ''}'),
                title: Text('${f['name'] ?? 'طالب'}'),
                trailing: FilledButton(
                  onPressed: sent.contains(f['uid']) || m == null
                      ? null
                      : () async {
                          final ok = await _sendInvite(
                            '${f['uid']}',
                            m!.rid,
                            m!.subj,
                          );
                          if (ok) {
                            set(() => sent.add('${f['uid']}'));
                          } else {
                            _toast('ما انرسلت الدعوة');
                          }
                        },
                  child: Text(
                    sent.contains(f['uid'])
                        ? 'انرسلت'
                        : fromWait
                        ? 'ادعُ'
                        : 'تحدَّ',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _share() async {
    final x = m;
    if (x == null) return;
    final text =
        'تحداك $myName بتحدي مباشر (${dlSubjName(x.subj)}) بتطبيق أكـادمي السادس. الرمز: ${x.rid.toUpperCase()}\n$appSiteUrl?dl=${x.rid}';
    try {
      final r = await SharePlus.instance.share(ShareParams(text: text));
      if (r.status != ShareResultStatus.unavailable) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    _toast('اننسخ الرابط');
  }

  void _code() {
    final c = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(s).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ادخل برمز التحدي',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              autofocus: true,
              maxLength: 6,
              textDirection: TextDirection.ltr,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'مثال: AB3K9Z',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) {
                Navigator.pop(s);
                _joinRoom(v);
              },
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(s);
                _joinRoom(c.text);
              },
              child: const Text('ادخل التحدي'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- the match ----------

  DlAns? _ans(String uid, int k) {
    final x = m!;
    if (uid == me && x.mine[k] != null) return x.mine[k];
    if (x.mode == 'bot') return uid == 'bot' ? x.bot[k] : x.mine[k];
    final p = x.room['p'];
    if (p is! Map || p[uid] is! Map) return null;
    return _ansOf((p[uid] as Map)['ans'])[k];
  }

  DlClock _clock() =>
      DlClock(m!.startAt, m!.qs, _ans, me.isEmpty ? 'me' : me, m!.opp!.uid);

  void _startMatch() {
    final x = m!;
    x.started = true;
    setState(() => screen = 'play');
    lastKey = '';
    _frame?.cancel();
    _frame = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    HapticFeedback.selectionClick();
  }

  void _tick() {
    final x = m;
    if (x == null || !mounted || x.qs.length < dlQn) return;
    final c = _clock(), t = now, p = c.phaseAt(t);
    if (x.mode == 'bot' && p.k >= 0 && p.ph != 'end') {
      for (var k = 0; k <= p.k; k++) {
        if (x.bot[k] == null && (k < p.k || p.o >= x.botPlan[k].t)) {
          x.bot[k] = x.botPlan[k];
        }
      }
    }
    if (x.mode == 'room' && !x.finished) {
      final pp = x.room['p'];
      if (pp is Map &&
          pp[x.opp!.uid] is Map &&
          (pp[x.opp!.uid] as Map)['left'] != null) {
        return _finish('left');
      }
    }
    if (p.ph == 'end') return _finish();
    if (p.ph == 'rev' && !x.shown.contains(p.k)) {
      x.shown.add(p.k);
      final mine = _ans(c.me, p.k), q = x.qs[p.k];
      final ok = mine != null && mine.i == q.c;
      ok ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
      if (mine != null && !ok) {
        Mistakes.instance.add({
          'src': 'quiz',
          's': q.s,
          'q': q.q,
          'ch': q.o,
          'a': q.c,
          'why': '',
          'pick': mine.i,
        });
      }
    }
    setState(() {});
  }

  void _pick(int i) {
    final x = m;
    if (x == null || !x.started) return;
    final c = _clock(), p = c.phaseAt(now);
    if (p.ph != 'q' || _ans(c.me, p.k) != null) return;
    final t = p.o.clamp(0, dlQms);
    x.mine[p.k] = (i: i, t: t);
    if (x.mode == 'room') {
      Auth.instance.putAs('duelRooms/${x.rid}/p/$me/ans/${p.k}', {
        'i': i,
        't': t,
      });
    }
    HapticFeedback.selectionClick();
    _tick();
  }

  void _finish([String? why]) {
    final x = m;
    if (x == null || x.finished) return;
    x.finished = true;
    _frame?.cancel();
    final c = _clock();
    var upto = dlQn - 1;
    if (why == 'left') upto = c.doneCount(now) - 1;
    final ms = upto >= 0 ? c.score(c.me, upto) : 0;
    final os = upto >= 0 ? c.score(c.opp, upto) : 0;
    var res = ms > os
        ? 'win'
        : ms < os
        ? 'lose'
        : 'draw';
    if (why == 'left') res = upto >= 2 ? 'win' : 'void';
    var right = 0, tsum = 0, n = 0;
    for (var j = 0; j <= upto; j++) {
      final a = _ans(c.me, j);
      if (a != null && a.i == x.qs[j].c) {
        right++;
        tsum += a.t;
        n++;
      }
    }
    var reward = 0;
    if (res != 'void') {
      if (res == 'win') {
        HonorStore.instance.wonDuel(me, x.mode == 'room' ? x.rid : null);
        st['w'] = _i('w') + 1;
        st['streak'] = _i('streak') + 1;
        st['best'] = math.max(_i('best'), _i('streak'));
      } else if (res == 'lose') {
        st['l'] = _i('l') + 1;
        st['streak'] = 0;
      } else {
        st['d'] = _i('d') + 1;
      }
      final day = st['day'] as Map, paid = st['paid'] as List;
      final key = x.mode == 'bot' ? null : x.rid;
      if (key == null || !paid.contains(key)) {
        reward = dlReward(x.mode, res, (day['pts'] as num?)?.toInt() ?? 0);
        if (reward > 0) {
          day['pts'] = ((day['pts'] as num?) ?? 0) + reward;
          if (key != null) {
            paid.add(key);
            if (paid.length > 40) paid.removeAt(0);
          }
        }
      }
      _save();
      if (reward > 0) Points.instance.add(reward);
    }
    if (x.mode == 'room' && x.host) {
      final rid = x.rid;
      Future.delayed(
        const Duration(seconds: 20),
        () => Auth.instance.putAs('duelRooms/$rid', null),
      );
    }
    result = {
      'res': res,
      'ms': ms,
      'os': os,
      'right': right,
      'upto': upto + 1,
      'avg': n > 0 ? (tsum / n / 100).round() / 10 : 0,
      'reward': reward,
      'opp': x.opp!.name,
      'why': why,
      'mode': x.mode,
    };
    _end(true);
    setState(() => screen = 'result');
    res == 'win' ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
  }

  Future<bool> _back() async {
    final x = m;
    if (x != null && x.started && !x.finished) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('تنسحب من التحدي؟'),
          content: const Text('خصمك يفوز إذا انسحبت.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('لا'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('انسحب'),
            ),
          ],
        ),
      );
      if (ok == true) _lobby();
      return false;
    }
    if (screen != 'lobby') {
      _lobby();
      return false;
    }
    return true;
  }

  // ---------- drawing ----------

  static int _hue(String s) {
    var h = 0;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) % 360;
    }
    return h;
  }

  Widget _av(String n, {double size = 40}) {
    final t = n.trim();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: HSLColor.fromAHSL(
        1,
        _hue(n).toDouble(),
        .6,
        .5,
      ).toColor(),
      child: Text(
        t.isEmpty ? '؟' : t.characters.first,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: size * .42,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (await _back() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0E3522),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: const TextStyle(
            fontFamily: 'Tajawal',
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
          title: Text(switch (screen) {
            'wait' => 'تحدي صديق',
            'result' => 'النتيجة',
            _ => 'تحدي مباشر',
          }),
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0E3522), Color(0xFF154A2F), Color(0xFF1C5B3A)],
            ),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: switch (screen) {
              'search' => _searching(),
              'wait' => _wait(),
              'play' => _play(),
              'result' => _result(),
              _ => _lobbyView(),
            },
          ),
        ),
      ),
    );
  }

  ButtonStyle get _main => FilledButton.styleFrom(
    backgroundColor: const Color(0xFFE9C987),
    foregroundColor: const Color(0xFF0E3522),
    padding: const EdgeInsets.symmetric(vertical: 14),
    textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  );
  ButtonStyle get _ghost => OutlinedButton.styleFrom(
    foregroundColor: Colors.white,
    side: const BorderSide(color: Colors.white38),
    padding: const EdgeInsets.symmetric(vertical: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  );

  Widget _lobbyView() {
    final tot = _i('w') + _i('l') + _i('d');
    final subjects = [
      ('mix', 'منوّع', const Color(0xFFB4622D)),
      for (final s in duelSubjects) (s.$1, s.$2, Color(s.$3)),
    ];
    Widget stat(String n, String l) => Expanded(
      child: Column(
        children: [
          Text(
            n,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          Text(l, style: const TextStyle(fontSize: 11, color: Colors.white70)),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
      children: [
        // the arena: you against whoever comes, your record as a scoreboard
        Container(
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: .1),
                Colors.white.withValues(alpha: .03),
              ],
            ),
            border: Border.all(color: const Color(0x55E9C987)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        _av(myName, size: 58),
                        const SizedBox(height: 6),
                        Text(
                          myName.trim().isEmpty ? 'إنت' : myName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 104,
                    height: 104,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: tot > 0 ? _i('w') / tot : 0,
                            strokeWidth: 7,
                            strokeCap: StrokeCap.round,
                            color: const Color(0xFFE9C987),
                            backgroundColor: Colors.white12,
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tot > 0
                                  ? '${(_i('w') / tot * 100).round()}%'
                                  : '—',
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFE9C987),
                              ),
                            ),
                            const Text(
                              'نسبة الفوز',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: .08),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: const Icon(
                            Icons.question_mark_rounded,
                            color: Colors.white54,
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'منافسك',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    stat('${_i('w')}', 'فوز'),
                    stat('${_i('l')}', 'خسارة'),
                    stat('${_i('streak')}', 'متتالي'),
                    stat('${_i('best')}', 'أفضل'),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (notice.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x33E9C987),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(notice, textAlign: TextAlign.center),
          ),
        for (final x in invites)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.sports_kabaddi, color: Color(0xFFE9C987)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${x['fn'] ?? 'صديقك'} يتحداك',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        dlSubjName('${x['subj']}'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF22C55E),
                  ),
                  onPressed: () => _joinRoom('${x['rid']}'),
                  child: const Text('اقبل'),
                ),
                IconButton(
                  tooltip: 'رفض',
                  color: Colors.white,
                  onPressed: () {
                    Auth.instance.putAs('duelInv/$me/${x['rid']}', null);
                    setState(() => invites.remove(x));
                  },
                  icon: const AkIcon(Icons.close),
                ),
              ],
            ),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text(
            'اختار المادة',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.3,
          children: [
            for (final s in subjects)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => sel = s.$1),
                child: Container(
                  decoration: BoxDecoration(
                    color: sel == s.$1
                        ? s.$3
                        : Colors.white.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: sel == s.$1
                          ? Colors.white
                          : s.$3.withValues(alpha: .5),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(dlSubjIcons[s.$1], color: Colors.white),
                      const SizedBox(height: 2),
                      Text(
                        s.$2,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: _main,
          onPressed: _quick,
          icon: const Icon(Icons.bolt),
          label: const Text('ابحث عن منافس'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: _ghost,
                onPressed: _friend,
                icon: const Icon(Icons.person_add_alt),
                label: const Text('تحدَّ صديق'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: _ghost,
                onPressed: () => _needLogin() ? null : _code(),
                icon: const Icon(Icons.tag),
                label: const Text('ادخل برمز'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.white70),
          onPressed: _startBot,
          icon: const Icon(Icons.smart_toy_outlined),
          label: const Text('تدرّب ضد الحاسوب'),
        ),
        const SizedBox(height: 8),
        const Text(
          '$dlQn أسئلة، ${dlQms ~/ 1000} ثانية لكل سؤال. الجواب الصحيح الأسرع يجيب نقاط أكثر، والأعلى نقاطاً يفوز.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.6),
        ),
        if (!Auth.instance.signedIn) ...[
          const SizedBox(height: 12),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFE9C987),
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoginPage()),
            ),
            child: const Text('سجّل دخولك حتى تتحدى أصدقائك'),
          ),
        ],
      ],
    );
  }

  Widget _radar(IconData i) => SizedBox(
    width: 150,
    height: 150,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(seconds: 2),
      onEnd: () => setState(() {}),
      builder: (_, v, _) => Stack(
        alignment: Alignment.center,
        children: [
          for (final d in [0.0, .33, .66])
            Opacity(
              opacity: (1 - ((v + d) % 1)).clamp(0, 1),
              child: Container(
                width: 50 + 100 * ((v + d) % 1),
                height: 50 + 100 * ((v + d) % 1),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE9C987), width: 2),
                ),
              ),
            ),
          CircleAvatar(
            radius: 28,
            backgroundColor: const Color(0xFFE9C987),
            child: AkIcon(i, color: const Color(0xFF0E3522), size: 30),
          ),
        ],
      ),
    ),
  );

  Widget _searching() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _radar(Icons.sports_kabaddi),
          const SizedBox(height: 16),
          Text(
            searchLabel,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            searchBot
                ? 'ما لكينا أحد هسه، تريد تتدرب ضد الحاسوب؟'
                : dlSubjName(sel),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
          if (searchBot) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              style: _main,
              onPressed: _startBot,
              icon: const Icon(Icons.smart_toy_outlined),
              label: const Text('العب ضد الحاسوب'),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton(
            style: _ghost,
            onPressed: _lobby,
            child: const Text('إلغاء'),
          ),
        ],
      ),
    ),
  );

  Widget _wait() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _radar(Icons.person),
          const SizedBox(height: 14),
          const Text(
            'بانتظار صديقك...',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          SelectableText(
            m?.rid.toUpperCase() ?? '',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 34,
              letterSpacing: 6,
              fontWeight: FontWeight.w900,
              color: Color(0xFFE9C987),
            ),
          ),
          const Text(
            'يدخل بهذا الرمز، أو من الرابط',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: _ghost,
                  onPressed: _share,
                  icon: const AkIcon(Icons.share),
                  label: const Text('دز الرابط'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: _ghost,
                  onPressed: () => _friend(fromWait: true),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('ادعُ من أصدقائك'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            onPressed: _lobby,
            child: const Text('إلغاء التحدي'),
          ),
        ],
      ),
    ),
  );

  Widget _play() {
    final x = m;
    if (x == null || x.qs.length < dlQn || x.opp == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final c = _clock(), p = c.phaseAt(now);
    if (p.ph == 'intro') {
      final n = (p.left / 1000).ceil();
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Column(
                  children: [
                    _av(x.myName, size: 76),
                    const SizedBox(height: 6),
                    const Text(
                      'أنت',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    'VS',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFE9C987),
                    ),
                  ),
                ),
                Column(
                  children: [
                    _av(x.opp!.name, size: 76),
                    const SizedBox(height: 6),
                    Text(
                      x.opp!.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 30),
            Text(
              p.left < 700 ? 'ابدأ!' : '${math.min(3, n)}',
              style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900),
            ),
            const Text(
              'جهّز نفسك، السؤال الأول يبدأ',
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }
    if (p.ph == 'end') return const SizedBox();
    final k = p.k, q = x.qs[k], rev = p.ph == 'rev';
    final mine = _ans(c.me, k), theirs = _ans(c.opp, k);
    final sk = rev ? k : k - 1;
    final ms = sk >= 0 ? c.score(c.me, sk) : 0,
        os = sk >= 0 ? c.score(c.opp, sk) : 0;
    final left = p.ph == 'q' ? p.left : 0;
    final ok = mine != null && mine.i == q.c;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
      children: [
        Row(
          children: [
            _av(x.myName, size: 34),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('أنت', style: TextStyle(fontSize: 12)),
                Text(
                  '$ms',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              '${k + 1} / $dlQn',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(x.opp!.name, style: const TextStyle(fontSize: 12)),
                Text(
                  '$os',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            _av(x.opp!.name, size: 34),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                Expanded(
                  flex: ms + os > 0 ? math.max(1, ms) : 1,
                  child: Container(color: const Color(0xFF22C55E)),
                ),
                Expanded(
                  flex: ms + os > 0 ? math.max(1, os) : 1,
                  child: Container(color: const Color(0xFFEF4444)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: left / dlQms,
                  minHeight: 8,
                  backgroundColor: Colors.white12,
                  color: left < 4000
                      ? const Color(0xFFEF4444)
                      : const Color(0xFFE9C987),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 26,
              child: Text(
                '${(left / 1000).ceil()}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              Text(
                q.s,
                style: const TextStyle(
                  color: Color(0xFF1C5B3A),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                q.q,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF2A2622),
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _opt(i, q, mine, theirs, rev),
          ),
        const SizedBox(height: 4),
        if (rev)
          Text(
            ok
                ? '+${dlPts(mine, q.c)}'
                : (mine != null ? 'غلط' : 'انتهى الوقت'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: ok ? const Color(0xFF4ADE80) : const Color(0xFFF87171),
            ),
          ),
        Text(
          p.ph == 'q'
              ? theirs != null
                    ? '${x.opp!.name} جاوب ✓'
                    : '${x.opp!.name} يفكر...'
              : '${k == dlQn - 1 ? 'النتيجة بعد' : 'السؤال الجاي بعد'} ${(p.left / 1000).ceil()}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 10),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white54),
          onPressed: _back,
          child: const Text('انسحاب'),
        ),
      ],
    );
  }

  Widget _opt(int i, DlQ q, DlAns? mine, DlAns? theirs, bool rev) {
    var color = dlOptColors[i];
    var opacity = 1.0;
    if (rev) {
      if (i == q.c) {
        color = const Color(0xFF16A34A);
      } else if (mine != null && mine.i == i) {
        color = const Color(0xFFDC2626);
      } else {
        opacity = .35;
      }
    } else if (mine != null && mine.i != i) {
      opacity = .45;
    }
    final badges = [
      if (rev && mine != null && mine.i == i) 'أنت',
      if (rev && theirs != null && theirs.i == i) m!.opp!.name.split(' ').first,
    ];
    return Opacity(
      opacity: opacity,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: mine != null || rev ? null : () => _pick(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: mine != null && mine.i == i && !rev
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white, width: 3),
                  )
                : null,
            child: Row(
              children: [
                Icon(dlOptIcons[i], color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    q.o[i],
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
                for (final b in badges)
                  Container(
                    margin: const EdgeInsetsDirectional.only(start: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      b,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _result() {
    final r = result!;
    final res = '${r['res']}';
    final t = switch (res) {
      'win' => ('فزت!', Icons.emoji_events, const Color(0xFFE9C987)),
      'lose' => (
        'خسرت هالمرة',
        Icons.sentiment_dissatisfied,
        const Color(0xFF93C5FD),
      ),
      'draw' => ('تعادل!', Icons.handshake, const Color(0xFFE9C987)),
      _ => ('انتهى التحدي', Icons.info_outline, const Color(0xFFE9C987)),
    };
    final msg = res == 'win'
        ? (r['why'] == 'left'
              ? 'خصمك انسحب وانت فزت'
              : 'أداء ممتاز، هيج الأبطال')
        : res == 'lose'
        ? 'لا تزعل، راجع أخطاءك بدفتر الغلطات وارجع للثأر'
        : res == 'void'
        ? 'خصمك غادر بالبداية وما انحسب التحدي'
        : 'تنافس قوي من الطرفين';
    Widget side(String name, String label, Object score, bool w) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: w ? .18 : .07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: w ? const Color(0xFFE9C987) : Colors.white12,
          ),
        ),
        child: Column(
          children: [
            _av(name, size: 44),
            const SizedBox(height: 4),
            FullText(label, maxLines: 1),
            Text(
              '$score',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
    Widget chip(String b, String s, {bool gold = false}) => Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: gold
              ? const Color(0x33FBBF24)
              : Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              b,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            Text(
              s,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 30),
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: .4, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, v, ch) => Transform.scale(scale: v, child: ch),
          child: Icon(t.$2, size: 90, color: t.$3),
        ),
        Text(
          t.$1,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900),
        ),
        Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            side(myName, 'أنت', r['ms'] as Object, res == 'win'),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('ضد'),
            ),
            side(
              '${r['opp']}',
              '${r['opp']}',
              r['os'] as Object,
              res == 'lose',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            chip('${r['right']} / ${r['upto']}', 'إجابات صحيحة'),
            chip(r['avg'] == 0 ? '—' : '${r['avg']}', 'ثانية بالمعدل'),
            if ((r['reward'] as int) > 0)
              chip('+${r['reward']}', 'نقطة', gold: true),
          ],
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          style: _main,
          onPressed: () => r['mode'] == 'bot' ? _startBot() : _lobby(),
          icon: const AkIcon(Icons.replay),
          label: Text(r['mode'] == 'bot' ? 'جولة ثانية' : 'تحدي جديد'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          style: _ghost,
          onPressed: _lobby,
          child: const Text('رجوع للقائمة'),
        ),
      ],
    );
  }
}
