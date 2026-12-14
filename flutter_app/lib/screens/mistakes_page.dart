import 'dart:convert';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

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
            leading: const Icon(Icons.photo_camera_outlined),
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
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.green,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'دفتر الغلطات',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                due > 0 ? '$due مستحقة اليوم' : 'كل غلطة ترجعلك لحد ما تتقنها',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
        body: !ready
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                children: switch (mode) {
                  'add' => _addView(),
                  'review' => _reviewView(),
                  'end' => _endView(),
                  _ => _homeView(),
                },
              ),
      ),
    );
  }

  Widget _btn(String t, IconData ic, VoidCallback? on, {bool ghost = false}) =>
      ghost
      ? OutlinedButton.icon(onPressed: on, icon: Icon(ic), label: Text(t))
      : FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          ),
          onPressed: on,
          icon: Icon(ic),
          label: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
        );

  Widget _stats(List<(String, String)> s) => Row(
    children: [
      for (final x in s)
        Expanded(
          child: Column(
            children: [
              Text(
                x.$1,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.green,
                ),
              ),
              Text(
                x.$2,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
    ],
  );

  List<Widget> _homeView() {
    final active = _active, done = all.where((x) => x['done'] != null).toList();
    if (all.isEmpty) {
      return [
        const SizedBox(height: 30),
        const Icon(Icons.edit_note, size: 64, color: AppColors.copper),
        const Text(
          'دفترك فارغ',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: due.isEmpty ? AppColors.greenLight : AppColors.copperLight,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Text(
              '${due.length}',
              style: const TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.w800,
                color: AppColors.green,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    due.isNotEmpty ? 'مستحقة اليوم' : 'ماكو شي مستحق اليوم',
                    style: const TextStyle(fontWeight: FontWeight.w800),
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
            if (due.isNotEmpty)
              _btn('ابدأ المراجعة', Icons.replay, () => _start()),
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
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('الكل'),
              selected: filter.isEmpty,
              showCheckmark: false,
              onSelected: (_) => setState(() => filter = ''),
            ),
            for (final s in subs)
              ChoiceChip(
                label: Text(s),
                selected: filter == s,
                showCheckmark: false,
                onSelected: (_) => setState(() => filter = s),
              ),
          ],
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
    return Card(
      color: AppColors.card,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _start('${x['id']}'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: th.isNotEmpty
                      ? NetImage(th)
                      : ColoredBox(
                          color: AppColors.chip,
                          child: Icon(src.$1, color: AppColors.copper),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${'${x['s'] ?? ''}'.isEmpty ? 'عام' : x['s']} · ${src.$2}${miss > 1 ? ' · غلطت بيه $miss مرات' : ''}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      text,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (var i = 0; i < 3; i++)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ok > i
                                  ? AppColors.green
                                  : AppColors.border,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                whenText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: x['done'] != null
                      ? AppColors.green
                      : (isDue ? AppColors.copper : AppColors.muted),
                ),
              ),
            ],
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
            ? AppColors.card
            : (j == a
                  ? AppColors.greenLight
                  : (j == r.pick ? AppColors.alertBg : AppColors.card));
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
                        radius: 13,
                        backgroundColor: AppColors.chip,
                        child: Text(
                          j < mkLetters.length ? mkLetters[j] : '${j + 1}',
                          style: const TextStyle(fontSize: 12),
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
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: r.i / r.ids.length,
          minHeight: 6,
          color: AppColors.green,
          backgroundColor: AppColors.greenLight,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Text(
            '${r.i + 1} من ${r.ids.length}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Text(
            '${'${it['s'] ?? ''}'.isEmpty ? 'عام' : it['s']} · ${src.$2}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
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
          if (res != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: _btn(
                r.i + 1 < r.ids.length ? 'التالي' : 'خلصت',
                Icons.chevron_left,
                _next,
              ),
            ),
          ],
        ],
      ),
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
      const SizedBox(height: 30),
      const Icon(Icons.check_circle, size: 64, color: AppColors.green),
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
          height: 170,
          decoration: BoxDecoration(
            color: AppColors.chip,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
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
                    Icon(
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
