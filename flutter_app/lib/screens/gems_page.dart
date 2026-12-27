import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/gold_seal.dart';
import '../widgets/premium_promo.dart' show premGold, premInk;
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/mods.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart' show LoginPage;

// The diamond store (متجر الماس), the website's js/gems.js. With diamonds
// (users/{uid}/gems) a student buys the blue verification badge for some
// days, unlocks the wallet once, or a short special student number. Prices
// are the panel's (gemShop/cfg). Diamonds come from GM-... codes. Every
// purchase is one write (diamonds down and the thing granted together),
// exactly as the website writes it, and the database rules check the price.

const idLengths = [3, 4, 6, 7, 8];
const _day = 86400000;

num _n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
String _ar(num n) => n.round().toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// Arabic and Persian digits to Western, everything else dropped.
String westernDigits(String s) {
  final b = StringBuffer();
  for (final c in s.runes) {
    if (c >= 0x660 && c <= 0x669) {
      b.writeCharCode(c - 0x660 + 48);
    } else if (c >= 0x6F0 && c <= 0x6F9) {
      b.writeCharCode(c - 0x6F0 + 48);
    } else if (c >= 48 && c <= 57) {
      b.writeCharCode(c);
    }
  }
  return b.toString();
}

/// Why a number can't be bought, before asking the database (website: check()).
/// Null when it may be free.
String? idProblem(String n, int len, Map cfg) {
  if (n.isEmpty) return '';
  if (len > 0 && n.length != len) return 'اكتب $len خانات بالضبط';
  if (!idLengths.contains(n.length)) {
    return n.length == 5
        ? 'الأرقام من 5 خانات ما تنباع، اختار 3 أو 4 أو من 6 إلى 8'
        : 'اكتب من 3 إلى 8 أرقام';
  }
  if (n[0] == '0') return 'الرقم ما يبدأ بصفر';
  if (idPriceOf(cfg, n.length) == null) return 'هذا الطول مو متاح هسه';
  return null;
}

num? idPriceOf(Map cfg, int len) {
  final p = cfg['idp'];
  final v = p is Map
      ? p['$len']
      : (p is List && len < p.length ? p[len] : null);
  return v is num ? v : null;
}

String newLogId() {
  final r = Random();
  const a = '0123456789abcdefghijklmnopqrstuvwxyz';
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  return t.substring(max(0, t.length - 5)) +
      List.generate(5, (_) => a[r.nextInt(36)]).join();
}

String _date(int t) {
  const m = [
    'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', //
    'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول',
  ];
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

class GemsPage extends StatefulWidget {
  /// For tests and screenshots: no database reads.
  final Map<String, dynamic>? sampleUser;
  final Map? sampleCfg;
  const GemsPage({super.key, this.sampleUser, this.sampleCfg});

  @override
  State<GemsPage> createState() => _GemsPageState();
}

class _GemsPageState extends State<GemsPage> {
  Map user = {};
  Map cfg = {};
  Map? verified;
  Map? prem;
  List<Map> log = [];
  bool loading = true, failed = false, busy = false;
  int len = 0;
  final idCtl = TextEditingController();
  String idState = '', idMsg = '';
  bool idOk = false;
  Timer? _chk;

  bool get _sample => widget.sampleUser != null;

  @override
  void initState() {
    super.initState();
    if (_sample) {
      user = widget.sampleUser!;
      cfg = widget.sampleCfg ?? {};
      loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _chk?.cancel();
    idCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    final a = Auth.instance;
    unawaited(Points.instance.syncClock());
    try {
      final r = await Future.wait([
        a.getAs('users/${a.uid}'),
        Rtdb.instance.get('gemShop/cfg').catchError((_) => null),
        Rtdb.instance.get('verified/${a.uid}').catchError((_) => null),
        a.getAs('gemLog/${a.uid}').catchError((_) => null),
        Rtdb.instance.get('premium/${a.uid}').catchError((_) => null),
      ]);
      user = r[0] is Map ? r[0] as Map : {};
      cfg = r[1] is Map ? r[1] as Map : {};
      verified = r[2] is Map ? r[2] as Map : null;
      final l = r[3];
      log = [
        if (l is Map)
          for (final v in l.values)
            if (v is Map) v,
      ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
      if (log.length > 6) log = log.sublist(0, 6);
      prem = r[4] is Map ? r[4] as Map : null;
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  int get _now => Points.instance.now();
  num get gems => _n(user['gems']);
  num? _price(String k) => cfg[k] is num ? cfg[k] as num : null;
  int get vdays => _n(cfg['vdays']) > 0 ? _n(cfg['vdays']).round() : 30;
  int get walletPrice => _n(cfg['wallet']) > 0 ? _n(cfg['wallet']).round() : 0;
  bool get walletLocked =>
      walletPrice > 0 && !(_n(user['wa']) > 0) && !(_n(user['balance']) > 0);

  void _toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<bool> _ask(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('تأكيد الدفع'),
            ),
          ],
        ),
      ) ??
      false;

  /// Reads the diamonds again just before paying. Null (and a message,
  /// and the top-up sheet) when they are not enough.
  Future<num?> _haveGems(num need) async {
    final a = Auth.instance;
    final g = _n(await a.getAs('users/${a.uid}/gems'));
    if (g < need) {
      _toast('ماسك ما يكفي (${_ar(g)} من ${_ar(need)})');
      if (mounted) setState(() => user = {...user, 'gems': g});
      _topup();
      return null;
    }
    return g;
  }

  Future<void> _buy(Future<void> Function() run, String denied) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await run();
    } on _Refused {
      _toast(denied);
    } catch (_) {
      _toast('ما تمت العملية، حاول مرة ثانية');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _write(Map<String, dynamic> up) async {
    if (!await Auth.instance.patchAs('', up)) throw _Refused();
  }

  // ---------- the verification ----------
  Future<void> _buyVerify() async {
    final vp = _price('verify');
    final a = Auth.instance;
    if (!a.signedIn || vp == null) return;
    final cur = verified;
    if (cur != null && cur['until'] is! num) {
      _toast('حسابك موثّق دائماً من الإدارة');
      return;
    }
    final now = _now;
    final base = cur != null && _n(cur['until']) > now
        ? _n(cur['until']).toInt()
        : now;
    if (!await _ask(
      '${cur != null ? 'تجدد' : 'توثّق'} حسابك؟',
      'تدفع ${_ar(vp)} ماس، والتوثيق يستمر $vdays يوم (لحد ${_date(base + vdays * _day)})',
    )) {
      return;
    }
    await _buy(() async {
      final g = await _haveGems(vp);
      if (g == null) return;
      final until = base + vdays * _day - 30000, t = _now;
      var nm = '${user['fullName'] ?? ''}'.trim();
      if (nm.isEmpty) nm = 'طالب';
      if (nm.length > 80) nm = nm.substring(0, 80);
      final v = {'at': t, 'name': nm, 'until': until};
      await _write({
        'users/${a.uid}/gems': g - vp,
        'verified/${a.uid}': v,
        'gemLog/${a.uid}/${newLogId()}': {'k': 'verify', 'g': vp, 'at': t},
      });
      setState(() {
        user = {...user, 'gems': g - vp};
        verified = v;
        log = [
          {'k': 'verify', 'g': vp, 'at': t},
          ...log,
        ].take(6).toList();
      });
      _toast(cur != null ? 'تم تجديد التوثيق' : 'تم توثيق حسابك');
    }, 'ما تمت العملية. تأكد إن المتجر مفعّل وإن الماس يكفي');
  }

  // ---------- the wallet, once ----------
  Future<void> _buyWallet() async {
    final wp = walletPrice, a = Auth.instance;
    if (!a.signedIn || wp <= 0) return;
    if (!walletLocked) {
      _toast('محفظتك مفعّلة');
      return;
    }
    if (!await _ask(
      'تفعّل محفظتك؟',
      'تدفع ${_ar(wp)} ماس مرة وحدة، وتبقى المحفظة لك دائماً.',
    )) {
      return;
    }
    await _buy(() async {
      final g = await _haveGems(wp);
      if (g == null) return;
      final t = _now;
      await _write({
        'users/${a.uid}/gems': g - wp,
        'users/${a.uid}/wa': t,
        'gemLog/${a.uid}/${newLogId()}': {'k': 'wallet', 'g': wp, 'at': t},
      });
      setState(() {
        user = {...user, 'gems': g - wp, 'wa': t};
        log = [
          {'k': 'wallet', 'g': wp, 'at': t},
          ...log,
        ].take(6).toList();
      });
      _toast('تفعّلت محفظتك');
    }, 'ما تمت العملية. تأكد إن الماس يكفي');
  }

  // ---------- the special number ----------
  void _pickLen(int l) {
    setState(() {
      len = l;
      final n = idCtl.text;
      if (n.length > l) idCtl.text = n.substring(0, l);
    });
    _checkId();
  }

  void _checkId() {
    final n = westernDigits(idCtl.text);
    if (n != idCtl.text) {
      idCtl.value = TextEditingValue(
        text: n,
        selection: TextSelection.collapsed(offset: n.length),
      );
    }
    _chk?.cancel();
    final bad = idProblem(n, len, cfg);
    if (bad != null) {
      setState(() {
        idState = n.isEmpty ? '' : 'bad';
        idMsg = bad;
        idOk = false;
      });
      return;
    }
    setState(() {
      idState = 'wait';
      idMsg = 'دا نتأكد...';
      idOk = false;
    });
    if (_sample) return;
    _chk = Timer(const Duration(milliseconds: 350), () async {
      final a = Auth.instance;
      try {
        final v = await a.getAs('numIndex/$n');
        if (!mounted || westernDigits(idCtl.text) != n) return;
        setState(() {
          if (v == a.uid) {
            idState = 'mine';
            idMsg = 'هذا رقمك هسه';
          } else if (v != null) {
            idState = 'taken';
            idMsg = 'هذا الرقم مأخوذ، جرّب غيره';
          } else {
            idState = 'free';
            idMsg = 'متاح. سعره ${_ar(idPriceOf(cfg, n.length)!)} ماس';
            idOk = true;
          }
        });
      } catch (_) {
        if (mounted && westernDigits(idCtl.text) == n) {
          setState(() {
            idState = 'bad';
            idMsg = 'تعذر التأكد، تحقق من النت';
          });
        }
      }
    });
  }

  Future<void> _buyId() async {
    final a = Auth.instance, n = westernDigits(idCtl.text);
    final p = idPriceOf(cfg, n.length);
    if (!a.signedIn || n.isEmpty || p == null || idState != 'free') return;
    if (!await _ask(
      'تاخذ الرقم $n؟',
      'تدفع ${_ar(p)} ماس، ورقمك القديم يتحرر ويقدر أحد غيرك ياخذه.',
    )) {
      return;
    }
    await _buy(() async {
      // somebody may have taken it while the question was open
      if (await a.getAs('numIndex/$n') != null) {
        _toast('الرقم انأخذ من أحد، جرّب رقم ثاني');
        setState(() {
          idState = 'taken';
          idMsg = 'هذا الرقم مأخوذ، جرّب غيره';
          idOk = false;
        });
        return;
      }
      final g = await _haveGems(p);
      if (g == null) return;
      final old = '${user['studentNumber'] ?? ''}', t = _now;
      final up = <String, dynamic>{
        'users/${a.uid}/gems': g - p,
        'users/${a.uid}/studentNumber': n,
        'pub/${a.uid}/s': n,
        'numIndex/$n': a.uid,
        'gemLog/${a.uid}/${newLogId()}': {'k': 'id', 'g': p, 'at': t, 'x': n},
      };
      if (old.isNotEmpty &&
          old != n &&
          RegExp(r'^[0-9]{1,12}$').hasMatch(old)) {
        up['numIndex/$old'] = null;
      }
      await _write(up);
      setState(() {
        user = {...user, 'gems': g - p, 'studentNumber': n};
        log = [
          {'k': 'id', 'g': p, 'at': t, 'x': n},
          ...log,
        ].take(6).toList();
        idCtl.clear();
        len = 0;
        idState = idMsg = '';
        idOk = false;
      });
      _toast('صار رقمك $n');
    }, 'ما تمت العملية. الرقم انأخذ أو الماس ما يكفي');
  }

  // ---------- codes ----------
  void _topup() {
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => _TopupSheet(
        gems: gems,
        onAdded: (g) => setState(() => user = {...user, 'gems': g}),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : failed
        ? Column(
            children: [
              SafeArea(
                bottom: false,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    tooltip: 'رجوع',
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              ),
              const EmptyState(
                icon: Icons.wifi_off,
                text: 'ما انفتح المتجر، تأكد من النت',
              ),
              TextButton(onPressed: _load, child: const Text('حاول مرة ثانية')),
            ],
          )
        : RefreshIndicator(
            onRefresh: _sample ? () async {} : _load,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                _hero(),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 14),
                          _premium(),
                          const SizedBox(height: 16),
                          _h('المتجر'),
                          _verifyCard(),
                          if (walletPrice > 0) ...[
                            const SizedBox(height: 12),
                            _walletCard(),
                          ],
                          const SizedBox(height: 12),
                          _idCard(),
                          if (log.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _h('آخر مشترياتك'),
                            _card([
                              for (final l in log)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              l['k'] == 'verify'
                                                  ? 'توثيق الحساب'
                                                  : l['k'] == 'wallet'
                                                  ? 'تفعيل المحفظة'
                                                  : l['k'] == 'prem'
                                                  ? 'Premium'
                                                  : 'ايدي مميز ${l['x'] ?? ''}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              _date(_n(l['at']).toInt()),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      GemPrice(_n(l['g'])),
                                    ],
                                  ),
                                ),
                            ]),
                          ],
                          const SizedBox(height: 16),
                          const Text(
                            'الماس عملة داخل التطبيق بس، وما ينسحب نقداً.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
  );

  static const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

  Widget _h(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10, right: 4),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const AkIcon(
            Icons.storefront_rounded,
            size: 18,
            color: AppColors.green,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          t,
          style: const TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w900,
            color: _ink,
          ),
        ),
      ],
    ),
  );

  Widget _card(List<Widget> children) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x100E3522),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _row(Color c, Widget icon, String title, String sub, Widget? right) =>
      Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [c, c.withValues(alpha: .7)],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: IconTheme(
              data: const IconThemeData(color: Colors.white),
              child: icon,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
                Text(
                  sub,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          ?right,
        ],
      );

  Widget _btn(String label, VoidCallback? onTap, {bool gem = true}) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: Colors.white,
        iconColor: _gold,
        padding: const EdgeInsets.symmetric(vertical: 13),
      ),
      onPressed: busy ? null : onTap,
      icon: gem
          ? const AkIcon(Icons.diamond, size: 18)
          : const SizedBox.shrink(),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
    ),
  );

  Widget _status(String t, {Color color = AppColors.muted}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      t,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    ),
  );

  Widget _hero() {
    final pad = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 16, 22),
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
              width: 104,
              height: 104,
              child: CustomPaint(painter: _Jewel()),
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
                      'متجر الماس',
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
                padding: const EdgeInsetsDirectional.only(start: 10, end: 110),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    const Text(
                      'رصيدك من الماس',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const AkIcon(
                          Icons.diamond,
                          color: Color(0xFF8FE3D0),
                          size: 30,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _ar(gems),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 38,
                                height: 1.1,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _gold,
                        foregroundColor: _ink,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 12,
                        ),
                      ),
                      onPressed: _topup,
                      icon: const AkIcon(Icons.add),
                      label: const Text(
                        'اشحن',
                        style: TextStyle(fontWeight: FontWeight.w900),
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

  Widget _premium() {
    final p = prem;
    final active =
        p != null &&
        (p['until'] is! num ||
            _n(p['until']) > DateTime.now().millisecondsSinceEpoch);
    final sub = active
        ? p['until'] is num
              ? 'مشترك. باقي ${max(0, ((_n(p['until']) - DateTime.now().millisecondsSinceEpoch) / _day).ceil())} يوم'
              : 'مشترك دائماً'
        : 'نقاطك تتضاعف ×2';
    return Material(
      color: const Color(0xFFFFF4DD),
      borderRadius: BorderRadius.circular(22),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: _gold, width: 1.5),
          borderRadius: BorderRadius.circular(22),
        ),
        leading: Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: [_gold, AppColors.copper]),
          ),
          child: const AkIcon(Icons.workspace_premium, color: Colors.white),
        ),
        title: const Text(
          'Premium',
          style: TextStyle(fontWeight: FontWeight.w900, color: _ink),
        ),
        subtitle: Text(sub, style: const TextStyle(color: AppColors.copper)),
        trailing: const Icon(Icons.chevron_left, color: AppColors.copper),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PremiumPage()),
          );
          if (mounted && !_sample) unawaited(_load());
        },
      ),
    );
  }

  Widget _verifyCard() {
    final v = verified, now = _now, vp = _price('verify');
    final permanent = v != null && v['until'] is! num;
    final active = v != null && (permanent || _n(v['until']) > now);
    final left = active && !permanent
        ? max(1, ((_n(v['until']) - now) / _day).ceil())
        : 0;
    var name = '${user['fullName'] ?? ''}'.trim();
    if (name.isEmpty) name = 'اسمك';
    return _card([
      _row(
        const Color(0xFF0095F6),
        const Icon(Icons.verified),
        'توثيق الحساب',
        'علامة زرقاء جنب اسمك لمدة $vdays يوم',
        vp == null ? null : GemPrice(vp),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.chip,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const Icon(Icons.verified, color: Color(0xFF0095F6), size: 18),
          ],
        ),
      ),
      permanent
          ? _status('موثّق دائماً من الإدارة', color: AppColors.green)
          : active
          ? _status(
              'موثّق لحد ${_date(_n(v['until']).toInt())} (باقي $left يوم)',
              color: AppColors.green,
            )
          : v != null
          ? _status('انتهى توثيقك. تريد تجدده؟', color: AppColors.copper)
          : _status('حسابك مو موثّق'),
      permanent
          ? _btn('موثّق دائماً', null, gem: false)
          : _btn(
              vp == null
                  ? 'غير متاح هسه'
                  : '${active ? 'جدّد' : 'وثّق حسابي'} ${_ar(vp)}',
              vp == null ? null : _buyVerify,
            ),
    ]);
  }

  Widget _walletCard() => _card([
    _row(
      const Color(0xFF10B981),
      const AkIcon(Icons.account_balance_wallet_outlined),
      'تفعيل المحفظة',
      'مرة وحدة وتبقى لك للأبد',
      GemPrice(walletPrice),
    ),
    walletLocked
        ? _status('محفظتك مقفولة')
        : _status('محفظتك مفعّلة', color: AppColors.green),
    walletLocked
        ? _btn('فعّل المحفظة', _buyWallet)
        : _btn('مفعّلة', null, gem: false),
  ]);

  Widget _idCard() {
    final sn = '${user['studentNumber'] ?? ''}';
    final lp = len > 0 ? idPriceOf(cfg, len) : null;
    final good = idState == 'free' || idState == 'wait';
    return _card([
      _row(
        AppColors.copper,
        const Icon(Icons.tag),
        'ايدي مميز',
        'رقم قصير يصير رقمك بالتطبيق',
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'رقمك '),
                TextSpan(
                  text: sn.isEmpty ? '-' : sn,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          for (final l in idLengths)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: _seg(l),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        controller: idCtl,
        enabled: len > 0,
        keyboardType: TextInputType.number,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLength: len > 0 ? len : 8,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
        ],
        onChanged: (_) => _checkId(),
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: 4,
        ),
        decoration: InputDecoration(
          counterText: '',
          hintText: len > 0
              ? 'اكتب رقم من $len خانات'
              : 'اختار عدد الخانات فوق',
          hintStyle: const TextStyle(
            fontSize: 14,
            letterSpacing: 0,
            fontWeight: FontWeight.w400,
          ),
          filled: true,
          fillColor: AppColors.chip,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      if (idMsg.isNotEmpty)
        _status(idMsg, color: good ? AppColors.green : AppColors.red),
      _btn(
        lp == null ? 'اشتري الرقم' : 'اشتري الرقم ${_ar(lp)}',
        idOk ? _buyId : null,
      ),
    ]);
  }

  Widget _seg(int l) {
    final p = idPriceOf(cfg, l), on = len == l;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: p == null ? null : () => _pickLen(l),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: on ? _ink : AppColors.chip,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              '$l',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: on
                    ? Colors.white
                    : (p == null ? AppColors.muted : AppColors.text),
              ),
            ),
            Text(
              p == null ? 'غير متاح' : _ar(p),
              style: TextStyle(
                fontSize: 10.5,
                color: on ? _gold : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Refused implements Exception {}

/// A price in diamonds.
class GemPrice extends StatelessWidget {
  final num value;
  const GemPrice(this.value, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0x1A0E7490),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AkIcon(Icons.diamond, size: 14, color: Color(0xFF0E7490)),
        const SizedBox(width: 3),
        Text(
          _ar(value),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: Color(0xFF0E7490),
          ),
        ),
      ],
    ),
  );
}

/// The code a student got from the panel: GM-XXXX-XXXX-XXXX.
String? cleanGemCode(String s) {
  final c = s.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  return RegExp(r'^GM-[A-Z0-9-]{3,21}$').hasMatch(c) ? c : null;
}

class _TopupSheet extends StatefulWidget {
  final num gems;
  final void Function(num gems) onAdded;
  const _TopupSheet({required this.gems, required this.onAdded});

  @override
  State<_TopupSheet> createState() => _TopupSheetState();
}

class _TopupSheetState extends State<_TopupSheet> {
  final ctl = TextEditingController();
  bool busy = false;
  String msg = '';

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    final a = Auth.instance;
    final code = cleanGemCode(ctl.text);
    if (!a.signedIn || code == null) {
      setState(() => msg = 'الكود غير صحيح، تأكد من كتابته');
      return;
    }
    setState(() {
      busy = true;
      msg = '';
    });
    final path = 'gemCodes/$code';
    try {
      final d = await a.getAs(path);
      if (d is! Map) {
        msg = 'الكود غير موجود';
      } else if (d['used'] == true) {
        msg = 'هذا الكود مستخدم من قبل';
      } else {
        final gain = _n(d['gems']).round();
        if (gain < 1) {
          msg = 'الكود غير صالح';
        } else {
          final g = _n(await a.getAs('users/${a.uid}/gems'));
          final ok = await a.patchAs('', {
            '$path/used': true,
            '$path/usedBy': a.uid,
            '$path/usedAt': Points.instance.now(),
            'users/${a.uid}/gems': g + gain,
            'users/${a.uid}/gc': path,
          });
          if (ok) {
            widget.onAdded(g + gain);
            if (mounted) {
              final m = ScaffoldMessenger.of(context);
              Navigator.pop(context);
              m.showSnackBar(
                SnackBar(content: Text('انضاف ${_ar(gain)} ماس لحسابك')),
              );
            }
            return;
          }
          msg = 'ما تفعّل الكود. تأكد من النت أو إنه ما انستخدم';
        }
      }
    } catch (_) {
      msg = 'ما تفعّل الكود. تأكد من النت أو إنه ما انستخدم';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      20 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'اشحن الماس',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AkIcon(Icons.diamond, color: Color(0xFF0E7490), size: 26),
            const SizedBox(width: 6),
            Text(
              _ar(widget.gems),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        const Text(
          'رصيدك الحالي',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        const Text(
          'عندك كود ماس؟',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: ctl,
                textDirection: TextDirection.ltr,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: 'GM-XXXX-XXXX-XXXX',
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.chip,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => busy ? null : _redeem(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              onPressed: busy ? null : _redeem,
              child: Text(busy ? '...' : 'فعّل'),
            ),
          ],
        ),
        if (msg.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(msg, style: const TextStyle(color: AppColors.red)),
        ],
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Premium (website js/premium.js): bought with diamonds for the panel's days.
// ONE write takes the diamonds and grants premium/{uid} = { at, name, until };
// the database rules check the price and days against premCfg.
// ---------------------------------------------------------------------------

/// Is this premium record active now (no `until` = given for good by the panel).
bool premActiveOf(Object? p, int now) =>
    p is Map && (p['until'] is! num || (p['until'] as num) > now);

class PremiumPage extends StatefulWidget {
  const PremiumPage({super.key, this.sample});

  /// For tests: (user, premium, premCfg) without database reads.
  final (Map, Map?, Map)? sample;

  @override
  State<PremiumPage> createState() => _PremiumPageState();
}

class _PremiumPageState extends State<PremiumPage> {
  Map user = {}, cfg = {};
  Map? prem;
  bool loading = true, failed = false, busy = false;

  @override
  void initState() {
    super.initState();
    final s = widget.sample;
    if (s != null) {
      user = s.$1;
      prem = s.$2;
      cfg = s.$3;
      loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final a = Auth.instance;
    if (!a.signedIn) {
      // a visitor still sees what it gives and the price
      try {
        final c = await Rtdb.instance.get('premCfg');
        cfg = c is Map ? c : {};
      } catch (_) {}
      if (mounted) setState(() => loading = false);
      return;
    }
    unawaited(Points.instance.syncClock());
    try {
      final r = await Future.wait([
        a.getAs('users/${a.uid}'),
        Rtdb.instance.getFresh('premium/${a.uid}'),
        Rtdb.instance.get('premCfg').catchError((_) => null),
      ]);
      user = r[0] is Map ? r[0] as Map : {};
      prem = r[1] is Map ? r[1] as Map : null;
      cfg = r[2] is Map ? r[2] as Map : {};
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  int get _now => widget.sample != null
      ? DateTime.now().millisecondsSinceEpoch
      : Points.instance.now();
  int get price => _n(cfg['price']) > 0 ? _n(cfg['price']).round() : 0;
  int get days => _n(cfg['days']) > 0 ? _n(cfg['days']).round() : 30;
  bool featOn(String f) => !(cfg['f'] is Map && (cfg['f'] as Map)[f] == false);
  bool get active => premActiveOf(prem, _now);
  int get mult {
    final n = _n(cfg['mult']).round();
    return n >= 1 && n <= 3 ? n : 2;
  }

  void _toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _buy() async {
    final a = Auth.instance;
    if (busy || !a.signedIn || price <= 0) return;
    final cur = prem;
    if (cur != null && cur['until'] is! num) {
      return _toast('اشتراكك دائم من الإدارة');
    }
    final now = _now;
    final renew = cur != null && _n(cur['until']) > now;
    final base = renew ? _n(cur['until']).toInt() : now;
    final ok =
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            icon: const AkIcon(
              Icons.workspace_premium,
              color: Color(0xFFF59E0B),
              size: 40,
            ),
            title: Text('${renew ? 'تجدد' : 'تشترك بـ'} Premium؟'),
            content: Text(
              'تدفع ${_ar(price)} ماس، والاشتراك $days يوم (لحد ${_date(base + days * _day)})',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('تأكيد الدفع'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    setState(() => busy = true);
    try {
      final g = _n(await a.getAs('users/${a.uid}/gems'));
      if (g < price) {
        _toast('ماسك ما يكفي (${_ar(g)} من ${_ar(price)})');
        setState(() {
          user = {...user, 'gems': g};
          busy = false;
        });
        if (mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const GemsPage()),
          );
          if (mounted) unawaited(_load());
        }
        return;
      }
      final until = base + days * _day - 30000, t = _now;
      var nm = '${user['fullName'] ?? ''}'.trim();
      if (nm.isEmpty) nm = 'طالب';
      if (nm.length > 80) nm = nm.substring(0, 80);
      final p = {'at': t, 'name': nm, 'until': until};
      final done = await a.patchAs('', {
        'users/${a.uid}/gems': g - price,
        'premium/${a.uid}': p,
        'gemLog/${a.uid}/${newLogId()}': {'k': 'prem', 'g': price, 'at': t},
      });
      if (!done) {
        _toast('ما تمت العملية. تأكد إن الاشتراك مفعّل وإن الماس يكفي');
      } else {
        setState(() {
          user = {...user, 'gems': g - price};
          prem = p;
        });
        _toast(cur != null ? 'تم تجديد Premium' : 'صرت مشترك Premium');
        // the gold seal by my name, now
        unawaited(ModStore.instance.refresh());
      }
    } catch (_) {
      _toast('ما تمت العملية، حاول مرة ثانية');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : failed
          ? _plain(
              const EmptyState(
                icon: Icons.wifi_off,
                text: 'ما انحملت، تأكد من النت',
              ),
            )
          : _body(),
    );
  }

  bool get _guest => !Auth.instance.signedIn && widget.sample == null;

  Future<void> _login() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (mounted && Auth.instance.signedIn) {
      setState(() => loading = true);
      unawaited(_load());
    }
  }

  Widget _body() {
    final guest = _guest;
    final now = _now,
        p = prem,
        perm = active && p != null && p['until'] is! num;
    final status = active
        ? perm
              ? 'مشترك دائماً (من الإدارة)'
              : 'مشترك. باقي ${max(0, ((_n(p!['until']) - now) / _day).ceil())} يوم (لحد ${_date(_n(p['until']).toInt())})'
        : p != null && p['until'] is num
        ? 'انتهى اشتراكك. جدّد حتى ترجع المزايا'
        : 'ادرس أكثر، وخلي حسابك يلمع';
    final ready = price > 0;
    final pad = MediaQuery.paddingOf(context).top;
    final me = '${user['fullName'] ?? ''}'.trim();
    return ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(8, pad + 6, 16, 64),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.green, Color(0xFF0F3A24)],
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
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'الاشتراكات',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: 92,
                height: 92,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: premGold,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x73E2B04A),
                      blurRadius: 30,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Image.asset('assets/icons/premium.webp'),
              ),
              const SizedBox(height: 12),
              const Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'أكاديمي '),
                    TextSpan(
                      text: 'Premium',
                      style: TextStyle(color: Color(0xFFF3C75A)),
                    ),
                  ],
                ),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xD9FFFFFF),
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (featOn('badge'))
                  _feat(
                    icon: const GoldSeal(size: 34),
                    iconBg: const Color(0xFFFFF7E0),
                    title: 'علامة توثيق ذهبية',
                    text: 'جنب اسمك بكل مكان: حسابك، الأوائل، الرسائل',
                    side: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 80),
                          child: Text(
                            me.isEmpty ? 'اسمك' : me.split(' ').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const GoldSeal(size: 20),
                      ],
                    ),
                  ),
                if (featOn('mult'))
                  _feat(
                    icon: Image.asset('assets/icons/timer.webp', width: 34),
                    iconBg: AppColors.greenLight,
                    title: 'نقاط مضاعفة ×$mult',
                    text: 'من كل المؤقتات: غرفتي، شناشيل، مطر بغداد وكلهن',
                    side: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          '25 دقيقة',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                        Text(
                          '+${25 * mult} نقطة',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (ready && !perm) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFE2B04A),
                        width: 2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'السعر',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                            Row(
                              children: [
                                Text(
                                  _ar(price),
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Image.asset('assets/icons/gem.webp', width: 24),
                              ],
                            ),
                          ],
                        ),
                        const Spacer(),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'المدة',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.muted,
                              ),
                            ),
                            Text(
                              '${_ar(days)} يوم',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                GestureDetector(
                  onTap: guest
                      ? _login
                      : perm || !ready || busy
                      ? null
                      : _buy,
                  child: Opacity(
                    opacity: !guest && (perm || !ready || busy) ? .55 : 1,
                    child: Container(
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: premGold,
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x59C48A22),
                            blurRadius: 20,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: premInk,
                              ),
                            )
                          : Text(
                              guest
                                  ? 'سجّل دخولك حتى تشترك'
                                  : perm
                                  ? 'اشتراكك دائم'
                                  : !ready
                                  ? 'الاشتراك غير متاح هسه'
                                  : active
                                  ? 'جدّد الاشتراك'
                                  : 'اشترك هسه',
                              style: const TextStyle(
                                color: premInk,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (!guest)
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      const Text(
                        'تدفع بالماس، وإذا خلصت المدة ترجع المزايا للوضع العادي. رصيدك:',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      Text(
                        _ar(_n(user['gems'])),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Image.asset('assets/icons/gem.webp', width: 15),
                      GestureDetector(
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const GemsPage()),
                          );
                          if (mounted && widget.sample == null) {
                            unawaited(_load());
                          }
                        },
                        child: const Text(
                          'اشحن ماس',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.green,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _feat({
    required Widget icon,
    required Color iconBg,
    required String title,
    required String text,
    required Widget side,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: icon,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        side,
      ],
    ),
  );

  Widget _plain(Widget child) => Column(
    children: [
      SafeArea(
        bottom: false,
        child: Row(
          children: [
            IconButton(
              tooltip: 'رجوع',
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const Text(
              'الاشتراك المميز',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
          ],
        ),
      ),
      Expanded(child: child),
    ],
  );
}

class _Jewel extends CustomPainter {
  const _Jewel();

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    c.drawCircle(
      Offset(w / 2, h / 2),
      w * .5,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x558FE3D0), Color(0x008FE3D0)],
        ).createShader(Offset.zero & s),
    );
    final top = h * .28, mid = h * .44, bot = h * .86;
    final l = w * .14, r = w * .86, il = w * .32, ir = w * .68;
    void face(List<Offset> pts, Color col) =>
        c.drawPath(Path()..addPolygon(pts, true), Paint()..color = col);
    face([
      Offset(il, top),
      Offset(ir, top),
      Offset(r, mid),
      Offset(l, mid),
    ], const Color(0xFFBFF3E6));
    face([
      Offset(l, mid),
      Offset(w / 2, mid),
      Offset(w / 2, bot),
    ], const Color(0xFF5CC7AE));
    face([
      Offset(w / 2, mid),
      Offset(r, mid),
      Offset(w / 2, bot),
    ], const Color(0xFF2E9C83));
    face([
      Offset(il, top),
      Offset(w / 2, mid),
      Offset(l, mid),
    ], const Color(0xFF8FE3D0));
    face([
      Offset(ir, top),
      Offset(r, mid),
      Offset(w / 2, mid),
    ], const Color(0xFF6FD3BC));
    final st = Paint()
      ..color = Colors.white.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    c.drawPath(
      Path()..addPolygon([
        Offset(il, top),
        Offset(ir, top),
        Offset(r, mid),
        Offset(w / 2, bot),
        Offset(l, mid),
      ], true),
      st,
    );
    final sp = Paint()..color = Colors.white;
    c.drawCircle(Offset(w * .74, h * .2), 2.6, sp);
    c.drawCircle(Offset(w * .2, h * .74), 1.8, sp);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
