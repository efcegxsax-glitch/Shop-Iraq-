import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/money.dart';
import '../widgets/common.dart';

// مصاريفي: wallets, income and expenses, a monthly budget, a daily
// allowance, goals and reports. Same data as the website (data/money.dart).

Color _hex(String? s) {
  final v = int.tryParse((s ?? '').replaceFirst('#', ''), radix: 16);
  return v == null ? AppColors.green : Color(0xFF000000 | v);
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

class _Coins extends CustomPainter {
  const _Coins();
  @override
  void paint(Canvas c, Size s) {
    final f = Paint()..color = _gold.withValues(alpha: .16);
    final st = Paint()
      ..color = _gold.withValues(alpha: .3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    // coin stack on the left
    final x = s.width * .1, base = s.height * .62;
    for (var i = 0; i < 4; i++) {
      final r = Rect.fromCenter(
        center: Offset(x, base - i * 9),
        width: 46,
        height: 15,
      );
      c.drawOval(r, f);
      c.drawOval(r, st);
    }
    // rising line
    final p = Path()..moveTo(s.width * .02, s.height * .95);
    final pts = [.12, .78, .22, .86, .34, .66, .46, .74, .6, .5, .72, .58];
    for (var i = 0; i < pts.length; i += 2) {
      p.lineTo(s.width * pts[i] + s.width * .2, s.height * pts[i + 1]);
    }
    c.drawPath(
      p,
      Paint()
        ..color = _gold.withValues(alpha: .22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    c.drawCircle(
      Offset(s.width * .92, s.height * .2),
      30,
      Paint()..color = Colors.white.withValues(alpha: .05),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

num _n(dynamic v) => v is num ? v : num.tryParse('$v') ?? 0;

const _dayNames = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

class _MoneyInput extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue o, TextEditingValue n) {
    final v = parseMoney(n.text).floor();
    final t = v == 0 ? '' : fmtMoney(v);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

class MoneyPage extends StatefulWidget {
  /// For tests: start with this data instead of the saved one.
  final MoneyData? sample;
  const MoneyPage({super.key, this.sample});

  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  MoneyData? d;
  bool ready = false, hide = false;
  int tab = 0;
  String ym = ymOf(DateTime.now());
  String filter = '', query = '';
  final store = MoneyStore.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.sample != null) {
      d = widget.sample;
      setState(() => ready = true);
      return;
    }
    d = await store.load();
    if (d != null && d!.applyRecurring()) await store.save(d!);
    setState(() => ready = true);
    final c = await store.pull(d);
    if (c != null && mounted) setState(() => d = c);
  }

  Future<void> _save() async {
    setState(() {});
    if (widget.sample == null) await store.save(d!);
  }

  void _toast(String t, {VoidCallback? undo}) {
    final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(t),
        action: undo == null
            ? null
            : SnackBarAction(label: 'تراجع', onPressed: undo),
      ),
    );
  }

  String _h(String s) => hide ? '••••' : s;

  @override
  Widget build(BuildContext context) {
    const tabs = [
      (Icons.dashboard_outlined, 'الرئيسية'),
      (Icons.receipt_long_outlined, 'الحركات'),
      (Icons.speed, 'الميزانية'),
      (Icons.flag_outlined, 'الأهداف'),
      (Icons.pie_chart_outline, 'تقارير'),
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      floatingActionButton: d == null
          ? null
          : FloatingActionButton(
              tooltip: 'إضافة حركة',
              backgroundColor: _gold,
              foregroundColor: _ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              onPressed: () => _txSheet(type: 'e'),
              child: const AkIcon(Icons.add_rounded, size: 30),
            ),
      bottomNavigationBar: d == null
          ? null
          : SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _ink,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x330E3522),
                          blurRadius: 18,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => setState(() {
                                tab = i;
                                ym = ymOf(DateTime.now());
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tab == i
                                            ? _gold
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        tabs[i].$1,
                                        size: 21,
                                        color: tab == i ? _ink : Colors.white60,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      tabs[i].$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: tab == i
                                            ? _gold
                                            : Colors.white60,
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
                ),
              ),
            ),
      body: !ready
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : d == null
          ? _setup()
          : ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                _top(),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: switch (tab) {
                          1 => _txTab(),
                          2 => _budTab(),
                          3 => _goalsTab(),
                          4 => _repTab(),
                          _ => _home(),
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // ---------------------------------------------------------------- header
  Widget _topBar({bool actions = true}) => Row(
    children: [
      IconButton(
        tooltip: 'رجوع',
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
      ),
      const Expanded(
        child: Text(
          'مصاريفي',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      if (actions) ...[
        IconButton(
          tooltip: 'إخفاء الأرقام',
          onPressed: () => setState(() => hide = !hide),
          icon: Icon(
            hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            color: Colors.white,
          ),
        ),
        IconButton(
          tooltip: 'مسح كل بياناتي',
          onPressed: _reset,
          icon: const AkIcon(Icons.delete_outline, color: Colors.white70),
        ),
      ],
    ],
  );

  Widget _topBox(Widget child) => Container(
    padding: EdgeInsets.fromLTRB(
      6,
      MediaQuery.paddingOf(context).top + 6,
      6,
      20,
    ),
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
        const Positioned.fill(child: CustomPaint(painter: _Coins())),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: child,
          ),
        ),
      ],
    ),
  );

  Widget _top() {
    final p = d!.plan();
    final s = d!.monthStats(ymOf(DateTime.now()));
    const titles = ['الرئيسية', 'الحركات', 'الميزانية', 'الأهداف', 'تقارير'];
    return _topBox(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _topBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: tab != 0
                ? Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _gold,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          titles[tab],
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Flexible(
                        child: Text(
                          'رصيدك ${_h(fmtMoney(p.bal))}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'رصيدك الكلي',
                        style: TextStyle(color: Colors.white70),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          '${_h(fmtMoney(p.bal))} د.ع',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _heroStat(
                              Icons.south_west,
                              'دخل الشهر',
                              _h(fmtMoney(s.inc)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _heroStat(
                              Icons.north_east,
                              'مصروف الشهر',
                              _h(fmtMoney(s.exp)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- setup
  final _s1 = TextEditingController(),
      _s2 = TextEditingController(text: 'كاش'),
      _s4 = TextEditingController();
  DateTime? _sNext;

  Widget _setup() => ListView(
    padding: const EdgeInsets.only(bottom: 24),
    children: [
      _topBox(_topBar(actions: false)),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _setupBody(),
            ),
          ),
        ),
      ),
    ],
  );

  List<Widget> _setupBody() => [
    _hero(
      'أهلاً بيك بمصاريفي',
      'دخّل شكد فلوسك هسه، وبعدها سجّل كل دخل ومصروف. أحسبلك شكد تصرف باليوم وشكد تكفيك، والمعلم يراقب ويكلك إذا زاد صرفك.',
    ),
    const SizedBox(height: 14),
    _label('شكد فلوسك هسه؟ (بالدينار)'),
    _moneyField(_s1, big: true),
    _chips([
      for (final v in [10000, 25000, 50000, 100000, 250000])
        (fmtMoney(v), false, () => setState(() => _s1.text = fmtMoney(v))),
    ]),
    _label('اسم المحفظة'),
    TextField(controller: _s2, maxLength: 20, decoration: _dec()),
    _label('متى يجيك المصروف الجاي؟ (اختياري)'),
    OutlinedButton.icon(
      onPressed: () async {
        final v = await _pickDate(_sNext, future: true);
        if (v != null) setState(() => _sNext = v);
      },
      icon: const Icon(Icons.event),
      label: Text(_sNext == null ? 'اختار تاريخ' : ymd(_sNext!)),
    ),
    _label('ميزانيتك الشهرية (اختياري)'),
    _moneyField(_s4, hint: 'مثلاً 150,000'),
    const SizedBox(height: 16),
    _go('ابدأ', Icons.rocket_launch_outlined, () async {
      final x = MoneyData.blank();
      x.wallets.first['n'] = _s2.text.trim().isEmpty ? 'كاش' : _s2.text.trim();
      x.wallets.first['b'] = max<num>(0, parseMoney(_s1.text)).floor();
      if (_sNext != null && dayDiff(DateTime.now(), _sNext!) >= 1) {
        x.nextIncome = ymd(_sNext!);
      }
      x.budget['t'] = max<num>(0, parseMoney(_s4.text)).floor();
      d = x;
      await _save();
      _toast('تم، ابدأ سجّل مصاريفك');
    }),
  ];

  // ---------------------------------------------------------------- home
  List<Widget> _home() {
    final p = d!.plan();
    final s = d!.monthStats(ymOf(DateTime.now()));
    final over = p.sp > p.base && p.base > 0;
    final risky = p.bal <= 0 || (p.runway != null && p.runway! < p.days);
    final pct = p.base > 0 ? p.sp / p.base : (p.sp > 0 ? 1 : 0);
    final recent = [...d!.tx]..sort((a, b) => _n(b['d']).compareTo(_n(a['d'])));
    return [
      // wallets
      SizedBox(
        height: 70,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final w in d!.wallets)
              _walletChip(
                w['n'],
                _h(fmtMoney(d!.walletBal(w))),
                _hex(w['c']),
                () => _walletSheet(w),
              ),
            _walletChip(
              'محفظة',
              '+',
              AppColors.muted,
              () => _walletSheet(null),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      // daily plan
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: risky
              ? const Color(0xFFB91C1C)
              : over
              ? AppColors.copper
              : _ink,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              height: 84,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: pct.clamp(0, 1).toDouble(),
                      strokeWidth: 8,
                      color: over ? const Color(0xFFFCA5A5) : _gold,
                      backgroundColor: Colors.white24,
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _h(shortMoney(max<num>(0, p.base - p.sp))),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text(
                        'باقي اليوم',
                        style: TextStyle(color: Colors.white70, fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Tajawal',
                  height: 1.6,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تصرف باليوم ${_h(fmtMoney(p.base))}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      'فلوسك تكفيك ${_h(p.runway == null
                          ? '—'
                          : p.runway! > 365
                          ? '+365'
                          : '${p.runway}')} يوم بمعدل صرفك',
                    ),
                    Text(
                      'باقي ${p.days} يوم للمصروف الجاي${p.custom ? '' : ' (آخر الشهر)'}',
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: _nextSheet,
                      child: Text(
                        p.custom
                            ? 'غيّر موعد المصروف'
                            : 'حدد موعد المصروف الجاي',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          _act(
            'مصروف',
            Icons.remove,
            const Color(0xFFDC2626),
            () => _txSheet(type: 'e'),
          ),
          _act(
            'دخل',
            Icons.add,
            const Color(0xFF16A34A),
            () => _txSheet(type: 'i'),
          ),
          _act(
            'تحويل',
            Icons.swap_horiz,
            const Color(0xFF2563EB),
            () => _txSheet(type: 'm'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _card('المعلم يراقب مصاريفك', [
        for (final i in d!.insights().take(4)) _insight(i.k, i.t),
      ], icon: Icons.school_outlined),
      if (d!.budgetTotal > 0) _budBar(s.exp),
      _card(
        'آخر الحركات',
        recent.isEmpty
            ? [_empty('ماكو حركات بعد. اضغط + وسجّل أول مصروف.')]
            : [for (final t in recent.take(5)) _row(t)],
        action: ('الكل', () => setState(() => tab = 1)),
      ),
    ];
  }

  Widget _heroStat(IconData i, String l, String v) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white24),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: const BoxDecoration(color: _gold, shape: BoxShape.circle),
          child: AkIcon(i, color: _ink, size: 15),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  v,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _walletChip(String? name, String bal, Color c, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: AkIcon(
                      bal == '+'
                          ? Icons.add_rounded
                          : Icons.account_balance_wallet_outlined,
                      color: c,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name ?? '',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                      if (bal != '+')
                        Text(
                          bal,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _insight(String k, String t) {
    final (IconData ic, Color c) = switch (k) {
      'bad' => (Icons.error_outline, const Color(0xFFDC2626)),
      'warn' => (Icons.warning_amber_rounded, const Color(0xFFD97706)),
      'ok' => (Icons.check_circle_outline, const Color(0xFF16A34A)),
      _ => (Icons.lightbulb_outline, AppColors.copper),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AkIcon(ic, color: c, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(height: 1.5))),
        ],
      ),
    );
  }

  Widget _budBar(num exp) {
    final b = d!.budgetTotal, p = exp / b;
    final c = p >= 1
        ? const Color(0xFFDC2626)
        : p >= .8
        ? const Color(0xFFF59E0B)
        : const Color(0xFF0D9488);
    return _card('ميزانية ${moneyMonths[DateTime.now().month - 1]}', [
      Text(
        _h('${fmtMoney(exp)} من ${fmtMoney(b)}'),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      _bar(p, c),
      const SizedBox(height: 6),
      Text(
        p >= 1
            ? 'تجاوزت الميزانية بـ ${_h(fmtMoney(exp - b))}'
            : 'باقي ${_h(fmtMoney(b - exp))}',
        style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
      ),
    ]);
  }

  Widget _row(Map t) {
    final Cat c;
    String title, sub, sign;
    Color amt;
    final w = d!.walletById('${t['w']}');
    if (t['t'] == 'm') {
      c = ('m', '', 0xFF2563EB);
      title = 'تحويل';
      sub = '${w?['n'] ?? '؟'} ← ${d!.walletById('${t['w2']}')?['n'] ?? '؟'}';
      sign = '';
      amt = const Color(0xFF2563EB);
    } else if (t['t'] == 'g') {
      Map? g;
      for (final x in d!.goals) {
        if (x['id'] == t['g']) g = x;
      }
      c = ('g', '', 0xFF0F766E);
      final back = _n(t['a']) < 0;
      title =
          '${back ? 'سحب من هدف' : 'ادخار'}${g != null ? ': ${g['n']}' : ''}';
      sub = '${w?['n'] ?? ''}';
      sign = back ? '+' : '-';
      amt = back ? const Color(0xFF16A34A) : const Color(0xFF2563EB);
    } else {
      c = catOf('${t['c']}');
      final note = '${t['n'] ?? ''}';
      title = note.isEmpty ? c.$2 : note;
      sub = '${note.isEmpty ? '' : '${c.$2} · '}${w?['n'] ?? ''}';
      sign = t['t'] == 'i' ? '+' : '-';
      amt = t['t'] == 'i' ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
    }
    return InkWell(
      onTap: () {
        if (t['t'] == 'g') {
          _toast('هذي حركة ادخار. عدّلها من تبويب الأهداف');
        } else {
          _txSheet(edit: t);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: Color(c.$3).withValues(alpha: .14),
              child: Icon(
                t['t'] == 'm'
                    ? Icons.swap_horiz
                    : t['t'] == 'g'
                    ? Icons.savings_outlined
                    : t['t'] == 'i'
                    ? Icons.south_west
                    : Icons.north_east,
                size: 18,
                color: Color(c.$3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              _h('$sign${fmtMoney(_n(t['a']).abs())}'),
              textDirection: TextDirection.ltr,
              style: TextStyle(color: amt, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- movements
  Widget _monthNav() {
    final now = ymOf(DateTime.now());
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'الشهر السابق',
          onPressed: () => setState(() => ym = shiftYm(ym, -1)),
          icon: const Icon(Icons.chevron_right),
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              monthName(ym),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
        ),
        IconButton(
          tooltip: 'الشهر التالي',
          onPressed: ym.compareTo(now) >= 0
              ? null
              : () => setState(() => ym = shiftYm(ym, 1)),
          icon: const Icon(Icons.chevron_left),
        ),
      ],
    );
  }

  List<Widget> _txTab() {
    final s = d!.monthStats(ym);
    final list = d!.inMonth(ym).where((t) {
      if (filter == 'm'
          ? !(t['t'] == 'm' || t['t'] == 'g')
          : filter.isNotEmpty && t['t'] != filter) {
        return false;
      }
      if (query.isNotEmpty) {
        final c = t['t'] == 'e' || t['t'] == 'i' ? catOf('${t['c']}').$2 : '';
        if (!'${t['n'] ?? ''} $c'.contains(query)) return false;
      }
      return true;
    }).toList()..sort((a, b) => _n(b['d']).compareTo(_n(a['d'])));
    final days = <String, List<Map>>{};
    for (final t in list) {
      (days[ymd(_n(t['d']))] ??= []).add(t);
    }
    return [
      _monthNav(),
      Row(
        children: [
          _kpi('دخل', _h(fmtMoney(s.inc)), const Color(0xFF16A34A)),
          _kpi('مصروف', _h(fmtMoney(s.exp)), const Color(0xFFDC2626)),
          _kpi('الصافي', _h(fmtMoney(s.inc - s.exp)), AppColors.text),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        decoration: _dec(hint: 'دور بالملاحظات أو النوع', icon: Icons.search),
        onChanged: (v) => setState(() => query = v.trim()),
      ),
      _chips([
        for (final f in const [
          ('', 'الكل'),
          ('e', 'مصروف'),
          ('i', 'دخل'),
          ('m', 'تحويل وادخار'),
        ])
          (f.$2, filter == f.$1, () => setState(() => filter = f.$1)),
      ]),
      _card(null, [
        if (days.isEmpty) _empty('ماكو حركات بهذا الشهر.'),
        for (final k in days.keys) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 2),
            child: Row(
              children: [
                Text(
                  k == todayStr()
                      ? 'اليوم'
                      : '${_dayNames[parseYmd(k)!.weekday - 1]} ${parseYmd(k)!.day}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted,
                  ),
                ),
                const Spacer(),
                if (!hide)
                  Builder(
                    builder: (_) {
                      final tot = days[k]!.fold<num>(
                        0,
                        (s, t) =>
                            s +
                            (t['t'] == 'e'
                                ? -_n(t['a'])
                                : t['t'] == 'i'
                                ? _n(t['a'])
                                : 0),
                      );
                      return Text(
                        '${tot > 0 ? '+' : ''}${fmtMoney(tot)}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          for (final t in days[k]!) _row(t),
        ],
      ]),
    ];
  }

  Widget _kpi(String l, String v, Color c) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: cardDecoration(radius: 14),
      child: Column(
        children: [
          Text(l, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          FittedBox(
            child: Text(
              v,
              style: TextStyle(color: c, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );

  // ---------------------------------------------------------------- add / edit
  Future<void> _txSheet({String type = 'e', Map? edit}) async {
    final x = d!;
    var t = edit != null ? '${edit['t']}' : type;
    var c = edit != null
        ? '${edit['c'] ?? 'food'}'
        : (t == 'i' ? 'allow' : 'food');
    var w = edit != null ? '${edit['w']}' : '${x.wallets.first['id']}';
    var w2 = edit != null && edit['w2'] != null
        ? '${edit['w2']}'
        : '${x.wallets.length > 1 ? x.wallets[1]['id'] : x.wallets.first['id']}';
    var day = edit != null ? ymd(_n(edit['d'])) : todayStr();
    var rep = false;
    final amount = TextEditingController(
      text: edit != null ? fmtMoney(_n(edit['a'])) : '',
    );
    final note = TextEditingController(
      text: edit != null ? '${edit['n'] ?? ''}' : '',
    );
    final yst = ymd(DateTime.now().subtract(const Duration(days: 1)));

    await _sheet(
      (ctx, set) => [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'e', label: Text('مصروف')),
            ButtonSegment(value: 'i', label: Text('دخل')),
            ButtonSegment(value: 'm', label: Text('تحويل')),
          ],
          selected: {t},
          onSelectionChanged: (v) => set(() {
            t = v.first;
            c = t == 'i' ? 'allow' : 'food';
          }),
        ),
        _label('المبلغ (دينار)'),
        _moneyField(amount, big: true),
        _chips([
          for (final v in [1000, 5000, 10000, 25000])
            (
              '+${fmtMoney(v)}',
              false,
              () => set(
                () => amount.text = fmtMoney(parseMoney(amount.text) + v),
              ),
            ),
        ]),
        if (t == 'm') ...[
          _label('من محفظة'),
          _chips([
            for (final x0 in x.wallets)
              ('${x0['n']}', w == x0['id'], () => set(() => w = '${x0['id']}')),
          ]),
          _label('إلى محفظة'),
          _chips([
            for (final x0 in x.wallets)
              (
                '${x0['n']}',
                w2 == x0['id'],
                () => set(() => w2 = '${x0['id']}'),
              ),
          ]),
        ] else ...[
          _label('النوع'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in t == 'i' ? incomeCats : expenseCats)
                ChoiceChip(
                  label: Text(k.$2),
                  selected: c == k.$1,
                  onSelected: (_) => set(() => c = k.$1),
                  selectedColor: Color(k.$3).withValues(alpha: .2),
                  avatar: CircleAvatar(backgroundColor: Color(k.$3), radius: 5),
                  showCheckmark: false,
                ),
            ],
          ),
          _label(t == 'i' ? 'يدخل بأي محفظة' : 'من أي محفظة'),
          _chips([
            for (final x0 in x.wallets)
              ('${x0['n']}', w == x0['id'], () => set(() => w = '${x0['id']}')),
          ]),
        ],
        _label('ملاحظة (اختياري)'),
        TextField(
          controller: note,
          maxLength: 60,
          decoration: _dec(hint: 'مثلاً: غداء بالكلية'),
        ),
        _label('التاريخ'),
        _chips([
          ('اليوم', day == todayStr(), () => set(() => day = todayStr())),
          ('البارحة', day == yst, () => set(() => day = yst)),
          (
            day != todayStr() && day != yst ? day : 'تاريخ ثاني',
            day != todayStr() && day != yst,
            () async {
              final v = await _pickDate(parseYmd(day));
              if (v != null) set(() => day = ymd(v));
            },
          ),
        ]),
        if (edit == null && t != 'm')
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: rep,
            onChanged: (v) => set(() => rep = v ?? false),
            title: const Text('يتكرر كل شهر بنفس اليوم'),
          ),
        const SizedBox(height: 8),
        _go(edit == null ? 'حفظ' : 'حفظ التعديل', Icons.check, () async {
          final a = parseMoney(amount.text).floor();
          final when = parseYmd(day) ?? DateTime.now();
          if (when.isAfter(DateTime.now().add(const Duration(days: 1)))) {
            return _toast('التاريخ ما يصير بالمستقبل');
          }
          if (a <= 0) return _toast('اكتب المبلغ');
          if (t == 'm' && w == w2) return _toast('اختار محفظتين مختلفتين');
          final wasP = x.plan();
          final before = x.monthStats(ymOf(when));
          final ts = day == todayStr()
              ? DateTime.now().millisecondsSinceEpoch
              : when.millisecondsSinceEpoch;
          final n = note.text.trim();
          final rec = <String, dynamic>{
            'i': edit?['i'] ?? newId(),
            't': t,
            'a': a,
            'w': w,
            'c': t == 'm' ? '' : c,
            'n': n.length > 60 ? n.substring(0, 60) : n,
            'd': edit != null && ymd(_n(edit['d'])) == day ? edit['d'] : ts,
          };
          if (t == 'm') rec['w2'] = w2;
          if (edit != null) {
            final k = x.tx.indexWhere((y) => y['i'] == edit['i']);
            if (k >= 0) {
              if (x.tx[k]['r'] != null) rec['r'] = x.tx[k]['r'];
              x.tx[k] = rec;
            }
          } else {
            x.tx.add(rec);
          }
          if (edit == null && rep && t != 'm') {
            x.recurring.add({
              'id': newId(),
              't': t,
              'a': a,
              'c': c,
              'w': w,
              'n': rec['n'],
              'day': min(28, when.day),
              'last': ymOf(when),
              'on': 1,
            });
          }
          Navigator.pop(ctx);
          await _save();
          // the tutor's quick word when a limit is crossed
          final bud = x.budgetTotal;
          if (t == 'e') {
            final after = x.monthStats(ymOf(when));
            final np = x.plan();
            if (bud > 0 && before.exp < bud && after.exp >= bud) {
              return _toast('انتبه: تجاوزت ميزانية الشهر');
            } else if (bud > 0 &&
                before.exp < bud * .8 &&
                after.exp >= bud * .8) {
              return _toast('وصلت 80% من ميزانية الشهر');
            } else if (np.sp > np.base && wasP.sp <= wasP.base) {
              return _toast('تعديت حدك اليومي');
            }
          }
          _toast('انحفظ');
        }),
        if (edit != null)
          _del('حذف الحركة', () async {
            final k = x.tx.indexWhere((y) => y['i'] == edit['i']);
            if (k < 0) return;
            final gone = x.tx.removeAt(k);
            Navigator.pop(ctx);
            await _save();
            _toast(
              'انحذفت الحركة',
              undo: () {
                x.tx.add(gone);
                _save();
              },
            );
          }),
      ],
    );
  }

  // ---------------------------------------------------------------- wallets / next income
  Future<void> _walletSheet(Map? w) async {
    final x = d!;
    final name = TextEditingController(text: w == null ? '' : '${w['n']}');
    final bal = TextEditingController(
      text: w == null ? '' : fmtMoney(x.walletBal(w)),
    );
    var col = w == null
        ? walletColors[x.wallets.length % walletColors.length]
        : '${w['c']}';
    await _sheet(
      (ctx, set) => [
        Text(
          w == null ? 'محفظة جديدة' : 'تعديل المحفظة',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        _label('الاسم'),
        TextField(
          controller: name,
          maxLength: 20,
          decoration: _dec(hint: 'كاش، بطاقة، زين كاش...'),
        ),
        _label(w == null ? 'شكد فيها فلوس' : 'شكد فلوسك بيها هسه'),
        _moneyField(bal, big: true),
        _label('اللون'),
        Wrap(
          spacing: 10,
          children: [
            for (final c in walletColors)
              GestureDetector(
                onTap: () => set(() => col = c),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: _hex(c),
                  child: col == c
                      ? const AkIcon(Icons.check, color: Colors.white, size: 18)
                      : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _go('حفظ', Icons.check, () async {
          final n = name.text.trim().isEmpty ? 'محفظة' : name.text.trim();
          final b = parseMoney(bal.text).floor();
          if (w == null) {
            if (x.wallets.length >= 6) return _toast('أكثر شي 6 محافظ');
            x.wallets.add({'id': 'w${newId()}', 'n': n, 'c': col, 'b': b});
          } else {
            final cur = x.walletBal(w);
            w['n'] = n;
            w['c'] = col;
            w['b'] = _n(w['b']) + b - cur;
          }
          Navigator.pop(ctx);
          await _save();
        }),
        if (w != null && x.wallets.length > 1)
          _del('حذف المحفظة وحركاتها', () async {
            final snap = MoneyData.fromJson(x.raw)!;
            final id = w['id'];
            x.raw['x'] = x.tx
                .where((t) => t['w'] != id && t['w2'] != id)
                .toList();
            x.raw['w'] = x.wallets.where((y) => y['id'] != id).toList();
            for (final r in x.recurring) {
              if (r['w'] == id) r['w'] = x.wallets.first['id'];
            }
            Navigator.pop(ctx);
            await _save();
            _toast(
              'انحذفت المحفظة',
              undo: () {
                d = snap;
                _save();
              },
            );
          }),
      ],
    );
  }

  Future<void> _nextSheet() async {
    final x = d!;
    var v = parseYmd(x.nextIncome);
    await _sheet(
      (ctx, set) => [
        const Text(
          'متى يجيك المصروف الجاي؟',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        const Text(
          'أحسب شكد تصرف باليوم لحد هذا اليوم.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 10),
        _chips([
          for (final o in const [
            (7, 'بعد أسبوع'),
            (14, 'بعد أسبوعين'),
            (30, 'بعد شهر'),
          ])
            (
              o.$2,
              false,
              () => set(() => v = DateTime.now().add(Duration(days: o.$1))),
            ),
          (
            v == null ? 'اختار تاريخ' : ymd(v!),
            v != null,
            () async {
              final p = await _pickDate(v, future: true);
              if (p != null) set(() => v = p);
            },
          ),
        ]),
        const SizedBox(height: 10),
        _go('حفظ', Icons.check, () async {
          if (v == null || dayDiff(DateTime.now(), v!) < 1) {
            return _toast('اختار تاريخ جاي');
          }
          x.nextIncome = ymd(v!);
          Navigator.pop(ctx);
          await _save();
        }),
        if (x.nextIncome.isNotEmpty)
          _del('رجّعه لآخر الشهر', () async {
            x.nextIncome = '';
            Navigator.pop(ctx);
            await _save();
          }),
      ],
    );
  }

  // ---------------------------------------------------------------- budget
  List<Widget> _budTab() {
    final x = d!;
    final s = x.monthStats(ymOf(DateTime.now()));
    final b = x.budgetTotal;
    return [
      _card(
        'ميزانية الشهر',
        b > 0
            ? [
                Text(
                  '${fmtMoney(s.exp)} من ${fmtMoney(b)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 6),
                _bar(
                  s.exp / b,
                  s.exp >= b
                      ? const Color(0xFFDC2626)
                      : s.exp >= b * .8
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF0D9488),
                ),
              ]
            : [_empty('ما حددت ميزانية للشهر.')],
        action: (b > 0 ? 'تعديل' : 'حدد', () => _budSheet('')),
      ),
      _card(
        'حد لكل باب',
        [
          for (final c in expenseCats)
            Builder(
              builder: (_) {
                final lim = _n(x.budgetCats[c.$1]);
                final sp = s.by[c.$1] ?? 0;
                final p = lim > 0 ? sp / lim : 0;
                return InkWell(
                  onTap: () => _budSheet(c.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        CircleAvatar(radius: 6, backgroundColor: Color(c.$3)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.$2,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              _bar(
                                p,
                                p >= 1
                                    ? const Color(0xFFDC2626)
                                    : p >= .8
                                    ? const Color(0xFFF59E0B)
                                    : Color(c.$3),
                                h: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          lim > 0
                              ? '${fmtMoney(sp)} / ${fmtMoney(lim)}'
                              : sp > 0
                              ? fmtMoney(sp)
                              : 'بلا حد',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
        action: ('اضغط وحدد', null),
      ),
      _card('الدفعات المتكررة', [
        if (x.recurring.isEmpty)
          _empty(
            'مثل إيجار أو إنترنت أو مصروف شهري. فعّل "يتكرر كل شهر" وأنت تضيف حركة.',
          ),
        for (final r in x.recurring)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 6,
              backgroundColor: Color(catOf('${r['c']}').$3),
            ),
            title: Text(
              '${(r['n'] ?? '') == '' ? catOf('${r['c']}').$2 : r['n']}',
            ),
            subtitle: Text(
              'كل شهر يوم ${r['day']} · ${r['t'] == 'i' ? 'دخل' : 'مصروف'} ${fmtMoney(_n(r['a']))}',
            ),
            trailing: IconButton(
              tooltip: 'وقّف الدفعة',
              icon: const AkIcon(Icons.close),
              onPressed: () async {
                x.recurring.remove(r);
                await _save();
                _toast(
                  'وقفت الدفعة المتكررة',
                  undo: () {
                    x.recurring.add(r);
                    _save();
                  },
                );
              },
            ),
          ),
      ]),
    ];
  }

  Future<void> _budSheet(String k) async {
    final x = d!;
    final cur = k.isEmpty ? x.budgetTotal : _n(x.budgetCats[k]);
    final ctl = TextEditingController(text: cur > 0 ? fmtMoney(cur) : '');
    Future<void> put(num v) async {
      if (k.isEmpty) {
        x.budget['t'] = v;
      } else if (v > 0) {
        x.budgetCats[k] = v;
      } else {
        x.budgetCats.remove(k);
      }
      await _save();
    }

    await _sheet(
      (ctx, set) => [
        Text(
          k.isEmpty ? 'ميزانية الشهر كله' : 'حد ${catOf(k).$2}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        _label('الحد بالشهر (دينار)'),
        _moneyField(ctl, big: true),
        const SizedBox(height: 10),
        _go('حفظ', Icons.check, () async {
          Navigator.pop(ctx);
          await put(parseMoney(ctl.text).floor());
        }),
        if (cur > 0)
          _del('شيل الحد', () async {
            Navigator.pop(ctx);
            await put(0);
          }),
      ],
    );
  }

  // ---------------------------------------------------------------- goals
  List<Widget> _goalsTab() {
    final x = d!;
    return [
      _hero(
        'أهدافك',
        'وفّر للجامعة أو لأي شي تريده. المبلغ اللي تضيفه للهدف ينخصم من محفظتك وينحسب مدخّر.',
      ),
      const SizedBox(height: 10),
      if (x.goals.isEmpty)
        _card(null, [_empty('ماكو أهداف. ابدأ بهدف "مصاريف الجامعة".')]),
      for (final g in x.goals)
        Builder(
          builder: (_) {
            final s = x.goalSaved(g), target = _n(g['target']);
            final done = s >= target;
            final due = parseYmd('${g['due'] ?? ''}');
            String eta = '';
            if (!done && due != null) {
              final mo = max(1, (dayDiff(DateTime.now(), due) / 30).ceil());
              eta =
                  'تحتاج ${fmtMoney((target - s) / mo)} بالشهر لحد ${g['due']}';
            }
            return _card(
              '${g['n']}',
              [
                Text(
                  done ? 'اكتمل الهدف، مبروك' : 'باقي ${fmtMoney(target - s)}',
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_h(fmtMoney(s))} من ${fmtMoney(target)} · ${(min(1, s / target) * 100).round()}%',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                _bar(
                  s / target,
                  done ? const Color(0xFF16A34A) : const Color(0xFF0F766E),
                ),
                if (eta.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    eta,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    _act(
                      'ضيف',
                      Icons.savings_outlined,
                      const Color(0xFF16A34A),
                      () => _moveSheet(g, 1),
                    ),
                    _act(
                      'اسحب',
                      Icons.undo,
                      const Color(0xFF2563EB),
                      () => _moveSheet(g, -1),
                    ),
                  ],
                ),
              ],
              action: ('تعديل', () => _goalSheet(g)),
            );
          },
        ),
      _go('هدف جديد', Icons.add, () => _goalSheet(null)),
    ];
  }

  Future<void> _goalSheet(Map? g) async {
    final x = d!;
    final name = TextEditingController(text: g == null ? '' : '${g['n']}');
    final target = TextEditingController(
      text: g == null ? '' : fmtMoney(_n(g['target'])),
    );
    var due = parseYmd('${g?['due'] ?? ''}');
    var ic = '${g?['ic'] ?? 'graduation-cap'}';
    await _sheet(
      (ctx, set) => [
        Text(
          g == null ? 'هدف جديد' : 'تعديل الهدف',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        if (g == null)
          _chips([
            for (final p in goalPresets)
              (
                p.$1,
                false,
                () => set(() {
                  name.text = p.$1;
                  ic = p.$2;
                }),
              ),
          ]),
        _label('اسم الهدف'),
        TextField(controller: name, maxLength: 30, decoration: _dec()),
        _label('المبلغ المطلوب (دينار)'),
        _moneyField(target, big: true),
        _label('تريد توصله لحد (اختياري)'),
        OutlinedButton.icon(
          onPressed: () async {
            final v = await _pickDate(due, future: true);
            if (v != null) set(() => due = v);
          },
          icon: const Icon(Icons.event),
          label: Text(due == null ? 'اختار تاريخ' : ymd(due!)),
        ),
        const SizedBox(height: 12),
        _go('حفظ', Icons.check, () async {
          final n = name.text.trim();
          final t = parseMoney(target.text).floor();
          if (n.isEmpty || t <= 0) return _toast('اكتب اسم الهدف والمبلغ');
          var gg = g;
          if (gg == null) {
            if (x.goals.length >= 12) return _toast('أكثر شي 12 هدف');
            gg = {
              'id': 'g${newId()}',
              'n': n,
              'target': t,
              'ic': ic,
              'due': '',
            };
            x.goals.add(gg);
          }
          gg['n'] = n.length > 30 ? n.substring(0, 30) : n;
          gg['target'] = t;
          gg['ic'] = ic;
          gg['due'] = due == null ? '' : ymd(due!);
          Navigator.pop(ctx);
          await _save();
        }),
        if (g != null)
          _del('حذف الهدف (الفلوس ترجع للمحفظة)', () async {
            final snap = MoneyData.fromJson(x.raw)!;
            x.raw['g'] = x.goals.where((y) => y['id'] != g['id']).toList();
            x.raw['x'] = x.tx
                .where((t) => !(t['t'] == 'g' && t['g'] == g['id']))
                .toList();
            Navigator.pop(ctx);
            await _save();
            _toast(
              'انحذف الهدف',
              undo: () {
                d = snap;
                _save();
              },
            );
          }),
      ],
    );
  }

  Future<void> _moveSheet(Map g, int dir) async {
    final x = d!;
    final saved = x.goalSaved(g);
    var w = '${x.wallets.first['id']}';
    final ctl = TextEditingController();
    final quick = dir > 0
        ? <num>[5000, 10000, 25000, 50000]
        : <num>[
            min(saved, 5000),
            min(saved, 10000),
            saved,
          ].where((v) => v > 0).toSet().toList();
    await _sheet(
      (ctx, set) => [
        Text(
          '${dir > 0 ? 'ضيف لهدف' : 'اسحب من هدف'} "${g['n']}"',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        _label('المبلغ'),
        _moneyField(ctl, big: true),
        _chips([
          for (final v in quick)
            (fmtMoney(v), false, () => set(() => ctl.text = fmtMoney(v))),
        ]),
        _label(dir > 0 ? 'من أي محفظة' : 'ترجع لأي محفظة'),
        _chips([
          for (final y in x.wallets)
            ('${y['n']}', w == y['id'], () => set(() => w = '${y['id']}')),
        ]),
        const SizedBox(height: 10),
        _go('تأكيد', Icons.check, () async {
          final a = parseMoney(ctl.text).floor();
          if (a <= 0) return _toast('اكتب المبلغ');
          if (dir > 0 && x.walletBal(x.walletById(w)!) < a) {
            return _toast('الفلوس بالمحفظة ما تكفي');
          }
          if (dir < 0 && x.goalSaved(g) < a) {
            return _toast('المدخر بالهدف أقل من هذا المبلغ');
          }
          final before = x.goalSaved(g);
          x.tx.add({
            'i': newId(),
            't': 'g',
            'a': dir * a,
            'w': w,
            'g': g['id'],
            'c': '',
            'n': '',
            'd': DateTime.now().millisecondsSinceEpoch,
          });
          Navigator.pop(ctx);
          await _save();
          _toast(
            before < _n(g['target']) && x.goalSaved(g) >= _n(g['target'])
                ? 'مبروك! وصلت هدف ${g['n']}'
                : 'انحفظ',
          );
        }),
      ],
    );
  }

  // ---------------------------------------------------------------- reports
  List<Widget> _repTab() {
    final x = d!;
    final s = x.monthStats(ym), prev = x.monthStats(shiftYm(ym, -1));
    final cur = ym == ymOf(DateTime.now());
    final dim = cur ? DateTime.now().day : daysIn(ym);
    final keys = s.by.keys.toList()
      ..sort((a, b) => s.by[b]!.compareTo(s.by[a]!));
    final delta = prev.exp > 0 ? ((s.exp / prev.exp - 1) * 100).round() : null;
    final days = [
      for (var i = 13; i >= 0; i--) DateTime.now().subtract(Duration(days: i)),
    ];
    final dv = [for (final t in days) x.spentOn(ymd(t))];
    final dmax = dv.fold<num>(1, max);
    var noSpend = 0;
    for (var i = 1; i <= dim; i++) {
      if (x.spentOn('$ym-${i.toString().padLeft(2, '0')}') == 0) noSpend++;
    }
    final months = [
      for (var i = 5; i >= 0; i--) shiftYm(ymOf(DateTime.now()), -i),
    ];
    final mv = [for (final m in months) x.monthStats(m)];
    final mmax = mv.fold<num>(1, (a, m) => max(a, max(m.inc, m.exp)));
    final big = x.inMonth(ym).where((t) => t['t'] == 'e').toList()
      ..sort((a, b) => _n(b['a']).compareTo(_n(a['a'])));
    return [
      _monthNav(),
      Row(
        children: [
          _kpi('الدخل', fmtMoney(s.inc), const Color(0xFF16A34A)),
          _kpi('المصروف', fmtMoney(s.exp), const Color(0xFFDC2626)),
          _kpi('الصافي', fmtMoney(s.inc - s.exp), AppColors.text),
          _kpi(
            'معدل اليوم',
            fmtMoney(dim > 0 ? s.exp / dim : 0),
            AppColors.text,
          ),
        ],
      ),
      _card('على شنو تصرف', [
        if (delta != null)
          Text(
            '${delta > 0 ? '+' : ''}$delta% عن الشهر اللي قبل',
            style: TextStyle(
              color: delta > 0
                  ? const Color(0xFFDC2626)
                  : const Color(0xFF16A34A),
              fontWeight: FontWeight.w700,
            ),
          ),
        if (keys.isEmpty) _empty('ماكو مصاريف بهذا الشهر.'),
        for (final k in keys)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(width: 110, child: Text(catOf(k).$2)),
                Expanded(
                  child: _bar(s.by[k]! / s.exp, Color(catOf(k).$3), h: 10),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${(s.by[k]! / s.exp * 100).round()}%',
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ]),
      _card('آخر 14 يوم', [
        Text(
          'أيام بلا صرف: $noSpend',
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 110,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = days.length - 1; i >= 0; i--)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        height: max(2, 80 * dv[i] / dmax).toDouble(),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: i == days.length - 1
                              ? AppColors.copper
                              : AppColors.green,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${days[i].day}',
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ]),
      _card('آخر 6 شهور', [
        SizedBox(
          height: 120,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = months.length - 1; i >= 0; i--)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            width: 9,
                            height: max(2, 85 * mv[i].inc / mmax).toDouble(),
                            color: const Color(0xFF16A34A),
                          ),
                          const SizedBox(width: 2),
                          Container(
                            width: 9,
                            height: max(2, 85 * mv[i].exp / mmax).toDouble(),
                            color: const Color(0xFFDC2626),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        moneyMonths[int.parse(months[i].substring(5)) - 1]
                            .split(' ')
                            .first,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Key(Color(0xFF16A34A), 'دخل'),
            SizedBox(width: 14),
            _Key(Color(0xFFDC2626), 'مصروف'),
          ],
        ),
      ]),
      if (big.isNotEmpty)
        _card('أكبر المصاريف', [for (final t in big.take(5)) _row(t)]),
    ];
  }

  // ---------------------------------------------------------------- reset
  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تمسح كل شي؟'),
        content: const Text(
          'تنمسح المحافظ والحركات والأهداف من هذا الجهاز ومن نسختك بالحساب.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إي، امسح كل شي'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (widget.sample == null) await store.reset();
    setState(() {
      d = null;
      tab = 0;
    });
  }

  // ---------------------------------------------------------------- bits
  Widget _hero(String t, String p) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      color: AppColors.copperLight,
      border: Border.all(color: _gold, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t,
          style: const TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Text(p, style: const TextStyle(color: AppColors.text, height: 1.6)),
      ],
    ),
  );

  Widget _card(
    String? title,
    List<Widget> children, {
    IconData? icon,
    (String, VoidCallback?)? action,
  }) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0F0E3522),
          blurRadius: 14,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _ink,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: AkIcon(icon, color: _gold, size: 17),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (action != null)
                  action.$2 == null
                      ? Text(
                          action.$1,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        )
                      : TextButton(
                          onPressed: action.$2,
                          child: Text(action.$1),
                        ),
              ],
            ),
          ),
        ...children,
      ],
    ),
  );

  Widget _bar(num p, Color c, {double h = 9}) => ClipRRect(
    borderRadius: BorderRadius.circular(h),
    child: LinearProgressIndicator(
      value: p.clamp(0, 1).toDouble(),
      minHeight: h,
      color: c,
      backgroundColor: AppColors.chip,
    ),
  );

  Widget _empty(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.muted),
    ),
  );

  Widget _act(String l, IconData i, Color c, VoidCallback onTap) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: FilledButton.icon(
        onPressed: onTap,
        icon: AkIcon(i, size: 18),
        label: Text(l),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.card,
          foregroundColor: c,
          side: BorderSide(color: c.withValues(alpha: .35)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(vertical: 13),
          textStyle: const TextStyle(
            fontFamily: 'Tajawal',
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
  );

  InputDecoration _dec({String? hint, IconData? icon}) => InputDecoration(
    hintText: hint,
    prefixIcon: icon == null ? null : AkIcon(icon),
    filled: true,
    fillColor: AppColors.card,
    counterText: '',
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.border),
    ),
  );

  Widget _moneyField(
    TextEditingController c, {
    bool big = false,
    String? hint,
  }) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [_MoneyInput()],
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: big ? 26 : 16, fontWeight: FontWeight.w800),
    decoration: _dec(hint: hint ?? '0'),
  );

  Widget _chips(List<(String, bool, VoidCallback)> items) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final i in items)
          ChoiceChip(
            label: Text(i.$1),
            selected: i.$2,
            onSelected: (_) => i.$3(),
            selectedColor: _ink,
            backgroundColor: AppColors.card,
            labelStyle: TextStyle(
              color: i.$2 ? _gold : AppColors.text,
              fontWeight: FontWeight.w700,
            ),
            side: BorderSide(color: i.$2 ? _ink : AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            showCheckmark: false,
          ),
      ],
    ),
  );

  Widget _go(String l, IconData i, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: FilledButton.icon(
      onPressed: onTap,
      icon: AkIcon(i),
      label: Text(l),
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: _gold,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(vertical: 14),
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
    ),
  );

  Widget _del(String l, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: TextButton.icon(
      onPressed: onTap,
      icon: const AkIcon(Icons.delete_outline),
      label: Text(l),
      style: TextButton.styleFrom(foregroundColor: AppColors.red),
    ),
  );

  Future<DateTime?> _pickDate(DateTime? initial, {bool future = false}) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial ?? (future ? now.add(const Duration(days: 1)) : now),
      firstDate: future
          ? now.add(const Duration(days: 1))
          : DateTime(now.year - 2),
      lastDate: future ? DateTime(now.year + 5) : now,
    );
  }

  Future<void> _sheet(List<Widget> Function(BuildContext, StateSetter) build) =>
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.bg,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * .9,
              ),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                children: build(ctx, set),
              ),
            ),
          ),
        ),
      );
}

/// A colour square and what it means, under a chart.
class _Key extends StatelessWidget {
  final Color color;
  final String text;
  const _Key(this.color, this.text);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(text, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
    ],
  );
}
