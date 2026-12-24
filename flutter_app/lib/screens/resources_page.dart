// الملازم (website: goToResources / renderResourcesList / openResource and
// the offline part): the booklets the admin publishes, by stage and subject,
// sorted by newest or downloads, the official ones only, and the ones saved
// on the phone. The PDF is inside the record (a data: URL) for old ones, or
// in resourceFiles/{id} (whole, or in pieces 0..n-1) for new ones, and is
// downloaded only when the student asks for it.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart'
    show Uint8List, kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/stages.dart';
import '../data/auth.dart';
import '../data/rtdb.dart';
import '../widgets/common.dart';
import 'chat_pages.dart' show MyProfile;

typedef ResSubject = ({String id, String name, IconData icon, Color color});

const resStages = [
  ('sixth-science', 'سادس علمي'),
  ('sixth-literary', 'سادس أدبي'),
  ('fifth-science', 'خامس علمي'),
  ('fifth-literary', 'خامس أدبي'),
];

const ResSubject _ar = (
  id: 'arabic',
  name: 'اللغة العربية',
  icon: Icons.menu_book_outlined,
  color: Color(0xFF8B5CF6),
);
const ResSubject _en = (
  id: 'english',
  name: 'اللغة الإنجليزية',
  icon: Icons.translate_rounded,
  color: Color(0xFF0EA5E9),
);
const List<ResSubject> _science = [
  _ar,
  _en,
  (
    id: 'math',
    name: 'الرياضيات',
    icon: Icons.calculate_outlined,
    color: Color(0xFF10B981),
  ),
  (
    id: 'chemistry',
    name: 'الكيمياء',
    icon: Icons.science_outlined,
    color: Color(0xFFEF4444),
  ),
  (
    id: 'physics',
    name: 'الفيزياء',
    icon: Icons.bolt_rounded,
    color: Color(0xFF8B5CF6),
  ),
  (
    id: 'biology',
    name: 'الأحياء',
    icon: Icons.eco_outlined,
    color: Color(0xFF22C55E),
  ),
];
const List<ResSubject> _literary5 = [
  _ar,
  _en,
  (
    id: 'history',
    name: 'التاريخ',
    icon: Icons.account_balance_outlined,
    color: Color(0xFFF59E0B),
  ),
  (
    id: 'geography',
    name: 'الجغرافية',
    icon: Icons.public_rounded,
    color: Color(0xFF3B82F6),
  ),
  (
    id: 'economics',
    name: 'الاقتصاد',
    icon: Icons.trending_up_rounded,
    color: Color(0xFFEC4899),
  ),
  (
    id: 'islamic',
    name: 'العلوم الإسلامية',
    icon: Icons.nightlight_outlined,
    color: Color(0xFF10B981),
  ),
];
const resSubjects = <String, List<ResSubject>>{
  'sixth-science': _science,
  'sixth-literary': [
    ..._literary5,
    (
      id: 'philosophy',
      name: 'الفلسفة',
      icon: Icons.psychology_outlined,
      color: Color(0xFFA855F7),
    ),
    (
      id: 'social',
      name: 'علم الاجتماع',
      icon: Icons.groups_outlined,
      color: Color(0xFF6366F1),
    ),
  ],
  'fifth-science': _science,
  'fifth-literary': _literary5,
};

const resSorts = [
  ('newest', 'الأحدث أولاً', Icons.schedule_rounded),
  ('downloads', 'الأكثر تحميلاً', Icons.trending_up_rounded),
  ('official', 'الرسمية فقط', Icons.verified_outlined),
  ('offline', 'المحفوظة بدون نت', Icons.wifi_off_rounded),
];

int _n(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

/// The admin saves the subject's Arabic name, older records hold the id.
bool resMatches(Map r, ResSubject s) =>
    r['subject'] == s.id || r['subject'] == s.name;

/// The list for a stage, a subject and a sort (website renderResourcesList).
List<Map> resFilter(
  List<Map> all, {
  required String stage,
  String? subject,
  String sort = 'newest',
}) {
  var l = all.where((r) => r['stage'] == stage).toList();
  if (subject != null) {
    final s = (resSubjects[stage] ?? const []).where((x) => x.id == subject);
    l = l
        .where(
          (r) =>
              r['subject'] == subject ||
              (s.isNotEmpty && r['subject'] == s.first.name),
        )
        .toList();
  }
  if (sort == 'official') l = l.where((r) => r['isOfficial'] == true).toList();
  if (sort == 'downloads') {
    l.sort((a, b) => _n(b['downloads']).compareTo(_n(a['downloads'])));
  } else {
    l.sort((a, b) => _n(b['id']).compareTo(_n(a['id'])));
  }
  return l;
}

/// 1500 -> 1.5K (website createResourceCard).
String resCount(int d) {
  if (d < 1000) return '$d';
  final s = (d / 1000).toStringAsFixed(1);
  return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}K';
}

/// The booklets saved on the phone (their records, without the PDF; the PDF
/// is a file in the app's folder). Not available on the web version.
class ResOffline {
  static const _k = 'isp_res_offline_v1';
  static Future<List<Map>> list() async {
    final p = await SharedPreferences.getInstance();
    try {
      return [
        for (final x in jsonDecode(p.getString(_k) ?? '[]') as List)
          if (x is Map) Map<String, dynamic>.from(x),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<Map> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode(l));
  }

  static Future<File> _file(int id) async {
    final d = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/malazim',
    );
    if (!d.existsSync()) d.createSync(recursive: true);
    return File('${d.path}/$id.pdf');
  }

  static Future<void> add(Map r, List<int> pdf) async {
    final f = await _file(_n(r['id']));
    await f.writeAsBytes(pdf, flush: true);
    final meta = Map<String, dynamic>.from(r)
      ..remove('fileUrl')
      ..['savedAt'] = DateTime.now().millisecondsSinceEpoch;
    final l = (await list()).where((x) => _n(x['id']) != _n(r['id'])).toList()
      ..add(meta);
    await _save(l);
  }

  static Future<String?> path(int id) async {
    final f = await _file(id);
    return f.existsSync() ? f.path : null;
  }

  static Future<void> remove(int id) async {
    final f = await _file(id);
    if (f.existsSync()) await f.delete();
    await _save((await list()).where((x) => _n(x['id']) != id).toList());
  }
}

/// The PDF's bytes: from the record, or from resourceFiles (four pieces at a
/// time, in order). [onPct] gets 25, 50, 75 while it loads.
Future<List<int>?> resFetchPdf(Map r, {void Function(int)? onPct}) async {
  final f = '${r['fileUrl'] ?? ''}';
  List<int>? fromData(String s) {
    final i = s.indexOf('base64,');
    if (!s.startsWith('data:') || i < 0) return null;
    try {
      return base64Decode(s.substring(i + 7));
    } catch (_) {
      return null;
    }
  }

  if (f.startsWith('data:')) return fromData(f);
  if (!f.startsWith('db:')) return null;
  final id = f.substring(3), n = _n(r['fileParts']);
  if (n > 0) {
    final out = List<String?>.filled(n, null);
    var next = 0, done = 0, shown = 0;
    var failed = false;
    Future<void> worker() async {
      while (!failed) {
        final i = next++;
        if (i >= n) return;
        Object? v;
        for (var t = 0; t < 3 && v is! String; t++) {
          v = await Rtdb.instance.getFresh('resourceFiles/$id/$i');
          if (v is! String) {
            await Future.delayed(Duration(milliseconds: 500 * (t + 1)));
          }
        }
        if (v is! String) {
          failed = true;
          return;
        }
        out[i] = v;
        done++;
        final pct = (done * 100 / n / 25).floor() * 25;
        if (pct > shown && pct < 100) {
          shown = pct;
          onPct?.call(pct);
        }
      }
    }

    await Future.wait([worker(), worker(), worker(), worker()]);
    if (failed) return null;
    try {
      return base64Decode(out.join());
    } catch (_) {
      return null;
    }
  }
  final v = await Rtdb.instance.getFresh('resourceFiles/$id');
  return v is String ? fromData(v) : null;
}

class ResourcesPage extends StatefulWidget {
  const ResourcesPage({super.key, this.grade, @visibleForTesting this.sample});

  /// The student's grade (literary or science), for the first stage shown.
  final String? grade;

  /// Tests only: booklets shown instead of the database's.
  final List<Map>? sample;
  @override
  State<ResourcesPage> createState() => _ResourcesPageState();
}

class _ResourcesPageState extends State<ResourcesPage> {
  List<Map> all = [], offline = [];
  bool got = false;
  late String stage = resStageFor(widget.grade ?? '') ?? 'sixth-science';
  String? subject;
  String sort = 'newest', q = '';
  Timer? _poll;
  final _busy = <int>{};

  @override
  void initState() {
    super.initState();
    if (widget.sample != null) {
      all = widget.sample!;
      got = true;
      return;
    }
    _loadOffline();
    _load(cached: true);
    if (widget.grade == null && Auth.instance.signedIn) {
      MyProfile.get()
          .then((u) {
            final s = resStageFor('${u['grade'] ?? ''}');
            if (mounted && s != null && s != stage && subject == null) {
              setState(() => stage = s);
            }
          })
          .catchError((_) {});
    }
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _loadOffline() async {
    if (kIsWeb) return;
    final l = await ResOffline.list();
    if (mounted) setState(() => offline = l);
  }

  List<Map> _ids(Object? v) {
    final out = <Map>[];
    if (v is Map) {
      v.forEach((k, e) {
        if (e is Map) {
          final m = Map<String, dynamic>.from(e);
          m['id'] = _n(m['id'] ?? k) == 0 ? _n(k) : _n(m['id']);
          out.add(m);
        }
      });
    }
    return out;
  }

  Future<void> _load({bool cached = false}) async {
    if (cached) {
      final c = await Rtdb.instance.cached('resources');
      if (c != null && mounted && !got) setState(() => all = _ids(c));
    }
    final v = await Rtdb.instance.get('resources');
    if (!mounted) return;
    setState(() {
      if (v != null || !cached) all = _ids(v);
      got = true;
    });
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  bool _saved(Map r) => offline.any((x) => _n(x['id']) == _n(r['id']));

  /// The saved copy, or the PDF fetched now (opened, not saved).
  Future<void> _open(Map r) async {
    final id = _n(r['id']);
    if (!kIsWeb) {
      final p = await ResOffline.path(id);
      if (p != null) {
        final res = await OpenFilex.open(p, type: 'application/pdf');
        if (res.type != ResultType.done) {
          await SharePlus.instance.share(ShareParams(files: [XFile(p)]));
        }
        return;
      }
    }
    if ('${r['fileUrl'] ?? ''}'.isEmpty) {
      return _toast('رابط الملف غير متوفر لهذه الملزمة');
    }
    setState(() => _busy.add(id));
    _toast('جاري تحميل الملزمة...');
    final pdf = await resFetchPdf(
      r,
      onPct: (p) => _toast('جاري تحميل الملزمة $p%'),
    );
    if (!mounted) return;
    setState(() => _busy.remove(id));
    if (pdf == null) {
      return _toast('تعذر تحميل الملف، تأكد من النت وحاول مرة ثانية');
    }
    final name = '${r['title'] ?? 'ملزمة'}.pdf'.replaceAll(
      RegExp(r'[\\/:*?"<>|]'),
      ' ',
    );
    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(pdf),
              mimeType: 'application/pdf',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
        ),
      );
      return;
    }
    final tmp = File('${(await getTemporaryDirectory()).path}/$id.pdf');
    await tmp.writeAsBytes(pdf, flush: true);
    final res = await OpenFilex.open(tmp.path, type: 'application/pdf');
    if (res.type != ResultType.done) {
      await SharePlus.instance.share(ShareParams(files: [XFile(tmp.path)]));
    }
  }

  Future<void> _download(Map r) async {
    if (kIsWeb) {
      _toast(
        'الحفظ بدون نت بالتطبيق على الهاتف. هنا تنفتح الملزمة وتكدر تحفظها',
      );
      return _open(r);
    }
    final id = _n(r['id']);
    if ('${r['fileUrl'] ?? ''}'.isEmpty) {
      return _toast('رابط الملف غير متوفر لهذه الملزمة');
    }
    setState(() => _busy.add(id));
    _toast('جاري الحفظ للاستخدام بدون نت...');
    try {
      final pdf = await resFetchPdf(
        r,
        onPct: (p) => _toast('جاري تحميل الملزمة $p%'),
      );
      if (pdf == null) {
        _toast('تعذر تحميل الملف، تأكد من النت وحاول مرة ثانية');
      } else {
        await ResOffline.add(r, pdf);
        await _loadOffline();
        _toast('تم حفظ الملزمة — متاحة الآن بدون إنترنت');
      }
    } catch (_) {
      _toast('تعذر الحفظ — تأكد من توفر مساحة تخزين كافية بالجهاز');
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  Future<void> _remove(Map r) async {
    await ResOffline.remove(_n(r['id']));
    await _loadOffline();
    _toast('تم حذف الملزمة من التخزين بدون نت');
  }

  List<Map> get _rows {
    if (sort == 'offline') {
      return [...offline]
        ..sort((a, b) => _n(b['savedAt']).compareTo(_n(a['savedAt'])));
    }
    final qq = q.trim();
    if (qq.isNotEmpty) {
      return all
          .where(
            (r) =>
                '${r['title'] ?? ''}'.contains(qq) ||
                '${r['description'] ?? ''}'.contains(qq) ||
                '${r['subject'] ?? ''}'.contains(qq),
          )
          .toList();
    }
    return resFilter(all, stage: stage, subject: subject, sort: sort);
  }

  void _sortSheet() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'ترتيب وفلترة الملازم',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          for (final (id, l, ic) in resSorts)
            if (!(kIsWeb && id == 'offline'))
              ListTile(
                leading: AkIcon(ic, color: sort == id ? AppColors.green : null),
                title: Text(l),
                trailing: sort == id
                    ? const AkIcon(Icons.check_rounded, color: AppColors.green)
                    : null,
                onTap: () {
                  Navigator.pop(c);
                  setState(() => sort = id);
                },
              ),
        ],
      ),
    ),
  );

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  @override
  Widget build(BuildContext context) {
    final subs = resSubjects[stage] ?? const [];
    final inStage = all.where((r) => r['stage'] == stage).toList();
    final rows = _rows;
    final subj = subs.where((s) => s.id == subject).firstOrNull;
    final sortLabel = resSorts.firstWhere((x) => x.$1 == sort).$2;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 30),
          children: [
            // the library's dark top: search and three counters
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_ink, AppColors.greenDark],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(30),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'رجوع',
                            color: Colors.white,
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          const Expanded(
                            child: Text(
                              'الملازم',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _sortSheet,
                            tooltip: 'ترتيب وفلترة',
                            color: _gold,
                            icon: const AkIcon(Icons.tune_rounded),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Row(
                              children: [
                                AkIcon(
                                  Icons.local_library_rounded,
                                  color: _gold,
                                  size: 20,
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'ملازم رسمية لكل المراحل',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              onChanged: (v) => setState(() => q = v),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: Colors.white,
                                prefixIcon: const AkIcon(
                                  Icons.search_rounded,
                                  color: AppColors.green,
                                ),
                                hintText: 'ابحث عن ملزمة...',
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                for (final (v, l, ic) in [
                                  (
                                    inStage.length,
                                    'ملزمة',
                                    Icons.menu_book_rounded,
                                  ),
                                  (subs.length, 'مادة', Icons.category_rounded),
                                  (
                                    offline.length,
                                    'بدون نت',
                                    Icons.offline_pin_rounded,
                                  ),
                                ])
                                  Expanded(
                                    child: Container(
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: .08,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          AkIcon(ic, color: _gold, size: 16),
                                          const SizedBox(width: 5),
                                          Text(
                                            '$v',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 16,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              l,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ),
                                        ],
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
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (q.trim().isEmpty && sort != 'offline') ...[
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final (id, l) in resStages)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text(l),
                          selected: stage == id,
                          showCheckmark: false,
                          selectedColor: AppColors.green,
                          backgroundColor: AppColors.card,
                          side: BorderSide(
                            color: stage == id
                                ? AppColors.green
                                : AppColors.border,
                          ),
                          labelStyle: TextStyle(
                            color: stage == id ? Colors.white : AppColors.text,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) => setState(() {
                            stage = id;
                            subject = null;
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Text(
                  subj != null
                      ? 'اضغط مرة ثانية لإلغاء الاختيار'
                      : 'اضغط على مادة لعرض ملازمها',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              // the subjects stand on a shelf like books
              SizedBox(
                height: 150,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final s in subs)
                      _subjTile(
                        s,
                        inStage.where((r) => resMatches(r, s)).length,
                      ),
                  ],
                ),
              ),
              Container(
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8A5A3B), AppColors.copper],
                  ),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 6,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              q.trim().isNotEmpty
                                  ? 'نتائج البحث'
                                  : sort == 'offline'
                                  ? 'المحفوظة بدون نت'
                                  : subj != null
                                  ? 'ملازم ${subj.name}'
                                  : 'كل الملازم',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          if (subject != null || sort != 'newest')
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.green,
                              ),
                              onPressed: () => setState(() {
                                subject = null;
                                sort = 'newest';
                              }),
                              child: const Text('عرض الكل'),
                            ),
                        ],
                      ),
                      Text(
                        '${rows.length} ملزمة${sort == 'offline' || q.trim().isNotEmpty ? '' : ' · $sortLabel'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (!got && rows.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(30),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.green,
                            ),
                          ),
                        )
                      else if (rows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: EmptyState(
                            icon: sort == 'offline'
                                ? Icons.wifi_off_rounded
                                : Icons.inbox_outlined,
                            text: sort == 'offline'
                                ? 'ما عندك ملازم محفوظة بدون نت\nاضغط على أيقونة التحميل بأي ملزمة لحفظها'
                                : q.trim().isNotEmpty
                                ? 'لا توجد نتائج، جرب كلمات بحث أخرى'
                                : '${subj != null ? 'ما كو ملازم لمادة ${subj.name} بعد' : 'ما كو ملازم لهذي المرحلة بعد'}\nتابعنا، راح تنضاف قريباً',
                          ),
                        )
                      else
                        for (final r in rows) _card(r),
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

  // one subject as a book standing on the shelf
  Widget _subjTile(ResSubject s, int n) {
    final on = subject == s.id;
    final dark = Color.lerp(s.color, Colors.black, .3)!;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 92,
        margin: EdgeInsets.only(top: on ? 0 : 12),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(10),
              bottom: Radius.circular(4),
            ),
            onTap: () => setState(() => subject = on ? null : s.id),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                  bottom: Radius.circular(4),
                ),
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: on
                      ? [dark, s.color, dark]
                      : [
                          s.color.withValues(alpha: .16),
                          s.color.withValues(alpha: .08),
                          s.color.withValues(alpha: .16),
                        ],
                ),
                border: Border.all(
                  color: on ? _gold : s.color.withValues(alpha: .35),
                  width: on ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Container(
                    height: 5,
                    margin: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                    decoration: BoxDecoration(
                      color: on ? _gold : s.color.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const Spacer(),
                  AkIcon(s.icon, color: on ? Colors.white : s.color, size: 28),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FullText(
                      s.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: on ? Colors.white : AppColors.text,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    color: on
                        ? Colors.black.withValues(alpha: .15)
                        : s.color.withValues(alpha: .12),
                    child: Text(
                      n > 0 ? '$n ملزمة' : 'قريباً',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : s.color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // a booklet: its cover with the page edges showing, and its details
  Widget _card(Map r) {
    final subj = (resSubjects[r['stage']] ?? const <ResSubject>[])
        .where((s) => resMatches(r, s))
        .firstOrNull;
    final saved = _saved(r), busy = _busy.contains(_n(r['id']));
    final thumb = '${r['thumbnail'] ?? ''}';
    final col = subj?.color ?? AppColors.green;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: cardDecoration(radius: 18),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _detail(r),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                SizedBox(
                  width: 74,
                  height: 96,
                  child: Stack(
                    children: [
                      for (final o in const [6.0, 3.0])
                        PositionedDirectional(
                          top: o,
                          bottom: o,
                          start: o + 4,
                          end: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.border),
                            ),
                          ),
                        ),
                      PositionedDirectional(
                        top: 0,
                        bottom: 0,
                        start: 0,
                        end: 8,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: thumb.isEmpty
                              ? DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        col,
                                        Color.lerp(col, Colors.black, .3)!,
                                      ],
                                    ),
                                  ),
                                  child: Icon(
                                    subj?.icon ?? Icons.picture_as_pdf_outlined,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                )
                              : NetImage(thumb, fit: BoxFit.cover),
                        ),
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
                        '${r['title'] ?? ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                      if ('${r['description'] ?? ''}'.isNotEmpty)
                        Text(
                          '${r['description']}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (subj != null) _tag(null, subj.name, subj.color),
                          _tag(
                            Icons.description_outlined,
                            '${r['fileSize'] ?? '—'}',
                            AppColors.muted,
                          ),
                          _tag(
                            Icons.download_outlined,
                            resCount(_n(r['downloads'])),
                            AppColors.muted,
                          ),
                          if (r['isOfficial'] == true)
                            _tag(
                              Icons.verified_rounded,
                              'رسمي',
                              AppColors.green,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                busy
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.green,
                          ),
                        ),
                      )
                    : IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: saved
                              ? AppColors.greenLight
                              : AppColors.green,
                          foregroundColor: saved
                              ? AppColors.green
                              : Colors.white,
                        ),
                        onPressed: () => saved ? _open(r) : _download(r),
                        tooltip: saved
                            ? 'فتح الملزمة المحفوظة'
                            : 'حفظ للاستخدام بدون نت',
                        icon: AkIcon(
                          saved
                              ? Icons.chrome_reader_mode_outlined
                              : Icons.download_rounded,
                        ),
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tag(IconData? i, String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (i != null) ...[
          AkIcon(i, size: 13, color: c),
          const SizedBox(width: 3),
        ],
        Text(
          t,
          style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  void _detail(Map r) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => StatefulBuilder(
        builder: (c, set) {
          final saved = _saved(r);
          final st = '${r['stage'] ?? ''}';
          final thumb = '${r['thumbnail'] ?? ''}';
          Widget row(String a, String b, [Color? col]) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Text(a, style: const TextStyle(color: AppColors.muted)),
                const Spacer(),
                Text(
                  b,
                  style: TextStyle(fontWeight: FontWeight.w700, color: col),
                ),
              ],
            ),
          );
          return Scaffold(
            backgroundColor: AppColors.bg,
            appBar: AppBar(),
            body: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 128,
                      height: 176,
                      child: thumb.isEmpty
                          ? const ColoredBox(
                              color: Color(0xFFE0E7FF),
                              child: Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 48,
                                color: Color(0xFF2563EB),
                              ),
                            )
                          : NetImage(thumb, fit: BoxFit.cover),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${r['title'] ?? ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                Text(
                  '${r['description'] ?? ''}${'${r['year'] ?? ''}'.isEmpty ? '' : ' - الطبعة ${r['year']}'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      '${r['fileSize'] ?? '—'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      '${_n(r['downloads'])} تحميل',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                    if (r['isOfficial'] == true)
                      const Text(
                        'معتمدة من أساتذة الوزارة',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF16A34A),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: saved
                        ? const Color(0xFF16A34A)
                        : AppColors.green,
                  ),
                  onPressed: () async {
                    saved ? await _open(r) : await _download(r);
                    set(() {});
                  },
                  icon: AkIcon(
                    saved ? Icons.wifi_off_rounded : Icons.download_rounded,
                  ),
                  label: Text(
                    saved
                        ? 'فتح الملزمة (محفوظة بدون نت)'
                        : (kIsWeb ? 'فتح الملزمة' : 'تحميل للاستخدام بدون نت'),
                  ),
                ),
                if (saved)
                  TextButton(
                    onPressed: () async {
                      await _remove(r);
                      set(() {});
                    },
                    child: const Text('إزالة من التخزين بدون نت'),
                  )
                else if (!kIsWeb)
                  TextButton(
                    onPressed: () => _open(r),
                    child: const Text('فتح بدون حفظ'),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(
                      text:
                          '${r['title'] ?? 'أكـادمي السادس'}\n${r['description'] ?? ''}\n$appSiteUrl',
                    ),
                  ),
                  icon: const AkIcon(Icons.share_outlined),
                  label: const Text('مشاركة'),
                ),
                const Divider(height: 30),
                const Text(
                  'معلومات إضافية',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                row(
                  'المرحلة',
                  '${st.contains('sixth') ? 'السادس' : 'الخامس'} ${st.contains('science') ? 'علمي' : 'أدبي'}',
                ),
                row('السنة', '${r['year'] ?? ''}'),
                row(
                  'الحالة',
                  saved ? 'محفوظة بدون إنترنت' : 'متاحة للتحميل',
                  const Color(0xFF16A34A),
                ),
                const Divider(height: 30),
                const Text(
                  'وصف الملزمة',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'ملزمة شاملة ومحدثة حسب المنهج الوزاري 2025 تحتوي على شرح مفصل وأمثلة وتمارين محلولة.',
                  style: TextStyle(color: AppColors.muted, height: 1.6),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
