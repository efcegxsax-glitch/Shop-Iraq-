// جدولي (website js/table.js): set up the week (school days and holidays,
// lectures a day, their length, the break and the first one's time, and how
// many lectures each subject has), the app spreads the subjects over the
// week, every cell and time can be edited, today's lecture now or next, the
// count per subject, a reminder before each lecture, asking the tutor about
// it, and the timetable as a picture to share or print.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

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
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('جدولي')),
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : setup
          ? _setup()
          : _main(),
    );
  }

  // ---------------------------------------------------------------- setup

  Widget _card(String title, List<Widget> children, [String hint = '']) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: cardDecoration(radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            if (hint.isNotEmpty)
              Text(
                hint,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            const SizedBox(height: 8),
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
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        ?lead,
        Expanded(child: Text(label)),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          tooltip: 'نقّص',
          onPressed: minus,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 52,
          child: Text(
            val,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          tooltip: 'زيد',
          onPressed: plus,
          icon: const Icon(Icons.add),
        ),
      ],
    ),
  );

  Widget _setup() {
    final x = draft ??= (d ?? Timetable.blank()).copy();
    final s = x.set;
    void up(void Function() f) => setState(f);
    const st = ['غير مفعّل', 'دوام', 'عطلة'];
    final total = x.subs.fold<int>(
      0,
      (a, e) => a + ((e['k'] as num?)?.toInt() ?? 0),
    );
    final cap = x.workDays.length * ((s['n'] as num?)?.toInt() ?? 6);
    void setSet(String k, int v) => up(() => x.j['set'] = {...s, k: v});
    final n = (s['n'] as num).toInt(),
        len = (s['len'] as num).toInt(),
        gap = (s['gap'] as num).toInt();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF134E4A)],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'سوّي جدولك الدراسي',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'اختار أيام الدوام والعطلة، عدد المحاضرات، وكم محاضرة لكل مادة، والتطبيق يوزّعها عليك وتكدر تعدّل بعدها.',
                style: TextStyle(color: Colors.white70, height: 1.5),
              ),
            ],
          ),
        ),
        _card('1. أيام الأسبوع', [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in tbOrder)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => up(() => x.setDay(g, (x.day(g) + 1) % 3)),
                  child: Container(
                    width: 84,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: [
                        AppColors.card,
                        const Color(0xFFCCFBF1),
                        const Color(0xFFE2E8F0),
                      ][x.day(g)],
                      border: Border.all(
                        color: [
                          AppColors.border,
                          const Color(0xFF0F766E),
                          const Color(0xFF64748B),
                        ][x.day(g)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text(
                          tbNames[g],
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          st[x.day(g)],
                          style: const TextStyle(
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
        ], 'اضغط اليوم يتبدل: غير مفعّل، دوام، عطلة.'),
        _card('2. المحاضرات', [
          _stepper(
            'عدد المحاضرات باليوم',
            '$n',
            () => setSet('n', (n - 1).clamp(1, 10)),
            () => setSet('n', (n + 1).clamp(1, 10)),
          ),
          _stepper(
            'مدة المحاضرة',
            '$len د',
            () => setSet('len', (len - 5).clamp(20, 120)),
            () => setSet('len', (len + 5).clamp(20, 120)),
          ),
          _stepper(
            'الاستراحة بين المحاضرات',
            '$gap د',
            () => setSet('gap', (gap - 5).clamp(0, 30)),
            () => setSet('gap', (gap + 5).clamp(0, 30)),
          ),
          Row(
            children: [
              const Expanded(child: Text('بداية أول محاضرة')),
              OutlinedButton(
                onPressed: () async {
                  final m = tbMins(s['start']);
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
                  );
                  if (t != null) {
                    setSet2(x, 'start', tbHhmm(t.hour * 60 + t.minute));
                  }
                },
                child: Text('${s['start']}', textDirection: TextDirection.ltr),
              ),
            ],
          ),
        ]),
        _card('3. المواد وعدد محاضراتها بالأسبوع', [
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
                      width: 12,
                      height: 12,
                      margin: const EdgeInsetsDirectional.only(end: 8),
                      decoration: BoxDecoration(
                        color: tbColor(x.subs[i]['c']),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف',
                  onPressed: () => up(() => x.subs = [...x.subs]..removeAt(i)),
                  icon: const Icon(Icons.close, color: AppColors.red),
                ),
              ],
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newSub,
                  maxLength: 30,
                  onSubmitted: (_) => _addSub(x),
                  decoration: const InputDecoration(
                    hintText: 'مادة جديدة',
                    isDense: true,
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () => _addSub(x),
                child: const Text('إضافة'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'المجموع $total محاضرة، والمتاح $cap${total > cap ? ' (راح تتقلّص شوية حتى تكفي)' : ''}',
            style: TextStyle(
              color: total > cap ? AppColors.red : AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ]),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () => _build(true),
          child: const Text('احفظ ووزّع المواد تلقائياً'),
        ),
        if (d != null) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _build(false),
            child: const Text('احفظ بدون ما أغيّر توزيعي'),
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

  Widget _main() {
    final x = d!;
    final now = DateTime.now(), g = now.weekday % 7;
    final today = cellsOf(
      x,
      g,
    ).where((c) => c != null && x.sub(c['s']) != null).length;
    String line;
    String fmt(int m) => m >= 60
        ? '${m ~/ 60} ساعة${m % 60 > 0 ? ' و${m % 60} دقيقة' : ''}'
        : '$m دقيقة';
    final cur = tbNow(x, now);
    if (x.day(g) == 2) {
      line = 'اليوم عطلة، ارتاح وراجع شوية';
    } else if (x.day(g) != 1) {
      line = 'اليوم مو من أيام جدولك';
    } else if (today == 0) {
      line = 'ماكو محاضرات اليوم';
    } else if (cur != null && cur.now) {
      line = 'هسه محاضرة ${cur.s!['n']}، تخلص بعد ${fmt(cur.left)}';
    } else if (cur != null && !cur.done) {
      line = 'الجاية ${cur.s!['n']} الساعة ${cur.at}، بعد ${fmt(cur.left)}';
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
    final rem = x.rem;
    Widget act(IconData i, String t, VoidCallback on, {Color? c}) =>
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: c),
          onPressed: on,
          icon: Icon(i, size: 18),
          label: Text(t),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 30),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF134E4A)],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tbNames[g], style: const TextStyle(color: Colors.white70)),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$today',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const TextSpan(text: ' محاضرة اليوم'),
                  ],
                ),
                style: const TextStyle(color: Colors.white),
              ),
              Text(
                line,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: cardDecoration(radius: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Expanded(
                    child: Text(
                      'جدولي الأسبوعي',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Text(
                    'اضغط أي خانة تعدّلها',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _grid(x, cur),
            ],
          ),
        ),
        _card('محاضرات الأسبوع ($total)', [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in x.subs)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tbColor(s['c']).withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${s['n']}  '),
                        TextSpan(
                          text: '${placed[s['id']] ?? 0}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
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
                  ),
                ),
            ],
          ),
        ]),
        _card('تنبيه قبل المحاضرة', [
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: rem['on'] == true,
              title: Text(
                rem['on'] == true
                    ? 'نبّهني قبل المحاضرة بـ'
                    : 'يطلعلك تنبيه قبل كل محاضرة بالجدول.',
              ),
              onChanged: (v) => _rem('on', v),
            ),
          ),
          if (rem['on'] == true) ...[
            Wrap(
              spacing: 6,
              children: [
                for (final m in [5, 10, 15, 30])
                  ChoiceChip(
                    label: Text('$m د'),
                    selected: rem['before'] == m,
                    onSelected: (_) => _rem('before', m),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'التنبيه يطلع داخل التطبيق وهو مفتوح.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ]),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const TutorPage(
                    initialText: 'شوف جدولي وكلي هلكد محاضرة آخذ اليوم وباچر وبالأسبوع، وشنو أراجع قبلها',
                  ),
                ),
              ),
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('اسأل المعلم عن جدولي'),
            ),
            act(Icons.image_outlined, 'حفظ كصورة / طباعة', () => _image(x)),
            act(
              Icons.tune_rounded,
              'الأيام والمواد',
              () => setState(() {
                setup = true;
                draft = null;
              }),
            ),
            act(Icons.auto_fix_high_rounded, 'وزّع من جديد', () => _redo(x)),
            act(Icons.delete_outline, 'امسح الجدول', _clear, c: AppColors.red),
          ],
        ),
      ],
    );
  }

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
                  onTap: () => _period(x, p),
                  child: Container(
                    width: pw,
                    height: ch,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF134E4A),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${p + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          t[p][0],
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                          ),
                        ),
                        Text(
                          t[p][1],
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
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
                  onTap: () => _dayMenu(x, g),
                  child: Container(
                    width: cw,
                    height: 30,
                    margin: const EdgeInsets.all(2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: x.day(g) == 2
                          ? const Color(0xFF64748B)
                          : g == today
                          ? AppColors.copper
                          : const Color(0xFF0F766E),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      tbNames[g],
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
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
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'عطلة',
                      style: TextStyle(
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w800,
                      ),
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
      onTap: () => _editCell(x, g, p),
      child: Container(
        width: w,
        height: h,
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.all(3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: col?.withValues(alpha: .14) ?? const Color(0xFFF1F5F3),
          border: Border(
            top: BorderSide(color: col ?? Colors.transparent, width: 4),
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: on
              ? [const BoxShadow(color: AppColors.copper, spreadRadius: 2)]
              : null,
        ),
        child: s == null
            ? const Text(
                '+',
                style: TextStyle(color: AppColors.muted, fontSize: 18),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${s['n']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  if ('${c!['t'] ?? ''}'.isNotEmpty)
                    Text(
                      '${c['t']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
              leading: const Icon(Icons.beach_access_outlined),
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
