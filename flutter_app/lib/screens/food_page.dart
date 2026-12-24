import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/nutrition.dart';
import '../data/reminders.dart';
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: o == null
            ? const Center(child: CircularProgressIndicator())
            : _body(o),
      ),
    );
  }

  Widget _body(NutData o) {
    final now = DateTime.now(), today = nutDate(now);
    final day = o.peek(today);
    final avg = NutData.avgOf(day);
    final top = MediaQuery.paddingOf(context).top;
    final logged = {for (final x in NutData.mealsOf(day)) '${x['meal']}'}
        .where(nutMealOrder.contains)
        .length;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _hero(top, o, day, avg, logged),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _water(o, day, now),
              _head(
                Icons.restaurant_menu_rounded,
                'وجباتي اليوم',
                avg > 0 ? _scoreChip('معدل أكلك $avg/10', avg) : null,
              ),
              for (final k in nutMealOrder) _mealCard(o, day, k),
              _head(
                Icons.psychology_alt_rounded,
                'أكلات تقوي الذاكرة',
                _pill(
                  Icons.auto_awesome,
                  'اقترحلي',
                  AppColors.copper,
                  () => _ideas(context),
                ),
              ),
              _ideaStrip(today),
              _head(Icons.insights_rounded, 'آخر 7 أيام', null),
              _week(o, now),
            ],
          ),
        ),
      ],
    );
  }

  // ----- the green top: title, and today in three numbers -----
  Widget _hero(
    double top,
    NutData o,
    Map<String, dynamic> day,
    int avg,
    int logged,
  ) {
    final cups = NutData.cupsOf(day).length;
    Widget glassBtn(IconData ic, String tip, VoidCallback on) => Material(
      color: Colors.white.withValues(alpha: .14),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tip,
        onPressed: on,
        icon: AkIcon(ic, color: Colors.white, size: 22),
      ),
    );
    Widget ring(double d) => IgnorePointer(
      child: Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: .08),
            width: 22,
          ),
        ),
      ),
    );
    Widget stat(IconData ic, Color ac, String v, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
        ),
        child: Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: ac.withValues(alpha: .22),
                shape: BoxShape.circle,
              ),
              child: AkIcon(ic, color: ac, size: 19),
            ),
            const SizedBox(height: 8),
            FullText(
              v,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            FullText(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .78),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
    return ClipPath(
      clipper: _Curve(),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 54),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF2A7A50), AppColors.green, AppColors.greenDark],
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PositionedDirectional(top: -60, start: -70, child: ring(200)),
            PositionedDirectional(bottom: -40, end: -50, child: ring(150)),
            Column(
              children: [
                Row(
                  children: [
                    glassBtn(
                      Icons.arrow_forward_rounded,
                      'رجوع',
                      () => Navigator.of(context).maybePop(),
                    ),
                    const Expanded(
                      child: Text(
                        'غذائي ومائي',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    glassBtn(
                      Icons.notifications_active_outlined,
                      'التنبيهات',
                      () => _settings(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'اشرب ماي وكل زين، وتركيزك يصير أحسن',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .85),
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    stat(
                      Icons.water_drop_rounded,
                      const Color(0xFF7DD3FC),
                      '$cups/${o.goal}',
                      'أكواب الماي',
                    ),
                    const SizedBox(width: 10),
                    stat(
                      Icons.restaurant_rounded,
                      const Color(0xFFE9C987),
                      avg > 0 ? '$avg/10' : '—',
                      'تقييم أكلك',
                    ),
                    const SizedBox(width: 10),
                    stat(
                      Icons.check_circle_rounded,
                      const Color(0xFF86EFAC),
                      '$logged/${nutMealOrder.length}',
                      'وجبات سجّلتها',
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _head(IconData ic, String t, Widget? end) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: AkIcon(ic, color: AppColors.green, size: 18),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
          ),
        ),
        ?end,
      ],
    ),
  );

  Widget _pill(IconData ic, String t, Color c, VoidCallback on) => Material(
    color: c.withValues(alpha: .1),
    borderRadius: BorderRadius.circular(30),
    child: InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: on,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AkIcon(ic, size: 16, color: c),
            const SizedBox(width: 5),
            Text(
              t,
              style: TextStyle(
                color: c,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _scoreChip(String t, int s) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

  // ----- water: a round glass that fills, drops for the cups -----
  Widget _water(NutData o, Map<String, dynamic> day, DateTime now) {
    final cups = NutData.cupsOf(day).length, goal = o.goal;
    final pct = (cups / goal).clamp(0.0, 1.0);
    var liters = (cups * o.cup / 1000).toStringAsFixed(2);
    if (liters.endsWith('0')) liters = liters.substring(0, liters.length - 1);
    if (liters.endsWith('.0')) liters = liters.substring(0, liters.length - 2);
    final left = goal - cups;
    final next = o.nextWater(now);
    final done = cups >= goal;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.water_drop_rounded, color: _waterBlue, size: 20),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'ماي اليوم',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _waterBlue.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$liters لتر',
                  style: const TextStyle(
                    color: Color(0xFF0369A1),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _WaterGlass(
                key: ValueKey('glass-$_pour'),
                pct: pct,
                cups: cups,
                goal: goal,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      done
                          ? 'كمّلت هدفك اليوم، عاشت إيدك.'
                          : 'باقيلك $left ${left == 1 ? 'كوب' : 'أكواب'} حتى توصل هدفك',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppColors.text,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 2,
                      runSpacing: 2,
                      children: [
                        for (var i = 0; i < goal; i++)
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            transitionBuilder: (c, a) =>
                                ScaleTransition(scale: a, child: c),
                            child: Icon(
                              i < cups
                                  ? Icons.water_drop_rounded
                                  : Icons.water_drop_outlined,
                              key: ValueKey(i < cups),
                              size: 19,
                              color: i < cups
                                  ? _waterBlue
                                  : const Color(0xFFBAE6FD),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _waterBlue,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => _drink(1),
                  icon: const AkIcon(Icons.add_rounded, size: 20),
                  label: const Text(
                    'شربت كوب',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              if (cups > 0) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton.outlined(
                    tooltip: 'رجّع كوب',
                    style: IconButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFBAE6FD)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () => _drink(-1),
                    icon: const Icon(
                      Icons.remove_rounded,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                AkIcon(
                  o.waterOn
                      ? Icons.notifications_none_rounded
                      : Icons.notifications_off_outlined,
                  size: 16,
                  color: const Color(0xFF0369A1),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    !o.waterOn
                        ? 'تذكير الماي طافي'
                        : next.isNotEmpty
                        ? 'التذكير الجاي $next'
                        : 'التذكير يرجع باچر من ${nutFmt12(o.from)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF0C4A6E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ----- a meal: its time, logged or not, and what was eaten -----
  Widget _mealCard(NutData o, Map<String, dynamic> day, String k) {
    final list = NutData.mealsOf(day).where((x) => x['meal'] == k).toList();
    final time = k == 'snack' ? 'بين الوجبات' : nutFmt12('${o.meals[k]}');
    final has = list.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: cardDecoration(radius: 20).copyWith(
        border: Border.all(
          color: has
              ? AppColors.green.withValues(alpha: .35)
              : const Color(0x0F2A2622),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: has
                        ? [AppColors.greenLight, const Color(0xFFD2E6D7)]
                        : [AppColors.copperLight, const Color(0xFFF2D6C1)],
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  _mealIcons[k],
                  color: has ? AppColors.green : AppColors.copper,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _mealName(k),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          has
                              ? Icons.check_circle_rounded
                              : Icons.schedule_rounded,
                          size: 13,
                          color: has ? AppColors.green : AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            has ? 'سجّلتها · $time' : time,
                            style: TextStyle(
                              fontSize: 12,
                              color: has ? AppColors.green : AppColors.muted,
                              fontWeight: has
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              has
                  ? _pill(
                      Icons.add_rounded,
                      'زيد',
                      AppColors.green,
                      () => logMeal(context, k),
                    )
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      onPressed: () => logMeal(context, k),
                      icon: const AkIcon(Icons.edit_rounded, size: 16),
                      label: const Text(
                        'سجّل',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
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
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (score > 0) ...[_ScoreRing(score), const SizedBox(width: 10)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${x['text'] ?? ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                    if ('${r['brain'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        '${r['brain']}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final i in items)
                  if (i is Map) _verdictChip('${i['name']}', '${i['v']}'),
              ],
            ),
          ],
          Row(
            children: [
              const Spacer(),
              TextButton.icon(
                onPressed: () => showMealResult(context, x),
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: const Text('التفاصيل'),
              ),
              IconButton(
                tooltip: 'حذف',
                onPressed: () => NutStore.instance.deleteMeal('${x['id']}'),
                icon: const AkIcon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ----- today's ideas, side by side -----
  Widget _ideaStrip(String today) {
    final ideas = nutDailyIdeas(today);
    return SizedBox(
      height: 146,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: ideas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final (t, m, why) = ideas[i];
          return Container(
            width: 190,
            padding: const EdgeInsets.all(14),
            decoration: cardDecoration(radius: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.copperLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _mealIcons[m],
                        color: AppColors.copper,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _mealName(m),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.copper,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  t,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(
                    why,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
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
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(t, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: cardDecoration(radius: 24),
      child: Column(
        children: [
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, d) in days.indexed)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final x = o.peek(nutDate(d));
                        final avg = NutData.avgOf(x);
                        final n = NutData.cupsOf(x).length;
                        final h = (n / o.goal).clamp(0.0, 1.0);
                        final isToday = i == days.length - 1;
                        return Column(
                          children: [
                            Text(
                              n > 0 ? '$n' : '',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Color(0xFF0369A1),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Expanded(
                              child: Container(
                                width: 18,
                                alignment: Alignment.bottomCenter,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0F9FF),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    begin: 0,
                                    end: h < .05 ? .05 : h,
                                  ),
                                  duration: Duration(
                                    milliseconds: 500 + i * 70,
                                  ),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, _) => FractionallySizedBox(
                                    heightFactor: v,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: h >= 1
                                              ? const [
                                                  Color(0xFF0EA5E9),
                                                  Color(0xFF0369A1),
                                                ]
                                              : const [
                                                  Color(0xFF7DD3FC),
                                                  _waterBlue,
                                                ],
                                        ),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 7),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: avg > 0
                                    ? _scoreColor(avg)
                                    : AppColors.border,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: isToday
                                  ? BoxDecoration(
                                      color: AppColors.green,
                                      borderRadius: BorderRadius.circular(8),
                                    )
                                  : null,
                              child: FullText(
                                isToday ? 'اليوم' : _weekNames[d.weekday % 7],
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isToday
                                      ? Colors.white
                                      : AppColors.muted,
                                  fontWeight: isToday
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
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
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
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
        child: AkIcon(ic, color: AppColors.copper),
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
        AkIcon(ic, color: c, size: 20),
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
      AkIcon(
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
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                Reminders.instance.supported
                    ? 'التنبيهات توصلك حتى لو التطبيق مسدود.'
                    : 'التنبيهات تطلع والتطبيق مفتوح.',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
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

class _Curve extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 34)
    ..quadraticBezierTo(s.width / 2, s.height + 8, s.width, s.height - 34)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(_Curve oldClipper) => false;
}

/// A round glass of water: the level rises to [pct] with a soft wave that
/// moves for a few seconds after it opens or a cup is added, then rests.
class _WaterGlass extends StatefulWidget {
  final double pct;
  final int cups, goal;
  const _WaterGlass({
    super.key,
    required this.pct,
    required this.cups,
    required this.goal,
  });

  @override
  State<_WaterGlass> createState() => _WaterGlassState();
}

class _WaterGlassState extends State<_WaterGlass>
    with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..forward();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 112,
    height: 112,
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: widget.pct),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, level, _) => RepaintBoundary(
        child: CustomPaint(
          painter: _GlassPainter(level, _wave),
          child: Center(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${widget.cups}',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  TextSpan(
                    text: '/${widget.goal}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              style: TextStyle(
                color: level > .55 ? Colors.white : const Color(0xFF0C4A6E),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _GlassPainter extends CustomPainter {
  final double level;
  final Animation<double> wave;
  _GlassPainter(this.level, this.wave) : super(repaint: wave);

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFF0F9FF));
    if (level > 0) {
      canvas.save();
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: c, radius: r - 5)),
      );
      // the wave calms down as the animation ends
      final t = wave.value, amp = 5 * (1 - Curves.easeOut.transform(t)) + 1.5;
      final y = s.height - (s.height - 10) * level - 5;
      Path surf(double phase, double a) {
        final p = Path()..moveTo(0, s.height);
        for (var x = 0.0; x <= s.width; x += 4) {
          p.lineTo(x, y + a * math.sin(x / s.width * 2 * math.pi + phase));
        }
        return p
          ..lineTo(s.width, s.height)
          ..close();
      }

      canvas.drawPath(
        surf(t * 6 * math.pi + 1.4, amp),
        Paint()..color = const Color(0x557DD3FC),
      );
      canvas.drawPath(
        surf(t * 6 * math.pi, amp),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
          ).createShader(Offset.zero & s),
      );
      canvas.restore();
    }
    canvas.drawCircle(
      c,
      r - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFFBAE6FD),
    );
    // a soft shine on the glass
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r - 12),
      math.pi * 1.1,
      math.pi * .35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .7),
    );
  }

  @override
  bool shouldRepaint(_GlassPainter old) => old.level != level;
}

/// A meal's score in a small ring.
class _ScoreRing extends StatelessWidget {
  final int score;
  const _ScoreRing(this.score);

  @override
  Widget build(BuildContext context) {
    final c = _scoreColor(score);
    return SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: score / 10,
            strokeWidth: 4,
            color: c,
            backgroundColor: c.withValues(alpha: .15),
            strokeCap: StrokeCap.round,
          ),
          Text(
            '$score/10',
            style: TextStyle(
              color: c,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
