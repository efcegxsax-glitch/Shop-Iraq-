import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/exam_paper.dart';
import '../data/notes_store.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'cards_page.dart';
import 'notes_draw.dart';
import 'notes_page.dart';
import 'papers_page.dart';
import 'plan_page.dart';
import 'tutor_page.dart';

// The study parts made with the AI tutor, the website's js/premai.js (free
// for everybody; the panel can switch each one off in premCfg/f):
//  - an exam from the student's own handout (mode pexam), answered here and
//    marked with an explanation of the mistakes (mode pgrade);
//  - a summary of a handout, a lecture link or photos (mode psummary);
//  - review cards from the student's own notebook pages (mode cards);
//  - the week's plan re-ordered after missed sessions (mode plan, replan).
// Exams are kept on the phone as the website keeps them: isp_pexams_<uid>,
// the newest 10.

const pmSubjects = [
  'الأحياء',
  'الفيزياء',
  'الكيمياء',
  'الرياضيات',
  'اللغة العربية',
  'اللغة الإنجليزية',
  'التربية الإسلامية',
];
const _maxB64 = 1900000;
const _months = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

/// The Worker's refusal: HTTP status and its error code.
class PmErr implements Exception {
  final int status;
  final String code;
  const PmErr(this.status, this.code);
  @override
  String toString() => 'PmErr($status, $code)';
}

/// The sentence for an error (website errText).
String pmErrText(Object e, String part) {
  final st = e is PmErr ? e.status : 0, c = e is PmErr ? e.code : '';
  if (st == 403) return 'هذا الجزء مو متاح هسه.';
  if (c == 'no_captions') {
    return 'هذا الفيديو ما بيه ترجمة أكدر أقراها. الصق نص المحاضرة أو ملاحظاتك بدالها.';
  }
  if (c == 'url') return 'الرابط مو رابط فيديو يوتيوب.';
  if (c == 'short') {
    return 'المادة قصيرة. الصق نص أطول (أكثر من 200 حرف) أو صوّر صفحات.';
  }
  if (st == 429 || c == 'slow_down') {
    return 'على كيفك، انتظر دقيقة وجرب مرة ثانية.';
  }
  if (c == 'busy') return 'المعلم مشغول هسه، جرب بعد دقيقة.';
  if (c == 'net') return 'ماكو نت، تأكد من الاتصال.';
  return part == 'grade'
      ? 'ما كدرت أصحح، جرب مرة ثانية.'
      : 'ما كدرت أكمل، جرب مرة ثانية.';
}

/// For tests: answers in place of the Worker.
Future<Map> Function(Map<String, dynamic> body)? pmPostOverride;

/// A request to the tutor's Worker (website _ttPost). Throws [PmErr].
Future<Map> pmPost(
  Map<String, dynamic> body, {
  Duration timeout = const Duration(seconds: 150),
}) async {
  if (pmPostOverride != null) return pmPostOverride!(body);
  final url = await Auth.instance.tutorUrl();
  final t = await Auth.instance.token();
  if (!url.startsWith('https://') || t == null) throw const PmErr(0, 'off');
  http.Response r;
  try {
    r = await http
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $t',
          },
          body: jsonEncode(body),
        )
        .timeout(timeout);
  } catch (_) {
    throw const PmErr(0, 'net');
  }
  Object? d;
  try {
    d = jsonDecode(utf8.decode(r.bodyBytes));
  } catch (_) {}
  if (r.statusCode != 200 || d is! Map) {
    throw PmErr(r.statusCode, d is Map ? '${d['error'] ?? ''}' : '');
  }
  if (d['error'] != null) throw PmErr(200, '${d['error']}');
  return d;
}

/// The student's exams on this phone, newest first.
class PmStore {
  static String get _key => 'isp_pexams_${Auth.instance.uid ?? 'guest'}';

  static Future<List<Map<String, dynamic>>> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final a = jsonDecode(p.getString(_key) ?? '[]');
      if (a is! List) return [];
      return [
        for (final x in a)
          if (x is Map && x['id'] != null && x['secs'] is List)
            Map<String, dynamic>.from(x),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<Map<String, dynamic>> a) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(a.take(10).toList()));
  }
}

/// The new exam's record from the Worker's answer (website pmExamGo).
Map<String, dynamic> pmExamFrom(Map r, Map meta, int now) {
  final secs = r['sections'] as List;
  var tot = 0;
  for (final s in secs) {
    if (s is Map && s['parts'] is List) {
      for (final p in s['parts'] as List) {
        if (p is Map && p['m'] is num) tot += (p['m'] as num).round();
      }
    }
  }
  final t = tot > 0 ? tot : meta['total'] as int;
  return {
    'id': 'p${now.toRadixString(36)}',
    'k': 'gen',
    'at': now,
    'sub': meta['subject'],
    'ch': meta['chapter'],
    't': '${r['title'] ?? 'امتحان'}',
    'tot': t,
    'dur': (t * 1.2).round().clamp(30, 180),
    'secs': secs,
  };
}

/// Is this part on (signed in and not switched off in the panel)? Tells
/// the student why not (website aiPart).
Future<bool> pmGate(BuildContext context, String id) async {
  final m = ScaffoldMessenger.of(context);
  if (!Auth.instance.signedIn) {
    m.showSnackBar(const SnackBar(content: Text('سجّل دخولك أول')));
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    return false;
  }
  Object? cfg;
  try {
    cfg = await Rtdb.instance.get('premCfg');
  } catch (_) {}
  if (cfg is Map && cfg['f'] is Map && (cfg['f'] as Map)[id] == false) {
    m.showSnackBar(const SnackBar(content: Text('هذا الجزء مو متاح هسه')));
    return false;
  }
  return true;
}

/// Opens a part from another screen (cards page, plan page, More).
Future<void> pmOpen(BuildContext context, String id) async {
  if (!await pmGate(context, id) || !context.mounted) return;
  final page = switch (id) {
    'exam' => const PmExamPage(),
    'summary' => const PmSummaryPage(),
    'cards' => const PmNotesCardsPage(),
    _ => null,
  };
  if (page != null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }
}

/// Photos of pages: JPEGs of at most 1600 px that fit what the Worker takes.
Future<List<Map<String, String>>> pmPickImages(int max) async {
  List<XFile> fs;
  try {
    fs = await ImagePicker().pickMultiImage(
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 82,
      limit: max,
    );
  } catch (_) {
    return [];
  }
  final out = <Map<String, String>>[];
  for (final f in fs.take(max)) {
    try {
      var b = await f.readAsBytes();
      final jpeg = b.length > 2 && b[0] == 0xFF && b[1] == 0xD8;
      if (!jpeg || base64.encode(b).length > _maxB64) {
        var pic = im.decodeImage(b);
        if (pic == null) continue;
        var side = 1600, q = 82;
        for (var i = 0; i < 4; i++) {
          final big = pic!.width > pic.height ? pic.width : pic.height;
          if (big > side) {
            pic = pic.width >= pic.height
                ? im.copyResize(pic, width: side)
                : im.copyResize(pic, height: side);
          }
          b = im.encodeJpg(pic, quality: q);
          if (base64.encode(b).length <= _maxB64) break;
          side = (side * .75).round();
          q = 70;
        }
      }
      final d = base64.encode(b);
      if (d.length <= _maxB64) out.add({'type': 'image/jpeg', 'data': d});
    } catch (_) {
      // a file that is not a picture is skipped
    }
  }
  return out;
}

String _date(int at) {
  final d = DateTime.fromMillisecondsSinceEpoch(at);
  return '${arDigits(d.day)} ${_months[d.month - 1]}';
}

void _toast(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

/// The dark top of every premium-teacher page: back, a gold icon, the title
/// and a small "Premium" badge, over faint sparkles.
class _PmBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final IconData icon;
  const _PmBar(this.title, this.icon);

  @override
  Size get preferredSize => const Size.fromHeight(70);

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      6,
      MediaQuery.paddingOf(context).top + 4,
      12,
      8,
    ),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [_ink, AppColors.greenDark, AppColors.green],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
    ),
    child: Stack(
      children: [
        const Positioned.fill(child: CustomPaint(painter: _Sparks())),
        Row(
          children: [
            IconButton(
              tooltip: 'رجوع',
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: _gold,
                borderRadius: BorderRadius.circular(12),
              ),
              child: AkIcon(icon, color: _ink, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _gold),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, color: _gold, size: 12),
                  SizedBox(width: 3),
                  Text(
                    'Premium',
                    style: TextStyle(
                      color: _gold,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Sparks extends CustomPainter {
  const _Sparks();
  @override
  void paint(Canvas c, Size s) {
    final g = Paint()..color = _gold.withValues(alpha: .35);
    void star(Offset o, double r) {
      final p = Path()
        ..moveTo(o.dx, o.dy - r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r);
      c.drawPath(p, g);
    }

    star(Offset(s.width * .3, s.height * .3), 6);
    star(Offset(s.width * .38, s.height * .75), 4);
    star(Offset(s.width * .55, s.height * .2), 3.5);
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

InputDecoration _field(String label, [String? hint]) => InputDecoration(
  labelText: label,
  hintText: hint,
  counterText: '',
  filled: true,
  fillColor: AppColors.card,
  alignLabelWithHint: true,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: AppColors.border),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: AppColors.border),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: _ink, width: 1.6),
  ),
);

Widget _wait(String t, String s) => Center(
  child: Padding(
    padding: const EdgeInsets.all(30),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 84,
          height: 84,
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle),
          child: const CircularProgressIndicator(color: _gold, strokeWidth: 3),
        ),
        const SizedBox(height: 16),
        Text(
          t,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: _ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          s,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted),
        ),
      ],
    ),
  ),
);

Widget _hint(String t) => Container(
  padding: const EdgeInsets.all(14),
  margin: const EdgeInsets.only(bottom: 14, top: 6),
  decoration: BoxDecoration(
    color: const Color(0xFFFFFCF4),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _gold, width: 1.3),
  ),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.lightbulb_outline, color: AppColors.copper, size: 20),
      const SizedBox(width: 8),
      Expanded(child: Text(t, style: const TextStyle(height: 1.6))),
    ],
  ),
);

Widget _err(String t) => t.isEmpty
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          t,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.red,
            fontWeight: FontWeight.w800,
          ),
        ),
      );

Widget _photos(int n, VoidCallback onTap, String label) => OutlinedButton.icon(
  onPressed: onTap,
  style: OutlinedButton.styleFrom(
    foregroundColor: _ink,
    backgroundColor: AppColors.card,
    side: const BorderSide(color: AppColors.border, width: 1.4),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
  ),
  icon: const AkIcon(Icons.photo_camera_outlined, color: AppColors.copper),
  label: Row(
    children: [
      Expanded(child: Text(label)),
      if (n > 0)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: _gold,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${arDigits(n)} صور',
            style: const TextStyle(fontWeight: FontWeight.w900, color: _ink),
          ),
        ),
    ],
  ),
);

Widget _goBtn(String label, IconData icon, VoidCallback? onTap) =>
    FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: _ink,
        foregroundColor: _gold,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(vertical: 15),
      ),
      onPressed: onTap,
      icon: AkIcon(icon),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
    );

Widget _h(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
  child: Row(
    children: [
      Container(
        width: 5,
        height: 20,
        decoration: BoxDecoration(
          color: AppColors.copper,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          t,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            color: _ink,
          ),
        ),
      ),
    ],
  ),
);

// ====================== an exam from the student's handout ======================

class PmExamPage extends StatefulWidget {
  const PmExamPage({super.key});
  @override
  State<PmExamPage> createState() => _PmExamPageState();
}

class _PmExamPageState extends State<PmExamPage> {
  final ch = TextEditingController(), tx = TextEditingController();
  String sub = pmSubjects.first, err = '';
  int tot = 50, nq = 4;
  List<Map<String, String>> imgs = [];
  List<Map<String, dynamic>> list = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    ch.dispose();
    tx.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final a = await PmStore.load();
    if (mounted) setState(() => list = a);
  }

  Future<void> _pick() async {
    final a = await pmPickImages(4);
    if (a.isNotEmpty && mounted) setState(() => imgs = a);
  }

  Future<void> _goExam() async {
    if (busy) return;
    final text = tx.text.trim();
    if (text.length < 200 && imgs.isEmpty) {
      setState(() => err = 'الصق نص الملزمة (أكثر من 200 حرف) أو صوّر صفحات.');
      return;
    }
    final meta = {
      'subject': sub,
      'chapter': ch.text.trim(),
      'total': tot,
      'nq': nq,
    };
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await pmPost({
        'mode': 'pexam',
        'text': text,
        'images': imgs,
        ...meta,
      });
      if (r['sections'] is! List) throw const PmErr(200, '');
      final x = pmExamFrom(r, meta, DateTime.now().millisecondsSinceEpoch);
      await PmStore.save([x, ...await PmStore.load()]);
      imgs = [];
      tx.clear();
      ch.clear();
      await _reload();
      if (mounted) setState(() => busy = false);
      if (mounted) _open(x);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = pmErrText(e, 'exam');
        });
      }
    }
  }

  void _open(Map<String, dynamic> x) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => PaperViewPage(paper: ExamPaper(x))),
  );

  Future<void> _answer(Map x) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PmAnswerPage(id: '${x['id']}')),
    );
    _reload();
  }

  Future<void> _del(Map x) async {
    await PmStore.save([
      for (final e in await PmStore.load())
        if (e['id'] != x['id']) e,
    ]);
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: const _PmBar('امتحان من ملزمتي', Icons.quiz_outlined),
    body: busy
        ? _wait(
            'المعلم دا يكتب الامتحان...',
            'تاخذ حدود دقيقة، لا تطلع من الصفحة',
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
            children: [
              _hint(
                'الصق نص الملزمة أو صوّر صفحاتها، والمعلم يكتبلك امتحان بأسلوب الوزاري. بعدها جاوب ويصححلك.',
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: sub,
                decoration: _field('المادة'),
                items: [
                  for (final s in pmSubjects)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (v) => setState(() => sub = v ?? sub),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ch,
                maxLength: 120,
                decoration: _field(
                  'الفصل أو الموضوع',
                  'مثلاً: الفصل الثالث، الخلية',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tx,
                maxLength: 40000,
                minLines: 6,
                maxLines: 10,
                decoration: _field(
                  'مادة الملزمة',
                  'الصق نص الملزمة هنا، أو صوّر صفحاتها بالزر اللي تحت',
                ),
              ),
              const SizedBox(height: 10),
              _photos(imgs.length, _pick, 'صوّر صفحات الملزمة (حد أقصى 4)'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: tot,
                      decoration: _field('الدرجة'),
                      items: [
                        for (final n in [50, 100])
                          DropdownMenuItem(value: n, child: Text('$n')),
                      ],
                      onChanged: (v) => setState(() => tot = v ?? tot),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: nq,
                      decoration: _field('عدد الأسئلة'),
                      items: [
                        for (final n in [3, 4, 5, 6])
                          DropdownMenuItem(value: n, child: Text('$n')),
                      ],
                      onChanged: (v) => setState(() => nq = v ?? nq),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _goBtn('سوّي الامتحان', Icons.auto_awesome, _goExam),
              _err(err),
              if (list.isNotEmpty) _h('امتحاناتي'),
              for (final x in list) _item(x),
            ],
          ),
  );

  Widget _item(Map<String, dynamic> x) {
    final g = x['grade'] is Map ? x['grade'] as Map : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0E3522),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${x['t']}',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          Text(
            [
              '${x['sub'] ?? ''}',
              _date(x['at'] is num ? (x['at'] as num).toInt() : 0),
              if (g != null)
                'درجتك ${arDigits(g['total'] ?? 0)}/${arDigits(g['max'] ?? 0)}',
            ].join(' · '),
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              OutlinedButton(
                onPressed: () => _open(x),
                child: const Text('افتح'),
              ),
              FilledButton(
                onPressed: () => _answer(x),
                child: Text(g != null ? 'صحّح من جديد' : 'جاوب وصحّح'),
              ),
              if (g != null)
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => PmGradePage(exam: x)),
                  ),
                  child: const Text('نتيجتي'),
                ),
              IconButton(
                tooltip: 'حذف',
                onPressed: () => _del(x),
                icon: const AkIcon(Icons.delete_outline, color: AppColors.red),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The student's answers, part by part, then the tutor marks them.
class PmAnswerPage extends StatefulWidget {
  final String id;
  const PmAnswerPage({super.key, required this.id});
  @override
  State<PmAnswerPage> createState() => _PmAnswerPageState();
}

class _PmAnswerPageState extends State<PmAnswerPage> {
  Map<String, dynamic>? x;
  final ctl = <String, TextEditingController>{};
  bool busy = false;
  String err = '';

  List<Map> get _secs => [
    for (final s in (x?['secs'] as List? ?? const []))
      if (s is Map) s,
  ];
  List<Map> _parts(Map s) => [
    for (final p in (s['parts'] as List? ?? const []))
      if (p is Map) p,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final list = await PmStore.load();
    final e = list.where((e) => e['id'] == widget.id).firstOrNull;
    if (e == null) return;
    final old = e['grade'] is Map && (e['grade'] as Map)['answers'] is Map
        ? (e['grade'] as Map)['answers'] as Map
        : const {};
    x = e;
    for (final s in _secs) {
      for (final p in _parts(s)) {
        final k = '${s['n']}|${p['l']}';
        ctl[k] = TextEditingController(text: '${old[k] ?? ''}');
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _grade() async {
    if (busy || x == null) return;
    final answers = [
      for (final s in _secs)
        for (final p in _parts(s))
          {
            'n': '${s['n']}',
            'l': '${p['l']}',
            'a': ctl['${s['n']}|${p['l']}']!.text.trim(),
          },
    ];
    if (!answers.any((a) => a['a']!.isNotEmpty)) {
      setState(() => err = 'اكتب جواب واحد على الأقل.');
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await pmPost({
        'mode': 'pgrade',
        'exam': {'title': x!['t'], 'sections': x!['secs']},
        'answers': [
          for (final a in answers)
            if (a['a']!.isNotEmpty) a,
        ],
      }, timeout: const Duration(seconds: 90));
      if (r['items'] is! List) throw const PmErr(200, '');
      final list = await PmStore.load();
      final e = list.where((e) => e['id'] == widget.id).firstOrNull;
      if (e == null) throw const PmErr(200, '');
      e['grade'] = {
        'total': r['total'],
        'max': r['max'],
        'items': r['items'],
        'tip': r['tip'],
        'answers': {for (final a in answers) '${a['n']}|${a['l']}': a['a']},
        'at': DateTime.now().millisecondsSinceEpoch,
      };
      await PmStore.save(list);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => PmGradePage(exam: e)),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = pmErrText(e, 'grade');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: const _PmBar('جاوب وصحّح', Icons.edit_note_rounded),
    body: busy
        ? _wait('المعلم دا يصحّح...', 'ثواني')
        : x == null
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
            children: [
              _hint(
                'اكتب جوابك لكل فرع (اللي ما تعرفه خليه فاضي). بعدها المعلم يصحّح ويشرح أخطاءك.',
              ),
              for (final s in _secs) ...[
                _h('${s['n']}: ${s['head'] ?? ''}'),
                for (final p in _parts(s))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${p['l']}- ${p['q']} ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  height: 1.6,
                                ),
                              ),
                              TextSpan(
                                text: '(${arDigits(p['m'] ?? 0)} درجة)',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: ctl['${s['n']}|${p['l']}'],
                          maxLength: 1500,
                          minLines: 2,
                          maxLines: 6,
                          decoration: _field('جوابك'),
                        ),
                      ],
                    ),
                  ),
              ],
              _goBtn('صحّح لي', Icons.done_all, _grade),
              _err(err),
            ],
          ),
  );
}

/// The mark, the tip and each part with what was wrong.
class PmGradePage extends StatelessWidget {
  final Map<String, dynamic> exam;
  const PmGradePage({super.key, required this.exam});

  @override
  Widget build(BuildContext context) {
    final g = exam['grade'] as Map;
    num n(Object? v) => v is num ? v : 0;
    final total = n(g['total']), max = n(g['max']);
    final pct = max > 0 ? (total / max * 100).round() : 0;
    final col = pct >= 80
        ? const Color(0xFF16A34A)
        : pct >= 50
        ? const Color(0xFFD97706)
        : const Color(0xFFDC2626);
    final answers = g['answers'] is Map ? g['answers'] as Map : const {};
    Map part(Object? sn, Object? l) {
      for (final s in (exam['secs'] as List? ?? const [])) {
        if (s is Map && s['n'] == sn) {
          for (final p in (s['parts'] as List? ?? const [])) {
            if (p is Map && p['l'] == l) return p;
          }
        }
      }
      return const {};
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const _PmBar('نتيجتي', Icons.emoji_events_outlined),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(vertical: 22),
            decoration: BoxDecoration(
              color: _ink,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Center(
              child: SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: (pct / 100).clamp(0, 1).toDouble(),
                        strokeWidth: 10,
                        strokeCap: StrokeCap.round,
                        color: col,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                    Container(
                      width: 120,
                      height: 120,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AppColors.card,
                        shape: BoxShape.circle,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: arDigits(total),
                                  style: TextStyle(
                                    fontSize: 36,
                                    fontWeight: FontWeight.w900,
                                    color: col,
                                  ),
                                ),
                                TextSpan(
                                  text: '/${arDigits(max)}',
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${arDigits(pct)}%',
                            style: TextStyle(
                              color: col,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if ('${g['tip'] ?? ''}'.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, color: Color(0xFFD97706)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${g['tip']}',
                      style: const TextStyle(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
          for (final it in (g['items'] as List? ?? const []))
            if (it is Map)
              () {
                final got = n(it['got']), m = n(it['m']);
                final c = got >= m && m > 0
                    ? const Color(0xFF16A34A)
                    : got > 0
                    ? const Color(0xFFD97706)
                    : const Color(0xFFDC2626);
                final ans = '${answers['${it['n']}|${it['l']}'] ?? ''}';
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.withValues(alpha: .5)),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${it['n']} - ${it['l']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Text(
                            '${arDigits(got)}/${arDigits(m)}',
                            style: TextStyle(
                              color: c,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${part(it['n'], it['l'])['q'] ?? ''}',
                        style: const TextStyle(height: 1.5),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        ans.isEmpty ? 'ما جاوبت' : 'جوابك: $ans',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${it['fb'] ?? ''}',
                        style: TextStyle(color: c, height: 1.6),
                      ),
                    ],
                  ),
                );
              }(),
          const SizedBox(height: 8),
          _goBtn(
            'جاوب من جديد',
            Icons.replay,
            () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => PmAnswerPage(id: '${exam['id']}'),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.list),
            label: const Text('امتحاناتي'),
          ),
        ],
      ),
    );
  }
}

// ====================== summary ======================

class PmSummaryPage extends StatefulWidget {
  const PmSummaryPage({super.key});
  @override
  State<PmSummaryPage> createState() => _PmSummaryPageState();
}

class _PmSummaryPageState extends State<PmSummaryPage> {
  final tx = TextEditingController(), url = TextEditingController();
  String sub = '', err = '';
  List<Map<String, String>> imgs = [];
  bool busy = false;

  @override
  void dispose() {
    tx.dispose();
    url.dispose();
    super.dispose();
  }

  Future<void> _summarize() async {
    if (busy) return;
    final text = tx.text.trim(), u = url.text.trim();
    if (text.length < 200 && u.isEmpty && imgs.isEmpty) {
      setState(
        () => err = 'الصق نص (أكثر من 200 حرف) أو رابط يوتيوب أو صوّر صفحات.',
      );
      return;
    }
    setState(() {
      busy = true;
      err = '';
    });
    try {
      final r = await pmPost({
        'mode': 'psummary',
        'text': text,
        'url': text.length >= 200 ? '' : u,
        'images': imgs,
        'subject': sub,
      }, timeout: const Duration(seconds: 120));
      if (r['points'] is! List) throw const PmErr(200, '');
      if (!mounted) return;
      setState(() => busy = false);
      final fresh = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => PmSummaryView(s: r)),
      );
      if (fresh == true && mounted) {
        setState(() {
          tx.clear();
          url.clear();
          imgs = [];
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = pmErrText(e, 'summary');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    appBar: const _PmBar('ملخص ذكي', Icons.auto_stories_outlined),
    body: busy
        ? _wait('المعلم دا يلخّص...', 'ثواني')
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
            children: [
              _hint(
                'الصق نص ملزمة أو محاضرة، أو رابط فيديو يوتيوب (يشتغل إذا الفيديو بيه ترجمة)، أو صوّر صفحات. يطلعلك ملخص وأسئلة مراجعة.',
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: sub,
                decoration: _field('المادة (اختياري)'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('بدون')),
                  for (final s in pmSubjects)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (v) => setState(() => sub = v ?? ''),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tx,
                maxLength: 30000,
                minLines: 6,
                maxLines: 10,
                decoration: _field('النص', 'الصق النص هنا'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: url,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.url,
                decoration: _field(
                  'أو رابط فيديو يوتيوب',
                  'https://youtu.be/...',
                ),
              ),
              const SizedBox(height: 10),
              _photos(imgs.length, () async {
                final a = await pmPickImages(4);
                if (a.isNotEmpty && mounted) setState(() => imgs = a);
              }, 'صوّر صفحات (حد أقصى 4)'),
              const SizedBox(height: 14),
              _goBtn('لخّص', Icons.auto_awesome, _summarize),
              _err(err),
            ],
          ),
  );
}

/// The summary: points, terms, review questions. Pops true for "ملخص جديد".
class PmSummaryView extends StatefulWidget {
  final Map s;
  const PmSummaryView({super.key, required this.s});
  @override
  State<PmSummaryView> createState() => _PmSummaryViewState();
}

class _PmSummaryViewState extends State<PmSummaryView> {
  final open = <int>{};

  List<String> get points => [
    for (final p in (widget.s['points'] as List? ?? const [])) '$p',
  ];
  List<Map> get terms => [
    for (final x in (widget.s['terms'] as List? ?? const []))
      if (x is Map) x,
  ];
  List<Map> get qs => [
    for (final x in (widget.s['questions'] as List? ?? const []))
      if (x is Map) x,
  ];

  String get _text => [
    '${widget.s['title'] ?? ''}',
    '',
    for (final p in points) '- $p',
    '',
    for (final x in terms) '${x['t']}: ${x['d']}',
    '',
    for (final x in qs) 'س: ${x['q']}\nج: ${x['a']}',
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final title = '${widget.s['title'] ?? ''}';
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: _PmBar(title.isEmpty ? 'الملخص' : title, Icons.article_outlined),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
        children: [
          _h('النقاط الرئيسية'),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 8, left: 8),
                    child: CircleAvatar(
                      radius: 3.5,
                      backgroundColor: AppColors.green,
                    ),
                  ),
                  Expanded(child: Text(p, style: const TextStyle(height: 1.7))),
                ],
              ),
            ),
          if (terms.isNotEmpty) _h('مصطلحات مهمة'),
          for (final x in terms)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: cardDecoration(radius: 12),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${x['t']}: ',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppColors.green,
                      ),
                    ),
                    TextSpan(text: '${x['d']}'),
                  ],
                ),
                style: const TextStyle(height: 1.6),
              ),
            ),
          if (qs.isNotEmpty) _h('أسئلة مراجعة'),
          for (var i = 0; i < qs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: AppColors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.border),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(
                    () => open.contains(i) ? open.remove(i) : open.add(i),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${qs[i]['q']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  height: 1.5,
                                ),
                              ),
                            ),
                            Icon(
                              open.contains(i)
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              color: AppColors.muted,
                            ),
                          ],
                        ),
                        if (open.contains(i))
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              '${qs[i]['a']}',
                              style: const TextStyle(
                                color: AppColors.green,
                                height: 1.6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          _goBtn('حوّلها لبطاقات مراجعة', Icons.layers_outlined, () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => KdPickPage(
                  title: title,
                  cards: [
                    for (final x in qs) {'q': '${x['q']}', 'a': '${x['a']}'},
                    for (final x in terms)
                      {'q': 'شنو معنى: ${x['t']}؟', 'a': '${x['d']}'},
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: _text));
                    if (context.mounted) _toast(context, 'اننسخ الملخص');
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('انسخ الملخص'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, true),
                  icon: const AkIcon(Icons.add),
                  label: const Text('ملخص جديد'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ====================== cards from the student's notebooks ======================

/// A notebook page as a white-backed JPEG (base64), or null when it is empty
/// (website ntPageJpeg).
Future<String?> pmPageJpeg(Map pg) async {
  if (ntContentBox(pg) == null) return null;
  final pic = await ntSnapshot(pg, 1600, pad: 30);
  final w = pic.width, h = pic.height;
  final rec = ui.PictureRecorder();
  Canvas(rec)
    ..drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = Colors.white,
    )
    ..drawImage(pic, Offset.zero, Paint());
  final out = await rec.endRecording().toImage(w, h);
  pic.dispose();
  final bd = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
  out.dispose();
  final rgba = im.Image.fromBytes(
    width: w,
    height: h,
    bytes: bd!.buffer,
    numChannels: 4,
  );
  return base64Encode(im.encodeJpg(rgba, quality: 82));
}

class PmNotesCardsPage extends StatefulWidget {
  const PmNotesCardsPage({super.key});
  @override
  State<PmNotesCardsPage> createState() => _PmNotesCardsPageState();
}

class _PmNotesCardsPageState extends State<PmNotesCardsPage> {
  List<Map<String, dynamic>>? notes;
  bool busy = false;
  String err = '', step = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Map<String, dynamic>> a = [];
    try {
      a = await NoteStore.instance.all();
    } catch (_) {}
    num ts(Map n) => n['ts'] is num ? n['ts'] as num : 0;
    a.sort((x, y) => ts(y).compareTo(ts(x)));
    if (mounted) setState(() => notes = a);
  }

  int _pages(Map n) => n['pages'] is List ? (n['pages'] as List).length : 0;
  String _title(Map n) {
    final t = '${n['title'] ?? ''}'.trim();
    return t.isEmpty ? 'دفتر بدون اسم' : t;
  }

  Future<void> _go(Map n) async {
    if (busy) return;
    setState(() {
      busy = true;
      err = '';
    });
    final all = <Map>[];
    var title = '';
    try {
      final pages = n['pages'] as List;
      var done = 0;
      for (var i = 0; i < pages.length && i < 8 && done < 4; i++) {
        final pg = pages[i];
        if (pg is! Map) continue;
        final data = await pmPageJpeg(pg);
        if (data == null) continue;
        done++;
        if (mounted) {
          setState(() => step = 'المعلم دا يقرا الصفحة ${arDigits(done)}...');
        }
        final r = await pmPost({
          'mode': 'cards',
          'src': 'notes',
          'image': {'type': 'image/jpeg', 'data': data},
          'subject': '',
        }, timeout: const Duration(seconds: 60));
        if (title.isEmpty) title = '${r['title'] ?? ''}';
        for (final c in (r['cards'] as List? ?? const [])) {
          if (c is Map &&
              '${c['q'] ?? ''}'.isNotEmpty &&
              '${c['a'] ?? ''}'.isNotEmpty &&
              all.length < 40) {
            all.add(c);
          }
        }
      }
      if (!mounted) return;
      if (all.isEmpty) {
        setState(() {
          busy = false;
          err = 'ما لكيت بالدفتر كتابة أسويها بطاقات. اكتب ملاحظات أكثر وجرب.';
        });
        return;
      }
      setState(() => busy = false);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              KdPickPage(cards: all, title: title.isEmpty ? _title(n) : title),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          err = pmErrText(e, 'cards');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = notes;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const _PmBar('بطاقات من ملاحظاتي', Icons.style_outlined),
      body: busy
          ? _wait(
              step.isEmpty ? 'دا أجهّز صفحات الدفتر...' : step,
              'تاخذ ثواني لكل صفحة',
            )
          : list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
              children: list.isEmpty
                  ? [
                      _hint(
                        'ما عندك دفاتر بعد. اكتب ملاحظاتك بدفتر الملاحظات وبعدها حوّلها لبطاقات من هنا.',
                      ),
                      _go2(),
                    ]
                  : [
                      _hint(
                        'اختار دفتر. المعلم يقرا أول 4 صفحات مكتوبة بيه ويسويها بطاقات (سؤال وجواب). بعدها تختار منها اللي تريده وتنضاف لمراجعتك الذكية.',
                      ),
                      for (final n in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: AppColors.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: const BorderSide(color: AppColors.border),
                            ),
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              leading: const AkIcon(
                                Icons.edit_note,
                                color: AppColors.green,
                              ),
                              title: Text(
                                _title(n),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                '${arDigits(_pages(n))} ${_pages(n) == 1 ? 'صفحة' : 'صفحات'}',
                              ),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: () => _go(n),
                            ),
                          ),
                        ),
                      _err(err),
                    ],
            ),
    );
  }

  Widget _go2() => _goBtn(
    'افتح دفتر الملاحظات',
    Icons.edit_outlined,
    () => Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const NotesPage()),
    ),
  );
}

// ====================== the week's plan, re-ordered ======================

/// The days already gone, their missed tasks ("s: t") and what was ticked
/// off in them (website pmReplan).
({List<String> missed, List<Map> keep, Map<String, int> keptDone})
pmReplanSplit(Map p, String today) {
  final done = p['done'] is Map ? p['done'] as Map : const {};
  final days = [
    for (final d in p['days'] as List)
      if (d is Map) d,
  ];
  final missed = <String>[], keep = <Map>[], keptDone = <String, int>{};
  for (var i = 0; i < days.length; i++) {
    final d = days[i];
    if ('${d['date']}'.compareTo(today) >= 0) continue;
    keep.add(d);
    final tasks = d['tasks'] is List ? d['tasks'] as List : const [];
    for (var j = 0; j < tasks.length; j++) {
      final t = tasks[j];
      if (done['${i}_$j'] != null) {
        keptDone['${keep.length - 1}_$j'] = 1;
      } else if (t is Map) {
        final s = '${t['s'] ?? ''}';
        missed.add('${s.isEmpty ? '' : '$s: '}${t['t'] ?? ''}');
      }
    }
  }
  return (missed: missed, keep: keep, keptDone: keptDone);
}

/// The plan re-ordered by the tutor with the missed tasks spread over the
/// coming days (website pmReplan). The days already gone stay as they were.
/// True when the plan changed.
Future<bool> pmReplan(BuildContext context) async {
  if (!await pmGate(context, 'plan') || !context.mounted) return false;
  final key = 'isp_plan_${Auth.instance.uid ?? 'guest'}';
  final prefs = await SharedPreferences.getInstance();
  Map? p;
  try {
    final v = jsonDecode(prefs.getString(key) ?? 'null');
    if (v is Map && v['days'] is List && (v['days'] as List).isNotEmpty) p = v;
  } catch (_) {}
  if (!context.mounted) return false;
  if (p == null) {
    _toast(context, 'سوّي خطة الأسبوع أول، وبعدها أعيد ترتيبها');
    return false;
  }
  final (:missed, :keep, :keptDone) = pmReplanSplit(p, dayKey(DateTime.now()));
  if (missed.isEmpty) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('أعيد ترتيب خطتك؟'),
        content: const Text(
          'ما فاتتك مهام. المعلم يسوي خطة جديدة للأيام الجاية ويحسب ما خلصته.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('أعد الترتيب'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
  }
  if (!context.mounted) return false;
  final m = ScaffoldMessenger.of(context);
  m.showSnackBar(const SnackBar(content: Text('المعلم دا يعيد ترتيب خطتك...')));
  final hours = p['hours'] is num ? (p['hours'] as num).toInt() : 2;
  final note0 = '${p['note'] ?? ''}';
  try {
    final context0 = await tutorContext().catchError((_) => '');
    final note =
        (missed.isNotEmpty
            ? 'فاتتني هذي المهام وأريد توزيعها على الأيام الباقية مع مهامي: ${missed.take(8).join('؛ ')}'
            : 'أعد ترتيب الخطة حسب جدولي') +
        (note0.isNotEmpty ? '. $note0' : '');
    final r = await pmPost({
      'mode': 'plan',
      'replan': true,
      'days': planDays(DateTime.now()),
      'hours': hours,
      'note': note,
      'context': context0,
    }, timeout: const Duration(seconds: 90));
    if (r['days'] is! List) throw const PmErr(200, '');
    final fresh = [
      for (final d in r['days'] as List)
        if (d is Map)
          {
            'date': '${d['date']}',
            'd': '${d['d']}',
            'tasks': d['tasks'] is List ? d['tasks'] : [],
          },
    ];
    await prefs.setString(
      key,
      jsonEncode({
        'at': DateTime.now().millisecondsSinceEpoch,
        'summary': '${r['summary'] ?? p['summary'] ?? ''}',
        'hours': hours,
        'days': [...keep, ...fresh],
        'done': keptDone,
        'note': note0,
      }),
    );
    m.showSnackBar(
      SnackBar(
        content: Text(
          missed.isNotEmpty
              ? 'وزّع المعلم المهام اللي فاتتك على الأيام الجاية'
              : 'انرتبت الخطة من جديد',
        ),
      ),
    );
    return true;
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text(pmErrText(e, 'plan'))));
    return false;
  }
}
