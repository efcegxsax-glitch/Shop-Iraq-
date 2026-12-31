import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/app_data.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../data/iraq_live.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';
import '../widgets/share_card.dart';
import 'account_pages.dart';
import '../widgets/vip.dart';
import 'student_profile.dart';
import 'govwar_page.dart';

// The website's small personal pages: مهامي اليومية (userTasks/{uid}),
// التقويم الشهري (userActivity/{uid}), وضع التركيز (focus stats on
// users/{uid}), الوقت الضايع (isp_waste on the phone) and غرفة المذاكرة
// (studyRoom/: who is studying now).

num _n(Object? v) => v is num ? v : 0;
String _p2(int n) => '$n'.padLeft(2, '0');

void _toast(BuildContext context, String t) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t)));

Widget _signIn(BuildContext context, String text) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.lock_outline, size: 48, color: AppColors.muted),
        const SizedBox(height: 10),
        Text(text, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          onPressed: () =>
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const LoginPage())),
          child: const Text('سجّل دخول'),
        ),
      ],
    ),
  ),
);

/// A section title with a small green icon square (the new pages' style).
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

// ============================ مهامي اليومية ============================

class DayTask {
  final int id;
  String text;
  int dueAt;
  bool done;
  DayTask(this.id, this.text, this.dueAt, this.done);
  static DayTask? from(Object? v) {
    if (v is! Map || v['id'] is! num) return null;
    return DayTask(
      (v['id'] as num).toInt(),
      '${v['text'] ?? ''}',
      _n(v['dueAt']).toInt(),
      v['done'] == true,
    );
  }

  Map<String, Object> toJson() => {
    'id': id,
    'text': text,
    'dueAt': dueAt,
    'done': done,
  };
  bool late(int now) => !done && dueAt > 0 && dueAt <= now;
}

/// The day's tasks, with the website's reminder for the overdue ones
/// (each told once; reopening a task lets it remind again).
class TaskStore extends ChangeNotifier {
  TaskStore._();
  static final instance = TaskStore._();
  List<DayTask> tasks = [];
  bool loaded = false;
  final _told = <int>{};
  Timer? _t;

  static List<DayTask> parse(Object? v) {
    final out = <DayTask>[];
    if (v is Map) {
      for (final x in v.values) {
        final t = DayTask.from(x);
        if (t != null) out.add(t);
      }
    } else if (v is List) {
      for (final x in v) {
        final t = DayTask.from(x);
        if (t != null) out.add(t);
      }
    }
    out.sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return out;
  }

  Future<void> load() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      tasks = parse(await a.getAs('userTasks/${a.uid}'));
      loaded = true;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> add(String text, int dueAt) async {
    final a = Auth.instance;
    final t = DayTask(
      DateTime.now().millisecondsSinceEpoch,
      text,
      dueAt,
      false,
    );
    tasks = [...tasks, t]..sort((x, y) => x.dueAt.compareTo(y.dueAt));
    notifyListeners();
    await a.putAs('userTasks/${a.uid}/${t.id}', t.toJson());
  }

  Future<void> toggle(DayTask t) async {
    final a = Auth.instance;
    t.done = !t.done;
    if (!t.done) _told.remove(t.id);
    notifyListeners();
    unawaited(Points.instance.logActivity(tasksDone: t.done ? 1 : -1));
    await a.putAs('userTasks/${a.uid}/${t.id}/done', t.done);
  }

  Future<void> remove(DayTask t) async {
    final a = Auth.instance;
    tasks = tasks.where((x) => x.id != t.id).toList();
    _told.remove(t.id);
    notifyListeners();
    await a.putAs('userTasks/${a.uid}/${t.id}', null);
  }

  /// The overdue tasks not told yet (and marks them told).
  List<DayTask> dueNow(int now) {
    final l = tasks.where((t) => t.late(now) && !_told.contains(t.id)).toList();
    _told.addAll(l.map((t) => t.id));
    return l;
  }

  /// Every 2 minutes while the app is open (website checkTaskReminders).
  void startReminders(void Function(String text) say) {
    _t?.cancel();
    Timer(const Duration(seconds: 20), load);
    _t = Timer.periodic(const Duration(minutes: 2), (_) {
      if (!Auth.instance.signedIn || tasks.isEmpty) return;
      final l = dueNow(DateTime.now().millisecondsSinceEpoch);
      if (l.isEmpty) return;
      SystemSound.play(SystemSoundType.alert);
      say(l.length == 1 ? l.first.text : '${l.length} مهام متأخرة');
    });
  }
}

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});
  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  final _text = TextEditingController();
  TimeOfDay? _time;
  final s = TaskStore.instance;

  @override
  void initState() {
    super.initState();
    s.addListener(_up);
    s.load();
  }

  void _up() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_up);
    _text.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final t = _text.text.trim();
    if (t.isEmpty) return _toast(context, 'اكتب نص المهمة');
    if (_time == null) return _toast(context, 'حدد وقت إنجاز المهمة');
    final n = DateTime.now();
    final due = DateTime(n.year, n.month, n.day, _time!.hour, _time!.minute);
    _text.clear();
    setState(() => _time = null);
    try {
      await s.add(t, due.millisecondsSinceEpoch);
    } catch (_) {
      if (mounted) _toast(context, 'ما انحفظت المهمة، تأكد من النت');
    }
  }

  String _clock(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${_p2(d.minute)} ${d.hour < 12 ? 'ص' : 'م'}';
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (t != null) setState(() => _time = t);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final top = MediaQuery.paddingOf(context).top;
    final signed = Auth.instance.signedIn;
    final open = s.tasks.where((t) => !t.done).toList();
    final done = s.tasks.where((t) => t.done).toList();
    final late = open.where((t) => t.late(now)).length;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _hero(top, signed, done.length, late),
          if (!signed)
            SizedBox(
              height: 300,
              child: _signIn(context, 'سجّل دخولك حتى تكتب مهامك'),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _addCard(),
                  if (!s.loaded)
                    const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (s.tasks.isEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 18),
                      decoration: cardDecoration(radius: 22),
                      child: const EmptyState(
                        icon: Icons.checklist,
                        text: 'ما عندك مهام. اكتب أول مهمة وحدد وقتها، ونذكّرك إذا تأخرت.',
                      ),
                    )
                  else ...[
                    if (open.isNotEmpty) ...[
                      _head(
                        Icons.pending_actions_rounded,
                        'الباقية',
                        _count(open.length, AppColors.green),
                      ),
                      for (final t in open) _taskCard(t, now),
                    ],
                    if (done.isNotEmpty) ...[
                      _head(
                        Icons.task_alt_rounded,
                        'خلصتها',
                        _count(done.length, AppColors.copper),
                      ),
                      for (final t in done) _taskCard(t, now),
                    ],
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ----- the green top: title, a progress ring and three numbers -----
  Widget _hero(double top, bool signed, int done, int late) {
    final total = s.tasks.length;
    final pct = total == 0 ? 0.0 : done / total;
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
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AkIcon(ic, color: ac, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Column(
                children: [
                  FullText(
                    v,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  FullText(
                    label,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .78),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    final msg = !signed
        ? 'رتّب يومك، ونذكّرك بكل مهمة بوقتها'
        : total == 0
        ? 'اكتب شنو لازم تخلص اليوم'
        : done == total
        ? 'عاشت إيدك! خلصت كل مهامك'
        : 'باقيلك ${total - done} من $total، كمّل';
    return ClipPath(
      clipper: _HeroCurve(),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 50),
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
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Material(
                        color: Colors.white.withValues(alpha: .14),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const Text(
                      'مهامي اليومية',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: pct),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => SizedBox(
                    width: 128,
                    height: 128,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: v,
                          strokeWidth: 11,
                          strokeCap: StrokeCap.round,
                          backgroundColor: Colors.white.withValues(alpha: .16),
                          color: const Color(0xFFE9C987),
                        ),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${(v * 100).round()}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'إنجازك اليوم',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: .8),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  msg,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .88),
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    stat(
                      Icons.list_alt_rounded,
                      const Color(0xFF7DD3FC),
                      '$total',
                      'كل المهام',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.check_circle_rounded,
                      const Color(0xFF86EFAC),
                      '$done',
                      'خلصتها',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.alarm_rounded,
                      const Color(0xFFFCA5A5),
                      '$late',
                      'متأخرة',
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

  Widget _count(int n, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '$n',
      style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13),
    ),
  );

  // ----- write a task and give it a time -----
  Widget _addCard() => Container(
    padding: const EdgeInsets.all(14),
    decoration: cardDecoration(radius: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.green, AppColors.greenDark],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const AkIcon(
                Icons.edit_note_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مهمة جديدة',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15.5,
                    ),
                  ),
                  Text(
                    'حدد وقتها ونذكّرك إذا تأخرت',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          maxLength: 120,
          decoration: InputDecoration(
            hintText: 'شنو لازم تخلص اليوم؟',
            counterText: '',
            filled: true,
            fillColor: AppColors.bg,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.green, width: 1.6),
            ),
          ),
          onSubmitted: (_) => _add(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Material(
                color: _time == null
                    ? AppColors.copper.withValues(alpha: .1)
                    : AppColors.greenLight,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickTime,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 19,
                          color: _time == null
                              ? AppColors.copper
                              : AppColors.green,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: FullText(
                            _time == null
                                ? 'وقت الإنجاز'
                                : _time!.format(context),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _time == null
                                  ? AppColors.copper
                                  : AppColors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.green,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _add,
              icon: const AkIcon(Icons.add_rounded),
              label: const Text(
                'أضف',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  // ----- one task: tick it, see its time, delete it -----
  Widget _taskCard(DayTask t, int now) {
    final isLate = t.late(now);
    final ac = t.done
        ? AppColors.copper
        : isLate
        ? AppColors.red
        : AppColors.green;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: cardDecoration(radius: 18),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: ac),
            const SizedBox(width: 10),
            Center(
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => s.toggle(t),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.done ? AppColors.green : Colors.transparent,
                    border: Border.all(
                      width: 2,
                      color: t.done
                          ? AppColors.green
                          : isLate
                          ? AppColors.red
                          : AppColors.border,
                    ),
                  ),
                  child: t.done
                      ? const AkIcon(Icons.check, size: 18, color: Colors.white)
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      t.text,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: t.done ? AppColors.muted : AppColors.text,
                        decoration: t.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: ac.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLate
                                ? Icons.alarm_rounded
                                : t.done
                                ? Icons.task_alt_rounded
                                : Icons.schedule_rounded,
                            size: 13,
                            color: ac,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '${isLate ? 'متأخرة • ' : ''}الساعة ${_clock(t.dueAt)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: ac,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Center(
              child: IconButton(
                tooltip: 'حذف',
                onPressed: () => s.remove(t),
                icon: const AkIcon(
                  Icons.delete_outline_rounded,
                  color: AppColors.red,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCurve extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 34)
    ..quadraticBezierTo(s.width / 2, s.height + 8, s.width, s.height - 34)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(_HeroCurve oldClipper) => false;
}

// ============================ التقويم الشهري ============================

const calMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// One month of userActivity: (points, sessions, tasks, active days) and
/// the points of each day.
({int pts, int ses, int tasks, int days, List<int> perDay}) calMonth(
  Map act,
  int year,
  int month,
) {
  final n = DateTime(year, month + 1, 0).day;
  var pts = 0, ses = 0, tasks = 0, days = 0;
  final per = <int>[];
  for (var d = 1; d <= n; d++) {
    final a = act['$year-${_p2(month)}-${_p2(d)}'];
    final p = a is Map ? _n(a['points']).toInt() : 0;
    final s = a is Map ? _n(a['studySessions']).toInt() : 0;
    final t = a is Map ? _n(a['tasksDone']).toInt() : 0;
    pts += p;
    ses += s;
    tasks += t;
    if (p > 0 || s > 0 || t > 0) days++;
    per.add(p);
  }
  return (pts: pts, ses: ses, tasks: tasks, days: days, perDay: per);
}

class CalendarPage extends StatefulWidget {
  /// Ready activity (tests and previews) instead of loading it.
  @visibleForTesting
  final Map? seed;
  const CalendarPage({super.key, this.seed});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  Map act = {};
  int off = 0;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.seed case final m?) {
      act = m;
      loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final v = await a.getAs('userActivity/${a.uid}');
      if (v is Map) act = v;
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final signed = Auth.instance.signedIn;
    final now = DateTime.now();
    final t = DateTime(now.year, now.month + off, 1);
    final m = calMonth(act, t.year, t.month);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _hero(top, signed, t, m),
          if (!signed)
            SizedBox(
              height: 300,
              child: _signIn(context, 'سجّل دخولك حتى تشوف تقويم أدائك'),
            )
          else if (loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _head(Icons.calendar_month_rounded, 'أيام الشهر', _legend()),
                  _grid(t, m, now),
                  _head(Icons.insights_rounded, 'نقاطك بكل يوم', _best(m)),
                  _chart(t, m, now),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ----- the green top: the month, its arrows and four numbers -----
  Widget _hero(
    double top,
    bool signed,
    DateTime t,
    ({int pts, int ses, int tasks, int days, List<int> perDay}) m,
  ) {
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
    Widget stat(IconData ic, Color ac, int v, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
        ),
        child: Column(
          children: [
            AkIcon(ic, color: ac, size: 19),
            const SizedBox(height: 5),
            FullText(
              '$v',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            FullText(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .78),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
    return ClipPath(
      clipper: _HeroCurve(),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 50),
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
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: glassBtn(
                        Icons.arrow_forward_rounded,
                        'رجوع',
                        () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const Text(
                      'التقويم الشهري',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    glassBtn(
                      Icons.chevron_right_rounded,
                      'الشهر السابق',
                      () => setState(() => off--),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            child: FullText(
                              '${calMonths[t.month - 1]} ${t.year}',
                              key: ValueKey(off),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            off == 0
                                ? 'هذا الشهر'
                                : off < 0
                                ? 'قبل ${-off} ${-off == 1 ? 'شهر' : 'أشهر'}'
                                : 'بعد $off ${off == 1 ? 'شهر' : 'أشهر'}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .8),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    glassBtn(
                      Icons.chevron_left_rounded,
                      'الشهر الجاي',
                      () => setState(() => off++),
                    ),
                  ],
                ),
                if (off != 0)
                  TextButton.icon(
                    onPressed: () => setState(() => off = 0),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFE9C987),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.today_rounded, size: 17),
                    label: const Text(
                      'ارجع لهذا الشهر',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  )
                else
                  const SizedBox(height: 14),
                Row(
                  children: [
                    stat(
                      Icons.star_rounded,
                      const Color(0xFFE9C987),
                      m.pts,
                      'نقطة',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.menu_book_rounded,
                      const Color(0xFF7DD3FC),
                      m.ses,
                      'جلسة مذاكرة',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.task_alt_rounded,
                      const Color(0xFF86EFAC),
                      m.tasks,
                      'مهمة منجزة',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.local_fire_department_rounded,
                      const Color(0xFFFCA5A5),
                      m.days,
                      'يوم نشاط',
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

  Widget _legend() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('أقل', style: TextStyle(fontSize: 11, color: AppColors.muted)),
      const SizedBox(width: 4),
      for (final a in const [.15, .4, .7, 1.0])
        Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: AppColors.green.withValues(alpha: a),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      const SizedBox(width: 4),
      const Text(
        'أكثر',
        style: TextStyle(fontSize: 11, color: AppColors.muted),
      ),
    ],
  );

  Widget? _best(({int pts, int ses, int tasks, int days, List<int> perDay}) m) {
    final mx = m.perDay.fold(0, math.max);
    if (mx == 0) return null;
    final d = m.perDay.indexOf(mx) + 1;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.copper.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AkIcon(
            Icons.emoji_events_rounded,
            size: 14,
            color: AppColors.copper,
          ),
          const SizedBox(width: 4),
          Text(
            'أحسن يوم: $d',
            style: const TextStyle(
              color: AppColors.copper,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ----- the month as a grid: the busier the day, the greener -----
  Widget _grid(
    DateTime t,
    ({int pts, int ses, int tasks, int days, List<int> perDay}) m,
    DateTime now,
  ) {
    final today = '${now.year}-${_p2(now.month)}-${_p2(now.day)}';
    final start = t.weekday % 7; // Sunday first, like the website
    final mx = math.max(1, m.perDay.fold(0, math.max));
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      decoration: cardDecoration(radius: 22),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.greenLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                for (final d in const [
                  'أحد',
                  'اثنين',
                  'ثلاثاء',
                  'أربعاء',
                  'خميس',
                  'جمعة',
                  'سبت',
                ])
                  Expanded(
                    child: FullText(
                      d,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.green,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
            children: [
              for (var i = 0; i < start; i++) const SizedBox(),
              for (var d = 1; d <= m.perDay.length; d++)
                _day(t, d, today, m.perDay[d - 1] / mx),
            ],
          ),
        ],
      ),
    );
  }

  Widget _day(DateTime t, int d, String today, double level) {
    final key = '${t.year}-${_p2(t.month)}-${_p2(d)}';
    final a = act[key];
    final p = a is Map ? _n(a['points']) : 0;
    final s = a is Map ? _n(a['studySessions']) : 0;
    final k = a is Map ? _n(a['tasksDone']) : 0;
    final on = p > 0 || s > 0 || k > 0;
    final isToday = key == today;
    // 4 shades like the legend; a day with only sessions/tasks gets the first.
    final shade = !on
        ? 0.0
        : level > .75
        ? 1.0
        : level > .45
        ? .7
        : level > .15
        ? .4
        : .15;
    final dark = shade >= .7;
    return Material(
      color: on ? AppColors.green.withValues(alpha: shade) : AppColors.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: isToday
            ? const BorderSide(color: AppColors.copper, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => _toast(
          context,
          on
              ? '$key: $p نقطة • $s جلسة مذاكرة • $k مهمة منجزة'
              : '$key: لا يوجد نشاط مسجل بهذا اليوم',
        ),
        child: Center(
          child: Text(
            '$d',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: on || isToday ? FontWeight.w800 : FontWeight.w600,
              color: dark
                  ? Colors.white
                  : isToday
                  ? AppColors.copper
                  : on
                  ? AppColors.greenDark
                  : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }

  // ----- the points of each day as bars (today copper) -----
  Widget _chart(
    DateTime t,
    ({int pts, int ses, int tasks, int days, List<int> perDay}) m,
    DateTime now,
  ) {
    final mx = math.max(1, m.perDay.fold(0, math.max));
    final thisMonth = t.year == now.year && t.month == now.month;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
      decoration: cardDecoration(radius: 22),
      child: Column(
        children: [
          SizedBox(
            height: 110,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < m.perDay.length; i++)
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey('$off-$i'),
                      tween: Tween(
                        begin: 0,
                        end: m.perDay[i] > 0
                            ? math.max(.06, m.perDay[i] / mx)
                            : .03,
                      ),
                      duration: Duration(milliseconds: 500 + i * 12),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        height: 110 * v,
                        decoration: BoxDecoration(
                          gradient: m.perDay[i] > 0
                              ? LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: thisMonth && i + 1 == now.day
                                      ? const [
                                          AppColors.copper,
                                          Color(0xFFE9C987),
                                        ]
                                      : const [
                                          AppColors.greenDark,
                                          AppColors.green,
                                        ],
                                )
                              : null,
                          color: m.perDay[i] > 0 ? null : AppColors.border,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 14),
          Row(
            children: [
              for (final d in const [1, 10, 20])
                Expanded(
                  child: Text(
                    '$d',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              Text(
                '${m.perDay.length}',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================ وضع التركيز ============================

const focusDurations = [15, 25, 45, 60];
const focusKey = 'isp_focus_session', focusGraceMs = 5000;

class _FocusRun {
  final int start, dur, minutes;
  final steady = Stopwatch()..start();
  int? hiddenAt, hiddenWall;
  _FocusRun(this.start, this.minutes) : dur = minutes * 60000;
}

typedef _FocusRes = ({
  bool ok,
  int minutes,
  int done,
  String reason,
  int golden,
});

/// Put the phone down: leaving the app for more than 5 seconds breaks the
/// session; a finished one gives its minutes as points (website focus mode).
class FocusPage extends StatefulWidget {
  final int? minutes;
  const FocusPage({super.key, this.minutes});
  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage>
    with KeepScreenOn<FocusPage>, WidgetsBindingObserver, McHold<FocusPage> {
  @override
  String get mcHold => run != null ? 'timer' : 'none';

  late int minutes = focusDurations.contains(widget.minutes)
      ? widget.minutes!
      : 25;
  _FocusRun? run;
  _FocusRes? res;
  bool starting = false;
  Map user = {};
  Timer? _t;
  final _sc = ScrollController();

  /// The countdown and the result live in the green top: show it.
  void _toTop() {
    if (_sc.hasClients) _sc.jumpTo(0);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    OneTimer.watch(
      this,
      'focus',
      () => run != null,
      () => _break('الإدارة أنهت الجلسة'),
    );
    _init();
  }

  Future<void> _init() async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(focusKey) != null) {
      // the app was closed in the middle of a session: it is broken
      await p.remove(focusKey);
      await _bump({'focusBroken': 1});
      if (mounted) _toast(context, 'انكسرت جلستك السابقة لأن التطبيق انسد');
    }
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map && mounted) setState(() => user = u);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    OneTimer.forget(this);
    if (run != null) _stop();
    _t?.cancel();
    _sc.dispose();
    super.dispose();
  }

  ({int done, int broken, int minutes}) get stats => (
    done: _n(user['focusDone']).toInt(),
    broken: _n(user['focusBroken']).toInt(),
    minutes: _n(user['focusMinutes']).toInt(),
  );

  Future<void> _bump(Map<String, int> add) async {
    final up = {for (final e in add.entries) e.key: _n(user[e.key]) + e.value};
    if (mounted) setState(() => user = {...user, ...up});
    try {
      await Points.instance.saveStats(up);
    } catch (_) {}
  }

  String get _gov {
    final g = normalizeGov('${user['governorate'] ?? ''}');
    return iraqGovernorates.contains(g) ? g : '';
  }

  Future<void> _start() async {
    if (run != null || starting || !OneTimer.ok('focus')) return;
    setState(() => starting = true);
    final a = Auth.instance;
    var free = true;
    if (a.signedIn) free = await Points.instance.sessionFree();
    if (!mounted) return;
    setState(() => starting = false);
    if (!free) {
      return _toast(
        context,
        'عندك جلسة شغالة بجهاز ثاني. خلّصها أو انتظرها تنتهي',
      );
    }
    if (a.signedIn) await Points.instance.syncClock();
    final now = Points.instance.now();
    final r = _FocusRun(now, minutes);
    (await SharedPreferences.getInstance()).setString(
      focusKey,
      jsonEncode({'start': now, 'dur': r.dur, 'minutes': minutes}),
    );
    if (a.signedIn) {
      if (_gov.isNotEmpty) {
        unawaited(
          Points.instance.sessionLock(now + r.dur + 60000, _gov, 'focus'),
        );
      }
      unawaited(
        a
            .putAs('studyRoom/${a.uid}', {
              'name': '${user['fullName'] ?? 'طالب'}',
              'avatar': '${user['avatar'] ?? ''}'.startsWith('data:')
                  ? ''
                  : '${user['avatar'] ?? ''}',
              'activity': 'focus',
              'startedAt': DateTime.now().millisecondsSinceEpoch,
            })
            .catchError((_) => false),
      );
    }
    _wake(true);
    if (!mounted) return;
    setState(() {
      run = r;
      res = null;
    });
    _toTop();
    Mascot.instance.hold(this, 'timer');
    HapticFeedback.mediumImpact();
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  /// Keep the screen on during a session (website wakeLock); the page
  /// itself holds it too while open.
  final _session = Object();
  void _wake(bool on) {
    try {
      on ? ScreenOn.hold(_session) : ScreenOn.release(_session);
    } catch (_) {}
  }

  int get _left {
    final f = run!;
    return f.dur -
        math.min(
          Points.instance.now() - f.start,
          f.steady.elapsedMilliseconds + 2000,
        );
  }

  void _tick() {
    final f = run;
    if (f == null || f.hiddenAt != null) return;
    if (_left <= 0) {
      _win();
      return;
    }
    setState(() {});
  }

  _FocusRun? _stop() {
    _t?.cancel();
    _t = null;
    SharedPreferences.getInstance().then((p) => p.remove(focusKey));
    _wake(false);
    Mascot.instance.release(this);
    final a = Auth.instance;
    if (a.signedIn) {
      unawaited(Points.instance.sessionUnlock().catchError((_) {}));
      unawaited(a.putAs('studyRoom/${a.uid}', null).catchError((_) => false));
    }
    final f = run;
    run = null;
    return f;
  }

  Future<void> _win() async {
    final f = _stop();
    if (f == null) return;
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.mediumImpact();
    setState(
      () => res = (
        ok: true,
        minutes: f.minutes,
        done: f.minutes,
        reason: '',
        golden: 0,
      ),
    );
    _toTop();
    final pts = Points.instance;
    final got = await pts.session(f.minutes), cm = got.paid;
    final note = Points.sessionNote(f.minutes, got);
    if (note != null && mounted) _toast(context, note);
    await _bump({'focusDone': 1, 'focusMinutes': got.time});
    if (!Auth.instance.signedIn || (cm == 0 && got.time == 0)) return;
    final golden = cm > 0
        ? (await pts.goldenCredit(f.start, f.dur, f.minutes) * cm / f.minutes)
              .round()
        : 0;
    if (mounted) {
      setState(
        () => res = (
          ok: true,
          minutes: f.minutes,
          done: f.minutes,
          reason: '',
          golden: golden,
        ),
      );
    }
    // the time first: the points may have to wait for their turn
    await pts.logActivity(
      kind: 'focus',
      points: cm + golden,
      studySessions: 1,
      minutes: got.time,
    );
    if (cm > 0) await pts.add(cm + golden);
    if (_gov.isNotEmpty) await govWarAdd(_gov, got.time);
  }

  void _break(String reason) {
    final f = _stop();
    if (f == null) return;
    HapticFeedback.heavyImpact();
    final done = math.max(0, (f.steady.elapsedMilliseconds / 60000).floor());
    _bump({'focusBroken': 1});
    setState(
      () => res = (
        ok: false,
        minutes: f.minutes,
        done: done,
        reason: reason,
        golden: 0,
      ),
    );
    _toTop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final f = run;
    if (f == null) return;
    if (state == AppLifecycleState.resumed) {
      if (f.hiddenAt == null) return;
      final away = math.max(
        f.steady.elapsedMilliseconds - f.hiddenAt!,
        DateTime.now().millisecondsSinceEpoch - (f.hiddenWall ?? 0),
      );
      f.hiddenAt = null;
      f.hiddenWall = null;
      if (away > focusGraceMs) {
        _break('طلعت من التطبيق أثناء الجلسة');
      } else {
        _tick();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      f.hiddenAt ??= f.steady.elapsedMilliseconds;
      f.hiddenWall ??= DateTime.now().millisecondsSinceEpoch;
    }
  }

  Future<bool> _giveUp() async {
    if (run == null) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تنهي الجلسة؟'),
        content: const Text('إذا أنهيتها هسه تنكسر وما تاخذ نقاطها.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('أكمل'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'أنهِ الجلسة',
              style: TextStyle(color: AppColors.red),
            ),
          ),
        ],
      ),
    );
    if (ok == true) _break('أنهيت الجلسة قبل وقتها');
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return PopScope(
      canPop: run == null,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (await _giveUp() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: ListView(
          controller: _sc,
          padding: EdgeInsets.zero,
          children: [
            _hero(top),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 34),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: run != null
                    ? _running()
                    : res != null
                    ? _result(res!)
                    : _setup(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double d) => IgnorePointer(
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

  // ----- the green top: what to do, the countdown, or how it went -----
  Widget _hero(double top) {
    final r = res;
    final Widget body;
    if (run != null) {
      body = _clock();
    } else if (r != null) {
      final c = r.ok ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5);
      body = Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: .4, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.withValues(alpha: .18),
                border: Border.all(color: c.withValues(alpha: .5), width: 2),
              ),
              child: Center(
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  child: AkIcon(
                    r.ok ? Icons.check_rounded : Icons.close_rounded,
                    size: 44,
                    color: r.ok ? AppColors.greenDark : AppColors.red,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            r.ok ? 'أحسنت! كملت الجلسة' : 'انكسرت الجلسة',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            r.ok
                ? 'ركّزت ${r.minutes} دقيقة بدون ما تلمس هاتفك'
                : '${r.reason}${r.done > 0 ? ' — ركّزت ${r.done} دقيقة من ${r.minutes}' : ''}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .88),
              fontSize: 13.5,
            ),
          ),
        ],
      );
    } else {
      final st = stats;
      Widget stat(IconData ic, Color ac, int v, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: .16)),
          ),
          child: Column(
            children: [
              AkIcon(ic, color: ac, size: 19),
              const SizedBox(height: 5),
              FullText(
                '$v',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              FullText(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .78),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
      body = Column(
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .1),
              border: Border.all(color: Colors.white.withValues(alpha: .2)),
            ),
            child: Center(
              child: Container(
                width: 66,
                height: 66,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const AkIcon(
                  Icons.phonelink_erase_rounded,
                  color: AppColors.green,
                  size: 34,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'لا تلمس الهاتف',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'اختر مدة، ابدأ، وخلي الهاتف على جنب. إذا كملت الجلسة تكسب نقاط، وإذا طلعت من التطبيق تنكسر وتخسرها.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .85),
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat(
                Icons.check_circle_rounded,
                const Color(0xFF86EFAC),
                st.done,
                'جلسة مكتملة',
              ),
              const SizedBox(width: 8),
              stat(
                Icons.heart_broken_rounded,
                const Color(0xFFFCA5A5),
                st.broken,
                'جلسة منكسرة',
              ),
              const SizedBox(width: 8),
              stat(
                Icons.timer_rounded,
                const Color(0xFFE9C987),
                st.minutes,
                'دقيقة تركيز',
              ),
            ],
          ),
        ],
      );
    }
    return ClipPath(
      clipper: _HeroCurve(),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 50),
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
            PositionedDirectional(top: -60, start: -70, child: _ring(200)),
            PositionedDirectional(bottom: -40, end: -50, child: _ring(150)),
            Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Material(
                        color: Colors.white.withValues(alpha: .14),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const Text(
                      'وضع التركيز',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                body,
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The running session's countdown ring (white on the green top).
  Widget _clock() {
    final f = run!;
    final left = math.max(0, _left);
    final secs = (left / 1000).ceil();
    final now = Points.instance.now();
    final gw = goldenWindow(now);
    final gold = f.minutes >= 25 && now >= gw.start && now < gw.end;
    return Column(
      children: [
        SizedBox(
          width: 230,
          height: 230,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .08),
                  ),
                ),
              ),
              CircularProgressIndicator(
                value: 1 - left / f.dur,
                strokeWidth: 12,
                color: const Color(0xFFE9C987),
                backgroundColor: Colors.white.withValues(alpha: .16),
                strokeCap: StrokeCap.round,
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 30),
                    child: FittedBox(
                      child: Text(
                        '${_p2(secs ~/ 60)}:${_p2(secs % 60)}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 50,
                          fontWeight: FontWeight.w900,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'متبقي من ${f.minutes} دقيقة',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .8),
                      fontSize: 13,
                    ),
                  ),
                  if (gold)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE9C987),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        '×2 ذهبية',
                        style: TextStyle(
                          color: Color(0xFF7C4A03),
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'ركّز… الهاتف على جنب',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  /// A white card with an icon square, a title and a line under it.
  Widget _infoCard(
    IconData i,
    Color c,
    String t, {
    String? title,
    VoidCallback? tap,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: cardDecoration(radius: 18),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: AkIcon(i, size: 20, color: c),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    Text(
                      t,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: title != null ? AppColors.muted : AppColors.text,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (tap != null)
                const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _bigBtn(String t, IconData ic, VoidCallback? on) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.green,
      minimumSize: const Size(0, 54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    onPressed: on,
    icon: AkIcon(ic, size: 24),
    label: Text(
      t,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
    ),
  );

  List<Widget> _setup() {
    final st = stats;
    final total = st.done + st.broken;
    final rate = total > 0 ? (st.done * 100 / total).round() : 0;
    return [
      _head(Icons.hourglass_bottom_rounded, 'مدة الجلسة', null),
      Row(
        children: [
          for (final m in focusDurations)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  decoration: BoxDecoration(
                    gradient: m == minutes
                        ? const LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [Color(0xFF2A7A50), AppColors.greenDark],
                          )
                        : null,
                    color: m == minutes ? null : AppColors.card,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: m == minutes ? AppColors.green : AppColors.border,
                    ),
                    boxShadow: m == minutes
                        ? [
                            BoxShadow(
                              color: AppColors.green.withValues(alpha: .3),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ]
                        : null,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() => minutes = m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Column(
                          children: [
                            Text(
                              '$m',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: m == minutes
                                    ? Colors.white
                                    : AppColors.text,
                              ),
                            ),
                            Text(
                              'دقيقة',
                              style: TextStyle(
                                fontSize: 11,
                                color: m == minutes
                                    ? Colors.white70
                                    : AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            FullText(
                              '+$m نقطة',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: m == minutes
                                    ? const Color(0xFFE9C987)
                                    : AppColors.copper,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 16),
      _bigBtn(
        'ابدأ $minutes دقيقة تركيز',
        Icons.play_arrow_rounded,
        starting ? null : _start,
      ),
      _head(Icons.rule_rounded, 'القواعد', null),
      _infoCard(
        Icons.logout_rounded,
        const Color(0xFFE5484D),
        'إذا طلعت من التطبيق أكثر من 5 ثواني تنكسر الجلسة',
      ),
      _infoCard(
        Icons.lock_outline_rounded,
        const Color(0xFFF59E0B),
        'قفل الشاشة يكسر الجلسة — الشاشة تبقى شغالة وحدها طول الجلسة',
      ),
      _infoCard(
        Icons.groups_outlined,
        AppColors.green,
        'تظهر بغرفة المذاكرة الجماعية حتى يشوفك زملاءك تركّز',
        tap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const StudyRoomPage())),
      ),
      _infoCard(
        Icons.flag_outlined,
        const Color(0xFFDC2626),
        'دقائقك تنحسب لمحافظتك بحرب المحافظات، شوف الترتيب',
        tap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const GovWarPage())),
      ),
      if (total > 0) ...[
        _head(Icons.insights_rounded, 'نسبة نجاحك', null),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: cardDecoration(radius: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '$rate%',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.green,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'نسبة نجاحك $rate% من $total جلسة',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: math.max(3, rate) / 100),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 10,
                    color: AppColors.green,
                    backgroundColor: AppColors.greenLight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      if (!Auth.instance.signedIn)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.copper.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppColors.copper),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'سجّل دخولك حتى تنحسب نقاطك وإنجازاتك',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.copper,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _running() {
    final f = run!;
    return [
      const SizedBox(height: 18),
      _infoCard(
        Icons.emoji_events_rounded,
        AppColors.copper,
        'كمّل الجلسة وتكسب ${f.minutes} نقطة. التطبيق مفتوح لحد ما يخلص الوقت.',
        title: 'جائزتك +${f.minutes} نقطة',
      ),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.red.withValues(alpha: .2)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.red, size: 20),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'إذا طلعت من التطبيق تنكسر الجلسة',
                style: TextStyle(
                  color: AppColors.red,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.red,
          side: const BorderSide(color: AppColors.red),
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        onPressed: _giveUp,
        icon: const AkIcon(Icons.stop_rounded),
        label: const Text(
          'إنهاء الجلسة الآن',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    ];
  }

  List<Widget> _result(_FocusRes r) {
    final st = stats;
    final signed = Auth.instance.signedIn;
    return [
      const SizedBox(height: 18),
      if (!r.ok)
        _infoCard(
          Icons.refresh_rounded,
          AppColors.red,
          'ما تنحسب نقاط الجلسة. جرّب مرة ثانية وخلي الهاتف على جنب.',
        ),
      if (r.ok && signed)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: cardDecoration(radius: 20),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFE9C987), AppColors.copper],
                  ),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  '+${r.minutes + r.golden} نقطة',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    fontSize: 20,
                  ),
                ),
              ),
              if (r.golden > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'منها ${r.golden} نقطة ذهبية من الساعة الذهبية',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFB45309),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (_gov.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '+${r.minutes} دقيقة لمحافظة $_gov بحرب المحافظات',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (r.ok && !signed)
        _infoCard(
          Icons.info_outline_rounded,
          AppColors.copper,
          'سجّل دخولك المرة الجاية حتى تنحسب نقاطك',
        ),
      const SizedBox(height: 16),
      _bigBtn(
        r.ok ? 'جلسة ثانية' : 'حاول مرة ثانية',
        Icons.play_arrow_rounded,
        _start,
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.green,
          side: const BorderSide(color: AppColors.green),
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        onPressed: r.ok
            ? () => showStorySheet(
                context,
                StoryOpts(
                  badge: 'وضع التركيز',
                  badgeColor: const Color(0xFF0F766E),
                  title: 'ركّزت ${r.minutes} دقيقة بدون ما ألمس هاتفي',
                  sub: 'كملت جلسة تركيز كاملة، وهاي إنجازاتي لحد هسه',
                  stats: [
                    ('${st.done}', 'جلسة مكتملة'),
                    ('${st.minutes}', 'دقيقة تركيز'),
                    ('+${r.minutes}', 'نقطة'),
                  ],
                ),
              )
            : () => setState(() => res = null),
        icon: AkIcon(r.ok ? Icons.share_rounded : Icons.arrow_forward_rounded),
        label: Text(
          r.ok ? 'شارك إنجازك' : 'رجوع',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      if (r.ok)
        TextButton(
          onPressed: () => setState(() => res = null),
          child: const Text('رجوع'),
        ),
    ];
  }
}

// ============================ الوقت الضايع ============================

const wasteCats = [
  ('reels', 'فيديوهات قصيرة', Icons.movie_outlined, Color(0xFFE5484D)),
  ('social', 'سوشيال ميديا', Icons.people_outline, Color(0xFF8B5CF6)),
  ('games', 'ألعاب', Icons.sports_esports_outlined, Color(0xFF0EA5E9)),
  ('series', 'مسلسلات ويوتيوب', Icons.tv, Color(0xFFF59E0B)),
  ('chat', 'دردشة', Icons.chat_bubble_outline, Color(0xFF16A34A)),
];
const wasteKey = 'isp_waste';

Map<String, double> wasteParse(Object? v) {
  final d = <String, double>{
    'reels': 1.5,
    'social': 1,
    'games': 1,
    'series': 1,
    'chat': .5,
  };
  if (v is Map) {
    for (final c in wasteCats) {
      final n = v[c.$1];
      final x = n is num ? n.toDouble() : double.tryParse('$n');
      if (x != null && !x.isNaN) d[c.$1] = x.clamp(0, 8).toDouble();
    }
  }
  return d;
}

String wasteH(double h) => h == 0
    ? 'ولا دقيقة'
    : h < 1
    ? '${(h * 60).round()} دقيقة'
    : '${(h * 10).round() / 10} ساعة'.replaceAll('.0 ', ' ');

/// Days to the next exam (or the ministerial exams on 10 June).
({int days, String label}) wasteHorizon(
  DateTime now,
  List<(String, DateTime)> exams,
) {
  final next = exams.where((e) => e.$2.isAfter(now)).toList()
    ..sort((a, b) => a.$2.compareTo(b.$2));
  int days(DateTime t) =>
      math.max(1, (t.difference(now).inMilliseconds / 864e5).ceil());
  if (next.isNotEmpty) {
    return (
      days: days(next.first.$2),
      label: 'امتحان ${next.first.$1.isEmpty ? 'الجاي' : next.first.$1}',
    );
  }
  var t = DateTime(now.year, 6, 10);
  if (!t.isAfter(now)) t = DateTime(now.year + 1, 6, 10);
  return (days: days(t), label: 'الامتحانات الوزارية');
}

({
  double daily,
  int month,
  int yearDays,
  double horizon,
  int chapters,
  int malazim,
  int sessions,
})
wasteCalc(Map<String, double> w, int days) {
  final daily = w.values.fold(0.0, (a, b) => a + b);
  final horizon = daily * days;
  return (
    daily: daily,
    month: (daily * 30).round(),
    yearDays: (daily * 365 / 24).round(),
    horizon: horizon,
    chapters: (horizon / 3).floor(),
    malazim: (horizon / 25).floor(),
    sessions: (horizon * 60 / 25).floor(),
  );
}

String _fmt(num n) {
  final s = n.round().toString();
  return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

class WastePage extends StatefulWidget {
  const WastePage({super.key});
  @override
  State<WastePage> createState() => _WastePageState();
}

class _WastePageState extends State<WastePage> {
  Map<String, double> w = wasteParse(null);
  int cut = 50;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      try {
        final v = jsonDecode(p.getString(wasteKey) ?? 'null');
        if (mounted) setState(() => w = wasteParse(v));
      } catch (_) {}
    });
  }

  void _set(String k, double v) {
    setState(() => w[k] = v);
    SharedPreferences.getInstance().then(
      (p) => p.setString(wasteKey, jsonEncode(w)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final hz = wasteHorizon(DateTime.now(), [
      for (final e in AppData.instance.exams) (e.subject, e.date),
    ]);
    final r = wasteCalc(w, hz.days);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _hero(top, r, hz),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 34),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _head(
                  Icons.phone_android_rounded,
                  'شكد تقضي باليوم على',
                  const Text(
                    'حرّك الشريط',
                    style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                  ),
                ),
                for (final c in wasteCats) _catCard(c),
                _total(r.daily),
                _head(
                  Icons.event_rounded,
                  'لحد ${hz.label}',
                  _chip('بعد ${hz.days} يوم', AppColors.copper),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10, right: 2),
                  child: Text(
                    'تضيع ${_fmt(r.horizon)} ساعة. بهالوقت تكدر تسوي:',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                _worth(r),
                _head(Icons.trending_down_rounded, 'لو قللتها', null),
                _cutCard(r, hz),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    minimumSize: const Size(0, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const FocusPage(minutes: 60),
                    ),
                  ),
                  icon: const AkIcon(Icons.timer_outlined),
                  label: const Text(
                    'حوّل ساعة لتركيز',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.green,
                    side: const BorderSide(color: AppColors.green),
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: () => showStorySheet(
                    context,
                    StoryOpts(
                      badge: 'الوقت الضايع',
                      badgeColor: const Color(0xFFDC2626),
                      title: 'كنت أضيع ${r.month} ساعة بالشهر على الهاتف',
                      sub: 'قررت أحول هالوقت للمذاكرة. احسب وقتك إنت هم',
                      stats: [
                        ('${r.month}', 'ساعة بالشهر'),
                        ('${r.chapters}', 'فصل ممكن أخلصه'),
                        ('${r.yearDays}', 'يوم بالسنة'),
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text(
                    'شارك كصورة',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      t,
      style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12),
    ),
  );

  // ----- the green top: the hours a month, big -----
  Widget _hero(
    double top,
    ({
      double daily,
      int month,
      int yearDays,
      double horizon,
      int chapters,
      int malazim,
      int sessions,
    })
    r,
    ({int days, String label}) hz,
  ) {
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
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
        ),
        child: Column(
          children: [
            AkIcon(ic, color: ac, size: 19),
            const SizedBox(height: 5),
            FullText(
              v,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            FullText(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .78),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
    final pct = (r.daily / 24 * 100).round();
    return ClipPath(
      clipper: _HeroCurve(),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, top + 8, 16, 50),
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
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Material(
                        color: Colors.white.withValues(alpha: .14),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                    const Text(
                      'الوقت الضايع',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFCA5A5).withValues(alpha: .2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AkIcon(
                        Icons.hourglass_bottom_rounded,
                        color: Color(0xFFFCA5A5),
                        size: 16,
                      ),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'الوقت اللي يروح على الهاتف',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: r.month.toDouble()),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Text(
                    _fmt(v),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 60,
                      height: 1.15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  'ساعة بالشهر، يعني ${_fmt(r.yearDays)} يوم كامل من سنتك',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .88),
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    stat(
                      Icons.pie_chart_rounded,
                      const Color(0xFFFCA5A5),
                      '$pct%',
                      'من يومك',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.calendar_today_rounded,
                      const Color(0xFFE9C987),
                      '${_fmt(r.yearDays)} يوم',
                      'تروح بالسنة',
                    ),
                    const SizedBox(width: 8),
                    stat(
                      Icons.event_rounded,
                      const Color(0xFF7DD3FC),
                      '${hz.days} يوم',
                      'باقي للامتحان',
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

  // ----- one kind of phone time, with its slider -----
  Widget _catCard((String, String, IconData, Color) c) {
    final v = w[c.$1]!;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      decoration: cardDecoration(radius: 18),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.$4.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(c.$3, color: c.$4, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  c.$2,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              _chip(wasteH(v), c.$4),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: c.$4,
              inactiveTrackColor: c.$4.withValues(alpha: .14),
              thumbColor: c.$4,
              overlayColor: c.$4.withValues(alpha: .12),
            ),
            child: Slider(
              value: v,
              max: 8,
              divisions: 32,
              label: wasteH(v),
              onChanged: (x) => _set(c.$1, x),
            ),
          ),
        ],
      ),
    );
  }

  // ----- the day's total, and how it splits between the kinds -----
  Widget _total(double daily) => Container(
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.greenLight,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      children: [
        Row(
          children: [
            const Icon(Icons.functions_rounded, color: AppColors.green),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'المجموع باليوم',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              wasteH(daily),
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: AppColors.greenDark,
              ),
            ),
          ],
        ),
        if (daily > 0) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (final c in wasteCats)
                    if (w[c.$1]! > 0)
                      Expanded(
                        flex: (w[c.$1]! * 100).round(),
                        child: Container(color: c.$4),
                      ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );

  // ----- what the hours to the exam could have been -----
  Widget _worth(
    ({
      double daily,
      int month,
      int yearDays,
      double horizon,
      int chapters,
      int malazim,
      int sessions,
    })
    r,
  ) {
    Widget card(IconData i, Color c, int n, String l) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: cardDecoration(radius: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: AkIcon(i, color: c, size: 19),
            ),
            const SizedBox(height: 8),
            Text(
              _fmt(n),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: c,
              ),
            ),
            Text(
              l,
              maxLines: 2,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card(
                Icons.menu_book_rounded,
                const Color(0xFF0EA5E9),
                r.chapters,
                'فصل تكدر تخلصه بهالوقت',
              ),
              const SizedBox(width: 8),
              card(
                Icons.local_library_rounded,
                const Color(0xFF8B5CF6),
                r.malazim,
                'ملزمة كاملة من البداية للنهاية',
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card(
                Icons.timer_outlined,
                AppColors.green,
                r.sessions,
                'جلسة تركيز 25 دقيقة',
              ),
              const SizedBox(width: 8),
              card(
                Icons.star_rounded,
                const Color(0xFFF59E0B),
                (r.horizon * 60).round(),
                'نقطة لو حولتها كلها لتركيز',
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ----- pick how much to cut, and see what it saves -----
  Widget _cutCard(
    ({
      double daily,
      int month,
      int yearDays,
      double horizon,
      int chapters,
      int malazim,
      int sessions,
    })
    r,
    ({int days, String label}) hz,
  ) {
    final saved = r.horizon * cut / 100;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final p in const [25, 50, 75])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Material(
                      color: p == cut ? AppColors.green : AppColors.bg,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => cut = p),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Text(
                            '$p%',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: p == cut ? Colors.white : AppColors.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF2A7A50), AppColors.greenDark],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Column(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: saved),
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Text(
                        _fmt(v),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Text(
                      'ساعة توفرها',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .8),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    '+${_fmt(saved * 60)} نقطة و${_fmt(saved / 3)} فصل زيادة',
                    style: const TextStyle(
                      color: Color(0xFFE9C987),
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'لو قللت وقت الهاتف $cut% بس، توفر ${_fmt(saved)} ساعة لحد ${hz.label}.\n'
            'هذا يكفي تخلص ${_fmt(saved / 3)} فصل زيادة وتكسب ${_fmt(saved * 60)} نقطة من جلسات التركيز.',
            style: const TextStyle(height: 1.7, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

// ============================ غرفة المذاكرة ============================

typedef StudyMate = ({
  String uid,
  String name,
  String avatar,
  String activity,
  int startedAt,
});

List<StudyMate> studyRoomParse(Object? v) {
  final out = <StudyMate>[];
  if (v is Map) {
    v.forEach((k, e) {
      if (e is! Map) return;
      out.add((
        uid: '$k',
        name: '${e['name'] ?? 'طالب'}',
        avatar: '${e['avatar'] ?? ''}',
        activity: '${e['activity'] ?? 'timer'}',
        startedAt: _n(e['startedAt']).toInt(),
      ));
    });
  }
  out.sort((a, b) => b.startedAt.compareTo(a.startedAt));
  return out;
}

class StudyRoomPage extends StatefulWidget {
  const StudyRoomPage({super.key, this.seed});

  /// Tests: a fixed list and no network / timer.
  @visibleForTesting
  final List<StudyMate>? seed;
  @override
  State<StudyRoomPage> createState() => _StudyRoomPageState();
}

class _StudyRoomPageState extends State<StudyRoomPage> {
  List<StudyMate>? list;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.seed != null) {
      list = widget.seed;
      return;
    }
    _load();
    _t = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.seed != null) return;
    try {
      final v = await Rtdb.instance.getFresh('studyRoom');
      if (mounted) setState(() => list = studyRoomParse(v));
    } catch (_) {
      if (mounted && list == null) setState(() => list = []);
    }
  }

  static const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

  String _act(String a) => a == 'youtube'
      ? 'يوتيوب دراسة'
      : a == 'focus'
      ? 'وضع التركيز'
      : 'مؤقت المذاكرة';

  IconData _actIc(String a) => a == 'youtube'
      ? Icons.smart_display_rounded
      : a == 'focus'
      ? Icons.phonelink_erase
      : Icons.timer_outlined;

  int _mins(StudyMate s, int now) =>
      s.startedAt > 0 ? math.max(0, ((now - s.startedAt) / 60000).round()) : 0;

  @override
  Widget build(BuildContext context) {
    final l = list;
    final now = DateTime.now().millisecondsSinceEpoch;
    final pad = MediaQuery.paddingOf(context).top;
    final total = l == null ? 0 : l.fold<int>(0, (a, s) => a + _mins(s, now));
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  _top(pad, l, total),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (l.isEmpty)
                              _empty()
                            else ...[
                              Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: AppColors.greenLight,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.chair_alt_rounded,
                                      color: AppColors.green,
                                      size: 19,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'المقاعد المشغولة',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15.5,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (final s in l) _desk(s, now),
                            ],
                            const SizedBox(height: 14),
                            _join(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _top(double pad, List<StudyMate> l, int total) {
    final shown = l.take(7).toList();
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 16, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Lamps())),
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
                      'غرفة المذاكرة',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x3322C55E),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0x8822C55E)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: Color(0xFF4ADE80)),
                        SizedBox(width: 5),
                        Text(
                          'مباشر',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${l.length}',
                            style: const TextStyle(
                              color: _gold,
                              fontSize: 46,
                              height: 1,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${l.length} طالب يذاكرون الآن',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '$total',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          const Text(
                            'دقيقة سوا',
                            style: TextStyle(color: _gold, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (shown.isNotEmpty) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: SizedBox(
                    height: 40,
                    child: Stack(
                      children: [
                        for (var i = 0; i < shown.length; i++)
                          PositionedDirectional(
                            start: i * 28.0,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: _gold,
                                shape: BoxShape.circle,
                              ),
                              child: StudentAvatar(
                                uid: shown[i].uid,
                                avatar: shown[i].avatar,
                                name: shown[i].name,
                                size: 36,
                              ),
                            ),
                          ),
                        if (l.length > shown.length)
                          PositionedDirectional(
                            start: shown.length * 28.0,
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _ink,
                                shape: BoxShape.circle,
                                border: Border.all(color: _gold, width: 2),
                              ),
                              child: Text(
                                '+${l.length - shown.length}',
                                style: const TextStyle(
                                  color: _gold,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _desk(StudyMate s, int now) {
    final m = _mins(s, now);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0E3522),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 74,
            height: 78,
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -.6),
                radius: .9,
                colors: [Color(0x55E9C987), Color(0x00E9C987)],
              ),
            ),
            alignment: Alignment.center,
            child: Container(
              padding: const EdgeInsets.all(2.5),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [_gold, AppColors.copper]),
              ),
              child: StudentAvatar(
                uid: s.uid,
                avatar: s.avatar,
                name: s.name,
                size: 48,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ModName(
                    uid: s.uid,
                    name: s.name,
                    maxLines: 1,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.greenLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _actIc(s.activity),
                          size: 13,
                          color: AppColors.green,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _act(s.activity),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.green,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            margin: const EdgeInsetsDirectional.only(end: 10, start: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.copperLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                const AkIcon(
                  Icons.hourglass_bottom_rounded,
                  size: 15,
                  color: AppColors.copper,
                ),
                Text(
                  'منذ $m دقيقة',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.copper,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() => Container(
    padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [Color(0x66E9C987), Color(0x00E9C987)],
            ),
          ),
          child: const AkIcon(Icons.groups_outlined, size: 40, color: _ink),
        ),
        const SizedBox(height: 8),
        const Text(
          'محد يذاكر هسه. ابدأ وضع التركيز وكون أول واحد!',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted),
        ),
      ],
    ),
  );

  Widget _join() => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const FocusPage())),
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(colors: [_ink, AppColors.green]),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _gold,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const AkIcon(Icons.phonelink_erase, color: _ink),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'ادخل وضع التركيز وانضم لهم',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 14.5,
                ),
              ),
            ),
            const Icon(Icons.arrow_back_rounded, color: _gold),
          ],
        ),
      ),
    ),
  );
}

class _Lamps extends CustomPainter {
  const _Lamps();

  @override
  void paint(Canvas c, Size s) {
    for (final (x, y, r) in const [
      (.15, .2, 46.0),
      (.5, .05, 34.0),
      (.88, .32, 52.0),
    ]) {
      final o = Offset(s.width * x, s.height * y);
      c.drawCircle(
        o,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFE9C987).withValues(alpha: .22),
              const Color(0x00E9C987),
            ],
          ).createShader(Rect.fromCircle(center: o, radius: r)),
      );
      c.drawCircle(o, 2.5, Paint()..color = const Color(0x88E9C987));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
