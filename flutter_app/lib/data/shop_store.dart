// The shop's data (website js/shop.js): products and categories the admin
// publishes (shop/cats, shop/items, price in dinar pd x shop/rate points),
// the cart on the device, orders (shopOrders + shopMine, paid in points in
// the same write or cash on delivery), the free giveaways (shop/inits,
// shopInitJoin, shopInitReq) with the panel's numbers, and donations.
// shop/imgs/{id} (the full picture) is read only when a product opens.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'rtdb.dart';

const shopRate = 10;
const shopPerSection = 6;
const shopIgUrl = 'https://www.instagram.com/x.hxw/';
const shopTgGroup = 'https://t.me/+KwrFFCt8Hts3ZTgy';

final _https = RegExp(r'''^https://[^\s"'<>]+$''');
final _dataImg = RegExp(r'^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$');

/// A link only if it is https (website https()).
String shopHttps(Object? u) => _https.hasMatch('${u ?? ''}') ? '$u' : '';

/// A picture: a small data: image or an https link (website imgSrc()).
String shopImg(Object? u) {
  final s = '${u ?? ''}';
  return _dataImg.hasMatch(s) ? s : shopHttps(s);
}

/// The TikTok video's id in its link ('' when the link names none).
String shopTtId(Object? u) =>
    RegExp(r'/video/(\d{6,25})').firstMatch('${u ?? ''}')?.group(1) ?? '';

int _n(Object? v) => v is num ? v.toInt() : (num.tryParse('$v') ?? 0).toInt();
num _d(Object? v) => v is num ? v : (num.tryParse('$v') ?? 0);

/// 12500 -> 12,500
String shopFmt(Object? n) {
  final v = _d(n).round();
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '$b';
}

/// The price in points, from the price in dinar and the rate.
int shopPts(Map x, int rate) =>
    _d(x['pd']) > 0 ? (_d(x['pd']) * (rate > 0 ? rate : shopRate)).round() : 0;

/// Order states (website ST)
const shopOrderSt = {
  'new': 'جديد',
  'prep': 'يتجهز',
  'sent': 'بالطريق',
  'done': 'وصل',
  'cancel': 'ملغي',
};

final shopPhone = RegExp(r'^(\+?964|0)?7[0-9]{9}$');

// ---- giveaways ----

String iniDigits(Object? v) {
  final s = '${v ?? ''}'.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
    final c = m[0]!.codeUnitAt(0);
    return '${c >= 0x06F0 ? c - 0x06F0 : c - 0x0660}';
  });
  return s.replaceAll(RegExp(r'\D'), '');
}

/// 0770 123 4567 / +964770... / 770... -> 07701234567
String iniPhone(Object? v) {
  var d = iniDigits(v);
  if (d.startsWith('964')) d = '0${d.substring(3)}';
  if (d.startsWith('7')) d = '0$d';
  return d.length > 11 ? d.substring(0, 11) : d;
}

String iniPhoneFmt(Object? v) {
  final d = iniPhone(v);
  return [
    if (d.isNotEmpty) d.substring(0, min(4, d.length)),
    if (d.length > 4) d.substring(4, min(7, d.length)),
    if (d.length > 7) d.substring(7),
  ].join(' ');
}

bool iniOver(Map x, int now) => _n(x['end']) > 0 && _n(x['end']) <= now;

int iniCount(Map joins, String id) =>
    (joins[id] is Map) ? (joins[id] as Map).length : 0;

bool iniMine(Map joins, String id, String? uid) =>
    uid != null && joins[id] is Map && (joins[id] as Map)[uid] != null;

/// How many are left (goal = how many the admin gives); null = no limit.
int? iniLeft(Map x, Map joins) {
  final g = _n(x['goal']);
  return g > 0 ? max(0, g - iniCount(joins, '${x['id']}')) : null;
}

String iniWhen(Map x, int now) {
  if (_n(x['end']) <= 0) return '';
  if (iniOver(x, now)) return 'خلصت';
  final days = ((_n(x['end']) - now) / 86400000).ceil();
  return days <= 1 ? 'آخر يوم' : 'باقي $days يوم';
}

/// My place in the queue: requests asked before mine that the panel has not
/// taken out yet (s), mine included. 0 when mine is no longer waiting.
int iniPos(String id, Map joins, Map? req, String? uid) {
  final j = joins[id] is Map ? joins[id] as Map : const {};
  final me = uid == null ? null : j[uid];
  final st = '${req?['st'] ?? 'new'}';
  if (req == null ||
      me is! Map ||
      !RegExp(r'^(new|processing|approved)$').hasMatch(st) ||
      me['s'] != null) {
    return 0;
  }
  final at = _n(me['at']);
  var n = 0;
  j.forEach((u, x) {
    if (x is! Map || x['s'] != null) return;
    final t = _n(x['at']);
    if (t < at || (t == at && '$u'.compareTo(uid!) <= 0)) n++;
  });
  return n;
}

/// (text, kind) of a request's state; kind: '' waiting, ok, go, no
(String, String) iniStatus(Map? r) => switch ('${r?['st'] ?? ''}') {
  'processing' => ('طلبك قيد المعالجة', ''),
  'approved' => ('تمت الموافقة على طلبك', 'ok'),
  'sent' => ('طلبك بالطريق إلك', 'go'),
  'done' => ('وصلك الطلب، بالعافية', 'ok'),
  'rejected' => ('انرفض طلبك', 'no'),
  'cancel' => ('انلغى طلبك', 'no'),
  _ => ('وصلنا طلبك، نجهزه إلك', ''),
};

typedef IniNums = ({int asked, int done, int prog, int hour, int today});

/// The real numbers: asked (live or the panel's, plus outside the app),
/// delivered and on the way as the panel keeps them.
IniNums iniNums(
  List<Map> inits,
  Map joins,
  Map stats,
  Map extra,
  DateTime now,
) {
  var asked = 0, done = 0, prog = 0, hour = 0, today = 0;
  final ms = now.millisecondsSinceEpoch;
  final d0 = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
  for (final x in inits) {
    final id = '${x['id']}';
    final j = joins[id] is Map ? joins[id] as Map : const {};
    final k = stats[id] is Map ? stats[id] as Map : const {};
    final e = extra[id] is Map ? extra[id] as Map : const {};
    asked += max(j.length, _n(k['n'])) + _n(e['n']);
    done += _n(k['done']) + _n(e['done']);
    prog += _n(k['prog']) + _n(e['prog']);
    for (final v in j.values) {
      final at = v is Map ? _n(v['at']) : 0;
      if (at > ms - 3600000) hour++;
      if (at >= d0) today++;
    }
  }
  return (asked: asked, done: done, prog: prog, hour: hour, today: today);
}

String iniAgo(int t, int now) {
  final m = max(0, ((now - t) / 60000).round());
  if (m < 1) return 'هسه';
  if (m < 60) return 'قبل $m دقيقة';
  if (m < 1440) return 'قبل ${(m / 60).round()} ساعة';
  return 'قبل ${(m / 1440).round()} يوم';
}

String shopNewId() {
  final r = Random();
  return DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
      List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join();
}

/// Search common Arabic spellings without changing the displayed text.
String libraryText(Object? input) => (input ?? '')
    .toString()
    .toLowerCase()
    .replaceAll(RegExp(r'[ً-ٰٟـ]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _shelfWord = RegExp(
  r'(?:^|[^ء-يa-z])(?:و?(?:ال)?(?:مكتبه|كتب|كتاب|ملازم|ملزمه|قرطاسيه|قرطاسيات|دفاتر|دفتر|كراسات|كراسه|اقلام|ادوات مدرسيه|لوازم مدرسيه|مستلزمات مدرسيه)|books?|stationery)(?=$|[^ء-يa-z])',
);

bool onLibraryShelf(Map item, String category, {bool? placement}) {
  if (item['h'] == true || shopPts(item, shopRate) <= 0) return false;
  return placement ??
      _shelfWord.hasMatch(
        libraryText(category.trim().isEmpty ? item['n'] : category),
      );
}

/// The whole shop's state, shared by the pages.
class ShopStore extends ChangeNotifier {
  ShopStore._();
  static final instance = ShopStore._();

  List<Map> cats = [], items = [], inits = [];
  Map<String, bool> placement = {};
  int _placementRevision = 0;

  List<Map> get libraryItems {
    final labels = {for (final c in cats) c['id']: '${c['n']}'};
    return [
      for (final x in items)
        if (onLibraryShelf(
          x,
          labels[x['cat']] ?? '',
          placement: placement[x['id']],
        ))
          x,
    ];
  }

  /// A missing override restores automatic placement. Only shop admins can
  /// write this branch. Never overwrite a product to change its placement.
  Future<bool> setPlacement(String id, bool? choice) async {
    if (!items.any((x) => x['id'] == id)) return false;
    if (!_sample && !await Auth.instance.putAs('shop/library/$id', choice)) {
      return false;
    }
    _placementRevision++;
    if (choice == null) {
      placement.remove(id);
    } else {
      placement[id] = choice;
    }
    notifyListeners();
    return true;
  }

  int rate = shopRate;
  Map tg = {}, don = {}, extra = {}, stats = {}, joins = {};
  String note = '';
  bool itemsLoaded = false, initsLoaded = false;

  /// my requests by giveaway id
  final req = <String, Map?>{};
  Map? tgMine;
  int tgOkAt = 0;
  final full = <String, String>{};
  Timer? _t, _tj;
  int _users = 0, _ticks = 0;

  /// Tests only
  @visibleForTesting
  void setSample({
    List<Map> cats = const [],
    List<Map> items = const [],
    List<Map> inits = const [],
    int rate = shopRate,
  }) {
    placement = {};
    this.cats = cats;
    this.items = items;
    this.inits = inits;
    this.rate = rate;
    itemsLoaded = initsLoaded = true;
    _sample = true;
    notifyListeners();
  }

  bool _sample = false;

  void start() {
    _users++;
    if (_sample || _t != null) return;
    _loadLight(cached: true).then((_) => _loadLight());
    _loadItems(cached: true).then((_) => _loadItems());
    _t = Timer.periodic(const Duration(seconds: 20), (_) {
      _loadLight();
      if (++_ticks % 6 == 0) _loadItems();
    });
  }

  void stop() {
    if (--_users > 0) return;
    _users = 0;
    _t?.cancel();
    _t = null;
    _tj?.cancel();
    _tj = null;
  }

  Future<void> refresh() async {
    if (_sample) return;
    await Future.wait([_loadLight(), _loadItems(), loadJoins()]);
  }

  List<Map> _list(Object? v, bool Function(Map) keep) {
    final out = <Map>[];
    if (v is Map) {
      v.forEach((k, e) {
        if (e is Map) {
          final m = Map<String, dynamic>.from(e)..['id'] = '$k';
          if (keep(m)) out.add(m);
        }
      });
    }
    out.sort((a, b) {
      final o = _n(a['o']).compareTo(_n(b['o']));
      return o != 0 ? o : _n(b['at']).compareTo(_n(a['at']));
    });
    return out;
  }

  Future<Object?> _get(String p, bool cached) =>
      cached ? Rtdb.instance.cached(p) : Rtdb.instance.get(p);

  Future<void> _loadItems({bool cached = false}) async {
    final revision = _placementRevision;
    final r = await Future.wait([
      _get('shop/cats', cached),
      _get('shop/items', cached),
      _get('shop/library', cached),
    ]);
    if (cached && r.every((x) => x == null)) return;
    final c = <Map>[];
    if (r[0] is Map) {
      (r[0] as Map).forEach((k, v) {
        if (v is Map && '${v['n'] ?? ''}'.isNotEmpty) {
          c.add({'id': '$k', 'n': '${v['n']}', 'o': _n(v['o'])});
        }
      });
    }
    c.sort((a, b) {
      final o = (a['o'] as int).compareTo(b['o'] as int);
      return o != 0 ? o : '${a['n']}'.compareTo('${b['n']}');
    });
    cats = c;
    if (revision == _placementRevision) {
      placement = {
        if (r[2] is Map)
          for (final e in (r[2] as Map).entries)
            if (e.value is bool) '${e.key}': e.value as bool,
      };
    }
    items = _list(
      r[1],
      (x) =>
          '${x['n'] ?? ''}'.isNotEmpty &&
          shopImg(x['img']).isNotEmpty &&
          x['h'] != true,
    );
    itemsLoaded = true;
    notifyListeners();
  }

  Future<void> _loadLight({bool cached = false}) async {
    final ps = [
      'shop/rate',
      'shop/inits',
      'shop/initTg',
      'shop/initNote',
      'shop/donCfg',
      'shop/initExtra',
      'shop/initStats',
    ];
    final r = await Future.wait([for (final p in ps) _get(p, cached)]);
    if (cached && r.every((x) => x == null)) return;
    final rt = _d(r[0]);
    rate = rt > 0 ? rt.round() : shopRate;
    inits = _list(r[1], (x) => '${x['t'] ?? ''}'.isNotEmpty && x['h'] != true);
    tg = r[2] is Map ? r[2] as Map : {};
    note = r[3] is String ? r[3] as String : '';
    don = r[4] is Map ? r[4] as Map : {};
    extra = r[5] is Map ? r[5] as Map : {};
    stats = r[6] is Map ? r[6] as Map : {};
    initsLoaded = true;
    notifyListeners();
  }

  /// Who asked for what (signed-in students only), my requests and my
  /// Telegram check. Every 20 s while the giveaways are open.
  void watchJoins(bool on) {
    _tj?.cancel();
    _tj = null;
    if (!on || _sample) return;
    loadJoins();
    _tj = Timer.periodic(const Duration(seconds: 20), (_) => loadJoins());
  }

  Future<void> loadJoins() async {
    final a = Auth.instance;
    if (!a.signedIn || _sample) return;
    try {
      final v = await a.getAs('shopInitJoin');
      joins = v is Map ? v : {};
    } catch (_) {
      return;
    }
    final uid = a.uid!;
    await Future.wait([
      for (final id in joins.keys)
        if (iniMine(joins, '$id', uid))
          a
              .getAs('shopInitReq/$id/$uid')
              .then((v) => req['$id'] = v is Map ? v : null, onError: (_) {}),
      a
          .getAs('tgMember/$uid')
          .then((v) => tgMine = v is Map ? v : null, onError: (_) {}),
    ]);
    req.removeWhere((id, _) => !iniMine(joins, id, uid));
    notifyListeners();
  }

  void markJoined(String id, Map r) {
    final uid = Auth.instance.uid;
    if (uid == null) return;
    joins = {
      ...joins,
      id: {
        ...(joins[id] is Map ? joins[id] as Map : const {}),
        uid: {'at': DateTime.now().millisecondsSinceEpoch, 'g': r['gov']},
      },
    };
    req[id] = r;
    notifyListeners();
  }

  void markLeft(String id) {
    final uid = Auth.instance.uid;
    if (joins[id] is Map) {
      joins = {...joins, id: Map.from(joins[id] as Map)..remove(uid)};
    }
    req.remove(id);
    notifyListeners();
  }

  /// The full picture of a product, once.
  Future<String> fullImg(String id) async {
    if (full.containsKey(id)) return full[id]!;
    final v = await Rtdb.instance.getFresh('shop/imgs/$id');
    return full[id] = shopImg(v);
  }

  bool get tgOn {
    final ok = RegExp(r'^[A-Za-z]\w{3,31}$');
    return tg['on'] == true &&
        ok.hasMatch('${tg['ch'] ?? ''}') &&
        ok.hasMatch('${tg['bot'] ?? ''}');
  }

  String get waitNote => note.trim().isNotEmpty
      ? note.trim()
      : 'بسبب كثرة الطلبات على الأشياء المجانية، شي طبيعي يتأخر طلبك كم يوم. راح نوصله إلك إن شاء الله.';

  // ---- the cart (on the device) ----
  String get _cartKey => 'isp_shopcart_${Auth.instance.uid ?? 'guest'}';
  Map<String, int> cart = {};

  Future<void> loadCart() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString(_cartKey) ?? '{}');
      cart = v is Map
          ? {for (final e in v.entries) '${e.key}': _n(e.value)}
          : {};
    } catch (_) {
      cart = {};
    }
    notifyListeners();
  }

  Future<void> saveCart(Map<String, int> c) async {
    cart = c;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_cartKey, jsonEncode(c));
  }

  /// Lines still for sale, with today's prices.
  List<({Map x, int q, String id})> get lines => [
    for (final e in cart.entries)
      if (items.where((y) => y['id'] == e.key).firstOrNull case final x?)
        if (shopPts(x, rate) > 0) (x: x, q: e.value.clamp(1, 20), id: e.key),
  ];

  int get cartCount => lines.fold(0, (a, l) => a + l.q);

  Future<void> add(String id, int q) async {
    final c = Map<String, int>.from(cart);
    c[id] = min(20, (c[id] ?? 0) + q);
    await saveCart(c);
  }

  Future<void> line(String id, int d) async {
    final c = Map<String, int>.from(cart);
    final q = (c[id] ?? 0) + d;
    if (q <= 0) {
      c.remove(id);
    } else {
      c[id] = min(20, q);
    }
    await saveCart(c);
  }
}
