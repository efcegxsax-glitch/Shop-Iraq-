import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/auth.dart';
import '../data/city_presence.dart';
import '../data/city_study.dart';
import '../data/models.dart' show arabicDigits;
import '../data/one_timer.dart';
import '../data/points.dart';
import '../data/study_goal.dart';
import '../data/study_log.dart';
import '../widgets/ak_icon.dart';
import '../widgets/city_scene.dart';
import '../widgets/common.dart';
import '../widgets/my_room_sound/room_sound.dart';
import '../widgets/screen_on.dart';

part 'city_timer.dart';

const _ink = AppColors.green;
const _title = TextStyle(
  color: _ink,
  fontSize: 23,
  fontWeight: FontWeight.w900,
);
const _body = TextStyle(
  fontSize: 16,
  fontWeight: FontWeight.w700,
  color: AppColors.text,
);
const _muted = TextStyle(fontSize: 13, color: AppColors.muted);

Future<void> _push(BuildContext c, Widget page) async {
  await Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => page));
}

Widget _card(Widget content, {Color color = Colors.white, double pad = 16}) =>
    Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: AppColors.border),
      ),
      child: content,
    );
Widget _primary(
  String title,
  VoidCallback? press, {
  IconData symbol = Icons.play_arrow_rounded,
}) => SizedBox(
  width: double.infinity,
  child: FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: _ink,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 56),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    onPressed: press,
    icon: Icon(symbol, size: 25),
    label: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
    ),
  ),
);
Widget _page(String title, List<Widget> children, Widget action) => Scaffold(
  backgroundColor: AppColors.bg,
  appBar: AppBar(
    title: Text(title, style: _title),
    centerTitle: true,
    backgroundColor: AppColors.bg,
    foregroundColor: _ink,
  ),
  body: SafeArea(
    top: false,
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 550),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
          children: children,
        ),
      ),
    ),
  ),
  bottomNavigationBar: SafeArea(
    top: false,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 550),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 7, 16, 13),
          child: action,
        ),
      ),
    ),
  ),
);

class CityShortcuts extends StatelessWidget {
  const CityShortcuts({super.key});
  @override
  Widget build(BuildContext context) {
    Widget item(String label, AkArt art, Widget page) => Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: () => _push(context, page),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
            child: Column(
              children: [
                AkIcon.art(art, size: 36),
                const SizedBox(height: 5),
                FullText(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Row(
        children: [
          item('أنقذني', AkArt.rescue, const RescuePage()),
          const SizedBox(width: 8),
          item('بغداد تنوّر', AkArt.city, const CityTimerPage()),
          const SizedBox(width: 8),
          item('صندوق اليوم', AkArt.chest, const ChestPage()),
        ],
      ),
    );
  }
}

class RescuePage extends StatefulWidget {
  const RescuePage({super.key});
  @override
  State<RescuePage> createState() => _RescueState();
}

class _RescueState extends State<RescuePage> {
  String subject = studySubjects.contains(StudyLog.instance.subject)
      ? StudyLog.instance.subject
      : 'الفيزياء';
  int minutes = 55;
  final topics = TextEditingController();
  @override
  void dispose() {
    topics.dispose();
    super.dispose();
  }

  List<CityStep> get plan =>
      rescuePlan(subject, minutes, topics.text.split(RegExp('[،,\n]')));
  Future<void> _chooseSubject() async {
    final s = await _pick<String>(
      context,
      'اختار المادة',
      studySubjects,
      subject,
      (x) => x,
    );
    if (s != null && mounted) {
      setState(() {
        if (subject != s) topics.clear();
        subject = s;
      });
    }
  }

  Future<void> _time() async {
    int value = minutes;
    final m = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('شكد عندك وقت؟', style: _title),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final n in [30, 55, 90, 120, 180, 240])
                      ChoiceChip(
                        label: Text(minutesText(n)),
                        selected: n == value,
                        onSelected: (_) => change(() => value = n),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'ناقص خمس دقايق',
                      onPressed: value > 10
                          ? () => change(() => value -= 5)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: Text(
                        minutesText(value),
                        textAlign: TextAlign.center,
                        style: _body,
                      ),
                    ),
                    IconButton(
                      tooltip: 'زائد خمس دقايق',
                      onPressed: value < 720
                          ? () => change(() => value += 5)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                Slider(
                  min: 10,
                  max: 720,
                  divisions: 142,
                  value: value.toDouble(),
                  onChanged: (v) => change(() => value = v.round()),
                ),
                _primary(
                  'رتّب الخطة',
                  () => Navigator.pop(context, value),
                  symbol: Icons.check,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (m != null && mounted) setState(() => minutes = m);
  }

  @override
  Widget build(BuildContext context) {
    final steps = plan;
    final study = steps
        .where((s) => !s.rest)
        .fold<int>(0, (n, s) => n + s.minutes);
    Widget field(String label, VoidCallback action) => Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: action,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            child: Row(
              children: [
                Expanded(child: FullText(label, style: _body)),
                const Icon(Icons.expand_more_rounded),
              ],
            ),
          ),
        ),
      ),
    );
    return _page(
      'أنقذني',
      [
        _card(
          Row(
            children: [
              const Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FullText('امتحانك باچر؟', style: _title),
                    SizedBox(height: 5),
                    FullText('خلّ نرتّب وقتك', style: _title),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Image.asset(
                  AkArt.rescue.asset,
                  fit: BoxFit.contain,
                  height: 134,
                ),
              ),
            ],
          ),
          color: const Color(0xffe3efdd),
          pad: 12,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            field(subject, _chooseSubject),
            const SizedBox(width: 10),
            field(minutesText(minutes), _time),
          ],
        ),
        const SizedBox(height: 11),
        TextField(
          controller: topics,
          onChanged: (_) => setState(() {}),
          maxLength: 130,
          maxLines: 2,
          minLines: 1,
          decoration: InputDecoration(
            fillColor: Colors.white,
            filled: true,
            counterText: '',
            border: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(16),
            ),
            labelText: 'الفصول من الأصعب للأسهل (اختياري)',
            hintText: 'مثلاً الكهرباء، الموجات',
            prefixIcon: AkIcon.art(AkArt.edit, size: 23),
          ),
        ),
        const SizedBox(height: 19),
        Row(
          children: [
            const Expanded(child: FullText('خطة الليلة', style: _title)),
            Text('$study د دراسة', style: _muted),
          ],
        ),
        const SizedBox(height: 11),
        _card(
          Column(
            children: [
              for (final (i, s) in steps.indexed) ...[
                if (i > 0) const Divider(height: 25, color: AppColors.border),
                Row(
                  children: [
                    if (s.rest)
                      const Icon(Icons.coffee_rounded, color: _ink, size: 32)
                    else
                      AkIcon.art(
                        i == steps.length - 1 ? AkArt.exams : AkArt.weekPlan,
                        size: 35,
                      ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.name, style: _body)),
                    const SizedBox(width: 8),
                    _card(
                      Text('${s.minutes} د', style: _body),
                      pad: 8,
                      color: s.rest
                          ? AppColors.copperLight
                          : AppColors.greenLight,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'تدرس بشبّاك بغداد وتكمّل كل فقرة بضغطة. الاستراحة ما تنحسب من الهدف.',
          style: _muted,
        ),
      ],
      _primary('ابدأ الدراسة', () {
        FocusScope.of(context).unfocus();
        _push(context, CityTimerPage(plan: CityRun(subject, steps)));
      }),
    );
  }
}

Future<T?> _pick<T>(
  BuildContext context,
  String title,
  List<T> items,
  T selected,
  String Function(T) name,
) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      children: [
        ListTile(title: Text(title, style: _title)),
        for (final i in items)
          ListTile(
            title: Text(name(i)),
            selected: i == selected,
            trailing: i == selected
                ? const Icon(Icons.check, color: _ink)
                : null,
            onTap: () => Navigator.pop(c, i),
          ),
      ],
    ),
  ),
);

class ChestPage extends StatefulWidget {
  const ChestPage({super.key});
  @override
  State<ChestPage> createState() => _ChestState();
}

class _ChestState extends State<ChestPage> with WidgetsBindingObserver {
  CityBook? book;
  bool busy = false;
  Timer? midnight;
  int serial = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Auth.instance.addListener(_account);
    _refresh();
  }

  void _account() {
    if (book?.current == false) {
      setState(() => book = null);
      _refresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      _refresh();
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    Auth.instance.removeListener(_account);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final epoch = ++serial;
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _refresh,
    );
    final b = await CityBook.load();
    if (!mounted || serial != epoch || !b.current) return;
    setState(() => book = b);
    await b.sync();
    if (!mounted ||
        serial != epoch ||
        !b.current ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await b.save();
    if (mounted) setState(() {});
  }

  Future<void> _claim(CityBook b) async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await b.claim(DateTime.now().millisecondsSinceEpoch);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) {
      _refresh();
      return;
    }
    final use = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: AkIcon.art(AkArt.chest, size: 88),
        title: const Text('مبروك!'),
        content: Text('انضافت ${b.received} لمجموعتك على هذا الجهاز.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('تم'),
          ),
          if (b.count <= 4)
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('استخدمها هسه'),
            ),
        ],
      ),
    );
    if (mounted && use == true) {
      switch (b.count) {
        case 1:
          b.theme = 1;
        case 2:
          b.audio = 'river';
          b.soundOn = true;
        case 3:
          b.theme = 2;
        case 4:
          b.audio = 'riverRain';
          b.soundOn = true;
      }
      await b.save();
      if (mounted) await _openTimer();
    }
  }

  Future<void> _openTimer() async {
    serial++;
    await _push(context, const CityTimerPage());
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final b = book;
    if (b == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final goal = b.goal;
    final title = b.claimed
        ? 'استلمت هدية اليوم'
        : b.ready
        ? 'عاشت إيدك!'
        : 'باقي ${minutesText(goal - b.today)}';
    return _page(
      'صندوق اليوم',
      [
        Center(
          child: Image.asset(
            AkArt.chest.asset,
            height: math
                .min(245, MediaQuery.sizeOf(context).height * .28)
                .toDouble(),
          ),
        ),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: _title),
        const SizedBox(height: 4),
        Text(
          b.claimed
              ? 'هدية جديدة تنتظرك باچر'
              : b.ready
              ? 'كمّلت هدفك اليوم'
              : 'كمّل هدفك وافتح صندوقك',
          textAlign: TextAlign.center,
          style: _body,
        ),
        const SizedBox(height: 20),
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('وقت الدراسة', style: _body)),
                  TextButton(
                    onPressed: () async {
                      final value = await _pick<int>(
                        context,
                        'هدف دراستي اليوم',
                        goalChoices,
                        goal,
                        minutesText,
                      );
                      if (value != null && mounted) {
                        await StudyToday.instance.setGoal(value);
                        if (mounted) _refresh();
                      }
                    },
                    child: const Text('تعديل الهدف'),
                  ),
                ],
              ),
              Text('${b.today} من $goal دقيقة', style: _muted),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (b.today / goal).clamp(0, 1).toDouble(),
                minHeight: 11,
                borderRadius: BorderRadius.circular(10),
                color: _ink,
                backgroundColor: AppColors.greenLight,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          Row(
            children: [
              if ((b.claimed ? b.count : b.count + 1).isEven && b.count <= 4)
                const Icon(Icons.graphic_eq, color: _ink, size: 37)
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    cityImage,
                    width: 76,
                    height: 64,
                    fit: BoxFit.cover,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.claimed ? 'هدية اليوم' : 'هديتك الجاية',
                      style: _muted,
                    ),
                    Text(b.claimed ? b.received : b.prize, style: _body),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          b.owner == null
              ? 'للزائر تنحسب دراسة بغداد على هذا الجهاز. سجّل دخول حتى تدخل جلساتك من بقية المؤقّتات.'
              : 'تنحسب دقايقك المسجّلة بكل المؤقّتات. الهدايا محفوظة على هذا الجهاز.',
          style: _muted,
        ),
        if (b.count > 0)
          Padding(
            padding: const EdgeInsets.only(top: 13),
            child: Text('مجموعتي • ${b.count}', style: _body),
          ),
        if (b.count > 0)
          Wrap(
            spacing: 6,
            children: [
              for (final name in cityPrizes.take(b.count))
                Chip(label: Text(name)),
              if (b.count > 4) Chip(label: Text('${b.count - 4} نجوم بغداد')),
            ],
          ),
        if (b.today > 0)
          TextButton.icon(
            onPressed: () => shareStudy(context, b.today),
            icon: const AkIcon(Icons.share),
            label: const Text('شارك إنجاز اليوم'),
          ),
      ],
      b.ready
          ? _primary(
              'استلم هديتك',
              busy ? null : () => _claim(b),
              symbol: Icons.card_giftcard,
            )
          : _primary('افتح مؤقّت بغداد', _openTimer),
    );
  }
}
