import 'package:material_ui/material_ui.dart';

import '../data/nutrition.dart';
import '../widgets/common.dart';

// غذائي ومائي (website js/food.js): meals judged for focus and memory, ideas, and water.

const _mealIcons = <String, IconData>{
  'breakfast': Icons.wb_twilight_rounded,
  'lunch': Icons.wb_sunny_outlined,
  'dinner': Icons.nightlight_outlined,
  'snack': Icons.apple,
};
const _waterBlue = Color(0xFF0EA5E9);
const _weekNames = ['أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت'];

Color _scoreColor(int s) => Color(
  s >= 7
      ? 0xFF16A34A
      : s >= 5
      ? 0xFFD97706
      : 0xFFDC2626,
);

String _mealName(String? k) => nutMeals[k]?.$1 ?? '';
String _noAl(String s) => s.startsWith('ال') ? s.substring(2) : s;

class FoodPage extends StatefulWidget {
  const FoodPage({super.key, this.meal});

  /// Opens the "what did you eat" sheet for this meal (from a reminder).
  final String? meal;

  @override
  State<FoodPage> createState() => _FoodPageState();
}

class _FoodPageState extends State<FoodPage> {
  NutData? _o;
  int _pour = 0;

  @override
  void initState() {
    super.initState();
    NutStore.instance.addListener(_load);
    _load();
    if (widget.meal != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) logMeal(context, widget.meal!);
      });
    }
  }

  @override
  void dispose() {
    NutStore.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final o = await NutStore.instance.load();
    if (mounted) setState(() => _o = o);
  }

  Future<void> _drink(int n) async {
    final before = _o == null
        ? 0
        : NutData.cupsOf(_o!.peek(nutDate(DateTime.now()))).length;
    final (_, given) = await NutStore.instance.drink(n);
    if (!mounted) return;
    if (n > 0) setState(() => _pour++);
    final m = ScaffoldMessenger.of(context);
    if (given) {
      m.showSnackBar(const SnackBar(content: Text('كمّلت ماي اليوم، +5 نقاط')));
    } else if (n > 0 && before == 0) {
      m.showSnackBar(const SnackBar(content: Text('بداية حلوة، كمّل')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    return Scaffold(
      appBar: AppBar(
        title: const Text('غذائي ومائي'),
        actions: [
          IconButton(
            tooltip: 'التنبيهات',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () => _settings(context),
          ),
        ],
      ),
      body: o == null
          ? const Center(child: CircularProgressIndicator())
          : _body(o),
    );
  }

  Widget _body(NutData o) {
    final now = DateTime.now(), today = nutDate(now);
    final day = o.peek(today);
    final avg = NutData.avgOf(day);
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        _water(o, day, now),
        _head(
          'وجباتي اليوم',
          avg > 0 ? _scoreChip('معدل أكلك $avg/10', avg) : null,
        ),
        for (final k in nutMealOrder) _mealCard(o, day, k),
        _head(
          'أكلات تقوي الذاكرة',
          TextButton.icon(
            onPressed: () => _ideas(context),
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('اقترحلي'),
          ),
        ),
        for (final (t, m, why) in nutDailyIdeas(today))
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: cardDecoration(radius: 14),
            child: Row(
              children: [
                Icon(_mealIcons[m], color: AppColors.copper, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _mealName(m),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                      Text(
                        t,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        why,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        _head('آخر 7 أيام', null),
        _week(o, now),
      ],
    );
  }

  Widget _head(String t, Widget? end) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        ?end,
      ],
    ),
  );

  Widget _scoreChip(String t, int s) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: _scoreColor(s).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      t,
      style: TextStyle(
        color: _scoreColor(s),
        fontWeight: FontWeight.w800,
        fontSize: 12,
      ),
    ),
  );

  Widget _water(NutData o, Map<String, dynamic> day, DateTime now) {
    final cups = NutData.cupsOf(day).length, goal = o.goal;
    final pct = (cups / goal).clamp(0.0, 1.0);
    var liters = (cups * o.cup / 1000).toStringAsFixed(2);
    if (liters.endsWith('0')) liters = liters.substring(0, liters.length - 1);
    if (liters.endsWith('.0')) liters = liters.substring(0, liters.length - 2);
    final left = goal - cups;
    final next = o.nextWater(now);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            key: ValueKey(_pour),
            tween: Tween(begin: 0.92, end: 1),
            duration: const Duration(milliseconds: 400),
            builder: (_, s, child) => Transform.scale(scale: s, child: child),
            child: Container(
              width: 74,
              height: 104,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF8FD),
                border: Border.all(color: const Color(0xFFBAE6FD), width: 2),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(18),
                  top: Radius.circular(6),
                ),
              ),
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  AnimatedFractionallySizedBox(
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    heightFactor: pct,
                    widthFactor: 1,
                    child: Container(color: _waterBlue.withValues(alpha: .75)),
                  ),
                  Center(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$cups',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          TextSpan(
                            text: '/$goal',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                      style: const TextStyle(color: Color(0xFF0C4A6E)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ماي اليوم',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  cups >= goal
                      ? 'كمّلت هدفك اليوم، عاشت إيدك.'
                      : 'باقيلك $left ${left == 1 ? 'كوب' : 'أكواب'} ($liters لتر لحد هسه)',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < goal; i++)
                      Container(
                        width: 12,
                        height: 16,
                        decoration: BoxDecoration(
                          color: i < cups ? _waterBlue : Colors.transparent,
                          border: Border.all(color: _waterBlue),
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(4),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _waterBlue,
                      ),
                      onPressed: () => _drink(1),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('شربت كوب'),
                    ),
                    if (cups > 0)
                      IconButton(
                        tooltip: 'رجّع كوب',
                        onPressed: () => _drink(-1),
                        icon: const Icon(Icons.undo_rounded),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      o.waterOn
                          ? Icons.notifications_none
                          : Icons.notifications_off_outlined,
                      size: 14,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        !o.waterOn
                            ? 'تذكير الماي طافي'
                            : next.isNotEmpty
                            ? 'التذكير الجاي $next'
                            : 'التذكير يرجع باچر من ${nutFmt12(o.from)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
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

  Widget _mealCard(NutData o, Map<String, dynamic> day, String k) {
    final list = NutData.mealsOf(day).where((x) => x['meal'] == k).toList();
    final time = k == 'snack' ? 'بين الوجبات' : nutFmt12('${o.meals[k]}');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(radius: 16).copyWith(
        color: list.isNotEmpty
            ? AppColors.greenLight.withValues(alpha: .5)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.copperLight,
                child: Icon(_mealIcons[k], color: AppColors.copper, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _mealName(k),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      time,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => logMeal(context, k),
                icon: Icon(list.isEmpty ? Icons.edit_outlined : Icons.add),
                label: Text(list.isEmpty ? 'سجّل' : 'زيد'),
              ),
            ],
          ),
          for (final x in list) _entry(x),
        ],
      ),
    );
  }

  Widget _entry(Map<String, dynamic> x) {
    final r = x['r'] is Map ? x['r'] as Map : const {};
    final items = r['items'] is List ? r['items'] as List : const [];
    final score = NutData.scoreOf(x);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${x['text'] ?? ''}'),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final i in items)
                  if (i is Map) _verdictChip('${i['name']}', '${i['v']}'),
              ],
            ),
          ],
          if ('${r['brain'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '${r['brain']}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
          Row(
            children: [
              if (score > 0) _scoreChip('$score/10', score),
              const Spacer(),
              TextButton(
                onPressed: () => showMealResult(context, x),
                child: const Text('التفاصيل'),
              ),
              IconButton(
                tooltip: 'حذف',
                onPressed: () => NutStore.instance.deleteMeal('${x['id']}'),
                icon: const Icon(Icons.delete_outline, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _week(NutData o, DateTime now) {
    final days = [
      for (var i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
    ];
    Widget legend(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 4, backgroundColor: c),
        const SizedBox(width: 4),
        Text(t, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(),
      child: Column(
        children: [
          SizedBox(
            height: 120,
            child: Row(
              children: [
                for (final d in days)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final x = o.peek(nutDate(d));
                        final avg = NutData.avgOf(x);
                        final h = (NutData.cupsOf(x).length / o.goal).clamp(
                          0.0,
                          1.0,
                        );
                        return Column(
                          children: [
                            Expanded(
                              child: Container(
                                width: 14,
                                alignment: Alignment.bottomCenter,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF8FD),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: FractionallySizedBox(
                                  heightFactor: h < .04 ? .04 : h,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: h >= 1
                                          ? const Color(0xFF0369A1)
                                          : _waterBlue,
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            CircleAvatar(
                              radius: 4,
                              backgroundColor: avg > 0
                                  ? _scoreColor(avg)
                                  : AppColors.border,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _weekNames[d.weekday % 7],
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              legend(_waterBlue, 'أكواب الماي'),
              legend(_scoreColor(9), 'أكل زين'),
              legend(_scoreColor(6), 'عادي'),
              legend(_scoreColor(3), 'يحتاج تعديل'),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- ideas ----------
  Future<void> _ideas(BuildContext context) async {
    final h = DateTime.now().hour;
    final meal = h < 11
        ? 'breakfast'
        : h < 16
        ? 'lunch'
        : h < 19
        ? 'snack'
        : 'dinner';
    final f = NutStore.instance.ideas(meal);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: FutureBuilder(
            future: f,
            builder: (_, s) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sheetHead(
                  Icons.auto_awesome,
                  'اقتراحات لل${_noAl(_mealName(meal))}',
                  'أكلات بسيطة تقوي الذاكرة والتركيز',
                ),
                if (!s.hasData)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 10),
                        Text('المعلم يختارلك...'),
                      ],
                    ),
                  )
                else ...[
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final (n, why) in s.data!.$1)
                          _itemRow(Icons.eco_outlined, 0xFF16A34A, n, why),
                      ],
                    ),
                  ),
                  _note(Icons.lightbulb_outline, s.data!.$2, tip: true),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => Navigator.pop(bc),
                  child: const Text('تمام'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- settings ----------
  Future<void> _settings(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => const _NutSettings(),
    );
  }
}

Widget _sheetHead(IconData ic, String t, String sub, {Widget? end}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Row(
    children: [
      CircleAvatar(
        radius: 20,
        backgroundColor: AppColors.copperLight,
        child: Icon(ic, color: AppColors.copper),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            Text(
              sub,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
      ?end,
    ],
  ),
);

Widget _verdictChip(String name, String v) {
  final c = Color(nutVerdicts[v]?.$2 ?? 0xFFD97706);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      name,
      style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

Widget _itemRow(
  IconData ic,
  int color,
  String title,
  String why, {
  String? tag,
}) {
  final c = Color(color);
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .07),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(ic, color: c, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: title,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (tag != null)
                      TextSpan(
                        text: '  $tag',
                        style: TextStyle(color: c, fontSize: 12),
                      ),
                  ],
                ),
              ),
              Text(
                why,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _note(IconData ic, String t, {bool tip = false}) => Container(
  margin: const EdgeInsets.only(top: 8),
  padding: const EdgeInsets.all(10),
  decoration: BoxDecoration(
    color: tip ? const Color(0xFFFEF3C7) : AppColors.greenLight,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        ic,
        size: 18,
        color: tip ? const Color(0xFFB45309) : AppColors.green,
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(t, style: const TextStyle(fontSize: 13))),
    ],
  ),
);

/// "What did you eat" for [meal], then the verdict (website fdLog / fdRate).
Future<void> logMeal(BuildContext context, String meal) async {
  final entry = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => _LogSheet(meal: meal),
  );
  if (entry != null && context.mounted) await showMealResult(context, entry);
}

class _LogSheet extends StatefulWidget {
  const _LogSheet({required this.meal});
  final String meal;

  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  final _c = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _chip(String t) {
    final v = _c.text.trim();
    _c.text = v.isNotEmpty ? '$v، $t' : t;
    _c.selection = TextSelection.collapsed(offset: _c.text.length);
  }

  Future<void> _rate() async {
    final text = _c.text.trim();
    if (_busy) return;
    if (text.length < 2) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اكتب شنو أكلت')));
      return;
    }
    setState(() => _busy = true);
    final e = await NutStore.instance.rate(widget.meal, text);
    if (mounted) Navigator.pop(context, e);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHead(
              _mealIcons[widget.meal] ?? Icons.restaurant,
              'شنو أكلت بال${_noAl(_mealName(widget.meal))}؟',
              'اكتب كل شي، وأكلك شنو يفيد مخك وشنو يضره',
            ),
            TextField(
              controller: _c,
              autofocus: true,
              enabled: !_busy,
              minLines: 3,
              maxLines: 5,
              maxLength: 400,
              decoration: const InputDecoration(
                hintText: 'مثلاً: بيضتين وخبز وشاي',
                border: OutlineInputBorder(),
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in nutChips)
                  ActionChip(
                    label: Text(c),
                    onPressed: _busy ? null : () => _chip(c),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _rate,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(_busy ? 'المعلم يقيّم أكلك' : 'قيّم أكلي'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A rated meal in full (website _fdSheet with res).
Future<void> showMealResult(BuildContext context, Map entry) {
  final r = entry['r'] is Map ? entry['r'] as Map : const {};
  final items = r['items'] is List ? r['items'] as List : const [];
  final next = r['next'] is List ? r['next'] as List : const [];
  final score = NutData.scoreOf(entry);
  final meal = '${entry['meal']}';
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (bc) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(bc).height * .85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            _sheetHead(
              _mealIcons[meal] ?? Icons.restaurant,
              _mealName(meal),
              '${entry['text'] ?? ''}',
              end: score > 0
                  ? Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$score',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const TextSpan(text: '/10'),
                        ],
                      ),
                      style: TextStyle(color: _scoreColor(score)),
                    )
                  : null,
            ),
            if (items.isNotEmpty)
              for (final i in items)
                if (i is Map)
                  _itemRow(
                    switch (i['v']) {
                      'good' => Icons.thumb_up_alt_outlined,
                      'bad' => Icons.thumb_down_alt_outlined,
                      _ => Icons.remove,
                    },
                    nutVerdicts[i['v']]?.$2 ?? 0xFFD97706,
                    '${i['name']}',
                    '${i['why'] ?? ''}',
                    tag: nutVerdicts[i['v']]?.$1,
                  ),
            if (items.isEmpty)
              const Text(
                'ما عرفت هالأكلات، جرب تكتبها بأسماء أوضح (مثلاً: بيض، تمن ومرق، شاورما).',
                style: TextStyle(color: AppColors.muted),
              ),
            if ('${r['brain'] ?? ''}'.isNotEmpty)
              _note(Icons.psychology_outlined, '${r['brain']}'),
            if ('${r['tip'] ?? ''}'.isNotEmpty)
              _note(Icons.lightbulb_outline, '${r['tip']}', tip: true),
            if (next.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'جرب بالوجبة الجاية',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final x in next) Chip(label: Text('$x'))],
              ),
            ],
            if (r['local'] == true)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'تقييم سريع من التطبيق (المعلم ما كان متاح).',
                  style: TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(bc),
              child: const Text('تمام'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NutSettings extends StatefulWidget {
  const _NutSettings();

  @override
  State<_NutSettings> createState() => _NutSettingsState();
}

class _NutSettingsState extends State<_NutSettings> {
  NutData? _o;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final o = await NutStore.instance.load();
    if (mounted) setState(() => _o = o);
  }

  Future<void> _set(String f, Object v) async {
    await NutStore.instance.setField(f, v);
    await _load();
  }

  Future<void> _time(String f, String cur) async {
    final m = nutMin(cur);
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (t == null) return;
    await _set(
      f,
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
    );
  }

  Widget _timeRow(String label, String f, String cur) => ListTile(
    dense: true,
    title: Text(label),
    trailing: OutlinedButton(
      onPressed: () => _time(f, cur),
      child: Text(nutFmt12(cur)),
    ),
  );

  Widget _pick(
    String label,
    String f,
    List<int> list,
    int cur,
    String Function(int) lbl,
  ) => ListTile(
    dense: true,
    title: Text(label),
    trailing: DropdownButton<int>(
      value: list.contains(cur) ? cur : null,
      items: [
        for (final v in list) DropdownMenuItem(value: v, child: Text(lbl(v))),
      ],
      onChanged: (v) {
        if (v != null) _set(f, v);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final o = _o;
    if (o == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return SafeArea(
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            _sheetHead(
              Icons.notifications_active_outlined,
              'التنبيهات',
              'تكدر تطفيها أو تغير أوقاتها',
            ),
            SwitchListTile(
              title: const Text('تنبيه الوجبات'),
              subtitle: const Text('قبل كل وجبة بربع ساعة'),
              value: o.mealOn,
              onChanged: (v) => _set('mealOn', v),
            ),
            if (o.mealOn)
              for (final k in const ['breakfast', 'lunch', 'dinner'])
                _timeRow(_mealName(k), 'meal.$k', '${o.meals[k]}'),
            SwitchListTile(
              title: const Text('تذكير الماي'),
              subtitle: const Text('يذكرك تشرب لحد ما تكمل هدفك'),
              value: o.waterOn,
              onChanged: (v) => _set('waterOn', v),
            ),
            if (o.waterOn) ...[
              _pick(
                'كل شكد',
                'every',
                const [45, 60, 90, 120, 180],
                o.every,
                (v) => v < 60
                    ? '$v دقيقة'
                    : v == 60
                    ? 'ساعة'
                    : v == 90
                    ? 'ساعة ونص'
                    : '${v ~/ 60} ساعات',
              ),
              _timeRow('من', 'from', o.from),
              _timeRow('إلى', 'to', o.to),
            ],
            _pick(
              'هدف الماي',
              'goal',
              const [6, 7, 8, 9, 10, 12],
              o.goal,
              (v) => '$v أكواب',
            ),
            _pick(
              'حجم الكوب',
              'cup',
              const [200, 250, 300, 500],
              o.cup,
              (v) => '$v مل',
            ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'التنبيهات تطلع والتطبيق مفتوح.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تمام'),
            ),
          ],
        ),
      ),
    );
  }
}
