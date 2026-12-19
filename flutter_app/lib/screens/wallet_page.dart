import 'dart:math' as math;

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

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: loading
        ? const Center(child: CircularProgressIndicator(color: AppColors.green))
        : failed
        ? SafeArea(
            child: Column(
              children: [
                _bar(dark: false),
                Expanded(
                  child: Center(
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
                  ),
                ),
              ],
            ),
          )
        : RefreshIndicator(
            onRefresh: _load,
            child: _locked ? _lockedView() : _walletView(),
          ),
  );

  Widget _bar({required bool dark}) {
    final fg = dark ? Colors.white : AppColors.green;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'رجوع',
            color: fg,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Text(
              'رصيدي',
              style: TextStyle(
                color: fg,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            tooltip: visible ? 'إخفاء الرصيد' : 'إظهار الرصيد',
            color: fg,
            onPressed: () => setState(() => visible = !visible),
            icon: Icon(
              visible
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ],
      ),
    );
  }

  String _hide(String s) => visible ? s : '••••';

  Widget _walletView() {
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
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        // the vault: a deep green top, the balance in the middle
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.greenDark, _ink],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                const Positioned.fill(child: CustomPaint(painter: _Rings())),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      children: [
                        _bar(dark: true),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.account_balance_wallet_rounded,
                                color: _gold,
                                size: 15,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'محفظة الطالب',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                user['studentNumber'] == null
                                    ? '—'
                                    : '#${user['studentNumber']}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: _gold,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: FittedBox(
                            child: Text(
                              _hide('\$ ${balance.toStringAsFixed(2)}'),
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 44,
                                fontWeight: FontWeight.w900,
                                letterSpacing: .5,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          '≈ ${_hide(_fmt(balIqd))} د.ع',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${user['fullName'] ?? 'الطالب'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 18),
                        // the money actions stay on the website for now
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              _action(Icons.north_east_rounded, 'تحويل'),
                              _action(Icons.qr_code_rounded, 'شحن بكود'),
                              _action(
                                Icons.currency_exchange_rounded,
                                'استبدال النقاط',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            'تحويل الرصيد والأكواد واستبدال النقاط تنفتح من الموقع بنفس حسابك، لحد ما نحولها.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // the split: one bar for what the student owns, floating up
        Transform.translate(
          offset: const Offset(0, -26),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _mix(balIqd, ptsIqd, pts, gems),
                    const SizedBox(height: 14),
                    _points(pts, ptsIqd, streak, next),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Icon(
                          Icons.receipt_long_rounded,
                          color: AppColors.copper,
                          size: 20,
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'سجل المعاملات',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        if (txs.isNotEmpty)
                          Text(
                            arabicDigits(txs.length),
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (txs.isEmpty)
                      const EmptyState(
                        icon: Icons.receipt_long_outlined,
                        text: 'لا توجد معاملات بعد — أول إيداع أو استبدال نقاط راح يظهر هنا',
                      )
                    else
                      _statement(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _action(IconData icon, String label) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => openLink(context, legacySiteUrl, title: 'رصيدي'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .1),
                border: Border.all(color: _gold.withValues(alpha: .6)),
              ),
              child: Icon(icon, color: _gold, size: 22),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
  );

  // what the student owns, as one coloured bar
  Widget _mix(int balIqd, int ptsIqd, num pts, num gems) {
    final total = balIqd + ptsIqd;
    final bf = total == 0 ? .5 : balIqd / total;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22154A2F),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'المجموع',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Flexible(
                child: FittedBox(
                  child: Text(
                    '${_hide(_fmt(balIqd + ptsIqd))} د.ع',
                    style: const TextStyle(
                      color: AppColors.green,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: (bf * 1000).round().clamp(1, 999),
                    child: Container(color: AppColors.green),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    flex: ((1 - bf) * 1000).round().clamp(1, 999),
                    child: Container(color: AppColors.copper),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _split(
                'الرصيد',
                '${_hide(_fmt(balIqd))} د.ع',
                Icons.payments_rounded,
                AppColors.green,
              ),
              _split(
                'النقاط',
                '${_hide(_fmt(pts))} نقطة',
                Icons.star_rounded,
                AppColors.copper,
                sub: '≈ ${_hide(_fmt(ptsIqd))} د.ع',
              ),
              _split(
                'الماس',
                _hide(_fmt(gems)),
                Icons.diamond_rounded,
                const Color(0xFF3A7BD5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _split(
    String label,
    String value,
    IconData icon,
    Color c, {
    String? sub,
  }) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: c, size: 15),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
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
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ),
        ],
      ),
    ),
  );

  // the points as a road with the swap offers as stops on it
  Widget _points(num pts, int ptsIqd, num streak, num? next) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.copperLight,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: const BoxDecoration(
                color: AppColors.copper,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.star_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_fmt(pts)} نقطة',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
              ),
            ),
            if (streak > 0)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '🔥 ${arabicDigits(streak.toInt())} يوم',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '≈ ${_fmt(ptsIqd)} د.ع · كل ${_fmt(10000)} نقطة = ${_fmt(_ptsIqd(10000))} د.ع',
          style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < _pointsOffers.length; i++) ...[
              if (i > 0)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value:
                            ((pts - _pointsOffers[i - 1]) /
                                    (_pointsOffers[i] - _pointsOffers[i - 1]))
                                .clamp(0, 1)
                                .toDouble(),
                        minHeight: 5,
                        color: AppColors.copper,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                ),
              SizedBox(
                width: 46,
                child: Column(
                  children: [
                    Container(
                      width: 23,
                      height: 23,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: pts >= _pointsOffers[i]
                            ? AppColors.copper
                            : Colors.white,
                        border: Border.all(color: AppColors.copper, width: 2),
                      ),
                      child: pts >= _pointsOffers[i]
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 13,
                            )
                          : null,
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      child: Text(
                        _fmt(_pointsOffers[i]),
                        style: TextStyle(
                          color: pts >= _pointsOffers[i]
                              ? AppColors.copper
                              : AppColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    FittedBox(
                      child: Text(
                        '${_fmt(_ptsIqd(_pointsOffers[i]))} د.ع',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 9.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(
              next == null ? Icons.celebration_rounded : Icons.flag_rounded,
              color: AppColors.copper,
              size: 16,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                next == null
                    ? 'نقاطك تكفي لأكبر عرض بمتجر النقاط — استبدلها الآن'
                    : 'باقي ${_fmt(next - pts)} نقطة وتقدر تستبدلها بـ ${_fmt(_ptsIqd(next))} د.ع',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  // the history as one paper statement
  Widget _statement() => Container(
    decoration: cardDecoration(radius: 20),
    child: Column(
      children: [
        for (var i = 0; i < txs.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: 62, end: 14),
              child: Divider(height: 1, color: AppColors.border),
            ),
          _txRow(txs[i]),
        ],
      ],
    ),
  );

  Widget _txRow(Map t) {
    final out = t['isNegative'] == true;
    final c = out ? AppColors.red : AppColors.green;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Icon(
                out ? Icons.north_east_rounded : Icons.south_west_rounded,
                color: c,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t['title'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: c.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _hide('${t['amount'] ?? ''}'),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // a closed vault door that opens with diamonds
  Widget _lockedView() {
    final have = _n(user['gems']);
    final miss = (walletPrice - have).clamp(0, walletPrice);
    final f = walletPrice == 0 ? 1.0 : (have / walletPrice).clamp(0, 1);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.greenDark, _ink],
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _bar(dark: true),
                SizedBox(
                  width: 170,
                  height: 170,
                  child: CustomPaint(
                    painter: _Vault(f.toDouble()),
                    child: const Center(
                      child: Icon(Icons.lock_rounded, size: 50, color: _gold),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'افتح محفظتك',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'فعّلها بالماس وتصير لك محفظة كاملة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 26),
              ],
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.1,
                    children: [
                      for (final (i, p) in const [
                        (Icons.north_east_rounded, 'حوّل رصيد لأصدقائك'),
                        (Icons.qr_code_rounded, 'عبّي رصيدك بالأكواد'),
                        (Icons.currency_exchange_rounded, 'بدّل نقاطك برصيد'),
                        (
                          Icons.all_inclusive_rounded,
                          'مرة وحدة وتبقى لك للأبد',
                        ),
                      ])
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: cardDecoration(radius: 16),
                          child: Row(
                            children: [
                              Icon(i, color: AppColors.green, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  p,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.copperLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Text(
                              'سعر التفعيل',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const Spacer(),
                            Text(
                              '💎 ${_fmt(walletPrice)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: f.toDouble(),
                            minHeight: 9,
                            color: AppColors.copper,
                            backgroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text('رصيدك 💎 ${_fmt(have)}'),
                            const Spacer(),
                            Text(
                              miss > 0 ? 'ناقصك ${_fmt(miss)}' : 'يكفي',
                              style: TextStyle(
                                color: miss > 0
                                    ? AppColors.red
                                    : AppColors.green,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const GemsPage()),
                      );
                      if (widget.sampleUser == null) _load();
                    },
                    icon: Icon(
                      miss > 0
                          ? Icons.diamond_rounded
                          : Icons.lock_open_rounded,
                    ),
                    label: Text(
                      miss > 0 ? 'اشحن الماس' : 'فعّل المحفظة',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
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

// soft gold rings behind the balance
class _Rings extends CustomPainter {
  const _Rings();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final c = Offset(size.width / 2, size.height * .38);
    for (var i = 1; i <= 6; i++) {
      p.color = const Color(0xFFE9C987).withValues(alpha: .09 - i * .012);
      canvas.drawCircle(c, 50.0 + i * 38, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// a round vault door; the gold arc is how many diamonds are there
class _Vault extends CustomPainter {
  final double f;
  const _Vault(this.f);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    canvas.drawCircle(c, r, Paint()..color = const Color(0x22FFFFFF));
    canvas.drawCircle(
      c,
      r * .72,
      Paint()
        ..color = const Color(0x18FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final tick = Paint()
      ..color = const Color(0x55E9C987)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 24; i++) {
      final a = i * 3.14159 * 2 / 24;
      final d = Offset(_cos(a), _sin(a));
      canvas.drawLine(c + d * (r * .78), c + d * (r * .86), tick);
    }
    final ring = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      ring,
      -3.14159 / 2,
      3.14159 * 2,
      false,
      Paint()
        ..color = const Color(0x22E9C987)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );
    canvas.drawArc(
      ring,
      -3.14159 / 2,
      3.14159 * 2 * f,
      false,
      Paint()
        ..color = const Color(0xFFE9C987)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 8,
    );
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(covariant _Vault old) => old.f != f;
}
