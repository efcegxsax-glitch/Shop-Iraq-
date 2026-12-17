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

import '../data/auth.dart';
import '../data/models.dart' show iraqGovernorates, normalizeGov;
import '../data/rtdb.dart';
import '../data/uni.dart';
import '../widgets/common.dart';
import 'chat_pages.dart' show MyProfile;

const _stCol = {
  'safe': Color(0xFF16A34A),
  'maybe': Color(0xFFD97706),
  'hard': Color(0xFFDC2626),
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

  @override
  Widget build(BuildContext context) {
    final list = uniCalc(avg: avg, gov: gov, priv: priv, cfg: cfg);
    final n = {'safe': 0, 'maybe': 0, 'hard': 0};
    for (final x in list) {
      n[x.st] = n[x.st]! + 1;
    }
    final reach = n['safe']! + n['maybe']!,
        pct = list.isEmpty ? 0.0 : reach / list.length;
    final hc = pct >= .6
        ? _stCol['safe']!
        : (pct >= .3 ? _stCol['maybe']! : _stCol['hard']!);
    final dr = list.where((x) => x.c.id == dream).firstOrNull;
    final shown = list.where((x) => f == 'all' || x.st == f).toList();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('حاسبة القبول')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [hc, Color.lerp(hc, Colors.black, .35)!],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                SegmentedButton<bool>(
                  style: SegmentedButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                    selectedBackgroundColor: Colors.white,
                    selectedForegroundColor: hc,
                  ),
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('حكومي'),
                      icon: Icon(Icons.account_balance_outlined),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('أهلي'),
                      icon: Icon(Icons.apartment_rounded),
                    ),
                  ],
                  selected: {priv},
                  onSelectionChanged: (v) {
                    setState(() {
                      priv = v.first;
                      f = 'all';
                      open = '';
                    });
                    _save();
                  },
                ),
                const SizedBox(height: 10),
                const Text(
                  'معدلك المتوقع',
                  style: TextStyle(color: Colors.white70),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'نقّص',
                      onPressed: () => _set(avg - .1),
                      icon: const Icon(Icons.remove),
                    ),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: _avg,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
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
                    IconButton.filledTonal(
                      tooltip: 'زيد',
                      onPressed: () => _set(avg + .1),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white30,
                    thumbColor: Colors.white,
                    overlayColor: Colors.white24,
                  ),
                  child: Slider(
                    min: 50,
                    max: 100,
                    value: avg,
                    onChanged: (v) => _set(v),
                  ),
                ),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('50', style: TextStyle(color: Colors.white70)),
                    Text('75', style: TextStyle(color: Colors.white70)),
                    Text('100', style: TextStyle(color: Colors.white70)),
                  ],
                ),
                if (!priv) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.place_outlined),
                        const SizedBox(width: 6),
                        const Text('محافظتك'),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButton<String>(
                            value: gov,
                            isExpanded: true,
                            underline: const SizedBox.shrink(),
                            items: [
                              for (final g in iraqGovernorates)
                                DropdownMenuItem(value: g, child: Text(g)),
                            ],
                            onChanged: (v) {
                              setState(() => gov = v ?? gov);
                              _save();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(radius: 18),
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: pct),
                          duration: const Duration(milliseconds: 600),
                          builder: (_, v, _) => CircularProgressIndicator(
                            value: v,
                            strokeWidth: 9,
                            color: hc,
                            backgroundColor: AppColors.border,
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$reach',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 24,
                            ),
                          ),
                          Text(
                            'من ${list.length}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        priv
                            ? 'الكليات الأهلية اللي تكدر تقدّم عليها'
                            : 'الكليات الحكومية اللي تكدر تنقبل بيها',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final k in ['safe', 'maybe', 'hard'])
                            if (!priv || k != 'maybe')
                              FilterChip(
                                avatar: Icon(
                                  _stIcon[k],
                                  size: 16,
                                  color: _stCol[k],
                                ),
                                label: Text('${n[k]} ${_lbl(k)}'),
                                selected: f == k,
                                selectedColor: _stCol[k]!.withValues(
                                  alpha: .15,
                                ),
                                onSelected: (_) =>
                                    setState(() => f = f == k ? 'all' : k),
                              ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (dr != null)
            _dream(dr)
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                children: [
                  Icon(Icons.star_rounded, color: Color(0xFFF59E0B)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'دوس النجمة على أي كلية حتى تصير "كلية حلمك" وتشوف شكد يعوزك توصلها',
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  f == 'all' ? 'كل الكليات' : 'الكليات: ${_lbl(f)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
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
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Text(
                  t,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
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
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: () => _share(list),
            icon: const Icon(Icons.share_outlined),
            label: const Text('شارك نتيجتك ويا ربعك'),
          ),
        ],
      ),
    );
  }

  Widget _note(IconData i, String t, String b) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: cardDecoration(radius: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(i, color: AppColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                b,
                style: const TextStyle(height: 1.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _dream(UniRow x) {
    String msg;
    if (x.priv != null) {
      msg = x.st == 'safe'
          ? 'معدلك يكفي تقدّم عليها. القسط تقريباً ${uniFee(x.priv!.fee)} بالسنة'
          : 'يعوزك ${uniFmt(x.gap)} درجة حتى توصل الحد الأدنى';
    } else {
      final top = x.unis.first, need = uniR1(top.cut + uniSafe - avg);
      msg = need <= 0
          ? 'معدلك يدخلك ${top.un} بالمضمون'
          : x.st == 'hard'
          ? 'يعوزك ${uniFmt(x.gap + uniSafe)} درجة حتى توصلها بأي جامعة'
          : 'تكدر توصلها. ويعوزك ${uniFmt(need)} درجة حتى تضمن ${top.un}';
    }
    final col = Color(x.c.color);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: col.withValues(alpha: .08),
        border: Border.all(color: col.withValues(alpha: .4)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: col,
            child: Icon(uniIcon(x.c.icon), color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  x.priv != null ? 'كلية حلمك (أهلي)' : 'كلية حلمك',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                Text(
                  x.c.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                Text(msg, style: const TextStyle(height: 1.5)),
              ],
            ),
          ),
          _pill(x.st),
        ],
      ),
    );
  }

  Widget _pill(String st) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: _stCol[st]!.withValues(alpha: .12),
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
    final sub = p != null
        ? (x.st == 'hard'
              ? 'يعوزك ${uniFmt(x.gap)} درجة للحد الأدنى'
              : 'القسط تقريباً ${uniFee(p.fee)} بالسنة')
        : x.st == 'hard'
        ? 'يعوزك ${uniFmt(x.gap)} درجة لأسهل جامعة'
        : '${x.pick!.un}${x.pick!.home ? '' : ' (خارج محافظتك)'}';
    String sign(double m) => m >= 0 ? '+${uniFmt(m)}' : uniFmt(m);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: _stCol[x.st]!, width: 4),
            ),
          ),
          child: Column(
            children: [
              ListTile(
                onTap: () => setState(() => open = isOpen ? '' : x.c.id),
                leading: CircleAvatar(
                  backgroundColor: col.withValues(alpha: .12),
                  child: Icon(uniIcon(x.c.icon), color: col),
                ),
                title: Text(
                  x.c.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(sub),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _pill(x.st),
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
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                  ],
                ),
              ),
              if (p == null &&
                  x.st == 'hard' &&
                  x.alt != null &&
                  x.alt!.st == 'safe')
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: OutlinedButton.icon(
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
              if (isOpen)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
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
                            for (final u in x.unis)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: _stCol[u.st],
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            u.un,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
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
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    SizedBox(
                                      width: 56,
                                      child: Text(
                                        sign(u.m),
                                        textAlign: TextAlign.end,
                                        style: TextStyle(
                                          color: _stCol[u.st],
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
            ],
          ),
        ),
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
        '. شوف وين يدخلك معدلك: $legacySiteUrl';
    SharePlus.instance.share(ShareParams(text: text));
  }
}
