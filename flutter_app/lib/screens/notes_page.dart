import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/note_geom.dart';
import '../data/notes_store.dart';
import '../widgets/common.dart';
import 'notes_draw.dart';

/// دفتر الملاحظات (js/notes.js): handwriting notebooks. Write with a pen or
/// a finger, draw, highlight, shapes (hold the pen a moment and the line is
/// straightened), text, sticky notes and mind maps, on ruled, grid, dotted,
/// graph or Cornell paper; pages, undo and redo, pinch to zoom. Everything
/// is kept on the phone, and a private copy goes to the student's account
/// (noteBackup/{uid}) so it comes back on another phone or on the website.

// ---------- settings (isp_nt_set, the website's own keys) ----------

class NtSet {
  NtSet._();
  static final Map<String, dynamic> v = {
    'finger': 'auto',
    'auto': false,
    'hold': true,
    'tool': 'pen',
    'col': ntCols[0],
    'hlc': ntHlc[0],
    'sz': {'pen': 1, 'pencil': 1, 'hl': 1, 'eraser': 1, 'shape': 1},
    'shape': 'line',
    'tsz': 1,
    'stk': ntStk[0],
  };
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final o = jsonDecode(p.getString('isp_nt_set') ?? '{}');
      if (o is Map) {
        for (final e in o.entries) {
          v['${e.key}'] = e.value;
        }
      }
    } catch (_) {}
    if (v['sz'] is! Map) {
      v['sz'] = {'pen': 1, 'pencil': 1, 'hl': 1, 'eraser': 1, 'shape': 1};
    }
    v['sz'] = Map<String, dynamic>.from(v['sz'] as Map);
  }

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('isp_nt_set', jsonEncode(v));
  }

  static String get tool => '${v['tool']}';
  static int sz(String k) =>
      ((v['sz'] as Map)[k] as num?)?.toInt().clamp(0, 2) ?? 1;
  static bool get cloud => v['cloud'] != false;
  static List<String> get folders => [
    if (v['folders'] is List)
      for (final f in v['folders'] as List)
        if (f is String && f.isNotEmpty) f,
  ];
}

/// The cloud copy waits 15 seconds after the last change.
class _Cloud {
  static Timer? _t;
  static Map? _pend;
  static void queue(Map n) {
    if (!NtSet.cloud || !NoteStore.instance.cloudOk) return;
    _pend = n;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 15), flush);
  }

  static Future<void> flush() async {
    _t?.cancel();
    final x = _pend;
    _pend = null;
    if (x != null) await NoteStore.instance.cloudPut(x);
  }
}

String _date(int t) {
  const m = [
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
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${d.day} ${m[d.month - 1]}';
}

/// The text of a notebook for the search: its title and every text on it.
String ntTextOf(Map n) {
  final b = StringBuffer('${n['title'] ?? ''}');
  for (final pg in (n['pages'] as List? ?? const [])) {
    for (final o in (pg is Map ? pg['objs'] as List? : null) ?? const []) {
      if (o is Map && o['s'] is String) b.write(' ${o['s']}');
    }
  }
  return b.toString().toLowerCase();
}

// ---------- the list of notebooks ----------

class NotesPage extends StatefulWidget {
  const NotesPage({super.key});
  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  List<Map<String, dynamic>>? notes;
  String folder = '', query = '';
  String newBg = 'ruled', newCol = '#ffffff';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await NtSet.load();
    final l = await NoteStore.instance.all();
    NoteStoreSeen.addAll([for (final n in l) '${n['id']}']);
    if (mounted) setState(() => notes = l);
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  List<String> get _folders {
    final s = <String>{...NtSet.folders};
    for (final n in notes ?? const <Map>[]) {
      if ('${n['folder'] ?? ''}'.isNotEmpty) s.add('${n['folder']}');
    }
    return s.take(40).toList();
  }

  Future<void> _open(Map<String, dynamic> n, {bool mind = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditor(note: n, startMind: mind),
      ),
    );
    _load();
  }

  void _newSheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'دفتر جديد',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const _Lbl('نوع الورقة'),
                _PaperChips(cur: newBg, onPick: (v) => set(() => newBg = v)),
                const _Lbl('لون الورقة'),
                _PcolChips(cur: newCol, onPick: (v) => set(() => newCol = v)),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => _create(c, false),
                  icon: const Icon(Icons.edit),
                  label: const Text('ابدأ الكتابة'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _create(c, true),
                  icon: const Icon(Icons.account_tree_outlined),
                  label: const Text('ابدأ بخريطة ذهنية'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _create(BuildContext sheet, bool mind) {
    Navigator.pop(sheet);
    final n = <String, dynamic>{
      'id': ntUid(),
      'title': '',
      'ts': DateTime.now().millisecondsSinceEpoch,
      'pages': [ntNewPage(newBg, newCol)],
      if (folder.isNotEmpty) 'folder': folder,
    };
    if (mind) {
      (n['pages'] as List).first['bg'] = 'blank';
      NtSet.v['tool'] = 'mind';
    } else if (NtSet.tool == 'mind') {
      NtSet.v['tool'] = 'pen';
    }
    _open(n, mind: mind);
  }

  Future<void> _newFolder() async {
    final c = TextEditingController();
    final nm = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('مجلد جديد'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 30,
          decoration: const InputDecoration(hintText: 'مثلاً: فيزياء'),
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('سوّي'),
          ),
        ],
      ),
    );
    final name = (nm ?? '').trim();
    if (name.isEmpty) return;
    NtSet.v['folders'] = {...NtSet.folders, name}.take(40).toList();
    NtSet.save();
    setState(() => folder = name);
  }

  Future<void> _delFolder() async {
    final f = folder;
    NtSet.v['folders'] = [
      for (final x in NtSet.folders)
        if (x != f) x,
    ];
    NtSet.save();
    for (final n in notes ?? const <Map<String, dynamic>>[]) {
      if (n['folder'] == f) {
        n.remove('folder');
        await NoteStore.instance.put(n);
        _Cloud.queue(n);
      }
    }
    setState(() => folder = '');
  }

  void _noteMenu(Map<String, dynamic> n) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${n['title'] ?? ''}'.isEmpty ? 'دفتر بدون اسم' : '${n['title']}',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outline),
              title: const Text('نقل لمجلد'),
              onTap: () {
                Navigator.pop(c);
                _moveMenu(n);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('نسخ الدفتر'),
              onTap: () async {
                Navigator.pop(c);
                final cp = ntNormNote(n)!
                  ..['id'] = ntUid()
                  ..['title'] =
                      '${'${n['title'] ?? ''}'.isEmpty ? 'دفتر' : n['title']} (نسخة)'
                  ..['ts'] = DateTime.now().millisecondsSinceEpoch;
                for (final p in cp['pages'] as List) {
                  (p as Map)['id'] = ntUid();
                }
                await NoteStore.instance.put(cp);
                _toast('انعمل نسخة');
                _load();
              },
            ),
            ListTile(
              leading: const AkIcon(
                Icons.delete_outline,
                color: Color(0xFFDC2626),
              ),
              title: const Text(
                'حذف الدفتر',
                style: TextStyle(color: Color(0xFFDC2626)),
              ),
              onTap: () {
                Navigator.pop(c);
                _delAsk(n);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _moveMenu(Map<String, dynamic> n) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: AkIcon(
                '${n['folder'] ?? ''}'.isEmpty
                    ? Icons.check
                    : Icons.folder_off_outlined,
              ),
              title: const Text('بدون مجلد'),
              onTap: () => _move(c, n, ''),
            ),
            for (final f in _folders)
              ListTile(
                leading: AkIcon(
                  n['folder'] == f ? Icons.check : Icons.folder_outlined,
                ),
                title: Text(f),
                onTap: () => _move(c, n, f),
              ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('مجلد جديد'),
              onTap: () {
                Navigator.pop(c);
                _newFolder();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _move(BuildContext c, Map<String, dynamic> n, String f) async {
    Navigator.pop(c);
    if (f.isEmpty) {
      n.remove('folder');
    } else {
      n['folder'] = f.length > 30 ? f.substring(0, 30) : f;
    }
    await NoteStore.instance.put(n);
    _Cloud.queue(n);
    setState(() {});
  }

  Future<void> _delAsk(Map n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('حذف الدفتر؟'),
        content: const Text(
          'الدفتر ينمسح من جهازك ومن النسخة السحابية نهائياً وما ترجعه.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('لا'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('نعم احذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await NoteStore.instance.del('${n['id']}');
    if (NoteStore.instance.cloudOk) {
      await NoteStore.instance.cloudDel('${n['id']}');
    }
    _load();
  }

  void _cloud() => showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _CloudSheet(
      notes: notes ?? [],
      onChanged: () {
        _load();
      },
    ),
  ).then((_) => setState(() {}));

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  @override
  Widget build(BuildContext context) {
    final all = notes;
    final q = query.trim().toLowerCase();
    final items = [...?all]
      ..sort(
        (a, b) => ((b['ts'] as num?) ?? 0).compareTo((a['ts'] as num?) ?? 0),
      );
    final shown = [
      for (final n in items)
        if ((folder.isEmpty || n['folder'] == folder) &&
            (q.isEmpty || ntTextOf(n).contains(q)))
          n,
    ];
    final fl = _folders;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: all == null
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                _top(all.length),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 40,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                _chip(
                                  'الكل',
                                  folder.isEmpty,
                                  () => setState(() => folder = ''),
                                  icon: Icons.apps_rounded,
                                ),
                                for (final f in fl)
                                  _chip(
                                    f,
                                    folder == f,
                                    () => setState(() => folder = f),
                                    icon: Icons.folder_rounded,
                                  ),
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.create_new_folder_outlined,
                                    size: 18,
                                    color: AppColors.copper,
                                  ),
                                  label: const Text('مجلد'),
                                  backgroundColor: AppColors.copperLight,
                                  side: BorderSide.none,
                                  onPressed: _newFolder,
                                ),
                              ],
                            ),
                          ),
                          if (folder.isNotEmpty)
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.red,
                                ),
                                onPressed: _delFolder,
                                icon: const AkIcon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                label: Text(
                                  'احذف مجلد "$folder" (دفاتره ترجع للكل)',
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (shown.isEmpty)
                            all.isEmpty
                                ? const EmptyState(
                                    icon: Icons.edit_note,
                                    text: 'دفترك الأول يبدي من هنا\n\nاكتب بالقلم أو بإصبعك، ارسم، سوّي خرائط ذهنية وأوراق لاصقة، وكل شي ينحفظ بجهازك.',
                                  )
                                : const EmptyState(
                                    icon: Icons.search_off,
                                    text: 'ما لكيت دفتر',
                                  )
                          else
                            GridView.count(
                              crossAxisCount:
                                  MediaQuery.of(context).size.width > 700
                                  ? 4
                                  : 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 14,
                              crossAxisSpacing: 12,
                              childAspectRatio: .7,
                              children: [for (final n in shown) _card(n)],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // the desk: title, the cloud switch, a big new-notebook button and search
  Widget _top(int count) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [AppColors.green, AppColors.greenDark, _ink],
      ),
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'دفتر الملاحظات',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (count > 0)
                        Text(
                          '$count ${count == 1 ? 'دفتر' : 'دفاتر'}',
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                // the cloud copy, as a small switch-like pill
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Material(
                    color: Colors.white.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _cloud,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              NtSet.cloud
                                  ? Icons.cloud_done_rounded
                                  : Icons.cloud_off_rounded,
                              color: NtSet.cloud ? _gold : Colors.white54,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'النسخة السحابية',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  NtSet.cloud ? 'شغّالة' : 'مطفية',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: NtSet.cloud ? _gold : Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const AkIcon(
                          Icons.search_rounded,
                          color: AppColors.green,
                        ),
                        hintText: 'ابحث بكل ملاحظاتك',
                        isDense: true,
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => setState(() => query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: _ink,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 15,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _newSheet,
                    icon: const AkIcon(Icons.add_rounded),
                    label: const Text(
                      'دفتر جديد',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _chip(String t, bool on, VoidCallback f, {IconData? icon}) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 6),
    child: ChoiceChip(
      avatar: icon == null
          ? null
          : AkIcon(icon, size: 16, color: on ? _gold : AppColors.green),
      label: Text(t),
      selected: on,
      showCheckmark: false,
      selectedColor: AppColors.green,
      backgroundColor: AppColors.card,
      side: BorderSide(color: on ? AppColors.green : AppColors.border),
      labelStyle: TextStyle(
        color: on ? Colors.white : AppColors.text,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => f(),
    ),
  );

  // a notebook: its first page as the cover, rings down the binding side
  Widget _card(Map<String, dynamic> n) {
    final pages = (n['pages'] as List);
    final title = '${n['title'] ?? ''}';
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _open(n),
      onLongPress: () => _noteMenu(n),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                // pages peeking out behind the cover
                PositionedDirectional(
                  top: 6,
                  bottom: 6,
                  start: 10,
                  end: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: 0,
                  bottom: 0,
                  start: 0,
                  end: 5,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A2A2622),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: ValueKey('${n['id']}${n['ts']}'),
                        painter: NtCover(pages.first as Map),
                      ),
                    ),
                  ),
                ),
                // the spiral
                PositionedDirectional(
                  top: 10,
                  bottom: 10,
                  start: -4,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (var i = 0; i < 6; i++)
                        Container(
                          width: 14,
                          height: 6,
                          decoration: BoxDecoration(
                            color: const Color(0xFFB9B2A8),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: const Color(0xFF8E877D),
                              width: .8,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                PositionedDirectional(
                  bottom: 8,
                  start: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.green,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${pages.length} ${pages.length == 1 ? 'صفحة' : 'صفحات'}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 0, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.isEmpty ? 'دفتر بدون اسم' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        _date(((n['ts'] as num?) ?? 0).toInt()),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                      if ('${n['folder'] ?? ''}'.isNotEmpty)
                        Row(
                          children: [
                            const Icon(
                              Icons.folder_rounded,
                              size: 12,
                              color: AppColors.copper,
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                '${n['folder']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.copper,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'خيارات',
                  onPressed: () => _noteMenu(n),
                  icon: const Icon(Icons.more_vert, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Lbl extends StatelessWidget {
  final String t;
  const _Lbl(this.t);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
    child: Text(
      t,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        color: AppColors.muted,
      ),
    ),
  );
}

class _PaperChips extends StatelessWidget {
  final String cur;
  final ValueChanged<String> onPick;
  const _PaperChips({required this.cur, required this.onPick});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final p in ntPapers)
        ChoiceChip(
          label: Text(p.$2),
          selected: cur == p.$1,
          onSelected: (_) => onPick(p.$1),
        ),
    ],
  );
}

class _PcolChips extends StatelessWidget {
  final String cur;
  final ValueChanged<String> onPick;
  const _PcolChips({required this.cur, required this.onPick});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final c in ntPcol) _Dot(c, cur == c, () => onPick(c), border: true),
    ],
  );
}

class _Dot extends StatelessWidget {
  final String c;
  final bool on, border;
  final VoidCallback onTap;
  const _Dot(this.c, this.on, this.onTap, {this.border = false});
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'لون',
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: ntColor(c),
          shape: BoxShape.circle,
          border: Border.all(
            color: on
                ? const Color(0xFF7C3AED)
                : border || c == '#ffffff'
                ? const Color(0xFF9CA3AF)
                : Colors.transparent,
            width: on ? 3 : 1,
          ),
        ),
      ),
    ),
  );
}

// ---------- the cloud copy sheet ----------

class _CloudSheet extends StatefulWidget {
  final List<Map<String, dynamic>> notes;
  final VoidCallback onChanged;
  const _CloudSheet({required this.notes, required this.onChanged});
  @override
  State<_CloudSheet> createState() => _CloudSheetState();
}

class _CloudSheetState extends State<_CloudSheet> {
  List<Map<String, dynamic>>? rows;
  String msg = 'لحظة...';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!NoteStore.instance.cloudOk) {
      setState(() {
        rows = [];
        msg = 'سجّل دخول حتى تشتغل النسخة السحابية.';
      });
      return;
    }
    final r = await NoteStore.instance.cloudList();
    if (!mounted) return;
    setState(() {
      rows = r ?? [];
      msg = r == null
          ? 'ما كدرت أوصل للسحابة، تأكد من النت.'
          : r.isEmpty
          ? 'ما بعد عندك دفاتر بالسحابة.'
          : '';
    });
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _all() async {
    if (!NoteStore.instance.cloudOk) return _toast('سجّل دخول أول');
    setState(() => busy = true);
    final list = [...widget.notes]
      ..sort(
        (a, b) => ((b['ts'] as num?) ?? 0).compareTo((a['ts'] as num?) ?? 0),
      );
    var ok = 0, big = 0, bad = 0;
    for (final n in list.take(NoteStore.maxCloudNotes)) {
      final r = await NoteStore.instance.cloudPut(n);
      if (r == 'ok') {
        ok++;
      } else if (r == 'big') {
        big++;
      } else {
        bad++;
      }
    }
    if (!mounted) return;
    setState(() => busy = false);
    _toast(
      'انرفع $ok دفتر${big > 0 ? ' - $big كبير ما انرفع' : ''}${bad > 0 ? ' - $bad فشل' : ''}',
    );
    _load();
  }

  Future<void> _get(Map r) async {
    final n = ntUnpack('${r['d']}');
    if (n == null) return _toast('ما كدرت أسترجع هذا الدفتر');
    n['id'] = r['id'];
    n['ts'] = r['ts'] == 0 ? DateTime.now().millisecondsSinceEpoch : r['ts'];
    await NoteStore.instance.put(n);
    final i = widget.notes.indexWhere((x) => x['id'] == r['id']);
    if (i >= 0) {
      widget.notes[i] = n;
    } else {
      widget.notes.insert(0, n);
    }
    widget.onChanged();
    _toast('رجع الدفتر');
    if (mounted) setState(() {});
  }

  Future<void> _del(Map r) async {
    final ok = await NoteStore.instance.cloudDel('${r['id']}');
    if (!ok) return _toast('ما انحذف، تأكد من النت');
    _toast('انحذف من السحابة');
    setState(() => rows?.remove(r));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * .8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text(
              'النسخة السحابية',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'دفاترك تنحفظ تلقائياً بحسابك بعد كل تعديل، وتكدر ترجعها إذا بدّلت جهازك أو مسحت التطبيق. محد غيرك يشوفها.',
              style: TextStyle(color: AppColors.muted, height: 1.6),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: NtSet.cloud,
              title: const Text('الحفظ التلقائي بالسحابة'),
              onChanged: (_) {
                setState(() => NtSet.v['cloud'] = !NtSet.cloud);
                NtSet.save();
              },
            ),
            FilledButton.icon(
              onPressed: busy ? null : _all,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: const Text('ارفع كل دفاتري هسه'),
            ),
            const _Lbl('الدفاتر المحفوظة بالسحابة'),
            if (msg.isNotEmpty)
              Text(msg, style: const TextStyle(color: AppColors.muted)),
            for (final r in rows ?? const <Map<String, dynamic>>[])
              () {
                final loc = widget.notes
                    .where((x) => x['id'] == r['id'])
                    .firstOrNull;
                final st = loc == null
                    ? 'استرجاع'
                    : (r['ts'] as int) > ((loc['ts'] as num?) ?? 0) + 2000
                    ? 'تحديث من السحابة'
                    : '';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${r['t']}'.isEmpty ? 'دفتر بدون اسم' : '${r['t']}',
                  ),
                  subtitle: Text(
                    '${r['pg']} صفحة - ${_date(r['ts'] as int)}${loc != null && st.isEmpty ? ' - موجود عندك' : ''}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (st.isNotEmpty)
                        TextButton(onPressed: () => _get(r), child: Text(st)),
                      IconButton(
                        tooltip: 'حذف من السحابة',
                        onPressed: () => _del(r),
                        icon: const AkIcon(Icons.delete_outline),
                      ),
                    ],
                  ),
                );
              }(),
          ],
        ),
      ),
    );
  }
}

// ---------- the editor ----------

const _tools = [
  ('pen', 'قلم', Icons.edit),
  ('pencil', 'رصاص', Icons.create_outlined),
  ('hl', 'ماركر', Icons.highlight),
  ('eraser', 'ممحاة', Icons.auto_fix_normal),
  ('select', 'تحديد', Icons.highlight_alt),
  ('shape', 'أشكال', Icons.category_outlined),
  ('text', 'نص', Icons.text_fields),
  ('sticky', 'ورقة لاصقة', Icons.sticky_note_2_outlined),
  ('mind', 'خريطة ذهنية', Icons.account_tree_outlined),
  ('hand', 'تحريك', Icons.pan_tool_outlined),
];
const _shapes = [
  ('line', 'خط', Icons.horizontal_rule),
  ('arrow', 'سهم', Icons.north_east),
  ('rect', 'مستطيل', Icons.crop_square),
  ('ellipse', 'دائرة', Icons.circle_outlined),
  ('tri', 'مثلث', Icons.change_history),
];

double _r1(double n) => (n * 10).roundToDouble() / 10;

/// One undo step is a list of these.
class _Op {
  final String k; // add | del | mod
  final Map<String, dynamic> o;
  final int i;
  final Map<String, dynamic>? a, b;
  _Op(this.k, this.o, {this.i = 0, this.a, this.b});
}

class _Ptr {
  Offset pos;
  final Offset start;
  final PointerDeviceKind kind;
  _Ptr(this.pos, this.kind) : start = pos;
}

class _St {
  final String tool;
  Map<String, dynamic>? o, snap, s;
  double pr = .5, er = 0;
  PointerDeviceKind kind = PointerDeviceKind.touch;
  Offset h = Offset.zero;
  Timer? holdT;
  String snapKind = '', mode = '';
  Pt? snapFrom, a, eraser, last;
  final hit = <Map<String, dynamic>>[];
  bool tap = false, moved = false;
  Map<String, dynamic>? fresh;
  List<Map<String, dynamic>> moveObjs = [];
  List<Map<String, dynamic>> moveBefore = [];
  double ax = 0, ay = 0, d0 = 1;
  final lasso = <Pt>[];
  _St(this.tool);
}

class NoteEditor extends StatefulWidget {
  final Map<String, dynamic> note;
  final bool startMind;
  const NoteEditor({super.key, required this.note, this.startMind = false});
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> with WidgetsBindingObserver {
  late final Map<String, dynamic> n = widget.note;
  late Map<String, dynamic> pg;
  double vx = 0, vy = 0, vz = 1;
  NtView get v => (x: vx, y: vy, z: vz);
  var undoS = <List<_Op>>[], redoS = <List<_Op>>[];
  var sel = <Map<String, dynamic>>[];
  _St? st;
  String mode = '';
  final ptrs = <int, _Ptr>{};
  bool penSeen = false, penDown = false, spaceDown = false, dirty = false;
  Timer? saveT;
  Size size = Size.zero;
  final baseTick = ValueNotifier(0), liveTick = ValueNotifier(0);
  final gone = <Map>{};
  ({double x, double y, Offset s})? tapAt;
  ({Map o, double t})? lastTap;
  ({
    double d0,
    double z0,
    Offset c,
    double vx,
    double vy,
    DateTime t0,
    bool moved,
    int n,
  })?
  pinch;
  final title = TextEditingController();
  final focus = FocusNode();
  // the text being typed
  Map<String, dynamic>? taObj;
  bool taNew = false;
  final taC = TextEditingController();
  final taF = FocusNode();
  bool _shown = false;

  List<Map<String, dynamic>> get objs =>
      (pg['objs'] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get pages =>
      (n['pages'] as List).cast<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (pages.isEmpty) n['pages'] = [ntNewPage()];
    pg = pages.first;
    title.text = '${n['title'] ?? ''}';
    if (!(n['ts'] is num && NoteStoreSeen.has('${n['id']}'))) dirty = true;
    taF.addListener(() {
      if (!taF.hasFocus) _finishTa();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    saveT?.cancel();
    st?.holdT?.cancel();
    baseTick.dispose();
    liveTick.dispose();
    title.dispose();
    focus.dispose();
    taC.dispose();
    taF.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.inactive) {
      _saveNow();
    }
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(s), duration: const Duration(seconds: 2)),
      );
  }

  void redraw() => baseTick.value++;
  void redrawLive() => liveTick.value++;
  void _ui() {
    if (mounted) setState(() {});
  }

  Pt toW(Offset s) => [(s.dx - vx) / vz, (s.dy - vy) / vz];

  // ---------- pages ----------

  void _showPage(int i) {
    _closeTa();
    pg['v'] = {'x': vx, 'y': vy, 'z': vz};
    pg = pages[i];
    _placeView();
    undoS = [];
    redoS = [];
    sel = [];
    st = null;
    redraw();
    redrawLive();
    _ui();
  }

  void _placeView() {
    final pv = pg['v'];
    final w = size.width == 0 ? 360.0 : size.width;
    final h = size.height == 0 ? 600.0 : size.height;
    if (pv is Map && pv['z'] is num) {
      vx = ntNum(pv['x']);
      vy = ntNum(pv['y']);
      vz = ntNum(pv['z'], 1).clamp(.15, 6);
      return;
    }
    vz = 1;
    vx = w / 2;
    vy = h / 3;
    final b = ntContentBox(pg);
    if (b != null) {
      vx = w / 2 - (b.x1 + b.x2) / 2;
      vy = h / 2 - (b.y1 + b.y2) / 2;
    }
  }

  void _fit() {
    final b = ntContentBox(pg);
    if (b == null) {
      vx = size.width / 2;
      vy = size.height / 3;
      vz = 1;
    } else {
      final z = math
          .min(
            (size.width - 40) / (b.w == 0 ? 1 : b.w),
            (size.height - 40) / (b.h == 0 ? 1 : b.h),
          )
          .clamp(.15, 2.0);
      vz = z;
      vx = size.width / 2 - (b.x1 + b.x2) / 2 * z;
      vy = size.height / 2 - (b.y1 + b.y2) / 2 * z;
    }
    redraw();
    redrawLive();
    _ui();
  }

  // ---------- saving ----------

  void _mark() {
    dirty = true;
    saveT?.cancel();
    saveT = Timer(const Duration(milliseconds: 1200), _saveNow);
    _ui();
  }

  Future<void> _saveNow() async {
    saveT?.cancel();
    if (!dirty) return;
    dirty = false;
    pg['v'] = {
      'x': vx.roundToDouble(),
      'y': vy.roundToDouble(),
      'z': (vz * 100).roundToDouble() / 100,
    };
    n['ts'] = DateTime.now().millisecondsSinceEpoch;
    final ok = await NoteStore.instance.put(n);
    NoteStoreSeen.add('${n['id']}');
    if (!ok) {
      _toast('ما انحفظ الدفتر، المساحة ممتلئة؟');
    } else {
      _Cloud.queue(n);
    }
  }

  Future<void> _close() async {
    _closeTa();
    // a notebook opened and left empty is not kept
    final empty =
        !NoteStoreSeen.has('${n['id']}') &&
        pages.every((p) => (p['objs'] as List).isEmpty) &&
        '${n['title'] ?? ''}'.isEmpty;
    if (!empty) {
      await _saveNow();
      unawaited(_Cloud.flush());
    }
    if (mounted) Navigator.of(context).pop();
  }

  // ---------- history ----------

  void _push(List<_Op> ops) {
    if (ops.isEmpty) return;
    undoS.add(ops);
    if (undoS.length > 100) undoS.removeAt(0);
    redoS = [];
    _mark();
    redraw();
    redrawLive();
  }

  void _restore(Map<String, dynamic> o, Map<String, dynamic> s) {
    o
      ..clear()
      ..addAll(ntNormObj(s));
    ntInvalid(o);
  }

  void _apply(List<_Op> ops, bool undo) {
    for (final op in undo ? ops.reversed : ops) {
      if (op.k == 'add') {
        if (undo) {
          objs.remove(op.o);
        } else {
          objs.insert(math.min(op.i, objs.length), op.o);
        }
      } else if (op.k == 'del') {
        if (undo) {
          objs.insert(math.min(op.i, objs.length), op.o);
        } else {
          objs.remove(op.o);
        }
      } else {
        _restore(op.o, (undo ? op.a : op.b)!);
      }
    }
    sel = [
      for (final o in sel)
        if (objs.contains(o)) o,
    ];
  }

  void _undo() {
    if (undoS.isEmpty) return;
    final ops = undoS.removeLast();
    _apply(ops, true);
    redoS.add(ops);
    _mark();
    redraw();
    redrawLive();
  }

  void _redo() {
    if (redoS.isEmpty) return;
    final ops = redoS.removeLast();
    _apply(ops, false);
    undoS.add(ops);
    _mark();
    redraw();
    redrawLive();
  }

  Map<String, dynamic> _clone(Map o) => ntNormObj(o);

  /// Change objects with fn and record one undo step.
  void _change(List<Map<String, dynamic>> list, void Function() fn) {
    final before = [for (final o in list) _clone(o)];
    fn();
    final ops = <_Op>[];
    for (var i = 0; i < list.length; i++) {
      ntInvalid(list[i]);
      final b = _clone(list[i]);
      if (jsonEncode(before[i]) != jsonEncode(b)) {
        ops.add(_Op('mod', list[i], a: before[i], b: b));
      }
    }
    _push(ops);
  }

  _Op _addObj(Map<String, dynamic> o) {
    var i = objs.length;
    if (o['t'] == 's' && o['k'] == 'hl') {
      i = objs.indexWhere((q) => !(q['t'] == 's' && q['k'] == 'hl'));
      if (i < 0) i = objs.length;
    }
    objs.insert(i, o);
    return _Op('add', o, i: i);
  }

  void _delObjs(List<Map<String, dynamic>> list) {
    final idx = [
      for (final o in list)
        if (objs.contains(o)) (objs.indexOf(o), o),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final ops = <_Op>[];
    for (final (i, o) in idx) {
      objs.removeAt(i);
      ops.add(_Op('del', o, i: i));
    }
    sel = [
      for (final o in sel)
        if (!list.contains(o)) o,
    ];
    _push(ops);
  }

  // ---------- geometry ----------

  bool _hitStroke(Map o, double x, double y, double r) {
    final b = ntBB(o);
    if (x < b.x1 - r || x > b.x2 + r || y < b.y1 - r || y > b.y2 + r) {
      return false;
    }
    final p = (o['p'] as List).cast<List<double>>();
    final rr = r + ntNum(o['w'], 2) / 2;
    final q = [x, y];
    if (p.length == 1) return ngDist(p[0], q) <= rr;
    for (var i = 1; i < p.length; i++) {
      if (ngDistToSeg(q, p[i - 1], p[i]) <= rr) return true;
    }
    return (o['cl'] == 1 || o['cl'] == true) &&
        ngDistToSeg(q, p.last, p[0]) <= rr;
  }

  Map<String, dynamic>? _hitAt(double x, double y, [bool Function(Map)? only]) {
    final r = 9 / vz;
    for (var i = objs.length - 1; i >= 0; i--) {
      final o = objs[i];
      if (gone.contains(o) || (only != null && !only(o))) continue;
      if (o['t'] == 's') {
        if (_hitStroke(o, x, y, r)) return o;
      } else {
        final b = ntBB(o), m = 4 / vz;
        if (x >= b.x1 - m && x <= b.x2 + m && y >= b.y1 - m && y <= b.y2 + m) {
          return o;
        }
      }
    }
    return null;
  }

  static bool _inPoly(List<num> pt, List<Pt> poly) {
    var c = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a[1] > pt[1]) != (b[1] > pt[1]) &&
          pt[0] < (b[0] - a[0]) * (pt[1] - a[1]) / (b[1] - a[1]) + a[0]) {
        c = !c;
      }
    }
    return c;
  }

  List<Map<String, dynamic>> _kids(Map o) {
    final out = <Map<String, dynamic>>[];
    void walk(Object? id, int depth) {
      if (depth > 60) return;
      for (final q in objs) {
        if (q['t'] == 'm' && q['p'] == id && !out.contains(q)) {
          out.add(q);
          walk(q['id'], depth + 1);
        }
      }
    }

    walk(o['id'], 0);
    return out;
  }

  List<Map<String, dynamic>> _withKids(List<Map<String, dynamic>> list) {
    final s = <Map<String, dynamic>>{...list};
    for (final o in list) {
      if (o['t'] == 'm') s.addAll(_kids(o));
    }
    return s.toList();
  }

  void _shift(Map o, double dx, double dy) {
    if (o['t'] == 's') {
      for (final q in (o['p'] as List).cast<List<double>>()) {
        q[0] += dx;
        q[1] += dy;
      }
    } else {
      o['x'] = ntNum(o['x']) + dx;
      o['y'] = ntNum(o['y']) + dy;
    }
    ntInvalid(o);
  }

  void _scaleObj(Map o, double ax, double ay, double f) {
    if (o['t'] == 's') {
      for (final q in (o['p'] as List).cast<List<double>>()) {
        q[0] = ax + (q[0] - ax) * f;
        q[1] = ay + (q[1] - ay) * f;
      }
      o['w'] = math.max(.5, ntNum(o['w'], 2) * f);
    } else {
      o['x'] = ax + (ntNum(o['x']) - ax) * f;
      o['y'] = ay + (ntNum(o['y']) - ay) * f;
      if (o['t'] == 't') o['sz'] = math.max(8.0, ntNum(o['sz'], 26) * f);
      if (o['t'] == 'k') {
        o['w'] = math.max(80.0, ntNum(o['w'], 190) * f);
        o['h'] = math.max(60.0, ntNum(o['h'], 160) * f);
      }
    }
    ntInvalid(o);
  }

  NgBox? _selBox() {
    if (sel.isEmpty) return null;
    var x1 = double.infinity, y1 = double.infinity;
    var x2 = double.negativeInfinity, y2 = double.negativeInfinity;
    for (final o in sel) {
      final b = ntBB(o);
      x1 = math.min(x1, b.x1);
      y1 = math.min(y1, b.y1);
      x2 = math.max(x2, b.x2);
      y2 = math.max(y2, b.y2);
    }
    return NgBox(x1, y1, x2, y2);
  }

  bool get _canScale => sel.isNotEmpty && sel.every((o) => o['t'] != 'm');

  // ---------- shapes ----------

  ({List<Pt> p, bool cl}) _shapePts(String kind, Pt a, Pt b0) {
    var b = b0;
    var dx = b[0] - a[0], dy = b[1] - a[1];
    if (kind == 'line' || kind == 'arrow') {
      final l = math.sqrt(dx * dx + dy * dy), ang = math.atan2(dy, dx);
      final snap = (ang / (math.pi / 12)).round() * (math.pi / 12);
      if ((ang - snap).abs() < 0.07) {
        b = [a[0] + math.cos(snap) * l, a[1] + math.sin(snap) * l];
        dx = b[0] - a[0];
        dy = b[1] - a[1];
      }
      if (kind == 'line') return (p: [a, b], cl: false);
      final hl = math.min(30.0, l * 0.35), an = math.atan2(dy, dx);
      final h1 = [b[0] - math.cos(an - .5) * hl, b[1] - math.sin(an - .5) * hl];
      final h2 = [b[0] - math.cos(an + .5) * hl, b[1] - math.sin(an + .5) * hl];
      return (p: [a, b, h1, b, h2], cl: false);
    }
    if (kind == 'rect') {
      return (
        p: [
          a,
          [b[0], a[1]],
          b,
          [a[0], b[1]],
        ],
        cl: true,
      );
    }
    if (kind == 'tri') {
      return (
        p: [
          [(a[0] + b[0]) / 2, a[1]],
          b,
          [a[0], b[1]],
        ],
        cl: true,
      );
    }
    return (
      p: ngEllipse(
        (a[0] + b[0]) / 2,
        (a[1] + b[1]) / 2,
        dx.abs() / 2,
        dy.abs() / 2,
      ),
      cl: true,
    );
  }

  Map<String, dynamic> _gStroke(Map src, List<Pt> pts, bool cl) => {
    't': 's',
    'k': src['k'],
    'c': src['c'],
    'w': src['w'],
    'g': 1,
    'cl': cl ? 1 : 0,
    'p': <List<double>>[
      for (final q in pts) [_r1(q[0]), _r1(q[1]), .5],
    ],
  };

  // ---------- pointer input ----------

  bool get _fingerBlocked =>
      NtSet.v['finger'] == 'no' || (NtSet.v['finger'] == 'auto' && penSeen);

  static bool _isPen(PointerDeviceKind k) =>
      k == PointerDeviceKind.stylus || k == PointerDeviceKind.invertedStylus;

  double _pressure(PointerEvent e) {
    if (!_isPen(e.kind)) return .5;
    final lo = e.pressureMin, hi = e.pressureMax;
    final p = hi > lo ? (e.pressure - lo) / (hi - lo) : e.pressure;
    return p <= 0 ? .5 : p.clamp(.05, 1.0);
  }

  void _onDown(PointerDownEvent e) {
    if (taObj != null) _closeTa();
    focus.requestFocus();
    if (e.kind == PointerDeviceKind.touch && penDown) return; // a palm
    if (_isPen(e.kind)) {
      penDown = true;
      if (!penSeen) {
        penSeen = true;
        if (NtSet.v['finger'] == 'auto') {
          _toast('تم التعرف على القلم. الإصبع هسه يحرّك الصفحة بس');
        }
      }
    }
    ptrs[e.pointer] = _Ptr(e.localPosition, e.kind);
    final touches = ptrs.values
        .where((p) => p.kind == PointerDeviceKind.touch)
        .toList();
    if (touches.length >= 2) {
      _cancelStroke();
      _startPinch();
      return;
    }
    if (ptrs.length > 1) return;
    final tool0 = NtSet.tool;
    final isPan = e.kind == PointerDeviceKind.mouse
        ? (e.buttons & (kMiddleMouseButton | kSecondaryMouseButton)) != 0 ||
              spaceDown ||
              tool0 == 'hand'
        : tool0 == 'hand' ||
              (e.kind == PointerDeviceKind.touch && _fingerBlocked);
    if (isPan) {
      mode = 'pan';
      return;
    }
    if (e.kind == PointerDeviceKind.mouse &&
        (e.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    final tool = e.kind == PointerDeviceKind.invertedStylus ? 'eraser' : tool0;
    _beginTool(tool, toW(e.localPosition), e);
  }

  void _onMove(PointerMoveEvent e) {
    final p = ptrs[e.pointer];
    if (p == null) return;
    final prev = p.pos;
    p.pos = e.localPosition;
    if (mode == 'pinch') return _doPinch();
    if (mode == 'pan') {
      vx += p.pos.dx - prev.dx;
      vy += p.pos.dy - prev.dy;
      redraw();
      redrawLive();
      return;
    }
    if (st == null) return;
    _moveTool(toW(e.localPosition), e);
    redrawLive();
  }

  void _onUp(PointerEvent e) {
    final p = ptrs.remove(e.pointer);
    if (p == null) return;
    if (_isPen(e.kind)) penDown = false;
    if (mode == 'pinch') {
      final left = ptrs.values
          .where((q) => q.kind == PointerDeviceKind.touch)
          .length;
      final pi = pinch;
      if (e is PointerUpEvent &&
          pi != null &&
          DateTime.now().difference(pi.t0).inMilliseconds < 280 &&
          !pi.moved) {
        // two-finger tap = undo, three = redo
        pi.n >= 3 ? _redo() : _undo();
        pinch = null;
      }
      if (left < 2) {
        mode = left == 0 ? '' : 'pan';
        if (left == 0) pinch = null;
      }
      _ui();
      return;
    }
    if (mode == 'pan') {
      if (ptrs.isEmpty) {
        mode = '';
        _ui();
      }
      return;
    }
    if (st == null) return;
    if (e is PointerCancelEvent) return _cancelStroke();
    _endTool(toW(e.localPosition));
  }

  void _startPinch() {
    final t = ptrs.values
        .where((p) => p.kind == PointerDeviceKind.touch)
        .toList();
    if (t.length < 2) return;
    mode = 'pinch';
    pinch = (
      d0: math.max(1, (t[0].pos - t[1].pos).distance),
      z0: vz,
      c: (t[0].pos + t[1].pos) / 2,
      vx: vx,
      vy: vy,
      t0: DateTime.now(),
      moved: false,
      n: t.length,
    );
  }

  void _doPinch() {
    final t = ptrs.values
        .where((p) => p.kind == PointerDeviceKind.touch)
        .toList();
    final pi = pinch;
    if (t.length < 2 || pi == null) return;
    final d = (t[0].pos - t[1].pos).distance, c = (t[0].pos + t[1].pos) / 2;
    final moved = pi.moved || (d - pi.d0).abs() > 8 || (c - pi.c).distance > 8;
    pinch = (
      d0: pi.d0,
      z0: pi.z0,
      c: pi.c,
      vx: pi.vx,
      vy: pi.vy,
      t0: pi.t0,
      moved: moved,
      n: math.max(pi.n, t.length),
    );
    final z = (pi.z0 * d / pi.d0).clamp(.15, 6.0);
    final wx = (pi.c.dx - pi.vx) / pi.z0, wy = (pi.c.dy - pi.vy) / pi.z0;
    vz = z;
    vx = c.dx - wx * z;
    vy = c.dy - wy * z;
    redraw();
    redrawLive();
    _ui();
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      final k = HardwareKeyboard.instance;
      if (k.isControlPressed || k.isMetaPressed) {
        _zoomAt(e.localPosition, math.exp(-e.scrollDelta.dy * 0.01));
      } else {
        vx -= e.scrollDelta.dx;
        vy -= e.scrollDelta.dy;
        redraw();
        redrawLive();
      }
    } else if (e is PointerScaleEvent) {
      _zoomAt(e.localPosition, e.scale);
    }
  }

  void _zoomAt(Offset m, double f) {
    final z = (vz * f).clamp(.15, 6.0);
    final wx = (m.dx - vx) / vz, wy = (m.dy - vy) / vz;
    vz = z;
    vx = m.dx - wx * z;
    vy = m.dy - wy * z;
    redraw();
    redrawLive();
    _ui();
  }

  void _cancelStroke() {
    final s = st;
    if (s != null) {
      for (final o in s.hit) {
        gone.remove(o);
      }
      for (var i = 0; i < s.moveBefore.length; i++) {
        _restore(s.moveObjs[i], s.moveBefore[i]);
      }
      s.holdT?.cancel();
    }
    st = null;
    redraw();
    redrawLive();
  }

  // ---------- tools ----------

  Map<String, dynamic> _penStyle(String tool) {
    if (tool == 'hl') {
      return {
        'k': 'hl',
        'c': NtSet.v['hlc'],
        'w': ntSizes['hl']![NtSet.sz('hl')],
      };
    }
    if (tool == 'pencil') {
      return {
        'k': 'pencil',
        'c': NtSet.v['col'],
        'w': ntSizes['pencil']![NtSet.sz('pencil')],
      };
    }
    return {
      'k': 'pen',
      'c': NtSet.v['col'],
      'w': ntSizes['pen']![NtSet.sz(tool == 'shape' ? 'shape' : 'pen')],
    };
  }

  void _beginTool(String tool, Pt w, PointerEvent e) {
    tapAt = (x: w[0], y: w[1], s: e.localPosition);
    final s = st = _St(tool);
    if (tool == 'pen' || tool == 'pencil' || tool == 'hl') {
      s.pr = _pressure(e);
      s.kind = e.kind;
      s.h = e.localPosition;
      s.o = {
        't': 's',
        'p': <List<double>>[
          [_r1(w[0]), _r1(w[1]), s.pr],
        ],
        ..._penStyle(tool),
      };
      _armHold();
    } else if (tool == 'eraser') {
      s.er = ntSizes['eraser']![NtSet.sz('eraser')] / vz;
      s.eraser = w;
      _eraseAt(w);
    } else if (tool == 'shape') {
      s.a = w;
      s.s = _penStyle('shape');
    } else if (tool == 'select' || tool == 'mind') {
      _beginSelect(s, w);
    } else if (tool == 'text' || tool == 'sticky') {
      s.tap = true;
    }
    redrawLive();
  }

  void _armHold() {
    final s = st;
    if (s == null || s.o == null || NtSet.v['hold'] == false) return;
    s.holdT?.cancel();
    s.holdT = Timer(const Duration(milliseconds: 560), () {
      if (st != s || s.snap != null) return;
      final p = (s.o!['p'] as List).cast<List<double>>();
      if (p.length < 5) return;
      final r = ngRecognize([
        for (final q in p) [q[0], q[1]],
      ]);
      if (r == null) return;
      s.snap = _gStroke(s.o!, r.p, r.cl);
      s.snapKind = r.k;
      if (r.k == 'line') s.snapFrom = r.p[0];
      HapticFeedback.lightImpact();
      redrawLive();
    });
  }

  void _moveTool(Pt w, PointerEvent e) {
    final s = st!, t = s.tool;
    if (t == 'pen' || t == 'pencil' || t == 'hl') {
      if (s.snap != null) {
        if (s.snapKind == 'line') {
          s.snap = _gStroke(s.o!, _shapePts('line', s.snapFrom!, w).p, false);
        }
        return;
      }
      final p = (s.o!['p'] as List).cast<List<double>>(), last = p.last;
      final a = _isPen(s.kind) ? 1.0 : .72;
      final x = last[0] + (w[0] - last[0]) * a,
          y = last[1] + (w[1] - last[1]) * a;
      if (math.sqrt(math.pow(x - last[0], 2) + math.pow(y - last[1], 2)) * vz <
          .5) {
        return;
      }
      final pr = _isPen(s.kind) ? s.pr + (_pressure(e) - s.pr) * .5 : .5;
      s.pr = pr;
      p.add([_r1(x), _r1(y), (pr * 100).roundToDouble() / 100]);
      ntInvalid(s.o!);
      if ((e.localPosition - s.h).distance > 3.5) {
        s.h = e.localPosition;
        _armHold();
      }
    } else if (t == 'eraser') {
      s.eraser = w;
      _eraseAt(w);
    } else if (t == 'shape') {
      final sh = _shapePts('${NtSet.v['shape']}', s.a!, w);
      s.snap = _gStroke(s.s!, sh.p, sh.cl);
    } else if (t == 'select' || t == 'mind') {
      _moveSelect(s, w);
    } else if (s.tap &&
        tapAt != null &&
        (e.localPosition - tapAt!.s).distance > 9) {
      s.tap = false;
    }
  }

  void _endTool(Pt w) {
    final s = st!;
    s.holdT?.cancel();
    st = null;
    final t = s.tool;
    if (t == 'pen' || t == 'pencil' || t == 'hl') {
      var o = s.o!;
      if (s.snap != null) {
        o = s.snap!;
      } else {
        final p = (o['p'] as List).cast<List<double>>();
        if (p.length == 1) p.add([p[0][0], p[0][1], p[0][2]]);
        if (NtSet.v['auto'] == true && p.length > 6 && o['k'] != 'hl') {
          final r = ngRecognize([
            for (final q in p) [q[0], q[1]],
          ]);
          if (r != null) o = _gStroke(o, r.p, r.cl);
        }
      }
      ntInvalid(o);
      _push([_addObj(o)]);
    } else if (t == 'eraser') {
      for (final o in s.hit) {
        gone.remove(o);
      }
      if (s.hit.isNotEmpty) {
        _delObjs(s.hit);
      } else {
        redraw();
      }
    } else if (t == 'shape') {
      if (s.snap != null &&
          ngPathLen((s.snap!['p'] as List).cast<List<double>>()) * vz > 14) {
        _push([_addObj(s.snap!)]);
      }
    } else if (t == 'select' || t == 'mind') {
      _endSelect(s, w);
    } else if (s.tap && tapAt != null) {
      _tapAt(t, [tapAt!.x, tapAt!.y]);
    }
    redrawLive();
    _ui();
  }

  void _eraseAt(Pt w) {
    final s = st!;
    for (final o in objs) {
      if (o['t'] == 's' &&
          !gone.contains(o) &&
          _hitStroke(o, w[0], w[1], s.er)) {
        gone.add(o);
        s.hit.add(o);
        redraw();
      }
    }
  }

  // ---------- select / lasso / move / scale ----------

  void _beginSelect(_St s, Pt w) {
    bool Function(Map)? only;
    if (s.tool == 'mind') only = (o) => o['t'] == 'm';
    void begin(List<Map<String, dynamic>> list) {
      s.moveObjs = list;
      s.moveBefore = [for (final o in list) _clone(o)];
    }

    final b = _selBox();
    if (s.tool == 'select' && b != null && _canScale) {
      final pad = 6 / vz;
      if (math.sqrt(
            math.pow(w[0] - (b.x2 + pad), 2) + math.pow(w[1] - (b.y2 + pad), 2),
          ) <
          20 / vz) {
        s
          ..mode = 'scale'
          ..ax = b.x1
          ..ay = b.y1
          ..d0 = math.max(
            1,
            math.sqrt(math.pow(w[0] - b.x1, 2) + math.pow(w[1] - b.y1, 2)),
          );
        begin(sel);
        return;
      }
    }
    final m = 8 / vz;
    if (b != null &&
        w[0] >= b.x1 - m &&
        w[0] <= b.x2 + m &&
        w[1] >= b.y1 - m &&
        w[1] <= b.y2 + m &&
        (only == null || sel.every(only))) {
      s
        ..mode = 'move'
        ..last = w;
      begin(_withKids(sel));
      return;
    }
    final h = _hitAt(w[0], w[1], only);
    if (h != null) {
      sel = [h];
      s
        ..mode = 'move'
        ..last = w
        ..fresh = h;
      begin(_withKids(sel));
      _ui();
      return;
    }
    sel = [];
    _ui();
    if (s.tool == 'mind') {
      s.mode = 'tapmind';
      return;
    }
    s.mode = 'lasso';
    s.lasso.add(w);
  }

  void _moveSelect(_St s, Pt w) {
    if (s.mode == 'lasso') {
      s.lasso.add(w);
    } else if (s.mode == 'move') {
      final dx = w[0] - s.last![0], dy = w[1] - s.last![1];
      s.last = w;
      s.moved = true;
      for (final o in s.moveObjs) {
        _shift(o, dx, dy);
      }
      redraw();
    } else if (s.mode == 'scale') {
      final f =
          (math.sqrt(math.pow(w[0] - s.ax, 2) + math.pow(w[1] - s.ay, 2)) /
                  s.d0)
              .clamp(.1, 8.0);
      for (var i = 0; i < s.moveObjs.length; i++) {
        _restore(s.moveObjs[i], s.moveBefore[i]);
        _scaleObj(s.moveObjs[i], s.ax, s.ay, f);
      }
      s.moved = true;
      redraw();
    }
  }

  void _endSelect(_St s, Pt w) {
    if (s.mode == 'lasso') {
      final poly = s.lasso;
      if (poly.length < 5 || ngPathLen(poly) * vz < 24) {
        sel = [];
      } else {
        sel = [
          for (final o in objs)
            if (!gone.contains(o) &&
                (o['t'] == 's'
                    ? (o['p'] as List)
                                  .cast<List<double>>()
                                  .where((q) => _inPoly(q, poly))
                                  .length /
                              (o['p'] as List).length >=
                          .5
                    : () {
                        final b = ntBB(o);
                        return _inPoly([
                          (b.x1 + b.x2) / 2,
                          (b.y1 + b.y2) / 2,
                        ], poly);
                      }()))
              o,
        ];
      }
      return;
    }
    if (s.mode == 'tapmind') {
      if (!objs.any((o) => o['t'] == 'm')) _newNode(null, w);
      return;
    }
    if (s.mode == 'move' || s.mode == 'scale') {
      if (s.moved) {
        final ops = <_Op>[];
        for (var i = 0; i < s.moveObjs.length; i++) {
          final o = s.moveObjs[i];
          ntInvalid(o);
          ops.add(_Op('mod', o, a: s.moveBefore[i], b: _clone(o)));
        }
        _push(ops);
      } else {
        // a tap on the already chosen thing: double tap edits it
        final now = DateTime.now().millisecondsSinceEpoch.toDouble();
        final o = s.fresh ?? (sel.length == 1 ? sel[0] : null);
        final lt = lastTap;
        if (o != null &&
            lt != null &&
            lt.o == o &&
            now - lt.t < 420 &&
            o['t'] != 's') {
          _editText(o, false);
          lastTap = null;
        } else if (o != null) {
          lastTap = (o: o, t: now);
        }
      }
    }
  }

  // ---------- text / sticky / mind ----------

  void _tapAt(String tool, Pt w) {
    if (tool == 'text') {
      final h = _hitAt(w[0], w[1], (o) => o['t'] == 't');
      if (h != null) return _editText(h, false);
      final sz =
          ntTextSz[NtSet.v['tsz'] is num
              ? (NtSet.v['tsz'] as num).toInt().clamp(0, 2)
              : 1];
      final col = NtSet.v['col'] == '#ffffff' && ntLum(pg['col']) > .5
          ? '#111827'
          : '${NtSet.v['col']}';
      _editText({
        't': 't',
        'x': w[0],
        'y': w[1] - sz / 2,
        's': '',
        'c': col,
        'sz': sz,
      }, true);
    } else if (tool == 'sticky') {
      final h = _hitAt(w[0], w[1], (o) => o['t'] == 'k');
      if (h != null) return _editText(h, false);
      _editText({
        't': 'k',
        'x': w[0] - 95,
        'y': w[1] - 80,
        'w': 190.0,
        'h': 160.0,
        's': '',
        'c': NtSet.v['stk'],
      }, true);
    }
  }

  void _editText(Map<String, dynamic> o, bool isNew) {
    _closeTa();
    taObj = o;
    taNew = isNew;
    taC.text = '${o['s'] ?? ''}';
    taC.selection = TextSelection(baseOffset: 0, extentOffset: taC.text.length);
    _ui();
    WidgetsBinding.instance.addPostFrameCallback((_) => taF.requestFocus());
  }

  void _closeTa() {
    if (taObj != null) _finishTa();
  }

  bool _cancelTa = false;
  void _finishTa() {
    final o = taObj;
    if (o == null) return;
    taObj = null;
    final isNew = taNew;
    var v = _cancelTa ? (isNew ? '' : '${o['s'] ?? ''}') : taC.text.trimRight();
    _cancelTa = false;
    if (v.length > 2000) v = v.substring(0, 2000);
    if (o['t'] == 'm') {
      _nodeDone(o, isNew, v);
    } else if (isNew) {
      if (v.isNotEmpty) {
        o['s'] = v;
        ntInvalid(o);
        _push([_addObj(o)]);
      }
    } else if (v.isEmpty) {
      _delObjs([o]);
    } else if (v != o['s']) {
      _change([o], () => o['s'] = v);
    }
    _ui();
  }

  Map<String, dynamic>? _rootOf(Map<String, dynamic> o) {
    Map<String, dynamic>? q = o;
    var g = 0;
    while (q != null && '${q['p'] ?? ''}'.isNotEmpty && g++ < 60) {
      final pid = q['p'];
      q = objs.where((x) => x['t'] == 'm' && x['id'] == pid).firstOrNull;
    }
    return q;
  }

  void _newNode(Map<String, dynamic>? parent, Pt at) {
    final root = parent == null;
    final o = <String, dynamic>{
      't': 'm',
      'id': ntUid(),
      'p': parent?['id'] ?? '',
      'x': at[0],
      'y': at[1],
      'w': 100.0,
      'h': 40.0,
      's': '',
      'c': root ? '#0f766e' : ntBranch[0],
      'r': root ? 1 : 0,
    };
    if (parent != null) {
      final top = _rootOf(parent);
      if (parent['r'] == 1 || parent['r'] == true) {
        final nk = objs
            .where((q) => q['t'] == 'm' && q['p'] == parent['id'])
            .length;
        o['c'] = ntBranch[nk % ntBranch.length];
      } else {
        o['c'] = parent['c'];
      }
      final px = ntNum(parent['x']);
      o['x'] = px + (px >= ntNum(top?['x'], px) ? 160 : -160);
      o['y'] = ntNum(parent['y']);
    }
    _editText(o, true);
  }

  void _nodeDone(Map<String, dynamic> o, bool isNew, String v) {
    if (isNew && v.isEmpty) return;
    if (isNew) {
      o['s'] = v;
      ntNodeSize(o);
      objs.add(o);
      final ops = [_Op('add', o, i: objs.length - 1)];
      _relayout(_rootOf(o), ops, o);
      sel = [o];
      _push(ops);
    } else if (v.isNotEmpty && v != o['s']) {
      final before = _clone(o);
      o['s'] = v;
      ntNodeSize(o);
      final ops = [_Op('mod', o, a: before, b: _clone(o))];
      _relayout(_rootOf(o), ops, null);
      _push(ops);
    } else if (v.isEmpty) {
      _delObjs([o, ..._kids(o)]);
    }
  }

  void _relayout(Map<String, dynamic>? root, List<_Op> ops, Map? skip) {
    if (root == null) return;
    final all = [root, ..._kids(root)];
    final pos = ngMindLayout([
      for (final x in all)
        (
          id: '${x['id']}',
          p: '${x['p'] ?? ''}',
          w: ntNum(x['w'], 100),
          h: ntNum(x['h'], 40),
        ),
    ], '${root['id']}');
    for (final x in all) {
      final p = pos['${x['id']}'];
      if (x == root || p == null) continue;
      final nx = ntNum(root['x']) + p[0], ny = ntNum(root['y']) + p[1];
      if ((nx - ntNum(x['x'])).abs() < .5 && (ny - ntNum(x['y'])).abs() < .5) {
        continue;
      }
      if (x == skip) {
        x['x'] = nx;
        x['y'] = ny;
        ntInvalid(x);
        continue;
      }
      final a = _clone(x);
      x['x'] = nx;
      x['y'] = ny;
      ntInvalid(x);
      ops.add(_Op('mod', x, a: a, b: _clone(x)));
    }
  }

  // ---------- selection actions ----------

  void _act(String a) {
    switch (a) {
      case 'del':
        _delObjs(_withKids(sel));
      case 'dup':
        final src = _withKids(sel), map = <String, String>{};
        final copies = [
          for (final o in src)
            () {
              final c = _clone(o);
              if (c['t'] == 'm') map['${o['id']}'] = ntUid();
              return c;
            }(),
        ];
        for (var i = 0; i < src.length; i++) {
          final c = copies[i];
          if (c['t'] == 'm') {
            c['id'] = map['${src[i]['id']}'];
            c['p'] = map['${src[i]['p']}'] ?? '';
          }
          _shift(c, 28, 28);
        }
        final ops = [for (final c in copies) _addObj(c)];
        sel = copies;
        _push(ops);
      case 'edit':
        if (sel.isNotEmpty && sel[0]['t'] != 's') _editText(sel[0], false);
      case 'child':
        if (sel.isNotEmpty && sel[0]['t'] == 'm') {
          _newNode(sel[0], [ntNum(sel[0]['x']), ntNum(sel[0]['y'])]);
        }
      case 'sib':
        if (sel.isNotEmpty && sel[0]['t'] == 'm') {
          final pid = sel[0]['p'];
          final par = objs
              .where((q) => q['t'] == 'm' && q['id'] == pid)
              .firstOrNull;
          if (par != null) {
            _newNode(par, [ntNum(par['x']), ntNum(par['y'])]);
          } else {
            _toast('الجذر ما إله أخ، اضغط فرع');
          }
        }
      case 'tidy':
        final o = sel.isNotEmpty
            ? sel[0]
            : objs
                  .where(
                    (q) => q['t'] == 'm' && (q['r'] == 1 || q['r'] == true),
                  )
                  .firstOrNull;
        final r = o == null ? null : _rootOf(o);
        if (r == null) return;
        final ops = <_Op>[];
        _relayout(r, ops, null);
        _push(ops);
      case 'root':
        _newNode(null, toW(Offset(size.width / 2, size.height / 2)));
    }
    _ui();
  }

  void _selCol(String c) {
    final l = sel;
    if (l.isEmpty) return;
    _change(l, () {
      for (final o in l) {
        if (o['t'] == 's' && o['k'] == 'hl') {
          if (ntHlc.contains(c)) o['c'] = c;
        } else {
          o['c'] = c;
        }
      }
    });
    _ui();
  }

  void _setTool(String id) {
    _closeTa();
    NtSet.v['tool'] = id;
    if (id != 'select' && id != 'mind') sel = [];
    NtSet.save();
    redrawLive();
    _ui();
  }

  void _set(String k, Object v) {
    NtSet.v[k] = v;
    NtSet.save();
    _ui();
  }

  void _setSz(String k, int i) {
    (NtSet.v['sz'] as Map)[k] = i;
    NtSet.save();
    _ui();
  }

  // ---------- keyboard ----------

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (taObj != null) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space) {
      spaceDown = e is! KeyUpEvent;
      return KeyEventResult.handled;
    }
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final kb = HardwareKeyboard.instance,
        ctl = kb.isControlPressed || kb.isMetaPressed;
    if (ctl && k == LogicalKeyboardKey.keyZ) {
      kb.isShiftPressed ? _redo() : _undo();
    } else if (ctl && k == LogicalKeyboardKey.keyY) {
      _redo();
    } else if ((k == LogicalKeyboardKey.delete ||
            k == LogicalKeyboardKey.backspace) &&
        sel.isNotEmpty) {
      _act('del');
    } else if (k == LogicalKeyboardKey.escape) {
      sel = [];
      redrawLive();
      _ui();
    } else {
      return KeyEventResult.ignored;
    }
    _ui();
    return KeyEventResult.handled;
  }

  // ---------- export ----------

  Future<void> _sharePng() async {
    try {
      final im = await ntSnapshot(pg, 2400, pad: 40);
      final bd = await im.toByteData(format: ui.ImageByteFormat.png);
      im.dispose();
      if (bd == null) return _toast('ما قدرت أسوي الصورة');
      final name =
          'notebook-${DateTime.now().toIso8601String().substring(0, 10)}-p${pages.indexOf(pg) + 1}.png';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bd.buffer.asUint8List(),
              mimeType: 'image/png',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
          title: '${n['title'] ?? ''}'.isEmpty ? 'دفتر' : '${n['title']}',
        ),
      );
    } catch (_) {
      _toast('ما قدرت أسوي الصورة');
    }
  }

  Future<void> _sharePdf() async {
    _toast('دا نسوي الـ PDF...');
    try {
      final imgs = <({int w, int h, Uint8List jpg})>[];
      for (final p in pages.take(60)) {
        final im = await ntSnapshot(p, 1700, pad: 40);
        final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
        final w = im.width, h = im.height;
        im.dispose();
        if (bd == null) throw StateError('rgba');
        final pic = img.Image.fromBytes(
          width: w,
          height: h,
          bytes: bd.buffer,
          numChannels: 4,
          order: img.ChannelOrder.rgba,
        );
        imgs.add((w: w, h: h, jpg: img.encodeJpg(pic, quality: 86)));
        await Future<void>.delayed(Duration.zero);
      }
      final pdf = ntBuildPdf(imgs);
      final name =
          'notebook-${DateTime.now().toIso8601String().substring(0, 10)}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(pdf, mimeType: 'application/pdf', name: name)],
          fileNameOverrides: [name],
        ),
      );
    } catch (_) {
      _toast('ما قدرت أسوي الـ PDF');
    }
  }

  // ---------- sheets ----------

  void _pagesSheet() {
    _closeTa();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          void re() {
            set(() {});
            _ui();
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'الصفحات والورق',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < pages.length; i++)
                        ChoiceChip(
                          label: Text('${i + 1}'),
                          selected: pages[i] == pg,
                          onSelected: (_) {
                            _showPage(i);
                            re();
                          },
                        ),
                      ActionChip(
                        avatar: const AkIcon(Icons.add, size: 18),
                        label: const Text('صفحة'),
                        onPressed: () {
                          final p = ntNewPage('${pg['bg']}', '${pg['col']}');
                          pages.insert(pages.indexOf(pg) + 1, p);
                          _mark();
                          _showPage(pages.indexOf(p));
                          re();
                        },
                      ),
                    ],
                  ),
                  const _Lbl('ورقة هذي الصفحة'),
                  _PaperChips(
                    cur: '${pg['bg']}',
                    onPick: (v) {
                      pg['bg'] = v;
                      _mark();
                      redraw();
                      re();
                    },
                  ),
                  const _Lbl('لون الورقة'),
                  _PcolChips(
                    cur: '${pg['col']}',
                    onPick: (v) {
                      pg['col'] = v;
                      _mark();
                      redraw();
                      re();
                    },
                  ),
                  if (pages.length > 1)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                      ),
                      onPressed: () {
                        final i = pages.indexOf(pg);
                        pages.removeAt(i);
                        _mark();
                        pg = pages[math.max(0, i - 1)];
                        _placeView();
                        undoS = [];
                        redoS = [];
                        sel = [];
                        redraw();
                        redrawLive();
                        re();
                      },
                      icon: const AkIcon(Icons.delete_outline),
                      label: const Text('حذف هذي الصفحة'),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _menuSheet() {
    _closeTa();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          Widget chip(String k, String val, String t) => ChoiceChip(
            label: Text(t),
            selected: NtSet.v[k] == val,
            onSelected: (_) => set(() => _set(k, val)),
          );
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'خيارات الدفتر',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  ListTile(
                    leading: const AkIcon(Icons.share_outlined),
                    title: const Text('حفظ الصفحة صورة / مشاركة'),
                    onTap: () {
                      Navigator.pop(c);
                      _sharePng();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.picture_as_pdf_outlined),
                    title: const Text('تصدير الدفتر كله PDF'),
                    onTap: () {
                      Navigator.pop(c);
                      _sharePdf();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.layers_clear_outlined),
                    title: const Text('مسح كل الصفحة'),
                    onTap: () {
                      Navigator.pop(c);
                      if (objs.isEmpty) return;
                      _delObjs(List.of(objs));
                      _toast('انمسحت الصفحة. تكدر تتراجع');
                    },
                  ),
                  const _Lbl('الإصبع'),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      chip('finger', 'auto', 'تلقائي'),
                      chip('finger', 'yes', 'يرسم'),
                      chip('finger', 'no', 'يحرّك بس (قلم فقط)'),
                    ],
                  ),
                  const _Lbl('تقويم الخط'),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: NtSet.v['hold'] != false,
                    title: const Text(
                      'ثبّت القلم لحظة بعد الرسم ويتقوّم الخط (مستقيم، دائرة، مستطيل...)',
                    ),
                    onChanged: (_) =>
                        set(() => _set('hold', NtSet.v['hold'] == false)),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: NtSet.v['auto'] == true,
                    title: const Text(
                      'تقويم تلقائي بعد رفع القلم (قد يغيّر خط يدك بالكتابة)',
                    ),
                    onChanged: (_) =>
                        set(() => _set('auto', NtSet.v['auto'] != true)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------- building ----------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _close();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFE5E7EB),
        body: SafeArea(
          child: Column(
            children: [
              _topBar(),
              Expanded(child: _stage()),
              _opts(),
              _bar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() => Material(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          IconButton(
            tooltip: 'رجوع',
            onPressed: _close,
            icon: const Icon(Icons.arrow_back),
          ),
          Expanded(
            child: TextField(
              controller: title,
              maxLength: 60,
              decoration: const InputDecoration(
                hintText: 'اسم الدفتر',
                border: InputBorder.none,
                counterText: '',
                isDense: true,
              ),
              style: const TextStyle(fontWeight: FontWeight.w800),
              onChanged: (v) {
                n['title'] = v;
                _mark();
              },
            ),
          ),
          IconButton(
            tooltip: 'تراجع',
            onPressed: undoS.isEmpty ? null : () => setState(_undo),
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'إعادة',
            onPressed: redoS.isEmpty ? null : () => setState(_redo),
            icon: const Icon(Icons.redo),
          ),
          TextButton.icon(
            onPressed: _pagesSheet,
            icon: const Icon(Icons.layers_outlined, size: 20),
            label: Text('${pages.indexOf(pg) + 1}/${pages.length}'),
          ),
          IconButton(
            tooltip: 'المزيد',
            onPressed: _menuSheet,
            icon: const Icon(Icons.more_horiz),
          ),
        ],
      ),
    ),
  );

  Widget _stage() => LayoutBuilder(
    builder: (context, cons) {
      final s = Size(cons.maxWidth, cons.maxHeight);
      if (s != size) {
        size = s;
        if (!_shown) {
          _shown = true;
          _placeView();
          if (widget.startMind) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _newNode(null, toW(Offset(s.width / 2, s.height / 2))),
            );
          }
        }
      }
      return Focus(
        focusNode: focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _onDown,
                  onPointerMove: _onMove,
                  onPointerUp: _onUp,
                  onPointerCancel: _onUp,
                  onPointerSignal: _onSignal,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(painter: _BasePainter(this)),
                        ),
                      ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(painter: _LivePainter(this)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (taObj != null) _ta(),
              PositionedDirectional(
                bottom: 10,
                start: 10,
                child: ActionChip(
                  label: Text('${(vz * 100).round()}%'),
                  onPressed: _fit,
                  tooltip: 'ملاءمة',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _ta() {
    final o = taObj!;
    final t = o['t'];
    final z = vz;
    NgBox b;
    if (t == 'm') {
      final w = ntNum(o['w'], 100), h = ntNum(o['h'], 40);
      final x = ntNum(o['x']), y = ntNum(o['y']);
      b = NgBox(x - w / 2, y - h / 2, x + w / 2, y + h / 2);
    } else if (taNew) {
      final x = ntNum(o['x']), y = ntNum(o['y']);
      b = NgBox(
        x,
        y,
        x + ntNum(o['w'], 140),
        y + ntNum(o['h'], ntNum(o['sz'], 26) * 1.4),
      );
    } else {
      b = ntBB(o);
    }
    var left = b.x1 * z + vx, top = b.y1 * z + vy;
    final minW = math.max(140.0, b.w * z);
    final double fs;
    final Color fg, bg;
    if (t == 'k') {
      fs = 17 * z;
      fg = const Color(0xFF1F2937);
      bg = ntColor(o['c']);
    } else if (t == 't') {
      fs = ntNum(o['sz'], 26) * z;
      fg = ntColor(o['c']);
      bg = const Color(0x99FFFFFF);
    } else {
      fs = 18 * z;
      fg = const Color(0xFF111827);
      bg = Colors.white;
    }
    // as wide as the text (it grows while typing), kept on the screen
    final lines = taC.text.split('\n');
    var tw = 0.0;
    for (final l in lines) {
      tw = math.max(tw, ntMeasure(l, fs / math.max(z, .01)) * z);
    }
    final maxW = math.max(160.0, size.width - 16);
    final w = t == 'k'
        ? math.min(maxW, math.max(140.0, ntNum(o['w'], 190) * z))
        : math.min(maxW, math.max(minW, tw + 70));
    if (t == 't' && (taNew || ntRtl(o['s']))) {
      // Arabic text grows to the left from where it was tapped
      left = (taNew ? ntNum(o['x']) : b.x2) * z + vx - w;
    } else if (t == 'm') {
      left = ntNum(o['x']) * z + vx - w / 2;
    }
    left = left.clamp(8, math.max(8, size.width - w - 8));
    top = top.clamp(0, math.max(0, size.height - 60));
    return Positioned(
      left: left,
      top: top,
      width: w,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: t == 'k' ? ntNum(o['h'], 160) * z : 0,
        ),
        child: SizedBox(
          child: Material(
            color: bg,
            elevation: 3,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: EdgeInsets.all(t == 'k' ? 12 * z : 4),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    _cancelTa = true;
                    taF.unfocus();
                  },
                },
                child: TextField(
                  controller: taC,
                  focusNode: taF,
                  maxLines: t == 'm' ? 1 : null,
                  minLines: 1,
                  textInputAction: t == 'm'
                      ? TextInputAction.done
                      : TextInputAction.newline,
                  keyboardType: t == 'm'
                      ? TextInputType.text
                      : TextInputType.multiline,
                  textAlign: t == 'm' ? TextAlign.center : TextAlign.start,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => taF.unfocus(),
                  style: TextStyle(
                    fontFamily: ntFont,
                    fontSize: fs.clamp(10, 80),
                    color: fg,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: t == 'm'
                        ? OutlineInputBorder(
                            borderSide: BorderSide(color: ntColor(o['c'])),
                          )
                        : InputBorder.none,
                    hintText: t == 'm' ? 'فكرة' : 'اكتب...',
                    suffixIcon: IconButton(
                      tooltip: 'تم',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => taF.unfocus(),
                      icon: const AkIcon(Icons.check, size: 20),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dots(List<String> list, String cur, ValueChanged<String> f) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [for (final c in list) _Dot(c, c == cur, () => f(c))],
  );

  Widget _sizes(String key) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        InkWell(
          onTap: () => _setSz(key, i),
          customBorder: const CircleBorder(),
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: NtSet.sz(key) == i ? const Color(0xFFEDE9FE) : null,
            ),
            child: Container(
              width: 6.0 + i * 5,
              height: 6.0 + i * 5,
              decoration: const BoxDecoration(
                color: Color(0xFF374151),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
    ],
  );

  Widget _hint(String s) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Text(
      s,
      style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
    ),
  );

  Widget _sep() => Container(
    width: 1,
    height: 26,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: const Color(0xFFE5E7EB),
  );

  Widget _a(String t, IconData i, VoidCallback f, {bool pri = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: pri
            ? FilledButton.tonalIcon(
                onPressed: f,
                icon: AkIcon(i, size: 18),
                label: Text(t),
              )
            : TextButton.icon(
                onPressed: f,
                icon: AkIcon(i, size: 18),
                label: Text(t),
              ),
      );

  Widget _opts() {
    final t = NtSet.tool;
    final kids = <Widget>[];
    if ((t == 'select' || t == 'mind') && sel.isNotEmpty) {
      final one = sel.length == 1 ? sel[0] : null,
          isNode = one != null && one['t'] == 'm';
      kids.addAll([
        _a('حذف', Icons.delete_outline, () => _act('del')),
        _a('نسخ', Icons.copy, () => _act('dup')),
        if (one != null && one['t'] != 's')
          _a('تعديل', Icons.edit_note, () => _act('edit')),
        if (isNode) ...[
          _a('فرع', Icons.call_split, () => _act('child'), pri: true),
          _a('أخ', Icons.subdirectory_arrow_left, () => _act('sib')),
          _a('ترتيب', Icons.auto_fix_high, () => _act('tidy')),
        ],
        _sep(),
        _dots(
          isNode
              ? ntBranch
              : sel.every((o) => o['t'] == 's' && o['k'] == 'hl')
              ? ntHlc
              : sel.any((o) => o['t'] == 'k')
              ? ntStk
              : ntCols,
          '',
          _selCol,
        ),
      ]);
    } else if (t == 'pen' || t == 'pencil') {
      kids.addAll([
        _dots(ntCols, '${NtSet.v['col']}', (c) => _set('col', c)),
        _sep(),
        _sizes(t),
      ]);
    } else if (t == 'hl') {
      kids.addAll([
        _dots(ntHlc, '${NtSet.v['hlc']}', (c) => _set('hlc', c)),
        _sep(),
        _sizes('hl'),
      ]);
    } else if (t == 'eraser') {
      kids.addAll([
        _hint('يمسح الخط كله بلمسة وحدة'),
        _sep(),
        _sizes('eraser'),
      ]);
    } else if (t == 'shape') {
      kids.addAll([
        for (final s in _shapes)
          _a(
            s.$2,
            s.$3,
            () => _set('shape', s.$1),
            pri: NtSet.v['shape'] == s.$1,
          ),
        _sep(),
        _dots(ntCols, '${NtSet.v['col']}', (c) => _set('col', c)),
        _sizes('shape'),
      ]);
    } else if (t == 'text') {
      kids.addAll([
        _dots(ntCols, '${NtSet.v['col']}', (c) => _set('col', c)),
        _sep(),
        for (var i = 0; i < 3; i++)
          InkWell(
            onTap: () => _set('tsz', i),
            child: Container(
              width: 36,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: NtSet.v['tsz'] == i ? const Color(0xFFEDE9FE) : null,
              ),
              child: Text(
                'أ',
                style: TextStyle(
                  fontSize: 12.0 + i * 5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        _hint('اضغط وين تريد تكتب'),
      ]);
    } else if (t == 'sticky') {
      kids.addAll([
        _dots(ntStk, '${NtSet.v['stk']}', (c) => _set('stk', c)),
        _hint('اضغط وين تريد الورقة'),
      ]);
    } else if (t == 'mind') {
      kids.addAll([
        _a('فكرة رئيسية', Icons.add, () => _act('root'), pri: true),
        _hint(
          objs.any((o) => o['t'] == 'm')
              ? 'اضغط عقدة وبعدين فرع'
              : 'اضغط الورقة لتبدأ الخريطة',
        ),
      ]);
    } else if (t == 'select') {
      kids.add(_hint('اسحب حول الرسم لتحديده، أو اضغط عليه'));
    } else if (t == 'hand') {
      kids.add(_hint('اسحب لتحريك الصفحة، وبإصبعين تكبّر وتصغّر'));
    }
    return Material(
      color: Colors.white,
      child: SizedBox(
        height: 48,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: kids),
        ),
      ),
    );
  }

  Widget _bar() => Material(
    color: Colors.white,
    elevation: 6,
    child: SizedBox(
      height: 62,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        children: [
          for (final t in _tools)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _setTool(t.$1),
                child: Container(
                  width: 62,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: NtSet.tool == t.$1 ? const Color(0xFFEDE9FE) : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        t.$3,
                        size: 22,
                        color: NtSet.tool == t.$1
                            ? const Color(0xFF7C3AED)
                            : const Color(0xFF374151),
                      ),
                      FullText(
                        t.$2,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: NtSet.tool == t.$1
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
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

/// The ids of notebooks already kept, so a new one left empty is not saved.
class NoteStoreSeen {
  static final _ids = <String>{};
  static bool has(String id) => _ids.contains(id);
  static void add(String id) => _ids.add(id);
  static void addAll(Iterable<String> ids) => _ids.addAll(ids);
}

class _BasePainter extends CustomPainter {
  final _NoteEditorState e;
  _BasePainter(this.e) : super(repaint: e.baseTick);
  @override
  void paint(Canvas c, Size size) =>
      ntRenderPage(c, e.pg, size, e.v, gone: e.gone);
  @override
  bool shouldRepaint(_BasePainter old) => true;
}

class _LivePainter extends CustomPainter {
  final _NoteEditorState e;
  _LivePainter(this.e) : super(repaint: e.liveTick);
  @override
  void paint(Canvas c, Size size) {
    final z = e.vz;
    c.save();
    c.translate(e.vx, e.vy);
    c.scale(z);
    final s = e.st;
    if (s != null) {
      if (s.snap != null) {
        ntDrawStroke(c, s.snap!);
      } else if (s.o != null) {
        ntDrawStroke(c, s.o!);
      }
      if (s.lasso.length > 1) {
        final path = Path()..moveTo(s.lasso[0][0], s.lasso[0][1]);
        for (final p in s.lasso) {
          path.lineTo(p[0], p[1]);
        }
        path.close();
        c.drawPath(path, Paint()..color = const Color(0x142563EB));
        c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 / z
            ..color = const Color(0xFF2563EB),
        );
      }
      if (s.eraser != null && s.tool == 'eraser') {
        final o = Offset(s.eraser![0], s.eraser![1]);
        c.drawCircle(o, s.er, Paint()..color = const Color(0x59FFFFFF));
        c.drawCircle(
          o,
          s.er,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / z
            ..color = const Color(0xCC646464),
        );
      }
    }
    final b = e._selBox();
    if (b != null) {
      final pad = 6 / z;
      final r = Rect.fromLTRB(b.x1 - pad, b.y1 - pad, b.x2 + pad, b.y2 + pad);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 / z
        ..color = const Color(0xFF2563EB);
      // dashed frame
      final dash = 7 / z, gap = 5 / z;
      void line(Offset a, Offset b2) {
        final d = (b2 - a).distance;
        final dir = (b2 - a) / d;
        for (var t = 0.0; t < d; t += dash + gap) {
          c.drawLine(a + dir * t, a + dir * math.min(d, t + dash), p);
        }
      }

      line(r.topLeft, r.topRight);
      line(r.topRight, r.bottomRight);
      line(r.bottomRight, r.bottomLeft);
      line(r.bottomLeft, r.topLeft);
      if (e._canScale) {
        c.drawCircle(r.bottomRight, 9 / z, Paint()..color = Colors.white);
        c.drawCircle(r.bottomRight, 9 / z, p..strokeWidth = 2 / z);
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_LivePainter old) => true;
}
