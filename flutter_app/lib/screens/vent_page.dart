import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/vent_filter.dart';
import '../widgets/common.dart';
import '../widgets/mascot.dart';

// فضفضة, the website's js/vent.js: students write what weighs on them with
// no name and no governorate; others answer with a hug, strength or a prayer,
// a ready-made kind reply or a short one of their own. Every text goes
// through the website's word filter first: rude words are refused and
// reported (ventAlerts); a post that sounds like the student may hurt
// themselves goes through with a kind word, and the admin is told.
// Who wrote what is kept apart (ventOwners), readable by the admin only.
// Deleting others' posts as a moderator stays on the website.

const ventMoods = {
  'sad': (
    'حزين',
    Icons.water_drop_outlined,
    Color(0xFF3B82F6),
    Color(0xFF6366F1),
  ),
  'worry': (
    'قلقان',
    Icons.thunderstorm_outlined,
    Color(0xFF8B5CF6),
    Color(0xFFD946EF),
  ),
  'tired': ('تعبان', Icons.battery_1_bar, Color(0xFF64748B), Color(0xFF334155)),
  'upset': (
    'متضايق',
    Icons.local_fire_department_outlined,
    Color(0xFFF43F5E),
    Color(0xFFF97316),
  ),
  'lost': (
    'ضايع',
    Icons.explore_outlined,
    Color(0xFFF59E0B),
    Color(0xFFEA580C),
  ),
  'hope': (
    'متفائل',
    Icons.wb_sunny_outlined,
    Color(0xFF10B981),
    Color(0xFF0D9488),
  ),
};
const _reacts = {
  'hug': ('حضن', Icons.volunteer_activism_outlined, 'حضنته'),
  'power': ('قوة', Icons.bolt, 'نطيته قوة'),
  'pray': ('دعاء', Icons.auto_awesome, 'دعيتله'),
};
const ventKind = {
  's': (
    'دعم',
    Icons.favorite_border,
    Color(0xFFEC4899),
    [
      'انت مو وحدك، كلنا وياك',
      'اللي تحس بيه طبيعي، لا تلوم نفسك',
      'فخور بيك لأنك حچيت',
      'قلبي وياك، خذ نفس عميق',
    ],
  ),
  'm': (
    'تحفيز',
    Icons.rocket_launch_outlined,
    Color(0xFFF59E0B),
    [
      'هاي الفترة راح تعدي وتصير ذكرى',
      'انت أقوى مما تتصور',
      'خطوة صغيرة اليوم تكفي',
      'تعبك ما راح يروح هدر',
      'راح تنجح وتتذكر هاليوم وتضحك',
    ],
  ),
  'd': (
    'دعاء',
    Icons.nightlight_outlined,
    Color(0xFF10B981),
    [
      'الله يفرجها عليك ويريح قلبك',
      'دعيتلك من قلبي',
      'الله يوفقك وينجحك',
      'ربي يكتبلك الخير وين ما كان',
    ],
  ),
};
const _cheer = [
  'خففت عن قلبك، وهذا شي شجاع',
  'الكلام اللي يطلع يخف ثقله',
  'انت مو وحدك، راح تشوف',
  'محد يعرف منو انت، بس الكل يحس بيك',
];
const _sv = {'.sv': 'timestamp'};

/// A ready-made reply key like "m3" to its group and text.
(String, IconData, Color, String)? ventPreset(Object? k) {
  final s = '${k ?? ''}';
  if (s.length < 2) return null;
  final g = ventKind[s[0]];
  final i = int.tryParse(s.substring(1));
  if (g == null || i == null || i < 1 || i > g.$4.length) return null;
  return (g.$1, g.$2, g.$3, g.$4[i - 1]);
}

num _n(Object? v) => v is num ? v : 0;

String _agoShort(Object? t) {
  final m = max(
    0,
    ((DateTime.now().millisecondsSinceEpoch - _n(t)) / 60000).round(),
  );
  return m < 1
      ? 'هسه'
      : m < 60
      ? '$m د'
      : m < 1440
      ? '${(m / 60).round()} س'
      : '${(m / 1440).round()} ي';
}

String _ago(Object? t) {
  final m = max(
    0,
    ((DateTime.now().millisecondsSinceEpoch - _n(t)) / 60000).round(),
  );
  return m < 1
      ? 'هسه'
      : m < 60
      ? 'قبل $m دقيقة'
      : m < 1440
      ? 'قبل ${(m / 60).round()} ساعة'
      : 'قبل ${(m / 1440).round()} يوم';
}

String _newKey() {
  final r = Random();
  return DateTime.now().millisecondsSinceEpoch.toRadixString(36) +
      List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join();
}

/// The feed a tab shows (website: _vtVisible).
List<Map<String, dynamic>> ventVisible(
  List<Map<String, dynamic>> posts,
  Map count,
  String tab,
  String mood,
  List<String> mine,
) {
  Map c(Map p) => count[p['id']] is Map ? count[p['id']] as Map : const {};
  if (tab == 'mine') return posts.where((p) => mine.contains(p['id'])).toList();
  var l = posts.where((p) => _n(c(p)['rep']) < 3).toList();
  if (mood.isNotEmpty) l = l.where((p) => p['m'] == mood).toList();
  if (tab == 'need') {
    l = [
      ...l.where((p) => _n(c(p)['rc']) == 0),
      ...l.where((p) => _n(c(p)['rc']) > 0),
    ];
  }
  return l;
}

class VentPage extends StatefulWidget {
  final List<Map<String, dynamic>>? sample;
  const VentPage({super.key, this.sample});

  @override
  State<VentPage> createState() => _VentPageState();
}

class _VentPageState extends State<VentPage> with McHold<VentPage> {
  @override
  String get mcHold => 'fun';

  List<Map<String, dynamic>> posts = [];
  Map count = {};
  String tab = 'new', mood = '';
  bool loaded = false, denied = false, banned = false, filter = false;
  List<String> mine = [];
  Map<String, dynamic> reacted = {};

  Auth get a => Auth.instance;
  bool get _sample => widget.sample != null;

  @override
  void initState() {
    super.initState();
    if (_sample) {
      posts = widget.sample!;
      loaded = true;
    } else {
      _local().then((_) => _load());
    }
  }

  Future<void> _local() async {
    final p = await SharedPreferences.getInstance();
    try {
      final m = jsonDecode(p.getString('isp_vent_mine_${a.uid}') ?? '[]');
      if (m is List) mine = [for (final x in m) '$x'];
      final r = jsonDecode(p.getString('isp_vent_react_${a.uid}') ?? '{}');
      if (r is Map) reacted = Map<String, dynamic>.from(r);
    } catch (_) {}
  }

  Future<void> _saveLocal(String k, Object v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('isp_vent_${k}_${a.uid}', jsonEncode(v));
  }

  Future<void> _load() async {
    try {
      final v = await a.getAs(
        'vent',
        query: {'orderBy': '"at"', 'limitToLast': '120'},
      );
      posts = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map &&
                '${(e.value as Map)['tx'] ?? ''}'.isNotEmpty &&
                ventMoods.containsKey((e.value as Map)['m']))
              {...Map<String, dynamic>.from(e.value), 'id': e.key},
      ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
      denied = false;
    } catch (_) {
      denied = true;
    }
    try {
      final c = await a.getAs('ventCount');
      count = c is Map ? c : {};
    } catch (_) {}
    try {
      banned = await a.getAs('ventBan/${a.uid}') == true;
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
  }

  void _toast(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  Map _c(String id) => count[id] is Map ? count[id] as Map : const {};

  void _alert(
    String tx,
    ({String? kind, List<String> words, bool danger}) r,
    String where,
  ) {
    a.putAs('ventAlerts/${_newKey()}', {
      'u': a.uid,
      'tx': tx.length > 500 ? tx.substring(0, 500) : tx,
      'kind': r.danger && r.kind == null ? 'danger' : r.kind,
      'w': () {
        final w = r.words.join('، ');
        return w.length > 120 ? w.substring(0, 120) : w;
      }(),
      'where': where,
      'at': _sv,
    });
  }

  Future<void> _modal(
    IconData ic,
    Color c,
    String title,
    String text, {
    String note = '',
    String ok = 'تمام',
  }) => showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: AkIcon(ic, color: c, size: 40),
      title: Text(title, textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.6),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              note,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
          ],
        ],
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.green),
          onPressed: () => Navigator.pop(ctx),
          child: Text(ok),
        ),
      ],
    ),
  );

  Future<void> _warn() => _modal(
    Icons.gpp_maybe_outlined,
    AppColors.red,
    'كلامك بيه ألفاظ ما تنفع',
    'الفضفضة مكان آمن للكل، فما نقبل سب ولا شتم ولا كلام خادش. عدّل كلامك وفضفض براحتك.',
    note: 'تكرار الكلام المسيء يوقف الكتابة من حسابك.',
    ok: 'تمام، راح أعدله',
  );

  Future<void> _write() async {
    final p = await SharedPreferences.getInstance();
    final last = int.tryParse(p.getString('isp_vent_last_${a.uid}') ?? '') ?? 0;
    final wait = max(
      0,
      300000 - (DateTime.now().millisecondsSinceEpoch - last),
    );
    if (!mounted) return;
    final out = await showModalBottomSheet<({String tx, String m})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      builder: (_) => _Composer(wait: wait),
    );
    if (out == null) return;
    final r = ventCheck(out.tx);
    if (r.kind != null) {
      _alert(out.tx, r, 'post');
      await _warn();
      return;
    }
    final id = _newKey();
    final ok = await a.patchAs('', {
      'vent/$id': {'tx': out.tx, 'm': out.m, 'at': _sv},
      'ventOwners/$id': a.uid,
      'ventLast/${a.uid}': _sv,
    });
    if (!ok) {
      _toast('ما انرسل. يمكن كتبت قبل أقل من 5 دقايق، أو ماكو نت');
      return;
    }
    mine = [id, ...mine].take(50).toList();
    await _saveLocal('mine', mine);
    await p.setString(
      'isp_vent_last_${a.uid}',
      '${DateTime.now().millisecondsSinceEpoch}',
    );
    if (r.danger) _alert(out.tx, r, 'post');
    setState(() {
      tab = 'new';
      posts.insert(0, {
        'id': id,
        'tx': out.tx,
        'm': out.m,
        'at': DateTime.now().millisecondsSinceEpoch,
      });
    });
    if (!mounted) return;
    if (r.danger) {
      await _modal(
        Icons.volunteer_activism,
        const Color(0xFFEC4899),
        'احنا وياك',
        'كلامك وصل، والطلاب راح يدعمونك. بس إذا تفكر تأذي نفسك، احچي هسه ويا شخص تثق بيه: أهلك، صديق، مدرسك، أو طبيب.',
        note: 'انت مهم، ووجودك يفرق. هاي الفترة تعدي.',
        ok: 'شكراً',
      );
    } else {
      await _modal(
        Icons.edit_note,
        AppColors.green,
        _cheer[Random().nextInt(_cheer.length)],
        'فضفضتك طلعت بدون اسم. ارجع بعدين وشوف الردود بـ "فضفضاتي".',
      );
    }
  }

  Future<void> _react(String pid, String k) async {
    if (reacted[pid] != null) return;
    setState(() => reacted[pid] = k);
    _saveLocal('react', reacted);
    _toast(_reacts[k]!.$3);
    final cur = _n(_c(pid)[k]);
    final ok = await a.patchAs('', {
      'ventReactOwners/$pid/${a.uid}': k,
      'ventCount/$pid/$k': cur + 1,
    });
    if (ok && mounted) {
      setState(() => count[pid] = {..._c(pid), k: cur + 1});
    }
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
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('إي'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _more(String pid) async {
    if (mine.contains(pid)) {
      if (!await _confirm('تحذف فضفضتك؟')) return;
      if (await a.patchAs('', {'vent/$pid': null, 'ventOwners/$pid': null})) {
        mine.remove(pid);
        _saveLocal('mine', mine);
        setState(() => posts.removeWhere((p) => p['id'] == pid));
        _toast('انحذفت');
      } else {
        _toast('ما انحذفت');
      }
      return;
    }
    if (!await _confirm(
      'تبلّغ عن هاي الفضفضة؟ إذا وصلها 3 تبليغات تختفي، والإدارة تراجعها.',
    )) {
      return;
    }
    final cur = _n(_c(pid)['rep']);
    if (await a.patchAs('', {
      'ventReports/$pid/${a.uid}': true,
      'ventCount/$pid/rep': cur + 1,
    })) {
      setState(() => count[pid] = {..._c(pid), 'rep': cur + 1});
      _toast('وصل تبليغك، شكراً');
    } else {
      _toast('بلّغت عنها قبل');
    }
  }

  void _openReplies(Map<String, dynamic> p) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bg,
    builder: (_) => _Replies(
      post: p,
      mine: mine.contains(p['id']),
      banned: banned,
      count: () => _n(_c('${p['id']}')['rc']),
      onSent: () => setState(
        () => count[p['id']] = {
          ..._c('${p['id']}'),
          'rc': _n(_c('${p['id']}')['rc']) + 1,
        },
      ),
      onBad: (tx, r) async {
        _alert(tx, r, 'reply');
        await _warn();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final list = ventVisible(posts, count, tab, mood, mine);
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5F1),
      floatingActionButton: banned
          ? null
          : FloatingActionButton.extended(
              backgroundColor: _gold,
              foregroundColor: _ink,
              onPressed: _write,
              icon: const Icon(Icons.edit),
              label: const Text(
                'فضفض',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
      body: RefreshIndicator(
        onRefresh: _sample ? () async {} : _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 90),
          children: [
            _top(list.length),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (filter || mood.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            ChoiceChip(
                              label: const Text('الكل'),
                              selected: mood.isEmpty,
                              showCheckmark: false,
                              onSelected: (_) => setState(() => mood = ''),
                            ),
                            for (final e in ventMoods.entries)
                              ChoiceChip(
                                label: Text(e.value.$1),
                                avatar: Icon(
                                  e.value.$2,
                                  size: 16,
                                  color: e.value.$3,
                                ),
                                selected: mood == e.key,
                                showCheckmark: false,
                                onSelected: (_) => setState(() => mood = e.key),
                              ),
                          ],
                        ),
                      ],
                      if (banned)
                        Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.alertBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'ما تكدر تكتب بالفضفضة. انمنعت الكتابة من حسابك بسبب كلام مسيء. تكدر تقرا وتدعم الباقين.',
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (!loaded)
                        const Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (denied)
                        const Text(
                          'الفضفضة بعدها ما مفعلة، أو ماكو نت.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        )
                      else if (list.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(30),
                          child: Text(
                            tab == 'mine'
                                ? 'بعدك ما فضفضت. اضغط "فضفض"، محد يعرف منو انت.'
                                : 'ماكو فضفضات هنا بعد.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ),
                      for (final p in list.take(80)) _card(p),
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

  Widget _top(int n) {
    final pad = MediaQuery.paddingOf(context).top;
    Widget seg(String v, String l, IconData ic) => Expanded(
      child: GestureDetector(
        onTap: () => setState(() => tab = v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            color: tab == v ? _gold : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AkIcon(ic, size: 15, color: tab == v ? _ink : Colors.white70),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  l,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: tab == v ? _ink : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final on = filter || mood.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: EdgeInsets.fromLTRB(8, pad + 6, 12, 16),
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
          const Positioned.fill(child: CustomPaint(painter: _Stars())),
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
                  const Expanded(
                    child: Text(
                      'فضفضة',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'فلترة حسب الحالة',
                    isSelected: on,
                    style: IconButton.styleFrom(
                      backgroundColor: on
                          ? _gold
                          : Colors.white.withValues(alpha: .12),
                      foregroundColor: on ? _ink : _gold,
                    ),
                    onPressed: () => setState(() {
                      filter = !on;
                      if (!filter) mood = '';
                    }),
                    icon: const AkIcon(Icons.tune),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: .1),
                        border: Border.all(color: _gold, width: 2),
                      ),
                      child: const Icon(
                        Icons.masks_rounded,
                        color: _gold,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'قول اللي بقلبك',
                            style: TextStyle(
                              color: _gold,
                              fontWeight: FontWeight.w900,
                              fontSize: 18,
                            ),
                          ),
                          SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                Icons.visibility_off_outlined,
                                size: 14,
                                color: Colors.white70,
                              ),
                              SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  'بدون اسم وبدون محافظة، محد يعرف منو انت',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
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
                    seg('new', 'الأحدث', Icons.auto_awesome_outlined),
                    seg('need', 'محتاجين دعم', Icons.favorite_border),
                    seg('mine', 'فضفضاتي', Icons.person_outline),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final md = ventMoods[p['m']]!,
        id = '${p['id']}',
        c = _c(id),
        my = reacted[id];
    final rc = _n(c['rc']).toInt();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [md.$3.withValues(alpha: .09), Colors.white],
          stops: const [0, .45],
        ),
        borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(6),
          topEnd: Radius.circular(24),
          bottomEnd: Radius.circular(24),
          bottomStart: Radius.circular(24),
        ),
        border: Border.all(color: md.$3.withValues(alpha: .25)),
        boxShadow: [
          BoxShadow(
            color: md.$3.withValues(alpha: .08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [md.$3, md.$4]),
                ),
                child: Icon(md.$2, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'طالب ${md.$1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _ink,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _agoShort(p['at']),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              if (mine.contains(id))
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Text(
                    'فضفضتك',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF1C5B3A),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: mine.contains(id) ? 'حذف' : 'تبليغ',
                onPressed: () => _more(id),
                icon: const Icon(Icons.more_horiz),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '${p['tx']}',
              style: const TextStyle(
                fontSize: 15.5,
                height: 1.7,
                color: AppColors.text,
              ),
            ),
          ),
          Row(
            children: [
              for (final e in _reacts.entries)
                Tooltip(
                  message: e.value.$1,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: my != null ? null : () => _react(id, e.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            e.value.$2,
                            size: 20,
                            color: my == e.key ? md.$3 : AppColors.muted,
                          ),
                          if (_n(c[e.key]) > 0) ...[
                            const SizedBox(width: 3),
                            Text(
                              '${_n(c[e.key])}',
                              style: TextStyle(
                                color: my == e.key ? md.$3 : AppColors.muted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF1C5B3A),
                ),
                onPressed: () => _openReplies(p),
                icon: const AkIcon(Icons.chat_bubble_outline, size: 18),
                label: Text(
                  rc > 0 ? '$rc ${rc == 1 ? 'رد' : 'ردود'}' : 'ادعمه برد',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatefulWidget {
  final int wait;
  const _Composer({required this.wait});

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final tx = TextEditingController();
  String m = '';

  @override
  void dispose() {
    tx.dispose();
    super.dispose();
  }

  void _send() {
    final t = tx.text.trim().replaceAll(RegExp(r'\n{3,}'), '\n\n');
    if (m.isEmpty) return _toast('اختار شلون حاس');
    if (t.length < 3) return _toast('اكتب اللي بقلبك');
    Navigator.pop(context, (tx: t, m: m));
  }

  void _toast(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      18,
      16,
      18,
      18 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'شلون حاس هسه؟',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final e in ventMoods.entries)
              ChoiceChip(
                label: Text(e.value.$1),
                avatar: Icon(
                  e.value.$2,
                  size: 16,
                  color: m == e.key ? Colors.white : e.value.$3,
                ),
                selected: m == e.key,
                selectedColor: e.value.$3,
                labelStyle: TextStyle(color: m == e.key ? Colors.white : null),
                showCheckmark: false,
                onSelected: (_) => setState(() => m = e.key),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: tx,
          maxLength: 400,
          maxLines: 5,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'اكتب اللي بقلبك... محد راح يعرف منو انت',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        Row(
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            const Spacer(),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1C5B3A),
              ),
              onPressed: widget.wait > 0 ? null : _send,
              icon: const AkIcon(Icons.send),
              label: Text(
                widget.wait > 0
                    ? 'تكدر تفضفض بعد ${(widget.wait / 60000).ceil()} دقيقة'
                    : 'فضفض',
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Replies extends StatefulWidget {
  final Map<String, dynamic> post;
  final bool mine, banned;
  final num Function() count;
  final VoidCallback onSent;
  final Future<void> Function(
    String tx,
    ({String? kind, List<String> words, bool danger}) r,
  )
  onBad;
  const _Replies({
    required this.post,
    required this.mine,
    required this.banned,
    required this.count,
    required this.onSent,
    required this.onBad,
  });

  @override
  State<_Replies> createState() => _RepliesState();
}

class _RepliesState extends State<_Replies> {
  List<Map<String, dynamic>> list = [];
  bool loaded = false;
  final tx = TextEditingController();

  Auth get a => Auth.instance;
  String get pid => '${widget.post['id']}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    tx.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await a.getAs('ventReplies/$pid');
      list = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map)
              {...Map<String, dynamic>.from(e.value), 'id': e.key},
      ]..sort((x, y) => _n(x['at']).compareTo(_n(y['at'])));
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
  }

  void _toast(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _reply([String? k]) async {
    final body = <String, dynamic>{'at': _sv};
    if (k != null) {
      body['k'] = k;
    } else {
      final t = tx.text.trim();
      if (t.length < 2) return _toast('اكتب كلمة');
      final r = ventCheck(t);
      if (r.kind != null) return widget.onBad(t, r);
      body['tx'] = t;
    }
    final rid = _newKey();
    final ok = await a.patchAs('', {
      'ventReplies/$pid/$rid': body,
      'ventReplyOwners/$pid/$rid': a.uid,
      'ventLastR/${a.uid}': _sv,
      'ventCount/$pid/rc': widget.count() + 1,
    });
    if (!mounted) return;
    if (ok) {
      tx.clear();
      widget.onSent();
      setState(
        () => list.add({
          ...body,
          'id': rid,
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      );
      _toast('وصلت كلمتك، الله يجزيك خير');
    } else {
      _toast('على كيفك، انتظر ثواني بين كل رد');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post, md = ventMoods[p['m']]!;
    final groups = <String, int>{};
    for (final r in list) {
      if (ventPreset(r['k']) != null) {
        groups['${r['k']}'] = (groups['${r['k']}'] ?? 0) + 1;
      }
    }
    final keys = groups.keys.toList()
      ..sort((x, y) => groups[y]!.compareTo(groups[x]!));
    final written = list.where((r) => '${r['tx'] ?? ''}'.isNotEmpty).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (_, sc) => ListView(
        controller: sc,
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [md.$3, md.$4]),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(md.$2, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      'طالب ${md.$1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _ago(p['at']),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${p['tx']}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            list.isNotEmpty ? 'الطلاب ويا صاحب الفضفضة' : 'كون أول واحد يدعمه',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 8),
          if (!loaded) const Center(child: CircularProgressIndicator()),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in keys)
                () {
                  final pr = ventPreset(k)!;
                  return Chip(
                    avatar: Icon(pr.$2, size: 16, color: pr.$3),
                    label: Text(
                      groups[k]! > 1 ? '${pr.$4} ×${groups[k]}' : pr.$4,
                    ),
                    backgroundColor: pr.$3.withValues(alpha: .1),
                    side: BorderSide.none,
                  );
                }(),
            ],
          ),
          for (final r in written)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.format_quote, color: Color(0xFF1C5B3A)),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${r['tx']}')),
                  Text(
                    _ago(r['at']),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (widget.mine)
            const Text(
              'هاي فضفضتك. الردود توصلك هنا، ومحد يعرف منو انت.',
              style: TextStyle(color: AppColors.muted),
            )
          else if (!widget.banned) ...[
            const Text(
              'اختار كلمة تدعمه بيها',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            for (final g in ventKind.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Row(
                  children: [
                    Icon(g.value.$2, size: 17, color: g.value.$3),
                    const SizedBox(width: 4),
                    Text(
                      g.value.$1,
                      style: TextStyle(
                        color: g.value.$3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < g.value.$4.length; i++)
                    ActionChip(
                      label: Text(g.value.$4[i]),
                      side: BorderSide(color: g.value.$3.withValues(alpha: .4)),
                      onPressed: () => _reply('${g.key}${i + 1}'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            const Text(
              'أو اكتب كلمة طيبة',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tx,
                    maxLength: 200,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'كلمة حلوة تفرق وياه...',
                      counterText: '',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF1C5B3A),
                  ),
                  tooltip: 'إرسال',
                  onPressed: () => _reply(),
                  icon: const AkIcon(Icons.send),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

const _ink = Color(0xFF0E3522), _gold = Color(0xFFE9C987);

class _Stars extends CustomPainter {
  const _Stars();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: .35);
    for (var i = 0; i < 22; i++) {
      c.drawCircle(
        Offset(
          s.width * ((i * 41) % 100) / 100,
          s.height * ((i * 29) % 100) / 100,
        ),
        i % 4 == 0 ? 1.8 : 1,
        p,
      );
    }
    final m = Offset(s.width * .5, s.height * .12);
    c.drawCircle(m, 16, Paint()..color = const Color(0x33E9C987));
    c.drawCircle(
      m + const Offset(6, -4),
      14,
      Paint()..color = const Color(0xFF0E3522),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
