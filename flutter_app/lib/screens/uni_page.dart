// حاسبة القبول (website js/uni.js): your expected average, your province,
// government or private, which colleges you can get into (guaranteed /
// possible / hard) at which university, your dream college and how much
// you still need, and a line to share. The panel's numbers come from
// admission (public), the rest from lib/data/uni.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/models.dart' show iraqGovernorates, normalizeGov;
import '../data/rtdb.dart';
import '../data/uni.dart';
import '../widgets/common.dart';
import 'chat_pages.dart' show MyProfile;

const _stCol = {
  'safe': AppColors.green,
  'maybe': AppColors.copper,
  'hard': AppColors.red,
};
const _stIcon = {
  'safe': Icons.verified_user_outlined,
  'maybe': Icons.help_outline,
  'hard': Icons.terrain_outlined,
};

IconData uniIcon(String n) => switch (n) {
  'stethoscope' => Icons.medical_services_outlined,
  'smile' => Icons.sentiment_satisfied_alt_outlined,
  'pill' => Icons.medication_outlined,
  'test-tube' => Icons.science_outlined,
  'heart-pulse' => Icons.monitor_heart_outlined,
  'paw-print' => Icons.pets_outlined,
  'fuel' => Icons.local_gas_station_outlined,
  'activity' => Icons.show_chart_rounded,
  'cpu' => Icons.memory_rounded,
  'zap' => Icons.bolt_rounded,
  'building-2' => Icons.apartment_rounded,
  'construction' => Icons.construction_rounded,
  'cog' => Icons.settings_outlined,
  'monitor' => Icons.computer_rounded,
  'leaf' => Icons.eco_outlined,
  'flask-conical' => Icons.biotech_outlined,
  'sigma' => Icons.functions_rounded,
  'atom' => Icons.blur_on_rounded,
  'scale' => Icons.balance_rounded,
  'briefcase' => Icons.work_outline_rounded,
  'graduation-cap' => Icons.school_outlined,
  'sprout' => Icons.grass_rounded,
  'dumbbell' => Icons.fitness_center_rounded,
  _ => Icons.account_balance_outlined,
};

class UniPage extends StatefulWidget {
  const UniPage({super.key, this.cfg});

  /// Tests only: the panel's numbers.
  final Map? cfg;
  @override
  State<UniPage> createState() => _UniPageState();
}

class _UniPageState extends State<UniPage> {
  double avg = 90;
  String gov = 'بغداد', dream = '', f = 'all', open = '';
  bool priv = false;
  Map cfg = const {};
  final _avg = TextEditingController(text: '90.0');
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _restore();
    if (widget.cfg != null) {
      cfg = widget.cfg!;
    } else {
      _loadCfg(cached: true).then((_) => _loadCfg());
      _poll = Timer.periodic(const Duration(minutes: 2), (_) => _loadCfg());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _avg.dispose();
    super.dispose();
  }

  Future<void> _loadCfg({bool cached = false}) async {
    final v = cached
        ? await Rtdb.instance.cached('admission')
        : await Rtdb.instance.get('admission');
    if (mounted && (v is Map || !cached)) {
      setState(() => cfg = v is Map ? v : const {});
    }
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    Map s = {};
    try {
      final v = jsonDecode(p.getString('isp_uni') ?? '{}');
      if (v is Map) s = v;
    } catch (_) {}
    String ug = '';
    if (Auth.instance.signedIn) {
      try {
        ug = normalizeGov('${(await MyProfile.get())['governorate'] ?? ''}');
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      final a = s['avg'] is num ? (s['avg'] as num).toDouble() : 90.0;
      avg = uniR1(math.min(100, math.max(50, a)));
      gov = iraqGovernorates.contains(s['gov'])
          ? '${s['gov']}'
          : iraqGovernorates.contains(ug)
          ? ug
          : 'بغداد';
      dream = '${s['dream'] ?? ''}';
      priv = s['kind'] == 'priv';
      _avg.text = uniFmt(avg);
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      'isp_uni',
      jsonEncode({
        'avg': avg,
        'gov': gov,
        'dream': dream,
        'kind': priv ? 'priv' : 'gov',
      }),
    );
  }

  void _set(num v, {bool fromField = false}) {
    setState(() {
      avg = uniClampAvg(v);
      if (!fromField) _avg.text = uniFmt(avg);
    });
    _save();
  }

  String _lbl(String k) => priv
      ? const {'safe': 'تكدر تقدّم', 'hard': 'تحت الحد', 'maybe': 'ممكن'}[k]!
      : const {'safe': 'مضمون', 'maybe': 'ممكن', 'hard': 'صعب'}[k]!;

  static const _gold = Color(0xFFE9C987);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final list = uniCalc(avg: avg, gov: gov, priv: priv, cfg: cfg);
    final n = {'safe': 0, 'maybe': 0, 'hard': 0};
    for (final x in list) {
      n[x.st] = n[x.st]! + 1;
    }
    final reach = n['safe']! + n['maybe']!;
    final dr = list.where((x) => x.c.id == dream).firstOrNull;
    final shown = list.where((x) => f == 'all' || x.st == f).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 34),
        children: [
          _topBar(list),
          const SizedBox(height: 12),
          _meterCard(),
          const SizedBox(height: 14),
          _summary(list.length, reach, n),
          const SizedBox(height: 14),
          if (dr != null) _dream(dr) else _dreamHint(),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 22, 2, 6),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.greenLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.account_balance_rounded,
                    color: AppColors.green,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    f == 'all' ? 'كل الكليات' : 'الكليات: ${_lbl(f)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16.5,
                    ),
                  ),
                ),
                if (f != 'all')
                  TextButton(
                    onPressed: () => setState(() => f = 'all'),
                    child: const Text('عرض الكل'),
                  ),
              ],
            ),
          ),
          if (shown.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'ماكو كليات بهذا التصنيف',
                textAlign: TextAlign.center,
              ),
            ),
          for (final (g, t) in uniGroups)
            if (shown.any((x) => x.c.grp == g)) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 8),
                child: Row(
                  children: [
                    Text(
                      t,
                      style: const TextStyle(
                        color: AppColors.copper,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 1,
                        color: AppColors.copper.withValues(alpha: .25),
                      ),
                    ),
                  ],
                ),
              ),
              for (final x in shown.where((x) => x.c.grp == g)) _card(x),
            ],
          if (priv)
            _note(
              Icons.account_balance_wallet_outlined,
              'شلون القبول بالأهلي؟',
              'الوزارة تحدد حد أدنى لكل كلية، وإذا معدلك يساويه أو أكثر تكدر تقدّم، وبعدها القبول حسب المقاعد. الأقساط تختلف من كلية لكلية، والمكتوب هنا تقريبي.',
            ),
          _note(
            Icons.info_outline,
            'الأرقام تقديرية',
            '${cfg['note'] ?? ''}'.trim().isNotEmpty ? '${cfg['note']}' : 'مبنية على معدلات القبول بالسنين الماضية وتتغير كل سنة حسب عدد المتقدمين والمقاعد. استخدمها حتى تعرف وين واكف، مو كنتيجة نهائية.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: () => _share(list),
            icon: const AkIcon(Icons.share_outlined),
            label: const Text(
              'شارك نتيجتك ويا ربعك',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundBtn(
    IconData ic,
    String tip,
    VoidCallback on, {
    bool dark = false,
  }) => Material(
    color: dark ? AppColors.green : AppColors.card,
    shape: CircleBorder(
      side: dark ? BorderSide.none : const BorderSide(color: AppColors.border),
    ),
    child: IconButton(
      tooltip: tip,
      onPressed: on,
      icon: AkIcon(ic, color: dark ? Colors.white : AppColors.text, size: 22),
    ),
  );

  // ----- a plain top: back, the title, share -----
  Widget _topBar(List<UniRow> list) => SizedBox(
    height: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _roundBtn(
            Icons.arrow_forward_rounded,
            'رجوع',
            () => Navigator.of(context).maybePop(),
          ),
        ),
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'حاسبة القبول',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
            Text(
              'وين يدخلك معدلك؟',
              style: TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _roundBtn(
            Icons.ios_share_rounded,
            'مشاركة',
            () => _share(list),
          ),
        ),
      ],
    ),
  );

  // ----- the dark card: kind, the average on a gauge, the province -----
  Widget _meterCard() => Container(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF1F5E3D), Color(0xFF123B27)],
      ),
      borderRadius: BorderRadius.circular(28),
      boxShadow: [
        BoxShadow(
          color: AppColors.greenDark.withValues(alpha: .35),
          blurRadius: 22,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Column(
      children: [
        _kindToggle(),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, c) {
            final w = math.min(c.maxWidth, 320.0);
            return SizedBox(
              key: const ValueKey('uni-gauge'),
              width: w,
              height: w * .62,
              child: GestureDetector(
                onTapUp: (e) => _dragGauge(e.localPosition, w),
                onPanStart: (e) => _dragGauge(e.localPosition, w),
                onPanUpdate: (e) => _dragGauge(e.localPosition, w),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: avg),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, child) =>
                      CustomPaint(painter: _GaugePainter(v), child: child),
                  child: Align(
                    alignment: const Alignment(0, .62),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'معدلك المتوقع',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .7),
                            fontSize: 12,
                          ),
                        ),
                        SizedBox(
                          width: 150,
                          child: TextField(
                            controller: _avg,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 40,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            onSubmitted: (v) => _set(double.tryParse(v) ?? avg),
                            onChanged: (v) {
                              final d = double.tryParse(v);
                              if (d != null && d >= 50 && d <= 100) {
                                _set(d, fromField: true);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        // left to right like the gauge: lower on the left
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              _stepBtn(Icons.remove_rounded, 'نقّص', () => _set(avg - .1)),
              const SizedBox(width: 8),
              for (final d in const [-1.0, 1.0]) ...[
                Expanded(
                  child: _quick(d < 0 ? '−1' : '+1', () => _set(avg + d)),
                ),
                const SizedBox(width: 8),
              ],
              _stepBtn(Icons.add_rounded, 'زيد', () => _set(avg + .1)),
            ],
          ),
        ),
        if (!priv) ...[
          const SizedBox(height: 12),
          Material(
            color: Colors.white.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _pickGov,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.place_rounded, color: _gold, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'محافظتك',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .75),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        gov,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white70,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  void _dragGauge(Offset p, double w) {
    // the arc's centre is at the bottom middle of the gauge's box
    final c = Offset(w / 2, w * .62 * .86);
    final a = math.atan2(c.dy - p.dy, p.dx - c.dx);
    final t = (1 - a.clamp(0, math.pi) / math.pi).toDouble();
    _set(uniR1(50 + t * 50));
  }

  Widget _stepBtn(IconData ic, String tip, VoidCallback on) => Material(
    color: _gold,
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tip,
      onPressed: on,
      icon: AkIcon(ic, color: AppColors.greenDark),
    ),
  );

  Widget _quick(String t, VoidCallback on) => Material(
    color: Colors.white.withValues(alpha: .1),
    borderRadius: BorderRadius.circular(14),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: on,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Text(
          t,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    ),
  );

  Widget _kindToggle() {
    Widget side(bool v, IconData ic, String t) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (priv == v) return;
          setState(() {
            priv = v;
            f = 'all';
            open = '';
          });
          _save();
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AkIcon(
              ic,
              size: 18,
              color: priv == v ? AppColors.greenDark : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              t,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: priv == v ? AppColors.greenDark : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: priv
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _gold,
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Row(
              children: [
                side(false, Icons.account_balance_outlined, 'حكومي'),
                side(true, Icons.apartment_rounded, 'أهلي'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickGov() async {
    final g = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (bc) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اختار محافظتك',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final x in iraqGovernorates)
                    ChoiceChip(
                      label: Text(x),
                      selected: x == gov,
                      selectedColor: AppColors.greenLight,
                      onSelected: (_) => Navigator.pop(bc, x),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (g == null || !mounted) return;
    setState(() => gov = g);
    _save();
  }

  // ----- how many colleges, split into the three kinds -----
  Widget _summary(int total, int reach, Map<String, int> n) {
    final keys = [
      for (final k in ['safe', 'maybe', 'hard'])
        if (!priv || k != 'maybe') k,
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '$reach',
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  color: AppColors.green,
                  height: 1,
                ),
              ),
              Text(
                ' / $total',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  priv
                      ? 'الكليات الأهلية اللي تكدر تقدّم عليها'
                      : 'الكليات الحكومية اللي تكدر تنقبل بيها',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (final k in keys)
                    if (n[k]! > 0)
                      Expanded(
                        flex: n[k]!,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          color: _stCol[k]!.withValues(
                            alpha: f == 'all' || f == k ? 1 : .3,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final k in keys) ...[
                Expanded(child: _kindTile(k, n[k]!)),
                if (k != keys.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _kindTile(String k, int count) {
    final on = f == k, c = _stCol[k]!;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: on ? c : c.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => f = f == k ? 'all' : k),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(
              children: [
                Icon(_stIcon[k], size: 20, color: on ? Colors.white : c),
                const SizedBox(height: 2),
                Text(
                  '$count',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: on ? Colors.white : c,
                  ),
                ),
                FullText(
                  _lbl(k),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : c,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dreamHint() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.copper.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.copper.withValues(alpha: .25)),
    ),
    child: const Row(
      children: [
        Icon(Icons.star_rounded, color: AppColors.copper, size: 26),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'دوس النجمة على أي كلية حتى تصير "كلية حلمك" وتشوف شكد يعوزك توصلها',
            style: TextStyle(fontSize: 12.5, height: 1.5),
          ),
        ),
      ],
    ),
  );

  Widget _note(IconData i, String t, String b) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(14),
    decoration: cardDecoration(radius: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: AkIcon(i, color: AppColors.green, size: 19),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(
                b,
                style: const TextStyle(
                  height: 1.5,
                  color: AppColors.muted,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  // ----- the dream college: how close you are -----
  Widget _dream(UniRow x) {
    String msg;
    double target;
    if (x.priv != null) {
      target = x.priv!.min;
      msg = x.st == 'safe'
          ? 'معدلك يكفي تقدّم عليها. القسط تقريباً ${uniFee(x.priv!.fee)} بالسنة'
          : 'يعوزك ${uniFmt(x.gap)} درجة حتى توصل الحد الأدنى';
    } else {
      final top = x.unis.first, need = uniR1(top.cut + uniSafe - avg);
      target = x.st == 'hard' ? avg + x.gap + uniSafe : top.cut + uniSafe;
      msg = need <= 0
          ? 'معدلك يدخلك ${top.un} بالمضمون'
          : x.st == 'hard'
          ? 'يعوزك ${uniFmt(x.gap + uniSafe)} درجة حتى توصلها بأي جامعة'
          : 'تكدر توصلها. ويعوزك ${uniFmt(need)} درجة حتى تضمن ${top.un}';
    }
    final col = Color(x.c.color);
    final prog = ((avg - 50) / math.max(1, target - 50)).clamp(0, 1).toDouble();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF2A7A50), AppColors.greenDark],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(uniIcon(x.c.icon), color: col, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, color: _gold, size: 15),
                        const SizedBox(width: 3),
                        Text(
                          x.priv != null ? 'كلية حلمك (أهلي)' : 'كلية حلمك',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _gold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      x.c.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ),
              ),
              _pill(x.st, onDark: true),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: prog),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 10,
                color: _gold,
                backgroundColor: Colors.white.withValues(alpha: .15),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'معدلك ${uniFmt(avg)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .8),
                  fontSize: 11.5,
                ),
              ),
              const Spacer(),
              Text(
                'تحتاج ${uniFmt(target)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .8),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            msg,
            style: const TextStyle(
              color: Colors.white,
              height: 1.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String st, {bool onDark = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: onDark ? Colors.white : _stCol[st]!.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      _lbl(st),
      style: TextStyle(
        color: _stCol[st],
        fontWeight: FontWeight.w800,
        fontSize: 12,
      ),
    ),
  );

  Widget _card(UniRow x) {
    final p = x.priv, isOpen = open == x.c.id, col = Color(x.c.color);
    final sc = _stCol[x.st]!;
    final sub = p != null
        ? (x.st == 'hard'
              ? 'يعوزك ${uniFmt(x.gap)} درجة للحد الأدنى'
              : 'القسط تقريباً ${uniFee(p.fee)} بالسنة')
        : x.st == 'hard'
        ? 'يعوزك ${uniFmt(x.gap)} درجة لأسهل جامعة'
        : '${x.pick!.un}${x.pick!.home ? '' : ' (خارج محافظتك)'}';
    String sign(double m) => m >= 0 ? '+${uniFmt(m)}' : uniFmt(m);
    final margin = p != null
        ? p.m
        : (x.st == 'hard' ? -x.gap : (x.pick?.m ?? -x.gap));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: cardDecoration(radius: 20),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() => open = isOpen ? '' : x.c.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [
                            col.withValues(alpha: .2),
                            col.withValues(alpha: .08),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(uniIcon(x.c.icon), color: col),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            x.c.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sub,
                            maxLines: 2,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _pill(x.st),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 58,
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: sc.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Text(
                            sign(margin),
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: sc,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'فرق',
                            style: TextStyle(
                              color: sc.withValues(alpha: .8),
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'كلية حلمي',
                      onPressed: () {
                        setState(() => dream = dream == x.c.id ? '' : x.c.id);
                        _save();
                      },
                      icon: Icon(
                        dream == x.c.id
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: AppColors.copper,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (p == null &&
                x.st == 'hard' &&
                x.alt != null &&
                x.alt!.st == 'safe')
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.copper,
                    side: BorderSide(
                      color: AppColors.copper.withValues(alpha: .4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => setState(() {
                    priv = true;
                    f = 'all';
                    open = '';
                    _save();
                  }),
                  icon: const Icon(Icons.apartment_rounded, size: 18),
                  label: Text(
                    'بالأهلي تكدر تقدّم عليها، القسط تقريباً ${uniFee(x.alt!.fee)} بالسنة',
                  ),
                ),
              ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !isOpen
                  ? const SizedBox(width: double.infinity)
                  : Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.bg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: p != null
                          ? Row(
                              children: [
                                for (final (l, v, c) in [
                                  ('الحد الأدنى', uniFmt(p.min), null),
                                  ('معدلك', uniFmt(avg), null),
                                  ('الفرق', sign(p.m), _stCol[x.st]),
                                  ('القسط السنوي', uniFee(p.fee), null),
                                ])
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Text(
                                          l,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                        Text(
                                          v,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: c,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            )
                          : Column(
                              children: [
                                for (final u in x.unis) _uniRow(u, sign),
                                const SizedBox(height: 4),
                                const Text(
                                  'الرقم الأول معدل القبول التقديري، والثاني الفرق بينه وبين معدلك',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// One university: its cut-off, and a bar of where your average sits.
  Widget _uniRow(UniAt u, String Function(double) sign) {
    final c = _stCol[u.st]!;
    final lo = math.min(u.cut, avg) - 3, hi = math.max(u.cut, avg) + 1;
    double at(double v) => ((v - lo) / (hi - lo)).clamp(0, 1).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u.un,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${u.prov}${u.home ? ' - محافظتك' : ''}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                uniFmt(u.cut),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              SizedBox(
                width: 56,
                child: Text(
                  sign(u.m),
                  textAlign: TextAlign.end,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: c, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 10,
            child: LayoutBuilder(
              builder: (_, b) => Directionality(
                textDirection: TextDirection.ltr,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      top: 3,
                      bottom: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 3,
                      bottom: 3,
                      width: b.maxWidth * at(avg),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.withValues(alpha: .6),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Positioned(
                      left: b.maxWidth * at(u.cut) - 1.5,
                      top: 0,
                      bottom: 0,
                      width: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.text,
                          borderRadius: BorderRadius.circular(2),
                        ),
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
  }

  void _share(List<UniRow> list) {
    final safe = list
        .where((x) => x.st == 'safe')
        .take(3)
        .map((x) => x.c.name)
        .toList();
    final text =
        'معدلي المتوقع ${uniFmt(avg)}'
        '${safe.isNotEmpty ? ' وحسب حاسبة القبول أكدر أدخل${priv ? ' بالأهلي' : ''}: ${safe.join('، ')}' : ''}'
        '. شوف وين يدخلك معدلك: $appSiteUrl';
    SharePlus.instance.share(ShareParams(text: text));
  }
}

/// The average as a half-circle gauge: ticks from 50 to 100, a gold arc up
/// to the average and a needle pointing at it.
class _GaugePainter extends CustomPainter {
  final double v;
  _GaugePainter(this.v);

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height * .86);
    final r = math.min(s.width / 2 - 14, s.height * .86 - 10);
    final rect = Rect.fromCircle(center: c, radius: r);
    final t = ((v - 50) / 50).clamp(0.0, 1.0);
    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .1),
    );
    if (t > 0) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * t,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.round
          ..shader = const SweepGradient(
            startAngle: math.pi,
            endAngle: math.pi * 2,
            colors: [Color(0xFF86EFAC), Color(0xFFE9C987), Color(0xFFD9A066)],
          ).createShader(rect),
      );
    }
    // ticks: every 1, long every 5, labels at 50/60/70/80/90/100
    for (var i = 0; i <= 50; i++) {
      final a = math.pi + math.pi * i / 50;
      final long = i % 5 == 0;
      final r1 = r - 18, r2 = r1 - (long ? 9 : 4);
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + d * r1,
        c + d * r2,
        Paint()
          ..strokeWidth = long ? 2 : 1
          ..color = Colors.white.withValues(
            alpha: i / 50 <= t ? (long ? .85 : .5) : (long ? .35 : .18),
          ),
      );
      if (i % 10 == 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '${50 + i}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .6),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = c + d * (r2 - 12);
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
      }
    }
    // the needle's head on the arc
    final a = math.pi + math.pi * t;
    final hp = c + Offset(math.cos(a), math.sin(a)) * r;
    canvas.drawCircle(
      hp,
      13,
      Paint()
        ..color = const Color(0xFFE9C987).withValues(alpha: .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(hp, 10, Paint()..color = Colors.white);
    canvas.drawCircle(hp, 5, Paint()..color = const Color(0xFFB8763E));
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.v != v;
}
