import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'auth.dart';
import 'mods.dart';
import 'points.dart';
import 'rtdb.dart';

/// خزنة Premium: for subscribers only. A day with `hrs` hours of study (the
/// minutes the database counts in rw/{uid}.dm) gives a ticket; `cost` tickets
/// open the vault once. The Worker (tutor-worker/src/vault.js) gives the
/// tickets, draws the prize and takes a winner's request; the app shows the
/// strip and claims a points prize under the database rules (POINTS_VAULT).

/// The four kinds of rarity: the colour under each prize and its name.
const vaultRarity = [
  (name: 'أسطوري', color: Color(0xFFF6C957)),
  (name: 'نادر', color: Color(0xFFA855F7)),
  (name: 'مميز', color: Color(0xFF38BDF8)),
  (name: 'عادي', color: Color(0xFF34D399)),
];

/// The app's own photos, used when the panel uploaded none.
const vaultAssets = ['phone', 'headphones', 'card', 'coins'];

int _int(Object? v, [int d = 0]) => v is num ? v.toInt() : d;

class VaultPrize {
  final String id, n, k, a;
  final String? v;
  final int r, pts, left;
  final double w;
  const VaultPrize({
    required this.id,
    required this.n,
    required this.k,
    required this.a,
    this.v,
    this.r = 3,
    this.pts = 0,
    this.left = 0,
    this.w = 1,
  });

  bool get isPts => k == 'pts';
  bool get inStock => isPts || left > 0;

  static VaultPrize? from(String id, Object? x) {
    if (x is! Map) return null;
    final k = '${x['k']}';
    if (!['ship', 'card', 'pts'].contains(k)) return null;
    final n = '${x['n'] ?? ''}'.trim();
    final w = x['w'] is num ? (x['w'] as num).toDouble() : 0.0;
    if (n.isEmpty || w <= 0) return null;
    final a = vaultAssets.contains(x['a'])
        ? '${x['a']}'
        : (k == 'pts' ? 'coins' : (k == 'card' ? 'card' : 'phone'));
    return VaultPrize(
      id: id,
      n: n,
      k: k,
      a: a,
      v: x['v'] is String ? x['v'] as String : null,
      r: _int(x['r'], 3).clamp(0, 3),
      pts: _int(x['pts']),
      left: _int(x['left']),
      w: w,
    );
  }
}

/// What one open gave.
class VaultWin {
  final String id, p, n, k, a;
  final String? v, st;
  final int r, pts, at;
  final bool c;
  const VaultWin({
    required this.id,
    required this.p,
    required this.n,
    required this.k,
    required this.a,
    this.v,
    this.st,
    this.r = 3,
    this.pts = 0,
    this.at = 0,
    this.c = false,
  });

  bool get isPts => k == 'pts';

  static VaultWin? from(String id, Object? x) {
    if (x is! Map) return null;
    return VaultWin(
      id: id,
      p: '${x['p'] ?? ''}',
      n: '${x['n'] ?? ''}',
      k: '${x['k'] ?? 'pts'}',
      a: vaultAssets.contains(x['a']) ? '${x['a']}' : 'coins',
      v: x['v'] is String ? x['v'] as String : null,
      st: x['st'] is String ? x['st'] as String : null,
      r: _int(x['r'], 3).clamp(0, 3),
      pts: _int(x['pts']),
      at: _int(x['at']),
      c: x['c'] == true,
    );
  }

  VaultWin withState({bool? c, String? st}) => VaultWin(
    id: id,
    p: p,
    n: n,
    k: k,
    a: a,
    v: v,
    st: st ?? this.st,
    r: r,
    pts: pts,
    at: at,
    c: c ?? this.c,
  );
}

/// A recent winner, shown to everyone.
typedef VaultWinner = ({String nm, String p, String a, int r, int at});

/// A request's state, as the panel moves it along.
String vaultStateText(String? st) => switch (st) {
  'new' => 'انطلبت، الإدارة تجهّزها',
  'ready' => 'تجهّزت',
  'way' => 'بالطريق إلك',
  'done' => 'وصلت',
  _ => 'ما انطلبت بعد',
};

class Vault extends ChangeNotifier {
  Vault._();
  static final instance = Vault._();

  bool on = true, loaded = false;
  int hrs = 10, cost = 2, wk = 3;
  List<VaultPrize> prizes = const [];
  final Map<String, Uint8List> imgs = {};
  List<VaultWinner> winners = const [];

  // the signed-in subscriber's own
  int tickets = 0, dm = 0, used = 0;
  bool today = false, mine = false;
  String? why; // the Worker's last refusal: off, prem, net
  List<VaultWin> opens = const [];
  String? _uid;

  int get need => hrs * 60;
  bool get signedIn => _testIn ?? Auth.instance.signedIn;

  /// Premium for the signed-in student, as the app knows it.
  bool get premium =>
      _testPrem ?? (mine || ModStore.instance.isPremiumNow(Auth.instance.uid));

  bool get canOpen =>
      on && premium && tickets >= cost && (wk == 0 || used < wk);

  /// Read once at start, and again when someone else signs in.
  void start() {
    unawaited(load());
    String? who = Auth.instance.uid;
    Auth.instance.addListener(() {
      if (Auth.instance.uid == who) return;
      who = Auth.instance.uid;
      unawaited(sync());
    });
  }

  Future<void> load() async {
    if (_testIn != null) return;
    try {
      _readCfg(await Rtdb.instance.get('vault/cfg'));
      final w = await Rtdb.instance.get(
        'vaultWins',
        query: {'orderBy': '"at"', 'limitToLast': '12'},
      );
      winners = _readWinners(w);
    } catch (_) {}
    loaded = true;
    notifyListeners();
    unawaited(_loadImgs());
    if (signedIn) await sync();
  }

  void _readCfg(Object? c) {
    on = !(c is Map && c['on'] == false);
    if (c is Map) {
      hrs = _int(c['hrs'], 10).clamp(1, 10);
      cost = _int(c['cost'], 2).clamp(1, 10);
      wk = _int(c['wk'], 3).clamp(0, 50);
    }
    final p = c is Map && c['p'] is Map ? c['p'] as Map : const {};
    final out = <VaultPrize>[];
    p.forEach((id, x) {
      final v = VaultPrize.from('$id', x);
      if (v != null) out.add(v);
    });
    out.sort(
      (a, b) => a.r != b.r ? a.r.compareTo(b.r) : b.pts.compareTo(a.pts),
    );
    prizes = out.isEmpty ? _defaults : out;
  }

  static const _defaults = [
    VaultPrize(
      id: 'p1000',
      n: '1000 نقطة',
      k: 'pts',
      a: 'coins',
      r: 1,
      pts: 1000,
      w: 5,
    ),
    VaultPrize(
      id: 'p500',
      n: '500 نقطة',
      k: 'pts',
      a: 'coins',
      r: 2,
      pts: 500,
      w: 15,
    ),
    VaultPrize(
      id: 'p250',
      n: '250 نقطة',
      k: 'pts',
      a: 'coins',
      r: 3,
      pts: 250,
      w: 35,
    ),
    VaultPrize(
      id: 'p100',
      n: '100 نقطة',
      k: 'pts',
      a: 'coins',
      r: 3,
      pts: 100,
      w: 45,
    ),
  ];

  static List<VaultWinner> _readWinners(Object? w) {
    final out = <VaultWinner>[];
    if (w is Map) {
      w.forEach((_, x) {
        if (x is Map) {
          out.add((
            nm: '${x['nm'] ?? 'طالب'}',
            p: '${x['p'] ?? ''}',
            a: vaultAssets.contains(x['a']) ? '${x['a']}' : 'phone',
            r: _int(x['r'], 3).clamp(0, 3),
            at: _int(x['at']),
          ));
        }
      });
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  Future<void> _loadImgs() async {
    for (final p in prizes) {
      if (imgs.containsKey(p.id)) continue;
      try {
        final v = await Rtdb.instance.get('vaultImg/${p.id}');
        if (v is String && v.startsWith('data:image/')) {
          final i = v.indexOf(',');
          if (i > 0) imgs[p.id] = base64Decode(v.substring(i + 1));
          notifyListeners();
        }
      } catch (_) {}
    }
  }

  /// Ask the Worker for today's ticket and the counts, and read the opens.
  Future<void> sync() async {
    if (_testIn != null) return;
    final a = Auth.instance;
    if (!a.signedIn) {
      tickets = dm = used = 0;
      mine = false;
      opens = const [];
      _uid = null;
      notifyListeners();
      return;
    }
    try {
      final (code, j) = await a.workerPost({'mode': 'vault'});
      if (code == 200 && j['ok'] == true) {
        why = null;
        mine = true;
        tickets = _int(j['n']);
        dm = _int(j['dm']);
        used = _int(j['used']);
        today = j['today'] == true;
        cost = _int(j['cost'], cost);
        wk = _int(j['wk'], wk);
        final nd = _int(j['need'], need);
        hrs = (nd / 60).round().clamp(1, 10);
      } else if (code == 200) {
        why = '${j['why']}';
        mine = false;
        if (why == 'off') on = false;
      } else {
        why = 'net';
      }
      final o = await a.getAs('vaultOpen/${a.uid}');
      final list = <VaultWin>[];
      if (o is Map) {
        o.forEach((id, x) {
          final v = VaultWin.from('$id', x);
          if (v != null) list.add(v);
        });
      }
      list.sort((x, y) => y.at.compareTo(x.at));
      opens = list;
      _uid = a.uid;
      // a points prize the app closed before claiming
      for (final w in list.where((w) => w.isPts && !w.c)) {
        await claim(w);
      }
    } catch (_) {
      why = 'net';
    }
    notifyListeners();
  }

  /// Called by the study clock when the day's minutes reach [need].
  void studied(int dayMinutes) {
    if (dayMinutes >= need && !today) unawaited(sync());
  }

  /// Open the vault. Returns the prize, or a reason: tickets, week, prem,
  /// off, busy, empty or net.
  Future<(VaultWin?, String?)> open() async {
    if (testOpen case final f?) return f();
    try {
      final (code, j) = await Auth.instance.workerPost({'mode': 'vaultopen'});
      if (code != 200) return (null, code == 429 ? 'busy' : 'net');
      if (j['ok'] != true) {
        if (j['n'] is num) tickets = _int(j['n']);
        notifyListeners();
        return (null, '${j['why']}');
      }
      final w = VaultWin.from('${j['id']}', j['prize']);
      if (w == null) return (null, 'net');
      tickets = _int(j['n']);
      used++;
      opens = [w, ...opens];
      notifyListeners();
      return (w, null);
    } catch (_) {
      return (null, 'net');
    }
  }

  /// Put a points prize into the account. True when it went in.
  Future<bool> claim(VaultWin w) async {
    if (testClaim case final f?) return f(w);
    if (!w.isPts || w.c) return w.c;
    final a = Auth.instance;
    final path = 'vaultOpen/${a.uid}/${w.id}';
    final np = await Points.instance.add(
      w.pts,
      claim: true,
      extra: {'$path/c': true, 'users/${a.uid}/pc': path},
    );
    if (np == null) return false;
    opens = [for (final o in opens) o.id == w.id ? o.withState(c: true) : o];
    notifyListeners();
    unawaited(addWalletTx(title: 'خزنة Premium', amount: '+${w.pts} نقطة'));
    return true;
  }

  /// A winner's request for a phone, headphones or a credit card.
  /// Returns null when sent, or a reason (bad, done, net).
  Future<String?> request(VaultWin w, Map<String, String> f) async {
    if (testRequest case final t?) return t(w, f);
    try {
      final (code, j) = await Auth.instance.workerPost({
        'mode': 'vaultreq',
        'id': w.id,
        ...f,
      });
      if (code != 200) return 'net';
      if (j['ok'] != true) return '${j['why']}';
      opens = [
        for (final o in opens) o.id == w.id ? o.withState(st: 'new') : o,
      ];
      notifyListeners();
      return null;
    } catch (_) {
      return 'net';
    }
  }

  /// The prizes to fill the strip with, weighted like the draw so the
  /// common ones pass most often; [win] sits at [winAt].
  List<VaultPrize> strip(int len, int winAt, VaultPrize? win, int seed) {
    final pool = prizes.where((p) => p.inStock).toList();
    final src = pool.isEmpty ? prizes : pool;
    var s = seed % 2147483647;
    if (s <= 0) s = 1;
    double rnd() => (s = (s * 16807) % 2147483647) / 2147483647;
    // the rare ones show a little more often than they come out
    double wt(VaultPrize p) =>
        p.w +
        (p.r == 0
            ? 3
            : p.r == 1
            ? 6
            : 0);
    final tot = src.fold<double>(0, (a, p) => a + wt(p));
    final out = <VaultPrize>[];
    for (var i = 0; i < len; i++) {
      var r = rnd() * tot;
      var pick = src.last;
      for (final p in src) {
        if ((r -= wt(p)) < 0) {
          pick = p;
          break;
        }
      }
      out.add(pick);
    }
    if (win == null) {
      // before the first open: one of each, the grand prize under the line
      final byR = [...src]..sort((a, b) => b.r.compareTo(a.r));
      final top = byR.removeLast();
      final mid = len ~/ 10;
      out[mid] = top;
      for (var i = 0; i < byR.length && i < 3; i++) {
        if (mid - 1 - i >= 0) out[mid - 1 - i] = byR[byR.length - 1 - i];
        if (mid + 1 + i < len) out[mid + 1 + i] = byR[i];
      }
    } else if (winAt < len) {
      out[winAt] = win;
      // a near miss: the grand prize just past the marker
      final top = src.firstWhere((p) => p.r == 0, orElse: () => src.first);
      if (winAt + 1 < len && win.id != top.id) out[winAt + 1] = top;
    }
    return out;
  }

  VaultPrize prizeOf(VaultWin w) => prizes.firstWhere(
    (p) => p.id == w.p,
    orElse: () =>
        VaultPrize(id: w.p, n: w.n, k: w.k, a: w.a, v: w.v, r: w.r, pts: w.pts),
  );

  // ---------- tests ----------
  bool? _testIn, _testPrem;
  @visibleForTesting
  Future<(VaultWin?, String?)> Function()? testOpen;
  @visibleForTesting
  Future<bool> Function(VaultWin w)? testClaim;
  @visibleForTesting
  Future<String?> Function(VaultWin w, Map<String, String> f)? testRequest;

  @visibleForTesting
  void setForTest({
    bool signedIn = true,
    bool premium = true,
    int tickets = 0,
    int dm = 0,
    int used = 0,
    bool on = true,
    Map? cfg,
    List<VaultWin> opens = const [],
    List<VaultWinner> winners = const [],
  }) {
    _testIn = signedIn;
    _testPrem = premium;
    this.tickets = tickets;
    this.dm = dm;
    this.used = used;
    this.opens = opens;
    this.winners = winners;
    hrs = 10;
    cost = 2;
    wk = 3;
    _readCfg(cfg);
    this.on = on;
    loaded = true;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    _testIn = _testPrem = null;
    testOpen = null;
    testClaim = null;
    testRequest = null;
    imgs.clear();
  }

  String? get uidForTest => _uid;
}
