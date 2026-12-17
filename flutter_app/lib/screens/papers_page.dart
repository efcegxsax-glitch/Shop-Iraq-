import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;
import 'dart:io' show File;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/exam_paper.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';

// الامتحانات (website js/exams.js): (1) question papers made from a handout (exams/{id}, k:'gen'),
// shown as A4 pages in the ministry's style with the app's logo, saved as pictures or a PDF;
// (2) past ministry papers as PDF (k:'past') by year, kept in pieces in examFiles/{id}/{i}.
// A student can sit either one against the clock.

const paperSubjects = <(String, int, IconData)>[
  ('الأحياء', 0xFF16A34A, Icons.biotech_outlined),
  ('الفيزياء', 0xFF2563EB, Icons.bolt_outlined),
  ('الكيمياء', 0xFFDC2626, Icons.science_outlined),
  ('الرياضيات', 0xFF7C3AED, Icons.functions),
  ('اللغة العربية', 0xFFB45309, Icons.translate),
  ('اللغة الإنجليزية', 0xFF0891B2, Icons.abc),
  ('التربية الإسلامية', 0xFF0F766E, Icons.mosque_outlined),
];

/// Megabytes with one decimal, without a trailing ".0" (as JavaScript prints it).
String _mb(int bytes) {
  final v = (bytes / 1048576 * 10).round() / 10;
  return v == v.roundToDouble() ? '${v.round()}' : '$v';
}

void _toast(BuildContext context, String s) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

/// A timed sitting (website startTimer / exFinish), shown under the papers pages.
class ExamSitting extends ChangeNotifier {
  ExamSitting._();
  static final instance = ExamSitting._();
  ExamPaper? x;
  int startAt = 0, endAt = 0;
  Timer? _t;

  bool get on => x != null;
  int get left =>
      ((endAt - DateTime.now().millisecondsSinceEpoch) / 1000).floor();

  void start(ExamPaper p) {
    stop();
    x = p;
    startAt = DateTime.now().millisecondsSinceEpoch;
    endAt = startAt + p.dur * 60000;
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (left <= 0) {
        stop();
        appMessengerKey.currentState?.showSnackBar(
          const SnackBar(content: Text('انتهى وقت الامتحان')),
        );
      }
      notifyListeners();
    });
    notifyListeners();
  }

  /// Returns the message for the student, or null when nothing was running.
  String? finish() {
    final p = x;
    if (p == null) return null;
    final mins = ((DateTime.now().millisecondsSinceEpoch - startAt) / 60000)
        .round();
    stop();
    return 'خلصت بـ ${mins < 1 ? 1 : mins} دقيقة من ${p.dur}';
  }

  void stop() {
    _t?.cancel();
    _t = null;
    x = null;
    notifyListeners();
  }
}

String examClock(int s) {
  if (s < 0) s = 0;
  return '${s >= 3600 ? '${s ~/ 3600}:' : ''}${((s ~/ 60) % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

class ExamTimerBar extends StatelessWidget {
  const ExamTimerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = ExamSitting.instance;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        if (!s.on) return const SizedBox.shrink();
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.all(10),
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            decoration: BoxDecoration(
              color: AppColors.greenDark,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  examClock(s.left),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.x!.t,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.greenDark,
                  ),
                  onPressed: () {
                    final m = s.finish();
                    if (m != null) _toast(context, m);
                  },
                  child: const Text('انتهيت'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Opens or shares a ready PDF / picture (website deliver).
Future<void> deliverFile(Uint8List bytes, String name, String mime) async {
  if (kIsWeb) {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mime, name: name)],
        fileNameOverrides: [name],
      ),
    );
    return;
  }
  final f = File('${(await getTemporaryDirectory()).path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  if (mime == 'application/pdf') {
    final r = await OpenFilex.open(f.path, type: mime);
    if (r.type == ResultType.done) return;
  }
  await SharePlus.instance.share(
    ShareParams(files: [XFile(f.path, mimeType: mime)]),
  );
}

class PapersPage extends StatefulWidget {
  const PapersPage({super.key, this.sample});

  /// For tests: the exams node, without reading the database.
  final Object? sample;

  @override
  State<PapersPage> createState() => _PapersPageState();
}

class _PapersPageState extends State<PapersPage> {
  List<ExamPaper> ex = [];
  bool loaded = false;
  String sub = '', tab = 'gen', year = 'all';
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.sample != null) {
      ex = ExamPaper.parseAll(widget.sample);
      loaded = true;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final c = await Rtdb.instance.cached('exams');
    if (c != null && mounted && !loaded) {
      setState(() {
        ex = ExamPaper.parseAll(c);
        loaded = true;
      });
    }
    final v = await Rtdb.instance.get('exams');
    if (!mounted) return;
    setState(() {
      ex = ExamPaper.parseAll(v);
      loaded = true;
    });
  }

  Future<void> _openPast(ExamPaper x) async {
    if (_busy.contains(x.id)) return;
    setState(() => _busy.add(x.id));
    _toast(context, 'دا يحمّل الأسئلة...');
    try {
      final parts = BytesBuilder();
      for (var i = 0; i < x.n; i++) {
        final v = await Rtdb.instance.getFresh('examFiles/${x.id}/$i');
        if (v is! String) throw 'missing';
        parts.add(base64Decode(v));
        if (mounted && x.n > 1) {
          _toast(context, 'دا يحمّل ${((i + 1) / x.n * 100).round()}%');
        }
      }
      final name = '${x.t.isEmpty ? 'أسئلة وزارية' : x.t}.pdf'.replaceAll(
        RegExp(r'[\\/:*?"<>|]'),
        ' ',
      );
      await deliverFile(parts.toBytes(), name, 'application/pdf');
    } catch (_) {
      if (mounted) _toast(context, 'ما كدرت أحمّل الملف، تأكد من النت');
    }
    if (mounted) setState(() => _busy.remove(x.id));
  }

  void _start(ExamPaper x) {
    ExamSitting.instance.start(x);
    if (x.k == 'past') {
      _openPast(x);
    } else {
      _toast(context, 'بدأ الوقت: ${x.dur} دقيقة. بالتوفيق');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: sub.isEmpty,
      onPopInvokedWithResult: (did, _) {
        if (!did && sub.isNotEmpty) setState(() => sub = '');
      },
      child: Scaffold(
        appBar: AppBar(title: Text(sub.isEmpty ? 'ورقة الأسئلة' : sub)),
        bottomNavigationBar: const ExamTimerBar(),
        body: !loaded
            ? const Center(child: CircularProgressIndicator())
            : sub.isEmpty
            ? _subjects()
            : _subject(),
      ),
    );
  }

  Widget _subjects() => GridView.count(
    crossAxisCount: 2,
    padding: const EdgeInsets.all(14),
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 1.35,
    children: [
      for (final (n, c, ic) in paperSubjects)
        Material(
          color: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() {
              sub = n;
              tab = 'gen';
              year = 'all';
            }),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  backgroundColor: Color(c).withValues(alpha: .12),
                  child: Icon(ic, color: Color(c)),
                ),
                const SizedBox(height: 6),
                Text(n, style: const TextStyle(fontWeight: FontWeight.w800)),
                Builder(
                  builder: (_) {
                    final g = ex.where((x) => x.sub == n).length;
                    return Text(
                      g > 0 ? '$g امتحان' : 'ما بعد',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _subject() {
    final mine = ex.where((x) => x.sub == sub).toList();
    final gen = mine.where((x) => x.k == 'gen').toList();
    final past = mine.where((x) => x.k == 'past').toList();
    final yrs = past.map((x) => x.yr).toSet().toList()
      ..sort((a, b) => (num.tryParse(b) ?? 0).compareTo(num.tryParse(a) ?? 0));
    final list = past.where((x) => year == 'all' || x.yr == year).toList();
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: 'gen',
              label: Text('امتحانات الملازم (${gen.length})'),
            ),
            ButtonSegment(
              value: 'past',
              label: Text('أسئلة وزارية (${past.length})'),
            ),
          ],
          selected: {tab},
          onSelectionChanged: (s) => setState(() => tab = s.first),
        ),
        const SizedBox(height: 12),
        if (tab == 'gen') ...[
          if (gen.isEmpty)
            const EmptyState(
              icon: Icons.quiz_outlined,
              text: 'ما أكو امتحانات من الملازم لهذه المادة بعد',
            ),
          for (final x in gen)
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.description_outlined,
                  color: AppColors.green,
                ),
                title: Text(
                  x.t,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${x.ch.isNotEmpty ? '${x.ch} . ' : ''}${arDigits(x.tot)} درجة . ${arDigits(x.dur)} دقيقة',
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PaperViewPage(paper: x)),
                ),
              ),
            ),
        ] else ...[
          if (yrs.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  selected: year == 'all',
                  label: const Text('الكل'),
                  onSelected: (_) => setState(() => year = 'all'),
                ),
                for (final y in yrs)
                  ChoiceChip(
                    selected: year == y,
                    label: Text(y),
                    onSelected: (_) => setState(() => year = y),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const EmptyState(
              icon: Icons.quiz_outlined,
              text: 'ما أكو أسئلة وزارية لهذه المادة بعد',
            ),
          for (final x in list)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_outlined,
                      color: AppColors.copper,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${x.yr} - ${x.rd}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '${arDigits(x.dur)} دقيقة . ${_mb(x.size)} MB',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_busy.contains(x.id))
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else ...[
                      TextButton(
                        onPressed: () => _openPast(x),
                        child: const Text('افتح'),
                      ),
                      FilledButton(
                        onPressed: () => _start(x),
                        child: const Text('امتحن نفسي'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// One question paper as A4 pages, with saving and a timed sitting (website openPaper).
/// Also opens a student's own paper that is not in the list (website exOpenLocal).
class PaperViewPage extends StatefulWidget {
  const PaperViewPage({super.key, required this.paper});
  final ExamPaper paper;

  @override
  State<PaperViewPage> createState() => _PaperViewPageState();
}

class _PaperViewPageState extends State<PaperViewPage> {
  late final PaperLayout layout = PaperLayout(widget.paper);
  ui.Image? logo;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    paperLogo().then((l) {
      if (mounted) setState(() => logo = l);
    });
  }

  Future<void> _save(String kind) async {
    if (busy) return;
    setState(() => busy = true);
    _toast(context, 'دا يجهّز الملف...');
    final name = widget.paper.fileName;
    try {
      if (kind == 'png') {
        for (var i = 0; i < layout.count; i++) {
          await deliverFile(
            await layout.png(i, logo),
            layout.count == 1 ? '$name.png' : '$name-${i + 1}.png',
            'image/png',
          );
        }
      } else {
        await deliverFile(
          await layout.pdf(logo),
          '$name.pdf',
          'application/pdf',
        );
        if (kind == 'print' && mounted) {
          _toast(context, 'افتح الـ PDF واطبعه من تطبيق الملفات أو المتصفح');
        }
      }
    } catch (_) {
      if (mounted) _toast(context, 'ما كدرت أسوي الملف، جرّب مرة ثانية');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final x = widget.paper;
    return Scaffold(
      backgroundColor: const Color(0xFFE5E1DA),
      appBar: AppBar(title: Text(x.t, overflow: TextOverflow.ellipsis)),
      bottomNavigationBar: const ExamTimerBar(),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              children: [
                for (final (k, ic, l) in const [
                  ('png', Icons.image_outlined, 'صورة'),
                  ('pdf', Icons.picture_as_pdf_outlined, 'PDF'),
                  ('print', Icons.print_outlined, 'طباعة'),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                      ),
                      onPressed: busy ? null : () => _save(k),
                      icon: Icon(ic, size: 18),
                      label: Text(l),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: () {
                    ExamSitting.instance.start(x);
                    _toast(context, 'بدأ الوقت: ${x.dur} دقيقة. بالتوفيق');
                  },
                  icon: const Icon(Icons.timer_outlined, size: 18),
                  label: const Text('امتحن نفسي'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
              itemCount: layout.count,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AspectRatio(
                  aspectRatio: paperW / paperH,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(color: Color(0x33000000), blurRadius: 8),
                      ],
                    ),
                    child: FittedBox(
                      child: SizedBox(
                        width: paperW,
                        height: paperH,
                        child: CustomPaint(
                          painter: _PagePainter(layout, i, logo),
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
}

class _PagePainter extends CustomPainter {
  _PagePainter(this.l, this.i, this.logo);
  final PaperLayout l;
  final int i;
  final ui.Image? logo;

  @override
  void paint(Canvas canvas, Size size) => l.paint(canvas, i, logo);

  @override
  bool shouldRepaint(covariant _PagePainter old) =>
      old.logo != logo || old.l != l || old.i != i;
}
