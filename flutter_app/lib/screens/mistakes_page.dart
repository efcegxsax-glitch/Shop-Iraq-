import 'board_page.dart';

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/mistakes.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'tutor_page.dart';

// دفتر الغلطات, the website's js/mistakes.js (data: lib/data/mistakes.dart).

const _src = {
  'quiz': (Icons.checklist, 'اختبار مفاجئ'),
  'duel': (Icons.bolt, 'تحدي مباشر'),
  'photo': (Icons.photo_camera_outlined, 'أضفته أنت'),
};

class MistakesPage extends StatefulWidget {
  /// For tests: the notebook instead of reading the phone.
  final List<Map<String, dynamic>>? sample;
  const MistakesPage({super.key, this.sample});

  @override
  State<MistakesPage> createState() => _MistakesPageState();
}

class _Review {
  final List<String> ids;
  final bool one;
  int i = 0, right = 0, wrong = 0, pts = 0;
  int? pick;
  bool reveal = false, paid = false;
  ({bool right, bool done, int days, int pts})? res;
  _Review(this.ids, this.one);
}

class _MistakesPageState extends State<MistakesPage> {
  final store = Mistakes.instance;
  List<Map<String, dynamic>> all = [];
  bool ready = false;
  String mode = 'home', filter = '';
  _Review? rv;
  final thumbs = <String, String>{};
  String? big;
  // adding
  String dS = '';
  final dQ = TextEditingController(), dA = TextEditingController();
  ({String big, String thumb})? dImg;

  bool get _sample => widget.sample != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _finish(closing: true);
    dQ.dispose();
    dA.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    all = _sample ? widget.sample! : await store.list();
    if (!_sample) {
      for (final x in all) {
        if (x['img'] == true && !thumbs.containsKey(x['id'])) {
          thumbs['${x['id']}'] = (await store.image('${x['id']}'))?.thumb ?? '';
        }
      }
    }
    if (mounted) setState(() => ready = true);
  }

  Future<void> _save() async {
    if (!_sample) await store.store(all);
  }

  void _toast(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  int get _now => DateTime.now().millisecondsSinceEpoch;
  num _n(Object? v) => v is num ? v : 0;
  List<Map<String, dynamic>> get _active =>
      all.where((x) => x['done'] == null).toList();

  // ---------------- reviewing
  void _start([String? id]) {
    final ids = id != null
        ? [id]
        : (_active.where((x) => _n(x['due']) <= _now).toList()
                ..sort((a, b) => _n(a['due']).compareTo(_n(b['due']))))
              .map((x) => '${x['id']}')
              .take(30)
              .toList();
    if (ids.isEmpty) return;
    setState(() {
      rv = _Review(ids, id != null);
      mode = 'review';
    });
    _loadBig();
  }

  Map<String, dynamic>? get _cur {
    final r = rv;
    if (r == null || r.i >= r.ids.length) return null;
    for (final x in all) {
      if (x['id'] == r.ids[r.i]) return x;
    }
    return null;
  }

  Future<void> _loadBig() async {
    big = null;
    final it = _cur;
    if (it == null || it['img'] != true || _sample) return;
    final v = await store.image('${it['id']}');
    if (mounted && _cur == it) setState(() => big = v?.big);
  }

  Future<void> _grade(bool right, {bool marked = false}) async {
    final r = rv, it = _cur;
    if (r == null || it == null || r.res != null) return;
    final g = mkGrade(it, right, pick: marked && !right ? r.pick : null);
    var pts = 0;
    if (right) {
      // points only for questions the app marks itself
      if (marked) {
        final want = mkPtsRight + (g.done ? mkPtsDone : 0);
        pts = _sample ? want : await store.takePoints(want);
      }
      r.right++;
    } else {
      r.wrong++;
    }
    r.pts += pts;
    await _save();
    if (mounted) {
      setState(
        () => r.res = (right: right, done: g.done, days: g.days, pts: pts),
      );
    }
  }

  void _next() {
    final r = rv;
    if (r == null) return;
    setState(() {
      r.i++;
      r.pick = null;
      r.reveal = false;
      r.res = null;
      if (r.i >= r.ids.length) {
        _finish();
        mode = r.one ? 'home' : 'end';
      }
    });
    _loadBig();
  }

  void _finish({bool quiet = false, bool closing = false}) {
    final r = rv;
    if (r == null || r.paid) return;
    r.paid = true;
    final n = r.right + r.wrong;
    if (n == 0 || !Auth.instance.signedIn || _sample) return;
    final pts = Points.instance;
    if (r.pts > 0) {
      pts.add(r.pts).then((np) {
        if (np != null) {
          pts.logActivity(points: r.pts, studySessions: n >= 3 ? 1 : 0);
        }
      });
      if (quiet && !closing && mounted) _toast('+${r.pts} نقطة من المراجعة');
    } else if (n >= 3) {
      pts.logActivity(studySessions: 1);
    }
  }

  Future<void> _delete() async {
    final it = _cur, r = rv;
    if (it == null || r == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('تشيل هذا السؤال من الدفتر؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('شيله'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    all.removeWhere((x) => x['id'] == it['id']);
    await _save();
    if (it['img'] == true) await store.deleteImage('${it['id']}');
    setState(() {
      r.ids.removeAt(r.i);
      r.pick = null;
      r.reveal = false;
      r.res = null;
      if (r.i >= r.ids.length) {
        _finish();
        mode = r.one || r.right + r.wrong == 0 ? 'home' : 'end';
      }
    });
    _loadBig();
  }

  // opens the tutor with the question (and its photo) ready to send
  Future<void> _ask() async {
    final it = _cur;
    if (it == null) return;
    final String text;
    if (mkIsChoice(it)) {
      final ch = [for (final c in it['ch'] as List) '$c'];
      text =
          'اشرحلي هذا السؤال، غلطت بيه قبل:\n${it['q']}\nالخيارات: ${[for (var i = 0; i < ch.length; i++) '${i < mkLetters.length ? mkLetters[i] : i + 1}) ${ch[i]}'].join('، ')}\nالجواب الصحيح: ${ch[it['a'] as int]}';
    } else {
      final q = '${it['q'] ?? ''}';
      text =
          'اشرحلي حل هذا السؤال خطوة بخطوة، غلطت بيه قبل.${q.isNotEmpty ? '\n$q' : ''}';
    }
    ({String type, String data, String thumb})? img;
    if (it['img'] == true) {
      final v = await store.image('${it['id']}');
      if (v != null && v.big.contains(',')) {
        img = (type: 'image/jpeg', data: v.big.split(',')[1], thumb: v.thumb);
      }
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TutorPage(initialText: text, initialImage: img),
      ),
    );
  }

  // ---------------- adding a photo
  void _openAdd() {
    if (mode == 'review') _finish(quiet: true);
    setState(() {
      mode = 'add';
      dS = filter;
      dQ.clear();
      dA.clear();
      dImg = null;
    });
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final f = await ImagePicker().pickImage(
        source: src,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 240);
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      final mime = (f.mimeType ?? '').startsWith('image/')
          ? f.mimeType!
          : 'image/jpeg';
      setState(
        () => dImg = (
          big: 'data:$mime;base64,${base64Encode(bytes)}',
          thumb: png == null
              ? ''
              : 'data:image/png;base64,${base64Encode(png.buffer.asUint8List())}',
        ),
      );
    } catch (_) {
      _toast('ما كدرت أقرا الصورة');
    }
  }

  void _photoSheet() => showModalBottomSheet(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const AkIcon(Icons.photo_camera_outlined),
            title: const Text('صوّر السؤال'),
            onTap: () {
              Navigator.pop(c);
              _pick(ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('اختار من الاستوديو'),
            onTap: () {
              Navigator.pop(c);
              _pick(ImageSource.gallery);
            },
          ),
        ],
      ),
    ),
  );

  Future<void> _saveDraft() async {
    final q = dQ.text.trim(), ans = dA.text.trim();
    if (dImg == null && q.isEmpty) {
      _toast('صوّر السؤال أو اكتبه');
      return;
    }
    if (dS.isEmpty) {
      _toast('اختار المادة');
      return;
    }
    final item = await store.add({
      'src': 'photo',
      's': dS,
      'q': q,
      'ans': ans,
      'img': dImg != null,
    });
    if (dImg != null) {
      try {
        await store.putImage('${item['id']}', dImg!.big, dImg!.thumb);
        thumbs['${item['id']}'] = dImg!.thumb;
      } catch (_) {
        _toast('ما انحفظت الصورة، المساحة ممتلئة');
      }
    }
    all = await store.list();
    setState(() => mode = 'home');
    _toast('انضاف، يرجعلك باجر');
  }

  // ---------------- UI
  void _back() {
    if (mode == 'review') _finish(quiet: true);
    setState(() => mode = 'home');
  }

  @override
  Widget build(BuildContext context) {
    final due = _active.where((x) => _n(x['due']) <= _now).length;
    return PopScope(
      canPop: mode == 'home',
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: Column(
          children: [
            _cover(due),
            Expanded(
              child: !ready
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.green),
                    )
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                          children: switch (mode) {
                            'add' => _addView(),
                            'review' => _reviewView(),
                            'end' => _endView(),
                            _ => _homeView(),
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static const _gold = Color(0xFFE9C987);
  static const _margin = Color(0xFFD9573B);

  // the notebook's green cover with a cream label and the spiral below it
  Widget _cover(int due) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [AppColors.green, AppColors.greenDark],
      ),
    ),
    child: SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 12, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'رجوع',
                  color: Colors.white,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _gold, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.menu_book_rounded,
                          color: AppColors.copper,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'دفتر الغلطات',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                  color: AppColors.green,
                                ),
                              ),
                              Text(
                                due > 0
                                    ? '$due مستحقة اليوم'
                                    : 'كل غلطة ترجعلك لحد ما تتقنها',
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(
            height: 18,
            width: double.infinity,
            child: CustomPaint(painter: _Spiral()),
          ),
        ],
      ),
    ),
  );

  // a sheet of ruled paper with a red margin line
  Widget _paper({
    required Widget child,
    EdgeInsetsGeometry? pad,
    Color? tint,
  }) => Container(
    decoration: BoxDecoration(
      color: tint ?? AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D2A2622),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(
      painter: const _Ruled(),
      child: Container(
        margin: const EdgeInsetsDirectional.only(start: 12),
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(
              color: _margin.withValues(alpha: .45),
              width: 1.5,
            ),
          ),
        ),
        child: Padding(
          padding: pad ?? const EdgeInsetsDirectional.fromSTEB(12, 14, 14, 14),
          child: child,
        ),
      ),
    ),
  );

  Widget _btn(String t, IconData ic, VoidCallback? on, {bool ghost = false}) =>
      ghost
      ? OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.green,
            side: const BorderSide(color: AppColors.border, width: 1.4),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: on,
          icon: AkIcon(ic),
          label: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        )
      : FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: on,
          icon: AkIcon(ic),
          label: Text(
            t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );

  Widget _stats(List<(String, String)> s) => Row(
    children: [
      for (final (i, x) in s.indexed)
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border(
                top: BorderSide(
                  color: [AppColors.green, AppColors.copper, _gold][i % 3],
                  width: 4,
                ),
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x0D2A2622), blurRadius: 6),
              ],
            ),
            child: Column(
              children: [
                Text(
                  x.$1,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.green,
                  ),
                ),
                Text(
                  x.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  // how a mistake climbs out of the notebook
  Widget _ladder() => Row(
    children: [
      for (final (i, x) in const [
        (Icons.looks_one_rounded, 'بعد يوم'),
        (Icons.looks_3_rounded, 'بعد 3 أيام'),
        (Icons.date_range_rounded, 'بعد أسبوع'),
        (Icons.emoji_events_rounded, 'يطلع'),
      ].indexed) ...[
        if (i > 0)
          const Icon(
            Icons.chevron_left_rounded,
            size: 16,
            color: AppColors.muted,
          ),
        Expanded(
          child: Column(
            children: [
              Icon(
                x.$1,
                size: 22,
                color: i == 3 ? AppColors.copper : AppColors.green,
              ),
              FittedBox(
                child: Text(
                  x.$2,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );

  List<Widget> _homeView() {
    final active = _active, done = all.where((x) => x['done'] != null).toList();
    if (all.isEmpty) {
      return [
        const SizedBox(height: 6),
        _paper(
          child: Column(
            children: [
              const AkIcon(
                Icons.edit_note_rounded,
                size: 60,
                color: AppColors.copper,
              ),
              const Text(
                'دفترك فارغ',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              const Text(
                'كل سؤال تغلط بيه بالاختبار المفاجئ ويا المعلم ينكتب هنا وحده. وتكدر تصوّر أي سؤال غلطت بيه بالمدرسة أو بالملزمة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 6),
              const Text(
                'الدفتر يرجعلك كل سؤال بعد يوم، وبعد 3 أيام، وبعد أسبوع، ولمن تجاوبه صح 3 مرات ورا بعض يطلع من الدفتر.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.6),
              ),
              const SizedBox(height: 14),
              _ladder(),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _btn('صوّر سؤال غلطت بيه', Icons.photo_camera_outlined, _openAdd),
      ];
    }
    final now = _now;
    final due = active.where((x) => _n(x['due']) <= now).toList();
    final week = all.where((x) => now - _n(x['at']) < 7 * 86400000).length;
    final subs = <String>{
      for (final x in active) '${x['s'] ?? ''}'.isEmpty ? 'عام' : '${x['s']}',
    }.toList();
    if (filter.isNotEmpty && !subs.contains(filter)) filter = '';
    String subOf(Map x) => '${x['s'] ?? ''}'.isEmpty ? 'عام' : '${x['s']}';
    final shown =
        active.where((x) => filter.isEmpty || subOf(x) == filter).toList()
          ..sort((a, b) => _n(a['due']).compareTo(_n(b['due'])));
    final sorted = [...active]
      ..sort((a, b) => _n(a['due']).compareTo(_n(b['due'])));
    final next = active.isNotEmpty && due.isEmpty
        ? mkWhen(sorted.first).$1
        : '';
    return [
      _paper(
        tint: due.isEmpty ? null : const Color(0xFFFFFBF6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Transform.rotate(
                  angle: -.12,
                  child: Container(
                    width: 78,
                    height: 78,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: due.isEmpty ? AppColors.green : _margin,
                        width: 3,
                      ),
                    ),
                    child: Container(
                      width: 64,
                      height: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: (due.isEmpty ? AppColors.green : _margin)
                              .withValues(alpha: .5),
                        ),
                      ),
                      child: Text(
                        '${due.length}',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: due.isEmpty ? AppColors.green : _margin,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        due.isNotEmpty ? 'مستحقة اليوم' : 'ماكو شي مستحق اليوم',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      if (due.isEmpty)
                        Text(
                          active.isNotEmpty
                              ? 'الوجبة الجاية $next. أحسنت.'
                              : 'اتقنت كل غلطاتك. أحسنت.',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (due.isNotEmpty) ...[
              const SizedBox(height: 12),
              _btn('ابدأ المراجعة', Icons.replay, () => _start()),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      _stats([
        ('${active.length}', 'بالدفتر'),
        ('${done.length}', 'اتقنتها'),
        ('$week', 'غلطات هالأسبوع'),
      ]),
      const SizedBox(height: 10),
      if (subs.length > 1)
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final s in ['', ...subs])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(s.isEmpty ? 'الكل' : s),
                    selected: filter == s,
                    showCheckmark: false,
                    selectedColor: AppColors.green,
                    labelStyle: TextStyle(
                      color: filter == s ? Colors.white : AppColors.text,
                      fontWeight: FontWeight.w700,
                    ),
                    side: const BorderSide(color: AppColors.border),
                    onSelected: (_) => setState(() => filter = s),
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: 6),
      if (shown.isEmpty)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'ماكو غلطات بهاي المادة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      for (final x in shown) _item(x),
      if (done.isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            'اللي اتقنتها (${done.length})',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          children: [for (final x in done.reversed.take(60)) _item(x)],
        ),
      const SizedBox(height: 10),
      _btn(
        'صوّر سؤال غلطت بيه',
        Icons.photo_camera_outlined,
        _openAdd,
        ghost: true,
      ),
    ];
  }

  Widget _item(Map<String, dynamic> x) {
    final src = _src[x['src']] ?? _src['photo']!;
    final (whenText, isDue) = x['done'] != null
        ? ('اتقنتها', false)
        : mkWhen(x);
    var text = '${x['q'] ?? ''}';
    if (text.isEmpty && x['img'] == true) text = 'سؤال بالصورة';
    if (text.length > 110) text = '${text.substring(0, 110)}...';
    final ok = x['done'] != null ? 3 : _n(x['ok']).toInt();
    final miss = _n(x['miss']).toInt();
    final th = thumbs['${x['id']}'] ?? '';
    final c = x['done'] != null
        ? AppColors.green
        : (isDue ? AppColors.copper : AppColors.muted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _start('${x['id']}'),
          child: _paper(
            pad: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(src.$1, size: 14, color: AppColors.copper),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${'${x['s'] ?? ''}'.isEmpty ? 'عام' : x['s']} · ${src.$2}${miss > 1 ? ' · غلطت بيه $miss مرات' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        text,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (var i = 0; i < 3; i++)
                            Container(
                              width: 16,
                              height: 16,
                              margin: const EdgeInsetsDirectional.only(end: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: ok > i ? AppColors.green : Colors.white,
                                border: Border.all(
                                  color: ok > i
                                      ? AppColors.green
                                      : AppColors.border,
                                  width: 1.5,
                                ),
                              ),
                              child: ok > i
                                  ? const AkIcon(
                                      Icons.check_rounded,
                                      size: 11,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              whenText,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: c,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (th.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Transform.rotate(
                    angle: .04,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        boxShadow: const [
                          BoxShadow(color: Color(0x22000000), blurRadius: 4),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          width: 56,
                          height: 56,
                          child: NetImage(th),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _reviewView() {
    final r = rv!;
    final it = _cur;
    if (it == null) return [const SizedBox()];
    final src = _src[it['src']] ?? _src['photo']!;
    final res = r.res;
    final body = <Widget>[];
    if (mkIsChoice(it)) {
      final ch = [for (final c in it['ch'] as List) '$c'];
      final a = it['a'] as int;
      final was = it['pick'];
      if (res == null && was is int && was < ch.length) {
        body.add(
          Text(
            'المرة اللي فاتت اخترت: ${ch[was]}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
        );
      }
      for (var j = 0; j < ch.length; j++) {
        final c = res == null
            ? AppColors.bg
            : (j == a
                  ? AppColors.greenLight
                  : (j == r.pick ? AppColors.alertBg : AppColors.bg));
        final lc = res == null
            ? AppColors.green
            : (j == a
                  ? AppColors.green
                  : (j == r.pick ? AppColors.red : AppColors.muted));
        body.add(
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: c,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: res != null
                    ? null
                    : () {
                        r.pick = j;
                        _grade(j == a, marked: true);
                      },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: lc.withValues(alpha: .14),
                        child: Text(
                          j < mkLetters.length ? mkLetters[j] : '${j + 1}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: lc,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(ch[j])),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
      final why = '${it['why'] ?? ''}';
      if (res != null && why.isNotEmpty && why != 'null') {
        body.add(
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              why,
              style: const TextStyle(color: AppColors.muted, height: 1.6),
            ),
          ),
        );
      }
    } else if (!r.reveal) {
      body.add(
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _btn(
            'حليته براسك؟ شوف الجواب',
            Icons.visibility_outlined,
            () => setState(() => r.reveal = true),
            ghost: true,
          ),
        ),
      );
    } else {
      final ans = '${it['ans'] ?? ''}';
      body.add(
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.greenLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'الجواب الصحيح',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              Text(
                ans.isNotEmpty
                    ? ans
                    : 'ما كاتب جواب. إذا مو متأكد اسأل المعلم.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
      if (res == null) {
        body.add(
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.red,
                    ),
                    onPressed: () => _grade(false),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('ما عرفته'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                    ),
                    onPressed: () => _grade(true),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('عرفته'),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    String resLine(({bool right, bool done, int days, int pts}) x) {
      final a = x.done
          ? (x.pts > 0 ? '+${x.pts} نقطة' : '')
          : x.right
          ? 'يرجعلك بعد ${x.days} أيام'
          : 'يرجعلك باجر';
      return '$a${!x.done && x.pts > 0 ? ' · +${x.pts} نقطة' : ''}';
    }

    return [
      Row(
        children: [
          for (var k = 0; k < r.ids.length && k < 30; k++)
            Expanded(
              child: Container(
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: k < r.i
                      ? AppColors.green
                      : (k == r.i ? AppColors.copper : AppColors.border),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Text(
            '${r.i + 1} من ${r.ids.length}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${'${it['s'] ?? ''}'.isEmpty ? 'عام' : it['s']} · ${src.$2}',
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _paper(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (it['img'] == true && big != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: NetImage(big!, fit: BoxFit.contain),
              ),
            if ('${it['q'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${it['q']}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
                ),
              ),
            ...body,
          ],
        ),
      ),
      if (res != null)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: res.right ? AppColors.greenLight : AppColors.alertBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Text(
                res.right ? (res.done ? 'اتقنته، طلع من الدفتر' : 'صح') : 'غلط',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: res.right ? AppColors.green : AppColors.red,
                ),
              ),
              const Spacer(),
              Text(resLine(res), style: const TextStyle(fontSize: 12.5)),
            ],
          ),
        ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _btn('اسأل المعلم', Icons.auto_awesome, _ask, ghost: true),
          ),
          const SizedBox(width: 8),
          Expanded(
            key: const Key('mk-board'),
            child: _btn('على السبورة', Icons.draw_outlined, () {
              final it = _cur;
              if (it != null) boardForMistake(context, it);
            }, ghost: true),
          ),
        ],
      ),
      if (res != null) ...[
        const SizedBox(height: 8),
        _btn(
          r.i + 1 < r.ids.length ? 'التالي' : 'خلصت',
          Icons.chevron_left,
          _next,
        ),
      ],
      TextButton(
        onPressed: _delete,
        child: const Text(
          'شيله من الدفتر',
          style: TextStyle(color: AppColors.muted),
        ),
      ),
    ];
  }

  List<Widget> _endView() {
    final r = rv ?? _Review([], false);
    final n = r.right + r.wrong;
    final say = n == 0
        ? ''
        : r.wrong == 0
        ? 'كلها صح. هيج الحفظ يثبت.'
        : r.right >= r.wrong
        ? 'زين، اللي غلطت بيهن يرجعلك باجر.'
        : 'لا تزعل، هاي فايدة الدفتر: تغلط هنا حتى ما تغلط بالامتحان.';
    return [
      const SizedBox(height: 20),
      Center(
        child: Transform.rotate(
          angle: -.15,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.green, width: 4),
            ),
            child: Container(
              margin: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.green.withValues(alpha: .5),
                ),
              ),
              child: const Icon(
                Icons.task_alt_rounded,
                size: 58,
                color: AppColors.green,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        'خلصت مراجعة اليوم',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 14),
      _stats([
        ('${r.right}', 'صح'),
        ('${r.wrong}', 'غلط'),
        ('${r.pts}', 'نقطة'),
      ]),
      const SizedBox(height: 12),
      Text(
        say,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 16),
      _btn(
        'رجوع للدفتر',
        Icons.arrow_forward,
        () => setState(() => mode = 'home'),
      ),
    ];
  }

  List<Widget> _addView() {
    final subs = <String>{
      ...tutorSubjects,
      for (final x in all)
        if ('${x['s'] ?? ''}'.isNotEmpty) '${x['s']}',
      'عام',
    }.toList();
    InputDecoration deco(String hint) => InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
    );
    return [
      InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _photoSheet,
        child: Container(
          height: 180,
          decoration: BoxDecoration(
            color: AppColors.copperLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.copper.withValues(alpha: .5),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: dImg != null
              ? NetImage(
                  dImg!.thumb.isNotEmpty ? dImg!.thumb : dImg!.big,
                  fit: BoxFit.contain,
                )
              : const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AkIcon(
                      Icons.photo_camera_outlined,
                      size: 38,
                      color: AppColors.copper,
                    ),
                    Text(
                      'صوّر السؤال',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'أو اختار صورة من الاستوديو',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ),
        ),
      ),
      const SizedBox(height: 14),
      const Text('المادة', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final s in subs)
            ChoiceChip(
              label: Text(s),
              selected: dS == s,
              showCheckmark: false,
              onSelected: (_) => setState(() => dS = s),
            ),
        ],
      ),
      const SizedBox(height: 14),
      const Text(
        'السؤال أو ملاحظتك (اختياري إذا صورته)',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: dQ,
        maxLines: 3,
        maxLength: 600,
        decoration: deco('مثلاً: نسيت أحول الوحدات للنظام الدولي'),
      ),
      const Text(
        'الجواب الصحيح (اختياري)',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: dA,
        maxLines: 2,
        maxLength: 600,
        decoration: deco('حتى تتأكد من نفسك وقت المراجعة'),
      ),
      const SizedBox(height: 8),
      _btn('ضيفه للدفتر', Icons.check, _saveDraft),
    ];
  }
}

// the spiral rings binding the cover to the pages
class _Spiral extends CustomPainter {
  const _Spiral();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
      Paint()..color = AppColors.bg,
    );
    final ring = Paint()
      ..color = const Color(0xFFB9B2A8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    final hole = Paint()..color = const Color(0xFF0E3522);
    for (var x = 14.0; x < size.width - 6; x += 22) {
      canvas.drawCircle(Offset(x, size.height * .72), 3, hole);
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(x, size.height * .5),
          width: 8,
          height: 18,
        ),
        3.3,
        3.0,
        false,
        ring,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// faint ruled lines and a red margin, like a school notebook page
class _Ruled extends CustomPainter {
  const _Ruled();
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0x143A7BD5)
      ..strokeWidth = 1;
    for (var y = 30.0; y < size.height; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
