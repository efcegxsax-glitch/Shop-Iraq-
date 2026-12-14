import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/models.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'gems_page.dart';

// رصيدي: the student's wallet, same numbers as the website: the cash
// balance (users/{uid}/balance, in dollars; ≈ ×1325 dinar), the points
// (worth points ÷ shop/rate dinar, 10 by default), the diamonds, and the
// history in walletTransactions/{uid}. This page only reads; moving money
// (transfer, codes, swapping points) stays on the website for now, where
// the database rules check every step.

const _dollarIqd = 1325;
const _pointsOffers = [5000, 10000, 20000, 50000];

num _n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;
String _fmt(num v) => arabicNumber(v.round());

class WalletPage extends StatefulWidget {
  /// For tests: show these instead of loading.
  final Map? sampleUser;
  final List<Map>? sampleTxs;
  final num samplePrice;
  const WalletPage({
    super.key,
    this.sampleUser,
    this.sampleTxs,
    this.samplePrice = 0,
  });

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  Map user = {};
  List<Map> txs = [];
  num rate = 10;
  num walletPrice = 0;
  bool loading = true, failed = false, visible = true;

  @override
  void initState() {
    super.initState();
    if (widget.sampleUser != null) {
      user = widget.sampleUser!;
      txs = widget.sampleTxs ?? [];
      walletPrice = widget.samplePrice;
      loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    final a = Auth.instance;
    try {
      final r = await Future.wait([
        a.getAs('users/${a.uid}'),
        a.getAs('walletTransactions/${a.uid}').catchError((_) => null),
        Rtdb.instance.get('shop/rate'),
        Rtdb.instance.get('gemShop/cfg'),
      ]);
      user = r[0] is Map ? r[0] as Map : {};
      final t = r[1];
      txs = [
        if (t is Map)
          for (final v in t.values)
            if (v is Map) v,
      ]..sort((x, y) => _n(y['id']).compareTo(_n(x['id'])));
      rate = _n(r[2]) > 0 ? _n(r[2]) : 10;
      walletPrice = r[3] is Map ? _n((r[3] as Map)['wallet']) : 0;
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  int _ptsIqd(num p) => (p / rate).round();

  bool get _locked =>
      walletPrice > 0 && !(_n(user['wa']) > 0) && !(_n(user['balance']) > 0);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: AppBar(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.green,
      title: const Text('رصيدي', style: TextStyle(fontWeight: FontWeight.w800)),
      actions: [
        IconButton(
          tooltip: visible ? 'إخفاء الرصيد' : 'إظهار الرصيد',
          onPressed: () => setState(() => visible = !visible),
          icon: Icon(
            visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
        ),
      ],
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator(color: AppColors.green))
        : failed
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EmptyState(
                  icon: Icons.wifi_off,
                  text: 'ما كدرت أجيب رصيدك، تأكد من النت',
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                  ),
                  onPressed: _load,
                  child: const Text('جرّب مرة ثانية'),
                ),
              ],
            ),
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                  children: _locked ? _lockedView() : _walletView(),
                ),
              ),
            ),
          ),
  );

  String _hide(String s) => visible ? s : '••••';

  List<Widget> _walletView() {
    final balance = _n(user['balance']);
    final pts = _n(user['points']);
    final gems = _n(user['gems']);
    final balIqd = (balance * _dollarIqd).round();
    final ptsIqd = _ptsIqd(pts);
    final streak = _n(user['loginStreak']);
    final num? next = _pointsOffers.cast<num?>().firstWhere(
      (o) => o! > pts,
      orElse: () => null,
    );
    return [
      // the card
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.green, AppColors.greenDark, Color(0xFF0E3522)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x331C5B3A),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'محفظة الطالب',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  user['studentNumber'] == null
                      ? '—'
                      : '#${user['studentNumber']}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _hide('\$ ${balance.toStringAsFixed(2)}'),
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              '≈ ${_hide(_fmt(balIqd))} د.ع',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            Text(
              '${user['fullName'] ?? 'الطالب'}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      // the split
      Row(
        children: [
          _split(
            'الرصيد',
            '${_hide(_fmt(balIqd))} د.ع',
            Icons.payments_outlined,
          ),
          _split(
            'النقاط',
            '${_hide(_fmt(pts))} نقطة',
            Icons.star_outline,
            sub: '≈ ${_hide(_fmt(ptsIqd))} د.ع',
          ),
          _split('الماس', _hide(_fmt(gems)), Icons.diamond_outlined),
        ],
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.greenLight,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Text(
              'المجموع',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            Text(
              '${_hide(_fmt(balIqd + ptsIqd))} د.ع',
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      // points
      Container(
        padding: const EdgeInsets.all(14),
        decoration: cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.star_rounded, color: AppColors.copper),
                const SizedBox(width: 6),
                Text(
                  '${_fmt(pts)} نقطة',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                const Spacer(),
                if (streak > 0)
                  Text(
                    '🔥 ${arabicDigits(streak.toInt())} يوم',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '≈ ${_fmt(ptsIqd)} د.ع · كل ${_fmt(10000)} نقطة = ${_fmt(_ptsIqd(10000))} د.ع',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: next == null
                    ? 1
                    : (pts / next).clamp(0.03, 1).toDouble(),
                minHeight: 8,
                color: AppColors.copper,
                backgroundColor: AppColors.chip,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              next == null
                  ? 'نقاطك تكفي لأكبر عرض بمتجر النقاط — استبدلها الآن'
                  : 'باقي ${_fmt(next - pts)} نقطة وتقدر تستبدلها بـ ${_fmt(_ptsIqd(next))} د.ع',
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      // the money actions stay on the website for now
      Row(
        children: [
          _action(Icons.send_outlined, 'تحويل'),
          _action(Icons.confirmation_number_outlined, 'شحن بكود'),
          _action(Icons.swap_horiz, 'استبدال النقاط'),
        ],
      ),
      const SizedBox(height: 6),
      const Text(
        'تحويل الرصيد والأكواد واستبدال النقاط تنفتح من الموقع بنفس حسابك، لحد ما نحولها.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.muted, fontSize: 12),
      ),
      const SizedBox(height: 18),
      const Text(
        'سجل المعاملات',
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
      const SizedBox(height: 8),
      if (txs.isEmpty)
        const EmptyState(
          icon: Icons.receipt_long_outlined,
          text: 'لا توجد معاملات بعد — أول إيداع أو استبدال نقاط راح يظهر هنا',
        ),
      for (final t in txs) _txRow(t),
    ];
  }

  Widget _split(String label, String value, IconData icon, {String? sub}) =>
      Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: cardDecoration(radius: 14),
          child: Column(
            children: [
              Icon(icon, color: AppColors.green, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              FittedBox(
                child: Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (sub != null)
                FittedBox(
                  child: Text(
                    sub,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _action(IconData icon, String label) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: OutlinedButton(
        onPressed: () => openLink(context, legacySiteUrl, title: 'رصيدي'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.green,
          side: const BorderSide(color: AppColors.border),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Column(
          children: [
            Icon(icon),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _txRow(Map t) {
    final out = t['isNegative'] == true;
    final c = out ? AppColors.red : AppColors.green;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(radius: 14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: c.withValues(alpha: .12),
            child: Icon(
              out ? Icons.north_east : Icons.south_west,
              color: c,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t['title'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${t['date'] ?? ''}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            _hide('${t['amount'] ?? ''}'),
            textDirection: TextDirection.ltr,
            style: TextStyle(color: c, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  List<Widget> _lockedView() {
    final have = _n(user['gems']);
    final miss = (walletPrice - have).clamp(0, walletPrice);
    return [
      const SizedBox(height: 20),
      const Icon(Icons.lock_outline, size: 54, color: AppColors.green),
      const SizedBox(height: 10),
      const Text(
        'افتح محفظتك',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
      ),
      const Text(
        'فعّلها بالماس وتصير لك محفظة كاملة',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 16),
      for (final p in const [
        'حوّل رصيد لأصدقائك',
        'عبّي رصيدك بالأكواد',
        'بدّل نقاطك برصيد',
        'مرة وحدة وتبقى لك للأبد',
      ])
        ListTile(
          dense: true,
          leading: const Icon(
            Icons.check_circle_outline,
            color: AppColors.green,
          ),
          title: Text(p),
        ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: cardDecoration(),
        child: Column(
          children: [
            Row(
              children: [
                const Text('سعر التفعيل'),
                const Spacer(),
                Text(
                  '💎 ${_fmt(walletPrice)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: walletPrice == 0
                  ? 1
                  : (have / walletPrice).clamp(0, 1).toDouble(),
              color: AppColors.copper,
              backgroundColor: AppColors.chip,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text('رصيدك 💎 ${_fmt(have)}'),
                const Spacer(),
                Text(
                  miss > 0 ? 'ناقصك ${_fmt(miss)}' : 'يكفي',
                  style: TextStyle(
                    color: miss > 0 ? AppColors.red : AppColors.green,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.green,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: () async {
          await Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const GemsPage()));
          if (widget.sampleUser == null) _load();
        },
        child: Text(miss > 0 ? 'اشحن الماس' : 'فعّل المحفظة'),
      ),
    ];
  }
}
