// تراكماتي: the lessons a student fell behind on (lib/data/backlog.dart),
// the plan that spreads them over the days left, and how to finish each one.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/backlog.dart';
import '../data/study_goal.dart' show minutesText;
import '../data/study_log.dart';
import '../widgets/ak_icon.dart';
import '../widgets/common.dart';
import '../widgets/free_turn.dart';
import '../widgets/subject_float.dart';
import 'board_page.dart';
import 'timer_page.dart';
import 'tutor_page.dart';

const _ink = AppColors.green;
const _h1 = TextStyle(
  fontSize: 24,
  fontWeight: FontWeight.w900,
  color: AppColors.text,
);
const _h2 = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w900,
  color: AppColors.text,
);
const _body = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: AppColors.text,
);
const _muted = TextStyle(fontSize: 13, color: AppColors.muted);

Widget _card(
  Widget child, {
  double pad = 16,
  Color color = Colors.white,
  Color? border,
}) => Container(
  padding: EdgeInsets.all(pad),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: border ?? AppColors.border),
  ),
  child: child,
);

Widget _subjectBadge(String s, {double size = 46}) {
  final (icon, fg, bg) = blSubjectLook(s);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(icon, color: fg, size: size * .52),
  );
}

Widget _levelChip(int lv) {
  final (fg, bg) = switch (lv) {
    2 => (AppColors.red, AppColors.alertBg),
    1 => (AppColors.copper, AppColors.copperLight),
    _ => (_ink, AppColors.greenLight),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      blLevels[lv],
      style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w800),
    ),
  );
}

Widget _primary(
  String label,
  VoidCallback? onTap, {
  IconData icon = Icons.timer_outlined,
}) => SizedBox(
  width: double.infinity,
  child: FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: _ink,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 56),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
    ),
    onPressed: onTap,
    icon: Icon(icon),
    label: Text(label),
  ),
);

/// Opens the timer on a focus session of [mins] for [subject].
Future<void> blStudy(BuildContext context, String subject, int mins) async {
  if (studySubjects.contains(subject)) {
    await StudyLog.instance.setSubject(subject);
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SubjectFloat(
        child: FreeTurn(child: TimerPage(focusMinutes: mins)),
      ),
    ),
  );
}

String _lessonsText(int n) => n == 1
    ? 'درس واحد'
    : n == 2
    ? 'درسين'
    : n <= 10
    ? '$n دروس'
    : '$n درس';

// ---------------------------------------------------------------------------
// تراكماتي
// ---------------------------------------------------------------------------

class BacklogPage extends StatefulWidget {
  const BacklogPage({super.key});
  @override
  State<BacklogPage> createState() => _BacklogPageState();
}

class _BacklogPageState extends State<BacklogPage> {
  final b = Backlog.instance;
  @override
  void initState() {
    super.initState();
    b.ensure();
  }

  Future<void> _add() async {
    final it = await blEdit(context);
    if (it != null && mounted && b.items.length == 1 && b.end == 0) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const BlPlanPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: b,
    builder: (context, _) {
      final plan = b.plan();
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          title: const Text('تراكماتي', style: _h1),
          actions: [
            if (b.items.isNotEmpty)
              TextButton.icon(
                key: const Key('bl-open-plan'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const BlPlanPage()),
                ),
                icon: const Icon(Icons.event_note_rounded, color: _ink),
                label: const Text(
                  'الخطة',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w900),
                ),
              ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          key: const Key('bl-add'),
          backgroundColor: _ink,
          foregroundColor: Colors.white,
          onPressed: _add,
          icon: const Icon(Icons.add_rounded),
          label: const Text(
            'ضيف تراكم',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        body: !b.loaded
            ? const Center(child: CircularProgressIndicator(color: _ink))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
                children: [
                  if (b.items.isEmpty) _empty() else _summary(plan),
                  if (b.items.isNotEmpty && b.missed) ...[
                    const SizedBox(height: 12),
                    _missedNote(context, plan),
                  ],
                  for (final it
                      in [...b.items]..sort(
                        (x, y) =>
                            (x.finished ? 1 : 0).compareTo(y.finished ? 1 : 0),
                      )) ...[const SizedBox(height: 12), _ItemCard(it)],
                ],
              ),
      );
    },
  );

  Widget _empty() => _card(
    Column(
      children: [
        AkIcon.art(AkArt.backlog, size: 96),
        const SizedBox(height: 10),
        const Text('ماكو تراكمات', style: _h2),
        const SizedBox(height: 6),
        const Text(
          'ضيف الدروس اللي تراكمت عليك، ونرتبلك خطة توزعها على الأيام لحد ما تخلصها.',
          textAlign: TextAlign.center,
          style: _muted,
        ),
      ],
    ),
    pad: 22,
  );

  Widget _summary(BlPlan plan) {
    final total = b.total, done = b.doneN;
    final pct = total == 0 ? 0.0 : done / total;
    final line = b.left == 0
        ? 'خلصت كل تراكماتك'
        : plan.finish == null
        ? ''
        : 'على الخطة تخلص ${blDateText(plan.finish!)}';
    return Container(
      key: const Key('bl-summary'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.green, AppColors.greenDark],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.left == 0
                      ? 'ماكو تراكم'
                      : 'عندك ${_lessonsText(b.left)} متراكم',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'خلصت $done · باقي ${b.left}',
                  style: const TextStyle(
                    color: Color(0xCCFFFFFF),
                    fontSize: 13,
                  ),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    line,
                    style: const TextStyle(
                      color: Color(0xFFF2C86B),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          _Ring(pct),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  final double v;
  const _Ring(this.v);
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 84,
    height: 84,
    child: CustomPaint(
      painter: _RingPainter(v),
      child: Center(
        child: Text(
          '${(v * 100).round()}%',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  final double v;
  _RingPainter(this.v);
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(5, 5, s.width - 10, s.height - 10);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    c.drawArc(r, 0, math.pi * 2, false, p..color = const Color(0x33FFFFFF));
    if (v > 0) {
      c.drawArc(
        r,
        -math.pi / 2,
        math.pi * 2 * v,
        false,
        p..color = const Color(0xFFF2C86B),
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v;
}

Widget _missedNote(BuildContext context, BlPlan plan) => _card(
  Row(
    children: [
      const Icon(Icons.autorenew_rounded, color: AppColors.copper),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          plan.over > 0
              ? 'فاتك يوم؟ ماكو مشكلة، رتبتلك الباقي من جديد. بس الوقت ما يكفي، زيد وقتك باليوم أو أخّر التاريخ.'
              : 'فاتك يوم؟ ماكو مشكلة، رتبتلك الباقي من جديد.',
          style: const TextStyle(
            color: AppColors.copper,
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
      ),
      IconButton(
        tooltip: 'تمام',
        onPressed: () => Backlog.instance.dismissMissed(),
        icon: const Icon(Icons.close_rounded, color: AppColors.copper),
      ),
    ],
  ),
  color: AppColors.copperLight,
  border: AppColors.copperLight,
  pad: 12,
);

class _ItemCard extends StatelessWidget {
  final BlItem it;
  const _ItemCard(this.it);
  @override
  Widget build(BuildContext context) {
    final n = it.ls.length, d = it.doneN;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => BlHowPage(id: it.id)),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              _subjectBadge(it.s),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(it.t, style: _h2.copyWith(fontSize: 16)),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Text(it.s, style: _muted),
                        const SizedBox(width: 8),
                        _levelChip(it.lv),
                        if (it.finished) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.check_circle_rounded,
                            color: _ink,
                            size: 18,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: n == 0 ? 0 : d / n,
                        minHeight: 7,
                        color: _ink,
                        backgroundColor: AppColors.chip,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Column(
                children: [
                  Text('$d/$n', style: _h2),
                  const Text('درس', style: _muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Add or change a backlog
// ---------------------------------------------------------------------------

/// The sheet that adds a backlog, or changes [it].
Future<BlItem?> blEdit(BuildContext context, {BlItem? it}) =>
    showModalBottomSheet<BlItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      builder: (_) => _EditSheet(it: it),
    );

class _EditSheet extends StatefulWidget {
  final BlItem? it;
  const _EditSheet({this.it});
  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late String s =
      widget.it?.s ??
      (studySubjects.contains(StudyLog.instance.subject)
          ? StudyLog.instance.subject
          : 'الفيزياء');
  late int lv = widget.it?.lv ?? 1;
  late int n = widget.it?.ls.length ?? 3;
  late final title = TextEditingController(text: widget.it?.t ?? '');
  late final names = TextEditingController(
    text: widget.it == null
        ? ''
        : [for (final l in widget.it!.ls) l.t].join('\n').trim(),
  );
  bool busy = false;

  @override
  void dispose() {
    title.dispose();
    names.dispose();
    super.dispose();
  }

  List<String> get _lessons {
    final typed = names.text
        .split('\n')
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    final count = math.max(n, typed.length);
    return [for (var i = 0; i < count; i++) i < typed.length ? typed[i] : ''];
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty || busy) return;
    setState(() => busy = true);
    final b = Backlog.instance;
    BlItem? out = widget.it;
    if (out == null) {
      out = await b.add(s: s, t: title.text, lv: lv, lessons: _lessons);
    } else {
      await b.update(out, s: s, t: title.text, lv: lv, lessons: _lessons);
    }
    if (mounted) Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.it == null ? 'ضيف تراكم' : 'عدّل التراكم', style: _h1),
            const SizedBox(height: 14),
            const Text('المادة', style: _body),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final x in studySubjects)
                  ChoiceChip(
                    label: Text(x),
                    selected: x == s,
                    onSelected: (_) => setState(() => s = x),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('bl-title'),
              controller: title,
              maxLength: 60,
              onChanged: (_) => setState(() {}),
              decoration: deco(
                'شنو المتراكم؟',
                hint: 'مثلاً الحث الكهرومغناطيسي',
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Expanded(child: Text('كم درس بيه؟', style: _body)),
                IconButton.filledTonal(
                  tooltip: 'ناقص درس',
                  onPressed: n > 1 ? () => setState(() => n--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 44,
                  child: Text('$n', textAlign: TextAlign.center, style: _h2),
                ),
                IconButton.filledTonal(
                  key: const Key('bl-more'),
                  tooltip: 'زائد درس',
                  onPressed: n < 40 ? () => setState(() => n++) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text('شگد صعب؟', style: _body),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: [
                for (var i = 0; i < 3; i++)
                  ButtonSegment(value: i, label: Text(blLevels[i])),
              ],
              selected: {lv},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => lv = v.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: names,
              minLines: 2,
              maxLines: 6,
              decoration: deco('أسماء الدروس (اختياري)', hint: 'كل درس بسطر'),
            ),
            const SizedBox(height: 18),
            _primary(
              widget.it == null ? 'ضيف' : 'احفظ',
              title.text.trim().isEmpty || busy ? null : _save,
              icon: Icons.check_rounded,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// خطة التراكمات
// ---------------------------------------------------------------------------

class BlPlanPage extends StatefulWidget {
  const BlPlanPage({super.key});
  @override
  State<BlPlanPage> createState() => _BlPlanPageState();
}

class _BlPlanPageState extends State<BlPlanPage> {
  final b = Backlog.instance;
  int sel = 0;

  @override
  void initState() {
    super.initState();
    b.ensure().then((_) => b.markSeen());
  }

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: b.end > 0 && blDate(b.end).isAfter(now)
          ? blDate(b.end)
          : DateTime(now.year, now.month, now.day + 14),
      firstDate: DateTime(now.year, now.month, now.day + 1),
      lastDate: DateTime(now.year + 1, now.month, now.day),
      helpText: 'لي متى تريد تخلصها؟',
    );
    if (d != null) await b.setPlan(end: blDay(d));
  }

  Future<void> _pickMins() async {
    final m = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('شگد وقت عندك باليوم للتراكمات؟', style: _h2),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final x in blMinsChoices)
                    ChoiceChip(
                      label: Text(minutesText(x)),
                      selected: x == b.mins,
                      onSelected: (_) => Navigator.pop(c, x),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (m != null) await b.setPlan(mins: m);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: b,
    builder: (context, _) {
      final plan = b.plan();
      final days = plan.days.take(14).toList();
      if (sel >= days.length) sel = 0;
      final day = days.isEmpty ? null : days[sel];
      Widget field(String label, String value, VoidCallback onTap, Key key) =>
          Expanded(
            child: Material(
              color: AppColors.chip,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: key,
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: _muted),
                      const SizedBox(height: 4),
                      Text(value, style: _h2),
                    ],
                  ),
                ),
              ),
            ),
          );
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          title: const Text('خطة التراكمات', style: _h1),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
          children: [
            _card(
              Row(
                children: [
                  field(
                    'أخلصها قبل',
                    b.end > 0 ? blDateText(blDate(b.end)) : 'اختار يوم',
                    _pickEnd,
                    const Key('bl-end'),
                  ),
                  const SizedBox(width: 10),
                  field(
                    'وقتي للتراكمات باليوم',
                    minutesText(b.mins),
                    _pickMins,
                    const Key('bl-mins'),
                  ),
                ],
              ),
              pad: 10,
            ),
            const SizedBox(height: 12),
            if (b.missed) ...[
              _missedNote(context, plan),
              const SizedBox(height: 12),
            ],
            _status(plan),
            const SizedBox(height: 14),
            if (days.isNotEmpty)
              SizedBox(
                height: 78,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: days.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 7),
                  itemBuilder: (_, i) => _DayChip(
                    days[i],
                    i == sel,
                    () => setState(() => sel = i),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            if (day != null) _dayCard(day, sel == 0),
            const SizedBox(height: 12),
            _card(
              const Row(
                children: [
                  Icon(Icons.bedtime_outlined, color: AppColors.copper),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'الجمعة يوم راحة، وكل درس يرجعلك بمراجعة قصيرة بعد يومين.',
                      style: TextStyle(
                        color: AppColors.copper,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              pad: 14,
            ),
          ],
        ),
      );
    },
  );

  Widget _status(BlPlan plan) {
    final (text, ok) = b.left == 0
        ? ('خلصت كل تراكماتك. عاشت إيدك.', true)
        : b.end == 0
        ? (
            plan.finish == null
                ? ''
                : 'على هذا الوقت تخلص ${blDateText(plan.finish!)}. اختار لي متى تريد تخلصها.',
            true,
          )
        : plan.over > 0
        ? (
            'الوقت ما يكفي، يبقى ${_lessonsText(plan.over)} بعد ${blDateText(blDate(b.end))}. زيد وقتك باليوم أو أخّر التاريخ.',
            false,
          )
        : (
            'ماشي على الخطة. تخلص ${blDateText(plan.finish!)}${plan.spare > 0 ? '، وباقي ${plan.spare == 1 ? 'يوم' : '${plan.spare} أيام'} احتياط' : ''}.',
            true,
          );
    if (text.isEmpty) return const SizedBox.shrink();
    return _card(
      Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
            color: ok ? _ink : AppColors.red,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              key: const Key('bl-status'),
              style: TextStyle(
                color: ok ? _ink : AppColors.red,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
      color: ok ? AppColors.greenLight : AppColors.alertBg,
      border: ok ? const Color(0xFFCFE3D3) : AppColors.alertBg,
      pad: 14,
    );
  }

  Widget _dayCard(BlDay d, bool today) {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  today ? 'اليوم' : '${blWeekday(d.day)} ${blDateText(d.day)}',
                  style: _h2,
                ),
              ),
              if (d.mins > 0) Text(_dur(d.mins), style: _muted),
            ],
          ),
          if (d.rest)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text('يوم راحة. ارتاح وارجع بقوة.', style: _muted),
            )
          else if (d.tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Text('ماكو شي بهذا اليوم.', style: _muted),
            ),
          for (final t in d.tasks) ...[
            const Divider(height: 22, color: AppColors.border),
            _TaskRow(t, today: today),
          ],
        ],
      ),
    );
  }
}

String _dur(int m) => m < 60
    ? '$m د'
    : m % 60 == 0
    ? '${m ~/ 60} س'
    : '${m ~/ 60} س ${m % 60} د';

class _DayChip extends StatelessWidget {
  final BlDay d;
  final bool on;
  final VoidCallback onTap;
  const _DayChip(this.d, this.on, this.onTap);
  @override
  Widget build(BuildContext context) {
    final fg = on ? Colors.white : AppColors.text;
    return Material(
      color: on ? _ink : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: 58,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? _ink : AppColors.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                blWeekday(d.day),
                style: TextStyle(
                  fontSize: 11,
                  color: on ? const Color(0xCCFFFFFF) : AppColors.muted,
                ),
              ),
              Text(
                '${d.day.day}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: fg,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final t in d.tasks.take(4))
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: t.review
                            ? AppColors.copper
                            : (on
                                  ? const Color(0xFFF2C86B)
                                  : blSubjectLook(t.item.s).$2),
                      ),
                    ),
                  if (d.rest)
                    Icon(
                      Icons.bedtime_outlined,
                      size: 10,
                      color: on ? Colors.white : AppColors.copper,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  final BlTask t;
  final bool today;
  const _TaskRow(this.t, {required this.today});
  @override
  Widget build(BuildContext context) {
    final b = Backlog.instance;
    final done = t.done;
    return Row(
      children: [
        if (today)
          Checkbox(
            value: done,
            activeColor: _ink,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            onChanged: (_) => t.review
                ? b.toggleReview(t.item, t.lesson)
                : b.toggle(t.item, t.lesson),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Icon(
              t.review ? Icons.replay_rounded : Icons.circle_outlined,
              size: 20,
              color: AppColors.muted,
            ),
          ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.name,
                style: _body.copyWith(
                  decoration: done ? TextDecoration.lineThrough : null,
                  color: done ? AppColors.muted : AppColors.text,
                ),
              ),
              const SizedBox(height: 2),
              Text('${t.item.s} · ${t.mins} د', style: _muted),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'ابدأ المؤقت',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.greenLight,
            foregroundColor: _ink,
          ),
          onPressed: () => blStudy(context, t.item.s, t.mins),
          icon: const Icon(Icons.play_arrow_rounded),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// شلون تخلصه
// ---------------------------------------------------------------------------

const _steps = [
  ('افهمه', 'اقرا الدرس من الملزمة أو شوف شرحه.'),
  ('لخّصه', 'اكتب القوانين والتعاريف بورقة وحدة.'),
  ('حل عليه', '5 أسئلة وزارية، والغلط سجله بدفتر الغلطات.'),
  ('ثبّته', 'يرجعلك بمراجعة قصيرة بخطة التراكمات بعد يومين.'),
];

class BlHowPage extends StatelessWidget {
  final String id;
  const BlHowPage({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    final b = Backlog.instance;
    return ListenableBuilder(
      listenable: b,
      builder: (context, _) {
        final it = b.items.where((x) => x.id == id).firstOrNull;
        if (it == null) {
          return Scaffold(
            backgroundColor: AppColors.bg,
            appBar: AppBar(backgroundColor: AppColors.bg),
          );
        }
        final today = b.plan().today;
        final todayIdx = {
          for (final t in today?.tasks ?? <BlTask>[])
            if (t.item.id == id && !t.review) t.lesson,
        };
        final next = [
          for (var i = 0; i < it.ls.length; i++)
            if (!it.ls[i].done) i,
        ].firstOrNull;
        return Scaffold(
          backgroundColor: AppColors.bg,
          appBar: AppBar(
            backgroundColor: AppColors.bg,
            title: const Text('شلون تخلصه', style: _h1),
            actions: [
              PopupMenuButton<String>(
                tooltip: 'خيارات',
                onSelected: (v) async {
                  if (v == 'edit') {
                    await blEdit(context, it: it);
                  } else {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('تمسح التراكم؟'),
                        content: Text('«${it.t}» ودروسه تنمسح من تراكماتك.'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c, false),
                            child: const Text('لا'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('امسح'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true && context.mounted) {
                      Navigator.pop(context);
                      await b.remove(it);
                    }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('عدّل')),
                  PopupMenuItem(value: 'del', child: Text('امسح')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            children: [
              _card(
                Row(
                  children: [
                    _subjectBadge(it.s),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(it.t, style: _h2),
                          const SizedBox(height: 3),
                          Text(
                            '${it.s} · ${_lessonsText(it.ls.length)} · ${blLevels[it.lv]}',
                            style: _muted,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.copperLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${it.doneN}/${it.ls.length}',
                        style: const TextStyle(
                          color: AppColors.copper,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _card(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('لكل درس، امشي هيج', style: _h2),
                    for (final (i, s) in _steps.indexed) ...[
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: AppColors.greenLight,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                color: _ink,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.$1, style: _body),
                                Text(s.$2, style: _muted),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _card(
                Column(
                  children: [
                    for (var i = 0; i < it.ls.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 8, color: AppColors.border),
                      Row(
                        children: [
                          Checkbox(
                            key: Key('bl-lesson-$i'),
                            value: it.ls[i].done,
                            activeColor: _ink,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                            onChanged: (_) => b.toggle(it, i),
                          ),
                          Expanded(
                            child: Text(
                              '${i + 1}. ${it.lessonName(i)}',
                              style: _body.copyWith(
                                decoration: it.ls[i].done
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: it.ls[i].done
                                    ? AppColors.muted
                                    : AppColors.text,
                              ),
                            ),
                          ),
                          if (todayIdx.contains(i))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.greenLight,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                'اليوم',
                                style: TextStyle(
                                  color: _ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
                pad: 8,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _soft(
                      'اسأل المعلم شلون أبدي',
                      () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => TutorPage(
                            initialText:
                                'عندي تراكم بمادة ${it.s}: ${it.t}، ${_lessonsText(it.ls.length)}، وصعوبته ${blLevels[it.lv]}. خلصت منه ${it.doneN}. شلون أبدي بيه وأرتبه؟',
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _soft(
                      'اشرحلي على السبورة',
                      () => BoardPage.open(
                        context,
                        q: 'اشرحلي ${it.lessonName(next ?? 0)} من ${it.t} بمادة ${it.s}',
                        subject: it.s,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _primary(
                next == null
                    ? 'خلصت هذا التراكم'
                    : 'ابدأ الدرس الجاي · ${it.mins} د',
                next == null ? null : () => blStudy(context, it.s, it.mins),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _soft(String label, VoidCallback onTap) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        height: 64,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: _body.copyWith(fontSize: 14),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// The home card: «تراكماتك اليوم: درسين»
// ---------------------------------------------------------------------------

class BacklogHomeCard extends StatefulWidget {
  const BacklogHomeCard({super.key});
  @override
  State<BacklogHomeCard> createState() => _BacklogHomeCardState();
}

class _BacklogHomeCardState extends State<BacklogHomeCard> {
  final b = Backlog.instance;
  @override
  void initState() {
    super.initState();
    b.ensure();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: b,
    builder: (context, _) {
      if (!b.loaded || b.left == 0) return const SizedBox.shrink();
      final t = b.plan().today;
      final left = t?.tasks.where((x) => !x.done && !x.review).length ?? 0;
      final done = t?.tasks.where((x) => x.done && !x.review).length ?? 0;
      final text = left > 0
          ? 'تراكماتك اليوم: ${_lessonsText(left)}'
          : done > 0
          ? 'خلصت تراكمات اليوم'
          : t?.rest == true
          ? 'اليوم راحة من التراكمات'
          : 'باقي ${_lessonsText(b.left)} متراكم';
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Material(
          key: const Key('bl-home-card'),
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    b.end > 0 ? const BlPlanPage() : const BacklogPage(),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  AkIcon.art(AkArt.backlog, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(text, style: _h2.copyWith(fontSize: 16)),
                        const SizedBox(height: 2),
                        Text('خلصت ${b.doneN} من ${b.total}', style: _muted),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left_rounded,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
