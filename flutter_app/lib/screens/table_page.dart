// جدولي (website js/table.js): set up the week (school days and holidays,
// lectures a day, their length, the break and the first one's time, and how
// many lectures each subject has), the app spreads the subjects over the
// week, every cell and time can be edited, today's lecture now or next, the
// count per subject, a reminder before each lecture, asking the tutor about
// it, and the timetable as a picture to share or print.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/ak_icon.dart';
import '../data/reminders.dart';
import '../data/timetable.dart';
import '../widgets/common.dart';
import 'tutor_page.dart';

Color tbColor(Object? hex) {
  final s = '${hex ?? ''}'.replaceAll('#', '');
  final v = int.tryParse(s.length == 6 ? 'FF$s' : s, radix: 16);
  return v == null ? AppColors.green : Color(v);
}

class TablePage extends StatefulWidget {
  const TablePage({super.key});
  @override
  State<TablePage> createState() => _TablePageState();
}

class _TablePageState extends State<TablePage> {
  final store = TimetableStore.instance;
  Timetable? d;
  bool loaded = false, setup = false;
  Timetable? draft;
  Timer? _t;
  final _newSub = TextEditingController();
  int? _sel;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _newSub.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final v = await store.load();
    if (!mounted) return;
    setState(() {
      d = v;
      loaded = true;
      setup = v == null;
      draft = null;
    });
  }

  Future<void> _save(Timetable x) async {
    await store.save(x);
    if (mounted) setState(() => d = x);
  }

  void _toast(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : setup
          ? _setup(top)
          : _main(top),
    );
  }

  // ------------------------------------------------------------- pieces

  static const _gold = Color(0xFFE9C987);

  Widget _glassBtn(IconData ic, String tip, VoidCallback on) => Material(
    color: Colors.white.withValues(alpha: .14),
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tip,
      onPressed: on,
      icon: AkIcon(ic, color: Colors.white, size: 22),
    ),
  );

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

  /// The green curved top every new page has, with this page's insides.
  Widget _heroBox(double top, List<Widget> children, {Widget? end}) => ClipPath(
    clipper: _TbCurve(),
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
                    child: _glassBtn(
                      Icons.arrow_forward_rounded,
                      'رجوع',
                      () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  const Text(
                    'جدولي',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (end != null)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: end,
                    ),
                ],
              ),
              ...children,
            ],
          ),
        ],
      ),
    ),
  );

  Widget _glassStat(IconData ic, Color ac, String v, String label) => Expanded(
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

  /// A section title with its green icon square.
  Widget _sec(IconData ic, String t, [Widget? end]) => Padding(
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

  Widget _hint(String t) =>
      Text(t, style: const TextStyle(fontSize: 11.5, color: AppColors.muted));

  Widget _pillBtn(IconData ic, String tip, VoidCallback on) => Material(
    color: AppColors.greenLight,
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: on,
      child: Tooltip(
        message: tip,
        child: SizedBox(
          width: 34,
          height: 34,
          child: AkIcon(ic, size: 18, color: AppColors.green),
        ),
      ),
    ),
  );

  // ---------------------------------------------------------------- setup

  Widget _card(
    int step,
    String title,
    List<Widget> children, [
    String hint = '',
  ]) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(14),
    decoration: cardDecoration(radius: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.green, AppColors.greenDark],
                ),
                shape: BoxShape.circle,
              ),
              child: Text(
                '$step',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15.5,
                    ),
                  ),
                  if (hint.isNotEmpty) _hint(hint),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );

  Widget _stepper(
    String label,
    String val,
    VoidCallback minus,
    VoidCallback plus, {
    Widget? lead,
    IconData? icon,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        ?lead,
        if (icon != null) ...[
          AkIcon(icon, size: 19, color: AppColors.copper),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _pillBtn(Icons.remove_rounded, 'نقّص', minus),
              SizedBox(
                width: 48,
                child: Text(
                  val,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                  ),
                ),
              ),
              _pillBtn(Icons.add_rounded, 'زيد', plus),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _setup(double top) {
    final x = draft ??= (d ?? Timetable.blank()).copy();
    final s = x.set;
    void up(void Function() f) => setState(f);
    const st = ['غير مفعّل', 'دوام', 'عطلة'];
    const stIc = [
      Icons.remove_circle_outline_rounded,
      Icons.school_rounded,
      Icons.beach_access_rounded,
    ];
    final total = x.subs.fold<int>(
      0,
      (a, e) => a + ((e['k'] as num?)?.toInt() ?? 0),
    );
    final cap = x.workDays.length * ((s['n'] as num?)?.toInt() ?? 6);
    void setSet(String k, int v) => up(() => x.j['set'] = {...s, k: v});
    final n = (s['n'] as num).toInt(),
        len = (s['len'] as num).toInt(),
        gap = (s['gap'] as num).toInt();
    final over = total > cap;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _heroBox(top, [
          const SizedBox(height: 14),
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .1),
              border: Border.all(color: Colors.white.withValues(alpha: .2)),
            ),
            child: Center(
              child: Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const AkIcon(
                  Icons.calendar_view_week_rounded,
                  color: AppColors.green,
                  size: 32,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'سوّي جدولك الدراسي',
            style: TextStyle(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'اختار أيام الدوام والعطلة، عدد المحاضرات، وكم محاضرة لكل مادة، والتطبيق يوزّعها عليك وتكدر تعدّل بعدها.',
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
              _glassStat(
                Icons.school_rounded,
                const Color(0xFF86EFAC),
                '${x.workDays.length}',
                'أيام دوام',
              ),
              const SizedBox(width: 8),
              _glassStat(
                Icons.view_agenda_rounded,
                _gold,
                '$n',
                'محاضرة باليوم',
              ),
              const SizedBox(width: 8),
              _glassStat(
                Icons.menu_book_rounded,
                const Color(0xFF7DD3FC),
                '${x.subs.length}',
                'مادة',
              ),
            ],
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _card(1, 'أيام الأسبوع', [
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: .95,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final g in tbOrder)
                      _dayToggle(
                        tbNames[g],
                        st[x.day(g)],
                        stIc[x.day(g)],
                        x.day(g),
                        () => up(() => x.setDay(g, (x.day(g) + 1) % 3)),
                      ),
                  ],
                ),
              ], 'اضغط اليوم يتبدل: غير مفعّل، دوام، عطلة.'),
              _card(2, 'المحاضرات', [
                _stepper(
                  'عدد المحاضرات باليوم',
                  '$n',
                  () => setSet('n', (n - 1).clamp(1, 10)),
                  () => setSet('n', (n + 1).clamp(1, 10)),
                  icon: Icons.view_agenda_outlined,
                ),
                _stepper(
                  'مدة المحاضرة',
                  '$len د',
                  () => setSet('len', (len - 5).clamp(20, 120)),
                  () => setSet('len', (len + 5).clamp(20, 120)),
                  icon: Icons.timelapse_rounded,
                ),
                _stepper(
                  'الاستراحة بين المحاضرات',
                  '$gap د',
                  () => setSet('gap', (gap - 5).clamp(0, 30)),
                  () => setSet('gap', (gap + 5).clamp(0, 30)),
                  icon: Icons.free_breakfast_outlined,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.alarm_rounded,
                      size: 19,
                      color: AppColors.copper,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'بداية أول محاضرة',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Material(
                      color: AppColors.greenLight,
                      borderRadius: BorderRadius.circular(30),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(30),
                        onTap: () async {
                          final m = tbMins(s['start']);
                          final t = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: m ~/ 60,
                              minute: m % 60,
                            ),
                          );
                          if (t != null) {
                            setSet2(x, 'start', tbHhmm(t.hour * 60 + t.minute));
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                size: 17,
                                color: AppColors.green,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${s['start']}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.green,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ]),
              _card(3, 'المواد وعدد محاضراتها بالأسبوع', [
                for (var i = 0; i < x.subs.length; i++)
                  Row(
                    children: [
                      Expanded(
                        child: _stepper(
                          '${x.subs[i]['n']}',
                          '${x.subs[i]['k']}',
                          () => up(() => _subK(x, i, -1)),
                          () => up(() => _subK(x, i, 1)),
                          lead: Container(
                            width: 10,
                            height: 26,
                            margin: const EdgeInsetsDirectional.only(end: 10),
                            decoration: BoxDecoration(
                              color: tbColor(x.subs[i]['c']),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'حذف',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            up(() => x.subs = [...x.subs]..removeAt(i)),
                        icon: const AkIcon(
                          Icons.close_rounded,
                          color: AppColors.red,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newSub,
                        maxLength: 30,
                        onSubmitted: (_) => _addSub(x),
                        decoration: InputDecoration(
                          hintText: 'مادة جديدة',
                          isDense: true,
                          counterText: '',
                          filled: true,
                          fillColor: AppColors.bg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: AppColors.border,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: AppColors.border,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.green,
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => _addSub(x),
                      icon: const AkIcon(Icons.add_rounded, size: 19),
                      label: const Text('إضافة'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: cap == 0 ? 0 : (total / cap).clamp(0, 1).toDouble(),
                    minHeight: 8,
                    color: over ? AppColors.red : AppColors.green,
                    backgroundColor: AppColors.greenLight,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'المجموع $total محاضرة، والمتاح $cap${over ? ' (راح تتقلّص شوية حتى تكفي)' : ''}',
                  style: TextStyle(
                    color: over ? AppColors.red : AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: () => _build(true),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text(
                  'احفظ ووزّع المواد تلقائياً',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              if (d != null) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.green,
                    side: const BorderSide(color: AppColors.green),
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: () => _build(false),
                  child: const Text(
                    'احفظ بدون ما أغيّر توزيعي',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    setup = false;
                    draft = null;
                  }),
                  child: const Text('إلغاء'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayToggle(
    String name,
    String state,
    IconData ic,
    int v,
    VoidCallback on,
  ) {
    final fg = v == 1
        ? Colors.white
        : v == 2
        ? AppColors.copper
        : AppColors.muted;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        gradient: v == 1
            ? const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF2A7A50), AppColors.greenDark],
              )
            : null,
        color: v == 2
            ? AppColors.copper.withValues(alpha: .1)
            : v == 0
            ? AppColors.bg
            : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: v == 1
              ? AppColors.green
              : v == 2
              ? AppColors.copper.withValues(alpha: .4)
              : AppColors.border,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: on,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AkIcon(ic, color: fg, size: 20),
                const SizedBox(height: 4),
                FullText(
                  name,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: v == 1 ? Colors.white : AppColors.text,
                  ),
                ),
                FullText(
                  state,
                  style: TextStyle(
                    fontSize: 10,
                    color: v == 1 ? Colors.white70 : fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void setSet2(Timetable x, String k, String v) =>
      setState(() => x.j['set'] = {...x.set, k: v});

  void _subK(Timetable x, int i, int dlt) {
    final l = x.subs;
    l[i] = {
      ...l[i],
      'k': (((l[i]['k'] as num?)?.toInt() ?? 0) + dlt).clamp(0, 12),
    };
    x.subs = l;
  }

  void _addSub(Timetable x) {
    final n = _newSub.text.trim();
    if (n.isEmpty) return;
    if (x.subs.any((s) => s['n'] == n)) return _toast('هذه المادة موجودة');
    if (x.subs.length >= 14) return _toast('وصلت الحد الأعلى للمواد');
    final used = x.subs.map((s) => s['c']).toSet();
    final c = tbColors.firstWhere(
      (e) => !used.contains(e),
      orElse: () => tbColors[x.subs.length % tbColors.length],
    );
    setState(() {
      x.subs = [
        ...x.subs,
        {
          'id': 's${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
          'n': n,
          'c': c,
          'k': 2,
        },
      ];
      _newSub.clear();
    });
  }

  Future<void> _build(bool auto) async {
    final x = draft;
    if (x == null) return;
    if (x.workDays.isEmpty) return _toast('اختار يوم دوام واحد على الأقل');
    if (x.subs.isEmpty) return _toast('أضف مادة وحدة على الأقل');
    final old = d, s = x.set, n = (s['n'] as num).toInt();
    x.times = old != null && old.times.length == n && !auto
        ? old.times
        : tbMakeTimes(
            n,
            '${s['start']}',
            (s['len'] as num).toInt(),
            (s['gap'] as num).toInt(),
          );
    if (auto || old == null) {
      x.cellsMap = tbDistribute(x);
    } else {
      final keep = <String, dynamic>{};
      for (final e in old.cellsMap.entries) {
        if (x.day(int.parse(e.key)) == 1 && e.value is List) {
          keep[e.key] = [
            for (final c in (e.value as List).take(n))
              c is Map && x.sub(c['s']) != null ? c : null,
          ];
        }
      }
      x.cellsMap = keep;
    }
    final cells = {...x.cellsMap};
    for (final g in x.workDays) {
      final a = List<dynamic>.from(
        cells['$g'] is List ? cells['$g'] as List : const [],
      );
      while (a.length < n) {
        a.add(null);
      }
      cells['$g'] = a;
    }
    x.cellsMap = cells;
    await _save(x);
    if (!mounted) return;
    setState(() {
      setup = false;
      draft = null;
    });
    _toast('انحفظ جدولك');
  }

  // ---------------------------------------------------------------- main

  String _fmtLeft(int m) => m >= 60
      ? '${m ~/ 60} ساعة${m % 60 > 0 ? ' و${m % 60} دقيقة' : ''}'
      : '$m دقيقة';

  Widget _main(double top) {
    final x = d!;
    final now = DateTime.now(), g = now.weekday % 7;
    final today = cellsOf(
      x,
      g,
    ).where((c) => c != null && x.sub(c['s']) != null).length;
    final cur = tbNow(x, now);
    final String line;
    if (x.day(g) == 2) {
      line = 'اليوم عطلة، ارتاح وراجع شوية';
    } else if (x.day(g) != 1) {
      line = 'اليوم مو من أيام جدولك';
    } else if (today == 0) {
      line = 'ماكو محاضرات اليوم';
    } else if (cur != null && cur.now) {
      line = 'هسه محاضرة ${cur.s!['n']}، تخلص بعد ${_fmtLeft(cur.left)}';
    } else if (cur != null && !cur.done) {
      line =
          'الجاية ${cur.s!['n']} الساعة ${cur.at}، بعد ${_fmtLeft(cur.left)}';
    } else {
      line = 'خلصت محاضرات اليوم، وقت المراجعة';
    }
    final placed = <String, int>{};
    var total = 0;
    for (final dd in x.workDays) {
      for (final c in cellsOf(x, dd)) {
        if (c != null && x.sub(c['s']) != null) {
          placed['${c['s']}'] = (placed['${c['s']}'] ?? 0) + 1;
          total++;
        }
      }
    }
    final shown = x.shownDays;
    var sel = _sel;
    if (sel == null || !shown.contains(sel)) {
      sel = shown.contains(g)
          ? g
          : (x.workDays.isNotEmpty
                ? x.workDays.first
                : (shown.isEmpty ? g : shown.first));
    }
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _heroBox(
          top,
          [
            const SizedBox(height: 12),
            _live(x, g, cur, line, today),
            const SizedBox(height: 12),
            Row(
              children: [
                _glassStat(
                  Icons.today_rounded,
                  _gold,
                  '$today',
                  'محاضرة اليوم',
                ),
                const SizedBox(width: 8),
                _glassStat(
                  Icons.date_range_rounded,
                  const Color(0xFF86EFAC),
                  '$total',
                  'بالأسبوع',
                ),
                const SizedBox(width: 8),
                _glassStat(
                  Icons.menu_book_rounded,
                  const Color(0xFF7DD3FC),
                  '${x.subs.length}',
                  'مادة',
                ),
              ],
            ),
          ],
          end: _glassBtn(
            Icons.tune_rounded,
            'الأيام والمواد',
            () => setState(() {
              setup = true;
              draft = null;
            }),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _strip(x, shown, sel, g),
              _sec(
                Icons.view_timeline_rounded,
                sel == g ? 'محاضرات اليوم' : 'محاضرات ${tbNames[sel]}',
                IconButton(
                  tooltip: 'خيارات اليوم',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _dayMenu(x, sel!),
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.muted,
                  ),
                ),
              ),
              _timeline(x, sel, sel == g ? cur : null, sel == g ? now : null),
              _sec(
                Icons.grid_view_rounded,
                'جدولي الأسبوعي',
                _hint('اضغط أي خانة تعدّلها'),
              ),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: cardDecoration(radius: 22),
                child: _grid(x, cur),
              ),
              _sec(Icons.pie_chart_outline_rounded, 'محاضرات الأسبوع ($total)'),
              _subjects(x, placed),
              _sec(Icons.notifications_active_outlined, 'تنبيه قبل المحاضرة'),
              _reminder(x.rem),
              const SizedBox(height: 20),
              _tutorBtn(),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.3,
                children: [
                  _tile(
                    Icons.image_outlined,
                    'حفظ كصورة / طباعة',
                    AppColors.green,
                    () => _image(x),
                  ),
                  _tile(
                    Icons.tune_rounded,
                    'الأيام والمواد',
                    AppColors.copper,
                    () => setState(() {
                      setup = true;
                      draft = null;
                    }),
                  ),
                  _tile(
                    Icons.auto_fix_high_rounded,
                    'وزّع من جديد',
                    const Color(0xFF7C3AED),
                    () => _redo(x),
                  ),
                  _tile(
                    Icons.delete_outline_rounded,
                    'امسح الجدول',
                    AppColors.red,
                    _clear,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The glass card on the green top: the lecture now (with how much of it
  /// is gone), the next one (with the wait), or how the day stands.
  Widget _live(Timetable x, int g, TbNow? cur, String line, int today) {
    final has = cur != null && !cur.done && cur.s != null;
    final col = has ? tbColor(cur.s!['c']) : _gold;
    var prog = 0.0;
    var range = '';
    if (has) {
      final t = x.times[cur.p];
      final a = tbMins(t[0]), b = tbMins(t[1]);
      range = '${t[0]} - ${t[1]}';
      if (cur.now && b > a) prog = 1 - cur.left / (b - a);
    }
    final note = has ? '${x.cell(cur.day, cur.p)?['t'] ?? ''}'.trim() : '';
    final label = !has
        ? tbNames[g]
        : cur.now
        ? 'هسه بالمحاضرة'
        : 'المحاضرة الجاية';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: .18)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 86,
            height: 86,
            child: Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: has && cur.now ? prog : (has ? 0 : 1)),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => CircularProgressIndicator(
                    value: v,
                    strokeWidth: 7,
                    strokeCap: StrokeCap.round,
                    color: has && cur.now ? _gold : Colors.white24,
                    backgroundColor: Colors.white.withValues(alpha: .14),
                  ),
                ),
                Center(
                  child: has
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              cur.left >= 60
                                  ? '${cur.left ~/ 60}:${'${cur.left % 60}'.padLeft(2, '0')}'
                                  : '${cur.left}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                              ),
                            ),
                            Text(
                              cur.left >= 60 ? 'ساعة' : 'دقيقة',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .75),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        )
                      : Icon(
                          x.day(g) == 2
                              ? Icons.beach_access_rounded
                              : today > 0
                              ? Icons.task_alt_rounded
                              : Icons.event_available_rounded,
                          color: _gold,
                          size: 34,
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: has && cur.now
                        ? _gold
                        : Colors.white.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (has && cur.now) ...[
                        const _LiveDot(),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          color: has && cur.now
                              ? AppColors.greenDark
                              : Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                if (has) ...[
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${cur.s!['n']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '$range${note.isEmpty ? '' : ' · $note'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .8),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  !has
                      ? line
                      : cur.now
                      ? 'تخلص بعد ${_fmtLeft(cur.left)}'
                      : 'تبدي بعد ${_fmtLeft(cur.left)}',
                  maxLines: 2,
                  style: TextStyle(
                    color: has ? _gold : Colors.white,
                    fontSize: has ? 12 : 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The week as a row of day buttons.
  Widget _strip(Timetable x, List<int> shown, int sel, int g) {
    int count(int d) =>
        cellsOf(x, d).where((c) => c != null && x.sub(c['s']) != null).length;
    return SizedBox(
      height: 92,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.only(top: 14, bottom: 12),
        children: [
          for (final dd in shown)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 70,
                decoration: BoxDecoration(
                  gradient: dd == sel
                      ? const LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [Color(0xFF2A7A50), AppColors.greenDark],
                        )
                      : null,
                  color: dd == sel ? null : AppColors.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: dd == sel
                        ? AppColors.green
                        : dd == g
                        ? AppColors.copper
                        : AppColors.border,
                    width: dd == g && dd != sel ? 1.6 : 1,
                  ),
                  boxShadow: dd == sel
                      ? [
                          BoxShadow(
                            color: AppColors.green.withValues(alpha: .28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => setState(() => _sel = dd),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FullText(
                          tbNames[dd],
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: dd == sel ? Colors.white : AppColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        x.day(dd) == 2
                            ? Icon(
                                Icons.beach_access_rounded,
                                size: 16,
                                color: dd == sel ? _gold : AppColors.copper,
                              )
                            : Text(
                                '${count(dd)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  color: dd == sel ? _gold : AppColors.green,
                                ),
                              ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// One day as a timeline: time, a rail with a dot, and the lecture.
  Widget _timeline(Timetable x, int g, TbNow? cur, DateTime? now) {
    if (x.day(g) == 2) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.copper.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.copper.withValues(alpha: .25)),
        ),
        child: const Column(
          children: [
            Icon(Icons.beach_access_rounded, color: AppColors.copper, size: 40),
            SizedBox(height: 8),
            Text(
              'عطلة',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: AppColors.copper,
              ),
            ),
            Text(
              'ارتاح وراجع شوية',
              style: TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ],
        ),
      );
    }
    final t = x.times;
    final m = now == null ? -1 : now.hour * 60 + now.minute;
    return Column(
      children: [
        for (var p = 0; p < t.length; p++)
          _slot(
            x,
            g,
            p,
            on: cur != null && cur.now && cur.p == p,
            next: cur != null && !cur.now && !cur.done && cur.p == p,
            past: m >= 0 && m >= tbMins(t[p][1]),
            prog: cur != null && cur.now && cur.p == p
                ? 1 - cur.left / math.max(1, tbMins(t[p][1]) - tbMins(t[p][0]))
                : 0,
            first: p == 0,
            last: p == t.length - 1,
          ),
      ],
    );
  }

  Widget _slot(
    Timetable x,
    int g,
    int p, {
    required bool on,
    required bool next,
    required bool past,
    required double prog,
    required bool first,
    required bool last,
  }) {
    final c = x.cell(g, p), s = c == null ? null : x.sub(c['s']);
    final col = s == null ? AppColors.border : tbColor(s['c']);
    final note = '${c?['t'] ?? ''}'.trim();
    final tm = x.times[p];
    const h = 82.0;
    return SizedBox(
      height: h,
      child: Row(
        children: [
          SizedBox(
            width: 50,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _period(x, p),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    tm[0],
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                      color: on ? AppColors.copper : AppColors.text,
                    ),
                  ),
                  Text(
                    tm[1],
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: first ? Colors.transparent : AppColors.border,
                  ),
                ),
                Container(
                  width: on ? 18 : 14,
                  height: on ? 18 : 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on
                        ? AppColors.copper
                        : s == null
                        ? AppColors.card
                        : col,
                    border: Border.all(
                      color: on
                          ? AppColors.copper.withValues(alpha: .3)
                          : s == null
                          ? AppColors.border
                          : Colors.white,
                      width: on ? 4 : 2.5,
                    ),
                    boxShadow: s == null
                        ? null
                        : [
                            BoxShadow(
                              color: (on ? AppColors.copper : col).withValues(
                                alpha: .35,
                              ),
                              blurRadius: 6,
                            ),
                          ],
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : AppColors.border,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: past && !on ? .55 : 1,
                child: Container(
                  height: h - 10,
                  decoration: s == null
                      ? BoxDecoration(
                          color: AppColors.card.withValues(alpha: .6),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                        )
                      : BoxDecoration(
                          gradient: LinearGradient(
                            begin: AlignmentDirectional.centerStart,
                            end: AlignmentDirectional.centerEnd,
                            colors: [
                              col.withValues(alpha: .16),
                              AppColors.card,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: on
                                ? AppColors.copper
                                : col.withValues(alpha: .28),
                            width: on ? 1.8 : 1,
                          ),
                          boxShadow: on
                              ? [
                                  BoxShadow(
                                    color: AppColors.copper.withValues(
                                      alpha: .25,
                                    ),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : null,
                        ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _editCell(x, g, p),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: s == null
                            ? const Row(
                                children: [
                                  AkIcon(
                                    Icons.add_circle_outline_rounded,
                                    color: AppColors.muted,
                                    size: 20,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'فارغة، اضغط حتى تضيف مادة',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: col,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${p + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${s['n']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                        if (on)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 5,
                                            ),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              child: LinearProgressIndicator(
                                                value: prog.clamp(0, 1),
                                                minHeight: 5,
                                                color: AppColors.copper,
                                                backgroundColor: AppColors
                                                    .copper
                                                    .withValues(alpha: .15),
                                              ),
                                            ),
                                          )
                                        else if (note.isNotEmpty)
                                          Text(
                                            note,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (on)
                                    _badge('الآن', AppColors.copper)
                                  else if (next)
                                    _badge('الجاية', AppColors.green)
                                  else if (past)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.green,
                                      size: 20,
                                    ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String t, Color c) => Container(
    margin: const EdgeInsetsDirectional.only(start: 6),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      t,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  /// Each subject: how many of its lectures are in the week.
  Widget _subjects(Timetable x, Map<String, int> placed) {
    final mx = x.subs.fold<int>(1, (a, s) {
      final k = math.max((s['k'] as num?)?.toInt() ?? 0, placed[s['id']] ?? 0);
      return math.max(a, k);
    });
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: cardDecoration(radius: 22),
      child: Column(
        children: [
          for (final s in x.subs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: tbColor(s['c']),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 92,
                    child: Text(
                      '${s['n']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: (placed[s['id']] ?? 0) / mx),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 9,
                          color: tbColor(s['c']),
                          backgroundColor: tbColor(s['c'])
                              .withValues(alpha: .12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 40,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${placed[s['id']] ?? 0}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: tbColor(s['c']),
                            ),
                          ),
                          if ((s['k'] as num? ?? 0) > 0 &&
                              s['k'] != (placed[s['id']] ?? 0))
                            TextSpan(
                              text: '/${s['k']}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _reminder(Map<String, dynamic> rem) {
    final on = rem['on'] == true;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: on
                      ? AppColors.copper.withValues(alpha: .14)
                      : AppColors.bg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: AkIcon(
                  on
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  color: on ? AppColors.copper : AppColors.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  on
                      ? 'نبّهني قبل المحاضرة بـ'
                      : 'يطلعلك تنبيه قبل كل محاضرة بالجدول.',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Switch(
                value: on,
                activeTrackColor: AppColors.green,
                onChanged: (v) => _rem('on', v),
              ),
            ],
          ),
          if (on) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                for (final m in [5, 10, 15, 30])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Material(
                        color: rem['before'] == m
                            ? AppColors.green
                            : AppColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _rem('before', m),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              '$m د',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: rem['before'] == m
                                    ? Colors.white
                                    : AppColors.text,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _hint(
              Reminders.instance.supported
                  ? 'التنبيه يوصلك حتى لو التطبيق مسدود.'
                  : 'التنبيه يطلع داخل التطبيق وهو مفتوح.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _tutorBtn() => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2A7A50), AppColors.greenDark],
      ),
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: AppColors.green.withValues(alpha: .3),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const TutorPage(
              initialText: 'شوف جدولي وكلي هلكد محاضرة آخذ اليوم وباچر وبالأسبوع، وشنو أراجع قبلها',
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: .2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.auto_awesome, color: _gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'اسأل المعلم عن جدولي',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'يكلك شنو تراجع قبل كل محاضرة',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .75),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tile(IconData ic, String t, Color c, VoidCallback on) => Material(
    color: AppColors.card,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: on,
      child: Ink(
        decoration: cardDecoration(radius: 18),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: AkIcon(ic, color: c, size: 19),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t,
                maxLines: 2,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: c == AppColors.red ? AppColors.red : AppColors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _grid(Timetable x, TbNow? cur) {
    final cols = x.shownDays, t = x.times, today = DateTime.now().weekday % 7;
    const cw = 76.0, ch = 58.0, pw = 58.0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              const SizedBox(width: pw, height: 34),
              for (var p = 0; p < t.length; p++)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _period(x, p),
                  child: Container(
                    width: pw,
                    height: ch,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [AppColors.green, AppColors.greenDark],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${p + 1}',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          t[p][0],
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          t[p][1],
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 9.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          for (final g in cols)
            Column(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _dayMenu(x, g),
                  child: Container(
                    width: cw,
                    height: 30,
                    margin: const EdgeInsets.all(2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: x.day(g) == 2
                          ? AppColors.copper.withValues(alpha: .14)
                          : g == today
                          ? AppColors.copper
                          : AppColors.greenLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      tbNames[g],
                      style: TextStyle(
                        color: x.day(g) == 2
                            ? AppColors.copper
                            : g == today
                            ? Colors.white
                            : AppColors.green,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                if (x.day(g) == 2)
                  Container(
                    width: cw,
                    height: t.length * (ch + 4) - 4,
                    margin: const EdgeInsets.all(2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.copper.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.copper.withValues(alpha: .2),
                      ),
                    ),
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.beach_access_rounded,
                          color: AppColors.copper,
                        ),
                        SizedBox(height: 4),
                        Text(
                          'عطلة',
                          style: TextStyle(
                            color: AppColors.copper,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (var p = 0; p < t.length; p++)
                    _cell(
                      x,
                      g,
                      p,
                      cur != null && cur.day == g && cur.p == p,
                      cw,
                      ch,
                    ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cell(Timetable x, int g, int p, bool on, double w, double h) {
    final c = x.cell(g, p), s = c == null ? null : x.sub(c['s']);
    final col = s == null ? null : tbColor(s['c']);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _editCell(x, g, p),
      child: Container(
        width: w,
        height: h,
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.all(3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: col == null
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    col.withValues(alpha: .24),
                    col.withValues(alpha: .08),
                  ],
                ),
          color: col == null ? AppColors.bg : null,
          border: on
              ? Border.all(color: AppColors.copper, width: 2)
              : Border(
                  top: BorderSide(color: col ?? Colors.transparent, width: 4),
                ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: on
              ? [
                  BoxShadow(
                    color: AppColors.copper.withValues(alpha: .35),
                    blurRadius: 10,
                  ),
                ]
              : null,
        ),
        child: s == null
            ? const AkIcon(Icons.add_rounded, color: AppColors.border, size: 20)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FullText(
                    '${s['n']}',
                    maxLines: 1,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  if ('${c!['t'] ?? ''}'.isNotEmpty)
                    FullText(
                      '${c['t']}',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.muted,
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _editCell(Timetable x, int g, int p) async {
    final c = x.cell(g, p);
    var pick = '${c?['s'] ?? ''}';
    final note = TextEditingController(text: '${c?['t'] ?? ''}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => StatefulBuilder(
        builder: (bc, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.of(bc).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${tbNames[g]} - المحاضرة ${p + 1}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              Text(
                '${x.times[p][0]} - ${x.times[p][1]}',
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in x.subs)
                    ChoiceChip(
                      label: Text('${s['n']}'),
                      selected: pick == s['id'],
                      selectedColor: tbColor(s['c']).withValues(alpha: .25),
                      onSelected: (_) => set(() => pick = '${s['id']}'),
                    ),
                  ChoiceChip(
                    label: const Text('فارغة'),
                    selected: pick.isEmpty,
                    onSelected: (_) => set(() => pick = ''),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                maxLength: 40,
                decoration: const InputDecoration(
                  hintText: 'ملاحظة (اسم المدرس أو القاعة)',
                  isDense: true,
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(bc, true),
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    final t = note.text;
    note.dispose();
    if (ok != true) return;
    final y = x.copy()
      ..setCell(
        g,
        p,
        pick.isEmpty
            ? null
            : {'s': pick, 't': t.length > 40 ? t.substring(0, 40) : t},
      );
    await _save(y);
  }

  Future<void> _period(Timetable x, int p) async {
    Future<TimeOfDay?> pick(String v) {
      final m = tbMins(v);
      return showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      );
    }

    final a = await pick(x.times[p][0]);
    if (a == null || !mounted) return;
    final b = await pick(x.times[p][1]);
    if (b == null) return;
    final ma = a.hour * 60 + a.minute, mb = b.hour * 60 + b.minute;
    if (mb <= ma) return _toast('الوقت غير صحيح');
    final y = x.copy();
    final t = y.times;
    t[p] = [tbHhmm(ma), tbHhmm(mb)];
    y.times = t;
    await _save(y);
  }

  Future<void> _dayMenu(Timetable x, int g) async {
    final w = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (bc) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tbNames[g],
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            ListTile(
              leading: const AkIcon(Icons.beach_access_outlined),
              title: Text(x.day(g) == 2 ? 'رجّعه يوم دوام' : 'خلّيه عطلة'),
              onTap: () => Navigator.pop(bc, 'off'),
            ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('امسح محاضرات هذا اليوم'),
              onTap: () => Navigator.pop(bc, 'clear'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('شيله من الجدول'),
              onTap: () => Navigator.pop(bc, 'hide'),
            ),
          ],
        ),
      ),
    );
    if (w == null) return;
    final y = x.copy(), n = y.times.length;
    if (w == 'off') y.setDay(g, y.day(g) == 2 ? 1 : 2);
    if (w == 'hide') y.setDay(g, 0);
    if (w == 'clear') {
      y.cellsMap = {...y.cellsMap, '$g': List<dynamic>.filled(n, null)};
    }
    if (y.day(g) == 1 && y.cellsMap['$g'] == null) {
      y.cellsMap = {...y.cellsMap, '$g': List<dynamic>.filled(n, null)};
    }
    await _save(y);
  }

  Future<bool> _confirm(String t) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(t),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('لا'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('إي'),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _redo(Timetable x) async {
    if (!await _confirm(
      'أوزّع المواد من جديد؟ تعديلاتك على الخانات راح تنمسح.',
    )) {
      return;
    }
    final y = x.copy();
    y.cellsMap = tbDistribute(y);
    await _save(y);
    if (mounted) _toast('انوزّع الجدول من جديد');
  }

  Future<void> _clear() async {
    if (!await _confirm('تمسح الجدول كله؟')) return;
    await store.save(null);
    if (!mounted) return;
    setState(() {
      d = null;
      setup = true;
      draft = null;
    });
  }

  Future<void> _rem(String k, Object v) async {
    final y = d!.copy();
    y.rem = {...y.rem, k: v};
    await _save(y);
    await store.clearSent();
    if (k == 'on' && v == true && mounted) _toast('راح أنبّهك قبل كل محاضرة');
  }

  Future<void> _image(Timetable x) async {
    final bytes = await tbPicture(x);
    if (bytes == null) return _toast('ما كدرت أسوي الصورة');
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(bytes, mimeType: 'image/png', name: 'جدولي.png'),
        ],
        fileNameOverrides: ['جدولي.png'],
        text: 'جدولي الدراسي',
      ),
    );
  }
}

class _TbCurve extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 34)
    ..quadraticBezierTo(s.width / 2, s.height + 8, s.width, s.height - 34)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(_TbCurve oldClipper) => false;
}

/// A small dot that softly breathes (the lecture is on now).
class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true, count: 8);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: .35, end: 1.0).animate(_c),
    child: Container(
      width: 7,
      height: 7,
      decoration: const BoxDecoration(
        color: AppColors.red,
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// The timetable as a picture (website tbImage, the same sizes and colours).
Future<Uint8List?> tbPicture(Timetable d) async {
  final cols = d.shownDays, t = d.times;
  const pw = 150.0,
      cw = 250.0,
      rh = 120.0,
      hh = 90.0,
      pad = 50.0,
      top = 170.0,
      legH = 110.0;
  final w = pad * 2 + pw + cols.length * cw,
      h = top + hh + t.length * rh + legH + pad;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  void rr(double x, double y, double ww, double hh2, double r, Color col) =>
      c.drawRRect(
        RRect.fromLTRBR(x, y, x + ww, y + hh2, Radius.circular(r)),
        Paint()..color = col,
      );
  void text(
    String s,
    double cx,
    double cy,
    double size,
    Color col, {
    FontWeight fw = FontWeight.w800,
    double maxW = 1e4,
    TextAlign al = TextAlign.center,
    TextDirection dir = TextDirection.rtl,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          color: col,
          fontWeight: fw,
          fontFamily: 'Tajawal',
        ),
      ),
      textDirection: dir,
      maxLines: 1,
      ellipsis: '',
      textAlign: al,
    )..layout(maxWidth: maxW);
    final dx = al == TextAlign.center
        ? cx - tp.width / 2
        : (al == TextAlign.right ? cx - tp.width : cx);
    tp.paint(c, Offset(dx, cy - tp.height / 2));
  }

  c.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xFFF1F5F3),
  );
  text(
    'جدولي الدراسي',
    w - pad,
    76,
    54,
    const Color(0xFF0F766E),
    al: TextAlign.right,
  );
  text(
    'أكـادمي السادس',
    w - pad,
    128,
    26,
    const Color(0xFF5B6E69),
    fw: FontWeight.w500,
    al: TextAlign.right,
  );
  double colX(int i) => w - pad - pw - (i + 1) * cw;
  for (var i = 0; i < cols.length; i++) {
    final g = cols[i];
    rr(
      colX(i) + 4,
      top,
      cw - 8,
      hh - 8,
      18,
      d.day(g) == 2 ? const Color(0xFF64748B) : const Color(0xFF0F766E),
    );
    text(tbNames[g], colX(i) + cw / 2, top + hh / 2 - 4, 34, Colors.white);
  }
  for (var p = 0; p < t.length; p++) {
    final y = top + hh + p * rh;
    rr(w - pad - pw + 4, y + 4, pw - 8, rh - 8, 18, const Color(0xFF134E4A));
    text('${p + 1}', w - pad - pw / 2, y + rh / 2 - 16, 38, Colors.white);
    text(
      '${t[p][0]} - ${t[p][1]}',
      w - pad - pw / 2,
      y + rh / 2 + 24,
      22,
      Colors.white,
      fw: FontWeight.w500,
      dir: TextDirection.ltr,
    );
    for (var i = 0; i < cols.length; i++) {
      final g = cols[i], px = colX(i) + 4;
      if (d.day(g) == 2) {
        if (p == 0) {
          rr(px, y + 4, cw - 8, t.length * rh - 8, 18, const Color(0xFFE2E8F0));
          text(
            'عطلة',
            px + (cw - 8) / 2,
            y + t.length * rh / 2,
            40,
            const Color(0xFF64748B),
          );
        }
        continue;
      }
      final cell = d.cell(g, p), s = cell == null ? null : d.sub(cell['s']);
      rr(
        px,
        y + 4,
        cw - 8,
        rh - 8,
        18,
        s == null
            ? const Color(0xFFE7EEEB)
            : tbColor(s['c']).withValues(alpha: .18),
      );
      if (s == null) continue;
      rr(px + 14, y + 4, cw - 36, 7, 4, tbColor(s['c']));
      final note = '${cell!['t'] ?? ''}';
      text(
        '${s['n']}',
        px + (cw - 8) / 2,
        y + rh / 2 - (note.isNotEmpty ? 8 : 0) + 4,
        32,
        const Color(0xFF0E1F1B),
        maxW: cw - 30,
      );
      if (note.isNotEmpty) {
        text(
          note,
          px + (cw - 8) / 2,
          y + rh / 2 + 28,
          21,
          const Color(0xFF5B6E69),
          fw: FontWeight.w500,
          maxW: cw - 30,
        );
      }
    }
  }
  var lx = w - pad, ly = top + hh + t.length * rh + 50;
  for (final s in d.subs) {
    final tp = TextPainter(
      text: TextSpan(
        text: '${s['n']}',
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          fontFamily: 'Tajawal',
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final ww = tp.width + 60;
    if (lx - ww < pad) {
      lx = w - pad;
      ly += 44;
    }
    rr(lx - 24, ly - 12, 24, 24, 6, tbColor(s['c']));
    text(
      '${s['n']}',
      lx - 36,
      ly,
      26,
      const Color(0xFF0E1F1B),
      fw: FontWeight.w600,
      al: TextAlign.right,
    );
    lx -= ww + 20;
  }
  final img = await rec.endRecording().toImage(w.round(), h.round());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}
