import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as im;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/vent_filter.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';

// صندوق الأفكار, the website's js/ideas.js: students suggest what the app
// should add and vote; the admin moves each idea through its status and
// answers it. Second half: problems and complaints sent to the admin.
// Writes are the website's own (ideas/{id}, ideaVotes, ideaMine, ideaLast,
// complaints/{uid}/{id}, complaintLast), with the server's time ({.sv}).

const ideaCats = {
  'study': ('الدراسة', Icons.school_outlined, Color(0xFF2563EB)),
  'play': ('المنافسة والنقاط', Icons.emoji_events_outlined, Color(0xFFF59E0B)),
  'look': ('الشكل والتصميم', Icons.palette_outlined, Color(0xFFEC4899)),
  'store': ('المتجر', Icons.storefront_outlined, Color(0xFF10B981)),
  'other': ('غيرها', Icons.auto_awesome, Color(0xFF8B5CF6)),
};
const ideaStatus = {
  'new': ('جديدة', Icons.radio_button_checked, Color(0xFF64748B)),
  'review': ('قيد الدراسة', Icons.search, Color(0xFF2563EB)),
  'doing': ('قيد التنفيذ', Icons.construction, Color(0xFFF59E0B)),
  'done': ('انضافت', Icons.verified, Color(0xFF16A34A)),
  'no': ('ما راح تنضاف', Icons.cancel_outlined, Color(0xFFDC2626)),
};
const _tabs = [
  ('top', 'الأكثر تصويت', Icons.local_fire_department_outlined),
  ('new', 'الأحدث', Icons.schedule),
  ('doing', 'قيد التنفيذ', Icons.construction),
  ('done', 'انضافت', Icons.verified_outlined),
];
const _cmKinds = {
  'bug': ('خطأ بالتطبيق', Icons.bug_report_outlined, Color(0xFFEF4444)),
  'problem': ('مشكلة', Icons.warning_amber, Color(0xFFF59E0B)),
  'complaint': ('شكوى', Icons.feedback_outlined, Color(0xFF8B5CF6)),
};
const _cmStatus = {
  'new': ('انرسلت', Icons.send, Color(0xFF64748B)),
  'seen': ('شافتها الإدارة', Icons.visibility_outlined, Color(0xFF2563EB)),
  'fixed': ('انحلت', Icons.verified, Color(0xFF16A34A)),
  'closed': ('مسدودة', Icons.block, Color(0xFF94A3B8)),
};
const _sv = {'.sv': 'timestamp'};

num _n(Object? v) => v is num ? v : 0;

String ago(Object? t, [int? now]) {
  final m = max(
    0,
    (((now ?? DateTime.now().millisecondsSinceEpoch) - _n(t)) / 60000).round(),
  );
  return m < 1
      ? 'هسه'
      : m < 60
      ? 'قبل $m دقيقة'
      : m < 1440
      ? 'قبل ${(m / 60).round()} ساعة'
      : 'قبل ${(m / 1440).round()} يوم';
}

Set<String> _words(String s) => {
  for (final w
      in s
          .replaceAll(RegExp(r'[^ء-يa-zA-Z0-9\s]'), ' ')
          .toLowerCase()
          .split(RegExp(r'\s+')))
    if (w.length > 2) w,
};

/// Ideas that look like [t] (half its words or more), best first, up to 3.
List<Map<String, dynamic>> similarIdeas(
  String t,
  List<Map<String, dynamic>> list,
) {
  final w = _words(t);
  if (w.length < 2) return [];
  final scored = <(Map<String, dynamic>, double)>[];
  for (final x in list) {
    if (x['st'] == 'no') continue;
    final xw = _words('${x['t']} ${x['d'] ?? ''}');
    final r = w.where(xw.contains).length / w.length;
    if (r >= 0.5) scored.add((x, r));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final s in scored.take(3)) s.$1];
}

/// The list a tab shows (website: _idList).
List<Map<String, dynamic>> ideasForTab(
  List<Map<String, dynamic>> all,
  String tab,
  String cat,
) {
  var l = all.where((x) => cat.isEmpty || x['c'] == cat).toList();
  int byV(Map a, Map b) => _n(b['v']).compareTo(_n(a['v']));
  int byAt(Map a, Map b) => _n(b['at']).compareTo(_n(a['at']));
  if (tab == 'top') {
    l = l.where((x) => x['st'] != 'no' && x['st'] != 'done').toList()
      ..sort((a, b) {
        final c = byV(a, b);
        return c != 0 ? c : byAt(a, b);
      });
  } else if (tab == 'new') {
    l.sort(byAt);
  } else {
    l = l.where((x) => x['st'] == tab).toList()..sort(byV);
  }
  return l;
}

/// The website's shrink loop: width up to 960 and quality 72, then smaller
/// and lower until the data URL fits 110,000 characters. Null if it can't.
String? shrinkToJpeg(Uint8List bytes) {
  final src = im.decodeImage(bytes);
  if (src == null) return null;
  var w = min(960, src.width), q = 72;
  var out = '';
  for (var i = 0; i < 6; i++) {
    final flat = im.Image(
      width: w,
      height: (src.height * w / src.width).round(),
    );
    im.fill(flat, color: im.ColorRgb8(255, 255, 255));
    im.compositeImage(flat, im.copyResize(src, width: w));
    out =
        'data:image/jpeg;base64,${base64Encode(im.encodeJpg(flat, quality: q))}';
    if (out.length <= 110000) return out;
    w = (w * 0.8).round();
    q = max(50, q - 6);
  }
  return null;
}

String _newId() {
  final r = Random();
  return DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
      List.generate(4, (_) => r.nextInt(36).toRadixString(36)).join();
}

class IdeasPage extends StatefulWidget {
  final List<Map<String, dynamic>>? sample;
  const IdeasPage({super.key, this.sample});

  @override
  State<IdeasPage> createState() => _IdeasPageState();
}

class _IdeasPageState extends State<IdeasPage> with McHold<IdeasPage> {
  @override
  String get mcHold => 'fun';

  String sec = 'ideas', tab = 'top', cat = '';
  List<Map<String, dynamic>> list = [];
  Map mine = {};
  bool loaded = false, denied = false, busy = false;
  final open = <String>{};
  List<Map<String, dynamic>> cm = [];
  bool cmLoaded = false, cmDenied = false;
  Map user = {};

  Auth get a => Auth.instance;
  bool get _sample => widget.sample != null;

  @override
  void initState() {
    super.initState();
    if (_sample) {
      list = widget.sample!;
      loaded = true;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final v = await a.getAs(
        'ideas',
        query: {'orderBy': '"at"', 'limitToLast': '300'},
      );
      list = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map &&
                '${(e.value as Map)['t'] ?? ''}'.isNotEmpty &&
                ideaStatus.containsKey((e.value as Map)['st']))
              {...Map<String, dynamic>.from(e.value), 'id': e.key},
      ];
      denied = false;
    } catch (_) {
      denied = true;
    }
    try {
      final m = await a.getAs('ideaMine/${a.uid}');
      mine = m is Map ? Map.from(m) : {};
    } catch (_) {}
    try {
      final u = await a.getAs('users/${a.uid}');
      if (u is Map) user = u;
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
  }

  Future<void> _loadCm() async {
    try {
      final v = await a.getAs(
        'complaints/${a.uid}',
        query: {'orderBy': '"at"', 'limitToLast': '50'},
      );
      cm = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map)
              {...Map<String, dynamic>.from(e.value), 'id': e.key},
      ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
      cmDenied = false;
    } catch (_) {
      cmDenied = true;
    }
    if (mounted) setState(() => cmLoaded = true);
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  Future<void> _vote(Map<String, dynamic> x) async {
    if (busy || _sample) return;
    final id = '${x['id']}', on = mine[id] == null;
    setState(() => busy = true);
    final ok = await a.patchAs('', {
      'ideaVotes/$id/${a.uid}': on ? true : null,
      'ideaMine/${a.uid}/$id': on ? true : null,
      'ideas/$id/v': _n(x['v']) + (on ? 1 : -1),
    });
    if (ok) {
      x['v'] = _n(x['v']) + (on ? 1 : -1);
      on ? mine[id] = true : mine.remove(id);
    } else {
      _toast('ما انحسب صوتك، حاول مرة ثانية');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _delete(Map<String, dynamic> x) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('تحذف فكرتك؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (await a.putAs('ideas/${x['id']}', null)) {
      setState(() => list.removeWhere((y) => y['id'] == x['id']));
      _toast('انحذفت');
    } else {
      _toast('ما انحذفت');
    }
  }

  Future<int> _wait(String k, int ms) async {
    final p = await SharedPreferences.getInstance();
    final last = int.tryParse(p.getString('${k}_${a.uid}') ?? '') ?? 0;
    return max(0, ms - (DateTime.now().millisecondsSinceEpoch - last));
  }

  Future<void> _compose() async {
    final wait = await _wait('isp_idea_last', 600000);
    if (!mounted) return;
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => _IdeaSheet(list: list, wait: wait, user: user),
    );
    if (sent == true) {
      setState(() {
        tab = 'new';
        loaded = false;
      });
      _toast('انرسلت فكرتك، خلي أصدقائك يصوتون عليها');
      _load();
    }
  }

  Future<void> _cmCompose() async {
    final wait = await _wait('isp_cm_last', 300000);
    if (!mounted) return;
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => _ComplaintSheet(wait: wait, user: user),
    );
    if (sent == true) {
      _toast('وصل بلاغك للإدارة، شكراً لك');
      _loadCm();
    }
  }

  static const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    floatingActionButton: FloatingActionButton(
      backgroundColor: _gold,
      foregroundColor: _ink,
      tooltip: sec == 'cmp' ? 'بلّغ عن مشكلة' : 'عندي فكرة',
      onPressed: sec == 'cmp' ? _cmCompose : _compose,
      child: const AkIcon(Icons.add),
    ),
    body: RefreshIndicator(
      onRefresh: _sample ? () async {} : (sec == 'cmp' ? _loadCm : _load),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 90),
        children: [
          _top(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: sec == 'cmp' ? _cmView() : _ideasView(),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _top() {
    final pad = MediaQuery.paddingOf(context).top;
    final cmp = sec == 'cmp';
    Widget seg(String v, String l, IconData ic) => Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => sec = v);
          if (sec == 'cmp' && !cmLoaded && !_sample) _loadCm();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            color: sec == v ? _gold : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AkIcon(ic, size: 16, color: sec == v ? _ink : Colors.white70),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  l,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: sec == v ? _ink : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(8, pad + 6, 12, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _Rays())),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  Expanded(
                    child: Text(
                      cmp ? 'الشكاوي والمشاكل' : 'صندوق الأفكار',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _gold,
                        boxShadow: [
                          BoxShadow(
                            color: _gold.withValues(alpha: .6),
                            blurRadius: 22,
                          ),
                        ],
                      ),
                      child: Icon(
                        cmp ? Icons.support : Icons.lightbulb,
                        color: _ink,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cmp
                                ? 'شفت خطأ أو عندك مشكلة بالتطبيق؟'
                                : 'عندك فكرة تخلي التطبيق أحلى؟',
                            style: const TextStyle(
                              color: _gold,
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cmp
                                ? 'اكتبها وأرفق صورة اذا تحب، والإدارة تشوفها وترد عليك هنا.'
                                : 'اقترحها، والطلاب يصوتون، والأفكار الأكثر تصويت تنضاف. وصاحب الفكرة ياخذ 100 نقطة.',
                            style: const TextStyle(
                              color: Colors.white70,
                              height: 1.5,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: _ink,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    onPressed: cmp ? _cmCompose : _compose,
                    icon: const AkIcon(Icons.add),
                    label: Text(
                      cmp ? 'بلّغ عن مشكلة' : 'عندي فكرة',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                margin: const EdgeInsetsDirectional.only(start: 4),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  children: [
                    seg('ideas', 'أفكار', Icons.lightbulb_outline),
                    seg('cmp', 'شكاوي ومشاكل', Icons.support_outlined),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String l, bool on, VoidCallback tap, {IconData? ic, Color? c}) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: Material(
          color: on ? _ink : Colors.white,
          shape: StadiumBorder(
            side: BorderSide(color: on ? _ink : AppColors.border),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ic != null) ...[
                    AkIcon(
                      ic,
                      size: 16,
                      color: on ? _gold : (c ?? AppColors.green),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    l,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: on ? Colors.white : AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _pill(String t, IconData ic, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: c.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkIcon(ic, size: 13, color: c),
        const SizedBox(width: 3),
        Text(
          t,
          style: TextStyle(
            fontSize: 11.5,
            color: c,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _reply(String r) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.copperLight,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            AkIcon(Icons.campaign_outlined, size: 16, color: AppColors.copper),
            SizedBox(width: 4),
            Text(
              'رد الإدارة',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.copper,
              ),
            ),
          ],
        ),
        Text(r),
      ],
    ),
  );

  List<Widget> _ideasView() {
    if (!loaded) {
      return const [
        Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (denied) {
      return const [
        Padding(
          padding: EdgeInsets.all(30),
          child: Text(
            'صندوق الأفكار بعده ما مفعل، أو ماكو نت.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      ];
    }
    int count(String st) => list.where((x) => x['st'] == st).length;
    final shown = ideasForTab(list, tab, cat);
    final crown = tab == 'top' && shown.isNotEmpty && _n(shown.first['v']) > 0
        ? shown.first['id']
        : null;
    return [
      Row(
        children: [
          for (final (i, s) in [
            ('${list.length}', 'فكرة', Icons.lightbulb_outline),
            ('${count('doing')}', 'قيد التنفيذ', Icons.construction),
            ('${count('done')}', 'انضافت', Icons.verified_outlined),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: i == 0 ? AppColors.copperLight : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Icon(
                      s.$3,
                      size: 18,
                      color: i == 0 ? AppColors.copper : AppColors.green,
                    ),
                    Text(
                      s.$1,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                      ),
                    ),
                    Text(
                      s.$2,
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
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 36,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final t in _tabs)
                _chip(
                  t.$2,
                  tab == t.$1,
                  () => setState(() => tab = t.$1),
                  ic: t.$3,
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 36,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip('الكل', cat.isEmpty, () => setState(() => cat = '')),
              for (final e in ideaCats.entries)
                _chip(
                  e.value.$1,
                  cat == e.key,
                  () => setState(() => cat = e.key),
                  ic: e.value.$2,
                  c: e.value.$3,
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.all(30),
          child: Text(
            tab == 'done'
                ? 'بعد ما انضافت أفكار'
                : tab == 'doing'
                ? 'ماكو أفكار قيد التنفيذ هسه'
                : 'بعد ماكو أفكار هنا. كون أول واحد يقترح.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
        ),
      for (final x in shown.take(120)) _card(x, x['id'] == crown),
    ];
  }

  Widget _card(Map<String, dynamic> x, bool crown) {
    final c = ideaCats[x['c']] ?? ideaCats['other']!, st = ideaStatus[x['st']]!;
    final id = '${x['id']}',
        voted = mine[id] != null,
        isMine = x['by'] == a.uid;
    final d = '${x['d'] ?? ''}',
        long = d.length > 140,
        closed = x['st'] == 'done' || x['st'] == 'no';
    final r = '${x['r'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: crown ? _gold : AppColors.border,
          width: crown ? 2.5 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0E3522),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: closed || busy ? null : () => _vote(x),
            child: Container(
              width: 56,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                gradient: voted
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [AppColors.green, _ink],
                      )
                    : null,
                color: voted ? null : AppColors.greenLight,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                children: [
                  Icon(
                    voted ? Icons.favorite : Icons.keyboard_arrow_up,
                    color: voted ? _gold : AppColors.green,
                  ),
                  Text(
                    '${_n(x['v'])}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      color: voted ? Colors.white : _ink,
                    ),
                  ),
                  Text(
                    voted ? 'صوتك' : 'صوّت',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: voted ? Colors.white70 : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    _pill(c.$1, c.$2, c.$3),
                    _pill(st.$1, st.$2, st.$3),
                    if (crown)
                      _pill(
                        'الأولى',
                        Icons.workspace_premium,
                        AppColors.copper,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${x['t']}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                if (d.isNotEmpty) ...[
                  Text(
                    d,
                    maxLines: long && !open.contains(id) ? 3 : null,
                    overflow: long && !open.contains(id)
                        ? TextOverflow.ellipsis
                        : null,
                    style: const TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                  if (long)
                    GestureDetector(
                      onTap: () => setState(
                        () =>
                            open.contains(id) ? open.remove(id) : open.add(id),
                      ),
                      child: Text(
                        open.contains(id) ? 'أقل' : 'اقرا أكثر',
                        style: const TextStyle(
                          color: AppColors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'فكرة ${x['n'] ?? 'طالب'} · ${ago(x['at'])}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    if (isMine)
                      const Text(
                        'فكرتك',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.green,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    if (isMine && x['st'] == 'new')
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'احذف',
                        onPressed: () => _delete(x),
                        icon: const AkIcon(Icons.delete_outline, size: 19),
                      ),
                  ],
                ),
                if (r.isNotEmpty) _reply(r),
                if (x['st'] == 'done')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '🎉 انضافت للتطبيق، شكراً ${x['n'] ?? ''}!',
                      style: const TextStyle(
                        color: Color(0xFF16A34A),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _cmView() {
    final out = <Widget>[];
    if (!cmLoaded) {
      return [...out, const Center(child: CircularProgressIndicator())];
    }
    if (cmDenied) {
      return [
        ...out,
        const Text(
          'البلاغات بعدها ما مفعلة، أو ماكو نت.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
      ];
    }
    if (cm.isEmpty) {
      return [
        ...out,
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'ما بلّغت عن شي لحد الحين',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      ];
    }
    return [
      ...out,
      const Text(
        'بلاغاتي',
        style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.green),
      ),
      const SizedBox(height: 6),
      for (final x in cm)
        () {
          final k = _cmKinds[x['k']] ?? _cmKinds['problem']!,
              st = _cmStatus[x['st']] ?? _cmStatus['new']!;
          final img = '${x['img'] ?? ''}',
              r = '${x['r'] ?? ''}',
              ph = '${x['ph'] ?? ''}';
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 4,
                  children: [
                    _pill(k.$1, k.$2, k.$3),
                    _pill(st.$1, st.$2, st.$3),
                  ],
                ),
                const SizedBox(height: 6),
                Text('${x['t'] ?? ''}'),
                if (img.startsWith('data:image/'))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        height: 160,
                        child: NetImage(img, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  '${ago(x['at'])}${ph.isNotEmpty ? ' · رقمك: $ph' : ''}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                if (r.isNotEmpty) _reply(r),
              ],
            ),
          );
        }(),
    ];
  }
}

InputDecoration _deco(String hint) => InputDecoration(
  hintText: hint,
  filled: true,
  fillColor: AppColors.card,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.border),
  ),
);

Widget _label(String t) => Padding(
  padding: const EdgeInsets.only(top: 12, bottom: 6),
  child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
);

Widget _sheetHead(BuildContext context, String t) => Row(
  children: [
    Expanded(
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: AppColors.green,
        ),
      ),
    ),
    IconButton(
      onPressed: () => Navigator.pop(context),
      icon: const AkIcon(Icons.close),
    ),
  ],
);

class _IdeaSheet extends StatefulWidget {
  final List<Map<String, dynamic>> list;
  final int wait;
  final Map user;
  const _IdeaSheet({
    required this.list,
    required this.wait,
    required this.user,
  });

  @override
  State<_IdeaSheet> createState() => _IdeaSheetState();
}

class _IdeaSheetState extends State<_IdeaSheet> {
  final t = TextEditingController(), d = TextEditingController();
  String c = '';
  bool busy = false;
  List<Map<String, dynamic>> sim = [];

  @override
  void dispose() {
    t.dispose();
    d.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _send() async {
    final tt = t.text.trim(), dd = d.text.trim();
    if (tt.length < 5) return _toast('اكتب الفكرة بجملة أوضح');
    if (c.isEmpty) return _toast('اختار الفكرة تخص شنو');
    if (ventCheck('$tt\n$dd').kind != null) {
      return _toast('بالفكرة كلمات ما تنفع، عدلها');
    }
    final a = Auth.instance;
    setState(() => busy = true);
    var n = '${widget.user['fullName'] ?? ''}'.trim().split(' ').first;
    if (n.isEmpty) n = 'طالب';
    if (n.length > 30) n = n.substring(0, 30);
    final o = <String, dynamic>{
      't': tt.length > 80 ? tt.substring(0, 80) : tt,
      'c': c,
      'by': a.uid,
      'n': n,
      'st': 'new',
      'v': 0,
      'at': _sv,
    };
    if (dd.isNotEmpty) o['d'] = dd.length > 400 ? dd.substring(0, 400) : dd;
    final ok = await a.patchAs('', {
      'ideas/${_newId()}': o,
      'ideaLast/${a.uid}': _sv,
    });
    if (!mounted) return;
    if (ok) {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        'isp_idea_last_${a.uid}',
        '${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) Navigator.pop(context, true);
    } else {
      setState(() => busy = false);
      _toast('ما انرسلت. يمكن اقترحت قبل أقل من 10 دقايق، أو ماكو نت');
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      18,
      14,
      18,
      18 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHead(context, 'فكرتك'),
          _label('شنو الفكرة باختصار؟ *'),
          TextField(
            controller: t,
            maxLength: 80,
            decoration: _deco('مثلاً: وضع ليلي لصفحة الملازم'),
            onChanged: (v) =>
                setState(() => sim = similarIdeas(v, widget.list)),
          ),
          if (sim.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.copperLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'أكو أفكار تشبهها، صوّت عليها بدل ما تكررها:',
                    style: TextStyle(fontSize: 12.5, color: AppColors.copper),
                  ),
                  for (final x in sim)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${x['t']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '${_n(x['v'])} صوت',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          _label('تخص شنو؟ *'),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final e in ideaCats.entries)
                ChoiceChip(
                  selected: c == e.key,
                  showCheckmark: false,
                  avatar: Icon(e.value.$2, size: 16, color: e.value.$3),
                  label: Text(e.value.$1),
                  onSelected: (_) => setState(() => c = e.key),
                ),
            ],
          ),
          _label('اشرحها أكثر (اختياري)'),
          TextField(
            controller: d,
            maxLength: 400,
            maxLines: 4,
            decoration: _deco('شلون تشتغل؟ وليش تفيد الطلاب؟'),
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: busy || widget.wait > 0 ? null : _send,
            icon: const AkIcon(Icons.send),
            label: Text(
              widget.wait > 0
                  ? 'تكدر تقترح بعد ${(widget.wait / 60000).ceil()} دقيقة'
                  : 'أرسل الفكرة',
            ),
          ),
        ],
      ),
    ),
  );
}

class _ComplaintSheet extends StatefulWidget {
  final int wait;
  final Map user;
  const _ComplaintSheet({required this.wait, required this.user});

  @override
  State<_ComplaintSheet> createState() => _ComplaintSheetState();
}

class _ComplaintSheetState extends State<_ComplaintSheet> {
  final t = TextEditingController(), ph = TextEditingController();
  String k = 'bug', img = '';
  bool busy = false;

  @override
  void dispose() {
    t.dispose();
    ph.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  /// A JPEG of at most ~110 KB as a data URL, like the website.
  Future<void> _pick() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f == null) return;
      final out = shrinkToJpeg(await f.readAsBytes());
      if (out == null) throw 'big';
      setState(() => img = out);
    } catch (_) {
      _toast('ما كدرت أجهز الصورة، جرب صورة ثانية');
    }
  }

  Future<void> _send() async {
    final tt = t.text.trim(), p = ph.text.replaceAll(RegExp(r'[^\d+]'), '');
    if (tt.length < 10) {
      return _toast('اكتب المشكلة بجملة أوضح (10 حروف على الأقل)');
    }
    if (p.isNotEmpty && (p.length < 9 || p.length > 16)) {
      return _toast('رقم الهاتف مو صحيح، صححه أو شيله');
    }
    final a = Auth.instance, u = widget.user;
    String cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
    final o = <String, dynamic>{
      'uid': a.uid,
      'k': k,
      't': cut(tt, 1000),
      'st': 'new',
      'at': _sv,
      'n': cut('${u['fullName'] ?? 'طالب'}', 80),
      's': cut('${u['studentNumber'] ?? ''}', 12),
      'ver': 'flutter',
      'view': 'ideas',
      'dev': cut('تطبيق فلاتر · ${Theme.of(context).platform.name}', 160),
    };
    if (p.isNotEmpty) o['ph'] = p;
    if (img.isNotEmpty) o['img'] = img;
    setState(() => busy = true);
    final ok = await a.patchAs('', {
      'complaints/${a.uid}/${_newId()}': o,
      'complaintLast/${a.uid}': _sv,
    });
    if (!mounted) return;
    if (ok) {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        'isp_cm_last_${a.uid}',
        '${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) Navigator.pop(context, true);
    } else {
      setState(() => busy = false);
      _toast('ما انرسل. يمكن بلّغت قبل أقل من 5 دقايق، أو ماكو نت');
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      18,
      14,
      18,
      18 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetHead(context, 'بلّغ عن مشكلة'),
          _label('شنو نوع البلاغ؟ *'),
          Wrap(
            spacing: 6,
            children: [
              for (final e in _cmKinds.entries)
                ChoiceChip(
                  selected: k == e.key,
                  showCheckmark: false,
                  avatar: Icon(e.value.$2, size: 16, color: e.value.$3),
                  label: Text(e.value.$1),
                  onSelected: (_) => setState(() => k = e.key),
                ),
            ],
          ),
          _label('اكتب المشكلة بالتفصيل *'),
          TextField(
            controller: t,
            maxLength: 1000,
            maxLines: 5,
            decoration: _deco(
              'شنو صار؟ بأي صفحة؟ شنو ضغطت؟ كل ما كتبت أكثر نكدر نحلها أسرع.',
            ),
          ),
          _label('صورة توضيحية (اختياري)'),
          if (img.isNotEmpty)
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 140,
                    width: double.infinity,
                    child: NetImage(img, fit: BoxFit.contain),
                  ),
                ),
                Positioned(
                  top: 4,
                  left: 4,
                  child: IconButton.filledTonal(
                    onPressed: () => setState(() => img = ''),
                    icon: const AkIcon(Icons.close),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('أرفق صورة من الكاليري'),
            ),
          _label('رقم هاتف للتواصل (اختياري)'),
          TextField(
            controller: ph,
            maxLength: 16,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: _deco('07xxxxxxxxx'),
          ),
          const Text(
            'اذا تحب نتواصل وياك أو نستفسر أكثر اكتب رقمك. وتوصل وياها بياناتك بالتطبيق (الاسم ورقم الطالب) حتى نكدر نحل المشكلة.',
            style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.green,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: busy || widget.wait > 0 ? null : _send,
            icon: const AkIcon(Icons.send),
            label: Text(
              widget.wait > 0
                  ? 'تكدر تبلّغ بعد ${(widget.wait / 60000).ceil()} دقيقة'
                  : 'أرسل البلاغ',
            ),
          ),
        ],
      ),
    ),
  );
}

class _Rays extends CustomPainter {
  const _Rays();

  @override
  void paint(Canvas c, Size s) {
    final o = Offset(s.width * .86, s.height * .32);
    final p = Paint()
      ..color = const Color(0xFFE9C987).withValues(alpha: .07)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i * 3.14159 / 6;
      c.drawLine(
        o + Offset(cos(a), sin(a)) * 50,
        o + Offset(cos(a), sin(a)) * 110,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
