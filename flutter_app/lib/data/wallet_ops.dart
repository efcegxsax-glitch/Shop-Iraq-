import 'dart:async';
import 'dart:math' as math;

import 'auth.dart';
import 'points.dart';

// The money moves of رصيدي, the same writes as the website (js/app.js) so the
// database rules accept them:
// - a top-up code (topupCodes/{code}: value in dinar) is marked used and the
//   balance raised in one write, with users/{uid}/bt naming the code;
// - a points code (PT-…, pointCodes/{code}) adds points the same way;
// - a diamonds code (GM-…, gemCodes/{code}) adds diamonds;
// - a transfer takes the money off my balance and leaves it in
//   incoming/{friend}/{id} in the same write (users/{uid}/bs = id); the
//   friend's app then adds it to their own balance (users/{uid}/bi = id).
// Nobody ever writes someone else's balance. The balance is in dollars.

const dollarIqd = 1325;

double _r2(num n) => (n * 100).round() / 100;
num _n(Object? v) => v is num ? v : num.tryParse('$v') ?? 0;

/// Where the reads and writes go (tests swap it for a map).
abstract class WalletDb {
  String? get uid;
  Future<dynamic> get(String path);
  Future<bool> patch(Map<String, dynamic> update);
  Future<int?> addPoints(int n, Map<String, dynamic> extra);
  Future<void> tx({
    required String title,
    required String amount,
    bool negative,
    String icon,
    String color,
  });
  int now();
}

class _AuthDb implements WalletDb {
  @override
  String? get uid => Auth.instance.signedIn ? Auth.instance.uid : null;
  @override
  Future<dynamic> get(String path) => Auth.instance.getAs(path);
  @override
  Future<bool> patch(Map<String, dynamic> u) => Auth.instance.patchAs('', u);
  @override
  Future<int?> addPoints(int n, Map<String, dynamic> extra) =>
      Points.instance.add(n, claim: true, extra: extra, expectedUid: uid);
  @override
  Future<void> tx({
    required String title,
    required String amount,
    bool negative = false,
    String icon = 'gift',
    String color = '#A855F7',
  }) => addWalletTx(
    title: title,
    amount: amount,
    negative: negative,
    icon: icon,
    color: color,
  );
  @override
  int now() => Points.instance.now();
}

/// What a code or a transfer ended with: ok, and the line to show.
typedef WalletResult = ({bool ok, String msg});

/// Both values come from the wallet write, never the QR or the cached balance.
typedef PointReceipt = ({int points, int balance});

enum PointCodeIssue implements Exception {
  invalid('الكود غير صحيح'),
  missing('الكود غير موجود، تأكد من كتابته صح'),
  used('هذا الكود مستخدم من قبل'),
  mine('استلمت هذا الكود من قبل، ونقاطه بحسابك'),
  signIn('سجّل دخولك من جديد'),
  unconfirmed('ما كدرت أتأكد من الاستلام. تأكد من النت وراجع رصيدك.');

  const PointCodeIssue(this.message);
  final String message;
}

/// A student found by their number, to send money to.
typedef WalletPerson = ({String uid, String name, String gov, String number});

class WalletOps {
  WalletOps._();
  static final instance = WalletOps._();

  WalletDb db = _AuthDb();
  Future<void>? _queue;
  int _waiting = 0;

  /// Told about every transfer that arrives (name, dollars).
  void Function(String name, double amount)? onIncoming;

  /// One balance change at a time on this phone, read fresh each time.
  Future<T> _one<T>(Future<T> Function() f) async {
    final before = _queue;
    final done = Completer<void>();
    _queue = done.future;
    _waiting++;
    try {
      if (before != null) await before;
      return await f();
    } finally {
      done.complete();
      if (--_waiting == 0) _queue = null;
    }
  }

  /// Sets the balance from a fresh read: [plan] gets it and returns the
  /// update (with the new balance in it), or null to give up.
  Future<double?> _balance(
    Map<String, dynamic>? Function(double cur) plan,
  ) async {
    final uid = db.uid;
    if (uid == null) return null;
    for (var i = 0; i < 4; i++) {
      final double cur;
      try {
        cur = _n(await db.get('users/$uid/balance')).toDouble();
      } catch (_) {
        return null;
      }
      final up = plan(cur);
      if (up == null) return null;
      if (await db.patch(up)) return _n(up['users/$uid/balance']).toDouble();
      await Future.delayed(Duration(milliseconds: 300 * (i + 1)));
    }
    return null;
  }

  static String? cleanCode(String s) {
    final c = s.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    return RegExp(r'^[A-Z0-9-]{4,24}$').hasMatch(c) ? c : null;
  }

  /// Any code from the panel: top-up (dinar), PT-… points or GM-… diamonds.
  Future<WalletResult> redeem(String raw) async {
    final uid = db.uid;
    if (uid == null) return (ok: false, msg: 'سجّل دخولك أول');
    final code = cleanCode(raw);
    if (code == null) {
      return (ok: false, msg: 'الكود غير صحيح، تأكد من كتابته صح');
    }
    try {
      if (code.startsWith('PT-')) {
        final receipt = await _points(uid, code);
        return (ok: true, msg: 'انضافت ${_iqd(receipt.points)} نقطة لحسابك');
      }
      if (code.startsWith('GM-')) return await _gems(uid, code);
      return await _topup(uid, code);
    } on PointCodeIssue catch (issue) {
      return (ok: false, msg: issue.message);
    } catch (_) {
      return (
        ok: false,
        msg: 'ما كدرت أتأكد من الكود، تأكد من النت وحاول مرة ثانية',
      );
    }
  }

  Future<WalletResult> _topup(String uid, String code) async {
    final path = 'topupCodes/$code';
    final d = await db.get(path);
    if (d is! Map) {
      return (ok: false, msg: 'الكود غير موجود، تأكد من كتابته صح');
    }
    if (d['used'] == true) return (ok: false, msg: 'هذا الكود مستخدم من قبل');
    final iqd = _n(d['value']);
    if (iqd <= 0) return (ok: false, msg: 'الكود غير صالح');
    final usd = iqd / dollarIqd;
    final nb = await _one(
      () => _balance(
        (cur) => {
          '$path/used': true,
          '$path/usedBy': uid,
          '$path/usedAt': db.now(),
          'users/$uid/balance': _r2(cur + usd),
          'users/$uid/bt': code,
        },
      ),
    );
    if (nb == null) {
      return (ok: false, msg: 'هذا الكود مستخدم من قبل أو ما كدرت أتأكد منه');
    }
    await db.tx(
      title: 'إيداع بكود تعبئة',
      amount: '+\$${usd.toStringAsFixed(2)}',
      icon: 'ticket',
      color: 'text-success',
    );
    return (ok: true, msg: 'انضاف ${_iqd(iqd)} د.ع لرصيدك');
  }

  // Same format as the panel's js/giftqr.js. A scanned URL, gem or cash
  // code must never fall through to the wallet's other redemption paths.
  static final _giftPattern = RegExp(
    r'^PT-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$',
  );

  Future<PointReceipt> redeemGift(String raw, {required String owner}) async {
    if (owner.isEmpty || owner != db.uid) throw PointCodeIssue.signIn;
    final code = raw.trim().toUpperCase();
    if (!_giftPattern.hasMatch(code)) throw PointCodeIssue.invalid;
    try {
      return await _points(owner, code);
    } on PointCodeIssue {
      rethrow;
    } catch (_) {
      throw PointCodeIssue.unconfirmed;
    }
  }

  Future<PointReceipt> _points(String uid, String code) async {
    final path = 'pointCodes/$code';
    final d = await db.get(path);
    if (uid != db.uid) throw PointCodeIssue.signIn;
    if (d is! Map) throw PointCodeIssue.missing;
    if (d['used'] == true) {
      throw d['usedBy'] == uid ? PointCodeIssue.mine : PointCodeIssue.used;
    }
    final amount = _n(d['points']);
    if (!amount.isFinite ||
        amount < 1 ||
        amount > 100000 ||
        amount != amount.round()) {
      throw PointCodeIssue.invalid;
    }
    final pts = amount.toInt();
    // The line in the student's history goes in the same write, so a gift is
    // never in the balance and missing from the history.
    final at = db.now();
    final row = walletTxRow(
      title: d['g'] != null ? 'باركود هدية' : 'نقاط بكود',
      amount: '+$pts نقطة',
      icon: 'coins',
      color: '#F59E0B',
    );
    final np = await db.addPoints(pts, {
      '$path/used': true,
      '$path/usedBy': uid,
      '$path/usedAt': at,
      'users/$uid/pc': path,
      'walletTransactions/$uid/${row['id']}': row,
    });
    if (uid != db.uid) throw PointCodeIssue.signIn;
    if (np == null) {
      final latest = await db.get(path);
      if (latest is! Map || latest['used'] != true) {
        throw PointCodeIssue.unconfirmed;
      }
      if (latest['usedBy'] != uid) throw PointCodeIssue.used;
      // This very write went through and only its answer was lost on the way.
      if (latest['usedAt'] == at) {
        return (
          points: pts,
          balance: _n(await db.get('users/$uid/points')).toInt(),
        );
      }
      throw PointCodeIssue.mine;
    }
    return (points: pts, balance: np);
  }

  Future<WalletResult> _gems(String uid, String code) async {
    final path = 'gemCodes/$code';
    final d = await db.get(path);
    if (d is! Map) {
      return (ok: false, msg: 'الكود غير موجود، تأكد من كتابته صح');
    }
    if (d['used'] == true) return (ok: false, msg: 'هذا الكود مستخدم من قبل');
    final gain = _n(d['gems']).round();
    if (gain < 1) return (ok: false, msg: 'الكود غير صالح');
    final g = _n(await db.get('users/$uid/gems'));
    final ok = await db.patch({
      '$path/used': true,
      '$path/usedBy': uid,
      '$path/usedAt': db.now(),
      'users/$uid/gems': g + gain,
      'users/$uid/gc': path,
    });
    if (!ok) {
      return (ok: false, msg: 'هذا الكود مستخدم من قبل أو ما كدرت أتأكد منه');
    }
    return (ok: true, msg: 'انضاف ${_iqd(gain)} ماس لحسابك');
  }

  /// The student with this number (5 digits, or a special ID), or null.
  Future<WalletPerson?> find(String number) async {
    final n = number.trim();
    if (!RegExp(r'^[0-9]{1,12}$').hasMatch(n)) return null;
    final uid = await db.get('numIndex/$n');
    if (uid is! String || uid.isEmpty) return null;
    final p = await db.get('pub/$uid');
    if (p is! Map) return null;
    return (
      uid: uid,
      name: '${p['n'] ?? 'طالب'}',
      gov: '${p['g'] ?? ''}',
      number: '${p['s'] ?? n}',
    );
  }

  /// Sends [amount] dollars to [to]. [myName] goes with it.
  Future<WalletResult> send(
    WalletPerson to,
    double amount,
    String myName,
  ) async {
    final uid = db.uid;
    if (uid == null) return (ok: false, msg: 'سجّل دخولك أول');
    final a = _r2(amount);
    if (a < 0.01) return (ok: false, msg: 'اكتب مبلغ أكبر من صفر');
    if (to.uid == uid) return (ok: false, msg: 'ما تكدر تحوّل لنفسك');
    final t = db.now();
    final id = 'tr_${t}_${math.Random().nextInt(10000)}';
    final name = myName.trim().isEmpty
        ? 'طالب'
        : myName.trim().substring(0, math.min(60, myName.trim().length));
    var short = false;
    final nb = await _one(
      () => _balance((cur) {
        if (cur + 0.0001 < a) {
          short = true;
          return null;
        }
        return {
          'users/$uid/balance': _r2(cur - a),
          'incoming/${to.uid}/$id': {
            'from': uid,
            'name': name,
            'amount': a,
            'at': t,
            'claimed': false,
          },
          'transfers/$id': {
            'from': uid,
            'to': to.uid,
            'amount': a,
            'createdAt': {'.sv': 'timestamp'},
          },
          'users/$uid/bs': id,
        };
      }),
    );
    if (nb == null) {
      return (
        ok: false,
        msg: short
            ? 'رصيدك ما يكفي لهالتحويل'
            : 'ما صار التحويل وما انخصم شي، تأكد من النت',
      );
    }
    await db.tx(
      title: 'تحويل إلى ${to.name}',
      amount: '-\$${a.toStringAsFixed(2)}',
      negative: true,
      icon: 'send',
      color: 'text-error',
    );
    return (
      ok: true,
      msg: 'انخصم \$${a.toStringAsFixed(2)} من رصيدك ووصل لـ ${to.name}',
    );
  }

  bool _claiming = false;

  /// Adds the transfers waiting for me to my balance, each one once.
  /// Returns how many dollars came in.
  Future<double> claimIncoming() async {
    final uid = db.uid;
    if (uid == null || _claiming) return 0;
    _claiming = true;
    var got = 0.0;
    try {
      final all = await db.get('incoming/$uid');
      if (all is! Map) return 0;
      for (final e in all.entries) {
        final id = '${e.key}', v = e.value;
        if (v is! Map || v['claimed'] != false) continue;
        if (!RegExp(r'^tr_[0-9]+_[0-9]+$').hasMatch(id)) continue;
        final a = _n(v['amount']).toDouble();
        if (a <= 0) continue;
        final nb = await _one(
          () => _balance(
            (cur) => {
              'users/$uid/balance': _r2(cur + a),
              'users/$uid/bi': id,
              'incoming/$uid/$id/claimed': true,
            },
          ),
        );
        if (nb == null) continue;
        got += a;
        final from = '${v['name'] ?? 'طالب'}';
        final who = from.substring(0, math.min(60, from.length));
        await db.tx(
          title: 'تحويل من $who',
          amount: '+\$${a.toStringAsFixed(2)}',
          icon: 'download',
          color: 'text-success',
        );
        onIncoming?.call(who, a);
      }
    } catch (_) {
    } finally {
      _claiming = false;
    }
    return got;
  }

  Timer? _every;

  /// Checks for transfers now and every few minutes while the app is open.
  void start() {
    _every?.cancel();
    unawaited(claimIncoming());
    _every = Timer.periodic(const Duration(minutes: 3), (_) => claimIncoming());
  }
}

String _iqd(num v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
