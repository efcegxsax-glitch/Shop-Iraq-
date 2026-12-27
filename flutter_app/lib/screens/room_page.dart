import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/room_earn.dart';
import '../data/auth.dart';
import '../data/one_timer.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../data/study_clock.dart';
import '../widgets/anime.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import 'chat_pages.dart' show filterBadWords;
import '../widgets/mascot.dart';

/// غرفتنا (js/sroom.js + js/room3d.js): study together in a shared room. A
/// student opens a room with a name and a short code, friends join by the
/// code or an invite, and everybody sits at a desk as a cute anime character.
/// Tap a character and it gets annoyed, hold it and it gets happy; a shake
/// shakes the room (papers fly) on every phone. A shared focus timer (25/5)
/// runs on the board. The more a student studies in rooms, the more
/// characters open up. The website draws the room in 3D (WebGL); here it is
/// painted in 2D with the same characters, desks, reactions and timer.
///
/// rmRooms/{rid}/meta {host, title, at, pm?} · members/{uid} {n, c, s, st, at,
/// m, j, y?} · kicked/{uid} · ev/{id} {u, t, at, to?} · chat/{id} {u, m, at};
/// rmInvites/{uid}/{rid} {from, fn, t, at}; rmMe/{uid} {min, c}.

const rmMax = 8, rmGone = 120000, rmFocus = 25, rmBreak = 5, rmIdle = 240000;
const _heart = Duration(seconds: 25);

final _rnd = math.Random();

/// A 6-letter room code without look-alike letters.
String rmCode([math.Random? r]) {
  const a = 'abcdefghjkmnpqrstuvwxyz23456789';
  r ??= _rnd;
  return List.generate(6, (_) => a[r!.nextInt(a.length)]).join();
}

String rmNewId() {
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final r = _rnd.nextInt(1 << 30).toRadixString(36).padLeft(6, '0');
  return t.substring(t.length - 5) + r.substring(r.length - 5);
}

String rmClock(int ms) {
  final s = math.max(0, (ms / 1000).round()), m = s ~/ 60;
  return '${'$m'.padLeft(2, '0')}:${'${s % 60}'.padLeft(2, '0')}';
}

/// A room code typed or pasted (a bare code, or a link with ?rm=).
String? rmCodeOf(String v) {
  final t = v.trim().toLowerCase();
  final m =
      RegExp(r'[?&]rm=([a-z0-9]{4,12})').firstMatch(t) ??
      RegExp(r'^([a-z0-9]{4,12})$').firstMatch(t);
  return m?[1];
}

const rmPos = [
  'حبيبي', 'حبيبتي', 'شكرا', 'شكراً', 'حلو', 'حلوة', 'كيوت', 'تشجع', 'تشجعي', //
  'شاطر',
  'شاطرة',
  'شطور',
  'احبك',
  'أحبك',
  'عاشت ايدك',
  'يسلمو',
  'مبدع',
  'مبدعة',
  'عسل', 'قمر', 'بطل', 'بطلة', 'ممتاز', 'رائع',
];
const rmNeg = [
  'غبي', 'غبية', 'اسكت', 'اسكتي', 'كلب', 'حمار', 'ثقيل', 'ثقيلة', 'كسلان', //
  'كسولة', 'مزعج', 'مزعجة', 'زفت', 'سخيف',
];

num _n(Object? v) => v is num ? v : 0;

/// The member to sit at: the first seat nobody present is using.
int rmFreeSeat(Iterable<num?> used) {
  final u = used.toSet();
  var s = 0;
  while (u.contains(s) && s < rmMax - 1) {
    s++;
  }
  return s;
}

/// How light the room is (0 night .. 1 day), as the website's setDaytime.
double rmDaylight(DateTime d) {
  final h = d.hour + d.minute / 60;
  if (h < 5.5 || h > 19.5) return 0;
  if (h < 7) return (h - 5.5) / 1.5 * 0.5;
  if (h < 17.5) return 1;
  return 1 + (0.3 - 1) * ((h - 17.5) / 2);
}

// ===== my progress: minutes studied in rooms and the chosen character =====

class RmMe {
  RmMe._();
  static final instance = RmMe._();
  int min = 0;
  String c = 'lulu';
  String _key = '';
  bool _pulled = false;
  Timer? _t;

  String get _k => 'isp:rm:me:${Auth.instance.uid ?? 'guest'}';

  Future<void> load() async {
    if (_key == _k) return;
    _key = _k;
    _pulled = false;
    min = 0;
    c = 'lulu';
    final p = await SharedPreferences.getInstance();
    try {
      final o = jsonDecode(p.getString(_k) ?? 'null');
      if (o is Map && o['min'] is num) {
        min = math.max(0, (o['min'] as num).floor());
        c = '${o['c'] ?? 'lulu'}';
      }
    } catch (_) {}
  }

  Future<void> save({bool push = false}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode({'min': min, 'c': c}));
    final a = Auth.instance;
    if (!push || !a.signedIn) return;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 4), () {
      a.putAs('rmMe/${a.uid}', {'min': min, 'c': c});
    });
  }

  /// The cloud copy wins when it has more minutes (a new phone).
  Future<bool> pull() async {
    final a = Auth.instance;
    if (!a.signedIn || _pulled) return false;
    _pulled = true;
    try {
      final v = await a.getAs('rmMe/${a.uid}');
      if (v is Map && v['min'] is num && (v['min'] as num) > min) {
        min = (v['min'] as num).floor();
        if (v['c'] is String) c = v['c'];
        await save();
        return true;
      }
      if (min > 0) await save(push: true);
    } catch (_) {}
    return false;
  }

  bool open(AnimeChar d) => min >= d.unlock;
}

Future<List<Map>> _recent() async {
  final p = await SharedPreferences.getInstance();
  try {
    final v = jsonDecode(p.getString('isp:rm:recent') ?? '[]');
    if (v is List) {
      return [
        for (final r in v)
          if (r is Map && r['rid'] != null) r,
      ].take(6).toList();
    }
  } catch (_) {}
  return [];
}

Future<void> _remember(String rid, String t, {bool drop = false}) async {
  final l = (await _recent()).where((r) => r['rid'] != rid).toList();
  if (!drop) {
    l.insert(0, {
      'rid': rid,
      't': (t.isEmpty ? 'غرفة' : t).characters.take(30).toString(),
    });
  }
  final p = await SharedPreferences.getInstance();
  await p.setString('isp:rm:recent', jsonEncode(l.take(6).toList()));
}

void _toast(BuildContext context, String s) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

String _err(Object e) => '$e'.contains('denied') || '$e'.contains('ermission')
    ? 'قاعدة البيانات رفضت الطلب'
    : 'تأكد من النت';

// ===== the lobby =====

class RoomsPage extends StatefulWidget {
  const RoomsPage({super.key});
  @override
  State<RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<RoomsPage>
    with KeepScreenOn<RoomsPage>, McHold<RoomsPage> {
  @override
  String get mcHold => 'busy';

  final me = RmMe.instance;
  final title = TextEditingController(), code = TextEditingController();
  List<Map> invites = [], recent = [];
  bool ready = false, busy = false, off = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    title.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await me.load();
    recent = await _recent();
    if (mounted) setState(() => ready = true);
    try {
      if (await Rtdb.instance.cached('siteConfig/features/room') == false) {
        if (mounted) setState(() => off = true);
      }
    } catch (_) {}
    final a = Auth.instance;
    if (!a.signedIn) return;
    if (await me.pull() && mounted) setState(() {});
    try {
      final v = await a.getAs('rmInvites/${a.uid}');
      final day = Points.instance.now() - 86400000;
      invites = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map && _n((e.value as Map)['at']) > day)
              {...e.value as Map, 'rid': e.key},
      ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _decline(String rid) {
    final a = Auth.instance;
    if (a.signedIn) a.putAs('rmInvites/${a.uid}/$rid', null);
    setState(() => invites.removeWhere((x) => x['rid'] == rid));
  }

  Future<String> _name() async {
    try {
      final u = await Auth.instance.getAs('users/${Auth.instance.uid}');
      final n = u is Map ? '${u['fullName'] ?? ''}'.trim() : '';
      return (n.isEmpty ? 'طالب' : n).characters.take(40).toString();
    } catch (_) {
      return 'طالب';
    }
  }

  Future<void> _create() async {
    final a = Auth.instance;
    if (!a.signedIn) return _toast(context, 'سجّل دخولك أول');
    if (busy) return;
    var t = filterBadWords(title.text.trim()).clean.trim();
    if (t.characters.length > 30) t = t.characters.take(30).toString();
    if (t.isEmpty) t = 'غرفة دراسة';
    setState(() => busy = true);
    try {
      var rid = '';
      for (var i = 0; i < 6; i++) {
        rid = rmCode();
        if (await a.getAs('rmRooms/$rid/meta') == null) break;
      }
      final now = Points.instance.now();
      final ok = await a
          .putAs('rmRooms/$rid', {
            'meta': {'host': a.uid, 'title': t, 'at': now},
            'members': {
              a.uid: {
                'n': await _name(),
                'c': me.c,
                's': 0,
                'st': 's',
                'at': now,
                'm': 0,
                'j': now,
              },
            },
          })
          .timeout(const Duration(seconds: 12));
      if (!ok) throw 'denied';
      await _remember(rid, t);
      if (!mounted) return;
      setState(() => busy = false);
      await _enter(rid, created: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      _toast(
        context,
        e is TimeoutException
            ? 'النت ضعيف، حاول مرة ثانية'
            : 'ما انفتحت الغرفة',
      );
    }
  }

  Future<void> _join(String rid) async {
    final a = Auth.instance;
    if (!a.signedIn) return _toast(context, 'سجّل دخولك أول');
    try {
      final r = await Future.wait([
        a.getAs('rmRooms/$rid/meta'),
        a.getAs('rmRooms/$rid/kicked/${a.uid}'),
      ]);
      if (!mounted) return;
      if (r[0] is! Map) {
        _toast(context, 'هاي الغرفة مو موجودة');
        await _remember(rid, '', drop: true);
        _decline(rid);
        recent = await _recent();
        if (mounted) setState(() {});
        return;
      }
      if (r[1] != null) {
        _toast(context, 'ما تكدر تدخل هاي الغرفة');
        _decline(rid);
        return;
      }
      _decline(rid);
      await _remember(rid, '${(r[0] as Map)['title'] ?? ''}');
      await _enter(rid);
    } catch (e) {
      if (mounted) _toast(context, 'ما كدرت أدخل، ${_err(e)}');
    }
  }

  Future<void> _enter(String rid, {bool created = false}) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RoomScene(rid: rid, created: created),
      ),
    );
    recent = await _recent();
    if (mounted) setState(() {});
  }

  void _pick(AnimeChar d) {
    if (!me.open(d)) {
      return _toast(
        context,
        'تفتح بعد ${d.unlock - me.min} دقيقة دراسة بالغرفة',
      );
    }
    setState(() => me.c = d.id);
    me.save(push: true);
  }

  static const _gold = Color(0xFFE9C987);
  static const _ink = Color(0xFF0E3522);

  InputDecoration _field(String hint) => InputDecoration(
    hintText: hint,
    counterText: '',
    isDense: true,
    filled: true,
    fillColor: AppColors.chip,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  ButtonStyle get _fill => FilledButton.styleFrom(
    backgroundColor: AppColors.green,
    foregroundColor: Colors.white,
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  );

  @override
  Widget build(BuildContext context) {
    final signed = Auth.instance.signedIn;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: !ready
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : off
          ? Column(
              children: [
                _bar(),
                const Expanded(
                  child: EmptyState(
                    icon: Icons.door_front_door_outlined,
                    text: 'هذه الصفحة مو متاحة هسه',
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                _hero(),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!signed) ...[
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              style: _fill,
                              onPressed: () => Navigator.of(context)
                                  .push(
                                    MaterialPageRoute(
                                      builder: (_) => const LoginPage(),
                                    ),
                                  )
                                  .then((_) {
                                    me._key = '';
                                    _load();
                                  }),
                              icon: const Icon(Icons.login),
                              label: const Text('سجّل دخولك حتى تدخل الغرفة'),
                            ),
                          ],
                          if (invites.isNotEmpty) ...[
                            _h(Icons.mail_outline, 'دعوات إلك'),
                            for (final x in invites) _invite(x),
                          ],
                          _h(Icons.add_circle_outline, 'غرفة جديدة'),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: cardDecoration(radius: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: title,
                                  maxLength: 30,
                                  decoration: _field(
                                    'اسم الغرفة، مثلاً: مذاكرة الفيزياء',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FilledButton.icon(
                                  style: _fill,
                                  onPressed: busy || !signed ? null : _create,
                                  icon: busy
                                      ? const SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.door_front_door_outlined,
                                        ),
                                  label: Text(
                                    busy ? 'دا تنفتح...' : 'افتح الغرفة',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _h(Icons.key_outlined, 'عندك رمز غرفة؟'),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.copperLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              children: [
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 6),
                                  child: Icon(
                                    Icons.vpn_key_rounded,
                                    color: AppColors.copper,
                                  ),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: code,
                                    maxLength: 40,
                                    textDirection: TextDirection.ltr,
                                    autocorrect: false,
                                    decoration: _field('اكتب الرمز')
                                        .copyWith(fillColor: Colors.white),
                                    onSubmitted: (_) => _joinCode(),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.copper,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                      horizontal: 16,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: signed ? _joinCode : null,
                                  child: const Text('ادخل'),
                                ),
                              ],
                            ),
                          ),
                          if (recent.isNotEmpty) ...[
                            _h(Icons.history, 'غرفك'),
                            SizedBox(
                              height: 128,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  for (final r in recent) _door(r, signed),
                                ],
                              ),
                            ),
                          ],
                          _h(Icons.auto_awesome, 'شخصياتك'),
                          _next(),
                          const SizedBox(height: 10),
                          CharGrid(onPick: _pick, current: me.c),
                          const SizedBox(height: 8),
                          const Text(
                            'اختار شخصيتك، وبالغرفة اضغط على أي شخصية واتفرج شنو تسوي!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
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

  Widget _bar({bool dark = false}) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'رجوع',
            color: dark ? Colors.white : AppColors.green,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Text(
            'غرفتنا',
            style: TextStyle(
              color: dark ? Colors.white : AppColors.green,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _invite(Map x) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(
      color: AppColors.greenLight,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.green.withValues(alpha: .25)),
    ),
    child: Row(
      children: [
        const CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.green,
          child: Icon(Icons.mail_rounded, color: _gold, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${x['t'] ?? 'غرفة دراسة'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                '${x['fn'] ?? 'صديقك'} دعاك',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.green,
            foregroundColor: Colors.white,
          ),
          onPressed: () => _join('${x['rid']}'),
          child: const Text('ادخل'),
        ),
        IconButton(
          tooltip: 'رفض',
          onPressed: () => _decline('${x['rid']}'),
          icon: const AkIcon(Icons.close),
        ),
      ],
    ),
  );

  // a room you were in, drawn as a small door
  Widget _door(Map r, bool signed) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 10),
    child: InkWell(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(50)),
      onTap: signed ? () => _join('${r['rid']}') : null,
      child: Container(
        width: 104,
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.green, AppColors.greenDark],
          ),
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(50),
            bottom: Radius.circular(10),
          ),
          border: Border.all(color: _gold.withValues(alpha: .6), width: 2),
        ),
        child: Column(
          children: [
            const Icon(Icons.door_front_door_rounded, color: _gold, size: 30),
            const Spacer(),
            Text(
              '${r['t']}',
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
            Text(
              '${r['rid']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: Colors.white54, fontSize: 10),
            ),
          ],
        ),
      ),
    ),
  );

  void _joinCode() {
    final c = rmCodeOf(code.text);
    if (c == null) return _toast(context, 'الرمز مو صحيح');
    _join(c);
  }

  Widget _h(IconData i, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.green,
            borderRadius: BorderRadius.circular(9),
          ),
          child: AkIcon(i, size: 16, color: _gold),
        ),
        const SizedBox(width: 8),
        Text(
          t,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5),
        ),
      ],
    ),
  );

  // the top: your character standing in an open doorway
  Widget _hero() {
    final open = animeChars.where(me.open).length;
    Widget stat(IconData i, String v, String l) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          children: [
            AkIcon(i, color: _gold, size: 18),
            Text(
              v,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            Text(
              l,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_ink, AppColors.greenDark, AppColors.green],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(
        children: [
          _bar(dark: true),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 112,
                  height: 140,
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, .4),
                      colors: [
                        _gold.withValues(alpha: .45),
                        _gold.withValues(alpha: .05),
                      ],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(56),
                    ),
                    border: Border.all(color: _gold, width: 3),
                  ),
                  alignment: Alignment.bottomCenter,
                  child: AnimePortrait(charById(me.c), size: 100),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'غرفتنا',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 22,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'ادرس ويا أصدقائك بغرفة وحدة، وشخصياتكم تدرس معاكم',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          stat(Icons.schedule, '${me.min}', 'دقيقة دراسة'),
                          const SizedBox(width: 8),
                          stat(
                            Icons.groups_outlined,
                            '$open/${animeChars.length}',
                            'شخصيات',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _next() {
    final next = animeChars.where((c) => c.unlock > me.min).toList()
      ..sort((a, b) => a.unlock.compareTo(b.unlock));
    if (next.isEmpty) {
      return const Text('فتحت كل الشخصيات، مبروك!');
    }
    final n = next.first;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.copperLight,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Opacity(
            opacity: .45,
            child: ClipOval(
              child: ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  Color(0xFF8A5A3B),
                  BlendMode.srcATop,
                ),
                child: AnimePortrait(n, size: 52),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'الجاية: '),
                      TextSpan(
                        text: n.n,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: math.min(1, me.min / n.unlock),
                    minHeight: 8,
                    color: AppColors.copper,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'باقي ${n.unlock - me.min} دقيقة دراسة بالغرفة',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The characters, open ones to choose and locked ones with their minutes.
class CharGrid extends StatelessWidget {
  final void Function(AnimeChar) onPick;
  final String current;
  const CharGrid({super.key, required this.onPick, required this.current});

  @override
  Widget build(BuildContext context) {
    final me = RmMe.instance;
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: .72,
      children: [
        for (final c in animeChars)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onPick(c),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: c.id == current ? AppColors.green : AppColors.border,
                  width: c.id == current ? 2.5 : 1,
                ),
              ),
              padding: const EdgeInsets.all(6),
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, b) => Opacity(
                        opacity: me.open(c) ? 1 : .35,
                        child: ColorFiltered(
                          colorFilter: me.open(c)
                              ? const ColorFilter.mode(
                                  Colors.transparent,
                                  BlendMode.dst,
                                )
                              : const ColorFilter.matrix([
                                  .33, .33, .33, 0, 0, //
                                  .33, .33, .33, 0, 0,
                                  .33, .33, .33, 0, 0,
                                  0, 0, 0, 1, 0,
                                ]),
                          child: AnimePortrait(
                            c,
                            size: math.min(b.maxWidth, b.maxHeight),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    c.n,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (me.open(c))
                    Text(
                      '${c.g == 'f' ? 'بنت' : 'ولد'} · ${c.about}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.muted,
                      ),
                    )
                  else
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock,
                          size: 12,
                          color: AppColors.muted,
                        ),
                        Flexible(
                          child: Text(
                            ' ${c.unlock} دقيقة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ===== inside the room =====

class RmChar {
  final String uid;
  AnimeChar def;
  int seat;
  String name = '', state = 'study';
  bool me = false, yt = false;
  String mood = '';
  double moodT = 0, blink, look, spawn = 0, t0;
  int pokes = 0;
  double pokeAt = -1e9, tagUntil = 0, bubbleUntil = 0;
  String bubble = '', expr = 'norm';
  // eased pose
  double hr = 0, hy = 0, hx = 0, hs = 1, cheekR = 0, bob = 0;
  bool cheek = false, write = false;
  RmChar(this.uid, this.def, this.seat)
    : t0 = _rnd.nextDouble() * 10,
      blink = 2 + _rnd.nextDouble() * 4,
      look = 4 + _rnd.nextDouble() * 6;
}

/// The room's characters and what they do (room3d.js: setMembers, say,
/// react, shake and _animate), drawn by [RoomPainter].
class RoomModel extends ChangeNotifier {
  final chars = <String, RmChar>{};
  final papers = <_Paper>[];
  double t = 0, shakeT = 0, shakePow = 1, day = 1;
  String clkTime = '00:00', clkLabel = 'وقت دراستك', clkSub = '';
  double clkFrac = 0;
  String clkKind = '';

  double get _ms => t * 1000;

  void setMembers(List<Map> list) {
    final keep = <String>{};
    for (final m in list.take(rmMax)) {
      final uid = '${m['uid']}';
      keep.add(uid);
      var c = chars[uid];
      final def = charById('${m['char']}');
      if (c != null && c.def.id != def.id) {
        c.def = def;
        c.spawn = 0;
      }
      final seat = m['seat'] is int ? m['seat'] as int : -1;
      bool taken(int s) => chars.values.any((o) => o != c && o.seat == s);
      if (c == null) {
        c = RmChar(
          uid,
          def,
          seat >= 0 && seat < rmMax && !taken(seat) ? seat : _free(),
        );
        chars[uid] = c;
      } else if (seat >= 0 && seat < rmMax && seat != c.seat && !taken(seat)) {
        c.seat = seat;
      }
      c
        ..name = '${m['name']}'
        ..state = '${m['state']}'
        ..me = m['me'] == true
        ..yt = m['yt'] == true;
    }
    chars.removeWhere((u, _) => !keep.contains(u));
    notifyListeners();
  }

  int _free() {
    final used = chars.values.map((c) => c.seat).toSet();
    for (var i = 0; i < rmMax; i++) {
      if (!used.contains(i)) return i;
    }
    return 0;
  }

  void say(String uid, String text, [int ms = 3000]) {
    final c = chars[uid];
    if (c == null) return;
    c
      ..bubble = text
      ..bubbleUntil = _ms + ms;
  }

  String _pick(List<String> l) => l[_rnd.nextInt(l.length)];

  void react(String uid, String kind, [String? text]) {
    final c = chars[uid];
    if (c == null) return;
    c.tagUntil = _ms + 2600;
    if (kind == 'poke') {
      c.pokes = _ms - c.pokeAt < 9000 ? c.pokes + 1 : 1;
      c.pokeAt = _ms;
      if (c.pokes == 1) {
        c
          ..mood = 'surprised'
          ..moodT = 1.1;
        say(uid, text ?? _pick(['هاه؟', 'منو؟', 'أوه!']), 1500);
      } else {
        c
          ..mood = 'angry'
          ..moodT = c.pokes >= 4 ? 3.6 : 2.4;
        say(
          uid,
          text ??
              (c.pokes >= 4
                  ? 'كافي!! دا أدرس!'
                  : _pick(['لا تضغط علي!', 'هيه، دا أركز!', 'اوف، ليش؟'])),
          2200,
        );
      }
    } else if (kind == 'pet') {
      c
        ..mood = 'cute'
        ..moodT = 3.2
        ..pokes = 0;
      say(uid, text ?? _pick(['شكراً', 'يعني حبيتك', 'هيهي']), 2200);
    } else if (kind == 'scared') {
      c
        ..mood = 'scared'
        ..moodT = 1.8;
      say(uid, text ?? 'آآه! شنو هذا؟', 1800);
    } else if (kind == 'cheer') {
      c
        ..mood = 'cute'
        ..moodT = 2.2;
      say(uid, text ?? 'تشجع!', 1800);
    } else if (kind == 'hi') {
      c
        ..mood = 'wave'
        ..moodT = 2.4;
      say(uid, text ?? 'هلا!', 1800);
    }
  }

  /// The whole room shakes and the students' papers fly.
  void shake(double power) {
    shakePow = power.clamp(0.4, 1.6);
    shakeT = 1.4 * shakePow;
    final n = (9 * shakePow).round();
    for (final c in chars.values) {
      for (var k = 0; k < n; k++) {
        papers.add(
          _Paper(
            seat: c.seat,
            dx: (_rnd.nextDouble() - .5) * .3,
            vx: (_rnd.nextDouble() - .5) * 2.4,
            vy: 2.2 + _rnd.nextDouble() * 2.2,
            w: _rnd.nextDouble() * 6,
            yellow: k % 3 == 0,
          ),
        );
      }
    }
    for (final e in chars.entries) {
      if (e.value.mood != 'angry') react(e.key, 'scared');
    }
  }

  void step(double dt) {
    t += dt;
    if (shakeT > 0) shakeT = math.max(0, shakeT - dt);
    for (final p in papers) {
      p.step(dt);
    }
    papers.removeWhere((p) => p.life <= 0);
    for (final c in chars.values) {
      _animate(c, dt);
    }
    notifyListeners();
  }

  void _animate(RmChar c, double dt) {
    final tt = t + c.t0;
    c.spawn = math.min(1, c.spawn + dt * 2.2);
    if (c.moodT > 0) {
      c.moodT -= dt;
      if (c.moodT <= 0) {
        c.mood = '';
        if (_ms - c.pokeAt >= 9000) c.pokes = 0;
      }
    }
    final mood = c.mood, st = c.state;
    var ex = switch (mood) {
      'angry' => 'angry',
      'surprised' || 'scared' => 'surprised',
      'cute' => 'cute',
      'wave' => 'happy',
      _ => st == 'sleep' ? 'sleepy' : 'norm',
    };
    if (mood.isEmpty) {
      c.blink -= dt;
      if (c.blink < 0.13 && st != 'sleep') ex = 'blink';
      if (c.blink < 0) c.blink = 2.5 + _rnd.nextDouble() * 4;
      if (st == 'rest' && math.sin(tt * 0.4) > 0.9) {
        ex = c.def.wink ? 'wink' : 'happy';
      }
    }
    c.expr = ex;
    double hy = 0, hr = 0, hs = 1, bob = 0, hx = 0, cheekR = 0;
    var cheek = false, wr = false;
    if (st == 'study' && mood.isEmpty) {
      hy = -0.03 + math.sin(tt * 0.8) * 0.004;
      hr = math.sin(tt * 0.37) * 0.025;
      hs = 0.985;
      wr = true;
      c.look -= dt;
      if (c.look < 0) {
        hy += 0.02;
        hs = 1;
        if (c.look < -1.2) c.look = 5 + _rnd.nextDouble() * 8;
      }
    } else if (st == 'sleep' && mood.isEmpty) {
      hy = -0.07;
      hr = 0.17 + math.sin(tt * 1.2) * 0.012;
      hs = 0.97;
      bob = math.sin(tt * 1.2) * 0.004;
    } else if (mood.isEmpty) {
      hx = math.sin(tt * 0.5) * 0.02;
      hr = math.sin(tt * 0.6) * 0.045;
      hy = math.sin(tt * 0.7) * 0.004;
      if (math.sin(tt * 0.23) > 0.4) {
        cheek = true;
        hr = -0.07;
      }
    }
    if (mood == 'angry') {
      hx = math.sin(tt * 38) * 0.012;
      hr = math.sin(tt * 30) * 0.04;
      bob = (math.sin(tt * 14)).abs() * 0.012;
    } else if (mood == 'cute') {
      bob = (math.sin(tt * 7)).abs() * 0.05;
      hr = math.sin(tt * 6) * 0.09;
      cheek = true;
      cheekR = math.sin(tt * 9) * 0.12;
    } else if (mood == 'scared') {
      bob =
          math.max(0, math.sin(math.min(1, (1.8 - c.moodT) * 2.2) * math.pi)) *
          0.15;
      hx = math.sin(tt * 40) * 0.008;
      hs = 1.02;
    } else if (mood == 'surprised') {
      bob = 0.02;
      hs = 1.03;
    } else if (mood == 'wave') {
      cheek = true;
      cheekR = math.sin(tt * 10) * 0.3;
      hr = 0.07;
      bob = (math.sin(tt * 6)).abs() * 0.02;
    }
    final k = math.min(1.0, dt * 10);
    double ease(double a, double b) => a + (b - a) * k;
    c
      ..hr = ease(c.hr, hr)
      ..hy = ease(c.hy, hy + bob)
      ..hx = ease(c.hx, hx)
      ..hs = ease(c.hs, hs)
      ..cheekR = ease(c.cheekR, cheek ? cheekR : 0)
      ..cheek = cheek
      ..write = wr && st == 'study'
      ..bob = mood == 'cute' || mood == 'scared' ? bob : 0;
  }
}

class _Paper {
  final int seat;
  final bool yellow;
  double x = 0, y = 0, dx, vx, vy, w, rot = 0, life = 9;
  bool rest = false;
  _Paper({
    required this.seat,
    required this.dx,
    required this.vx,
    required this.vy,
    required this.w,
    required this.yellow,
  });
  // in metres: x sideways, y up from the desk; the floor is 0.95 m down
  void step(double dt) {
    life -= dt;
    if (rest) return;
    vy -= 6 * dt;
    vx *= math.pow(0.6, dt).toDouble();
    x += vx * dt;
    y += vy * dt;
    rot += w * dt;
    if (y < -0.95) {
      y = -0.95;
      rest = true;
    }
  }
}

/// Where a seat is on the screen: its centre, the desk's top and the size of
/// the bust's 512 box. Seats 0-3 are the front row, 4-7 the back row, as on
/// the website (SEATS_W).
({double x, double desk, double s}) rmSeat(int seat, Size size) {
  final w = size.width, h = size.height;
  final u = math.min(w / 4, h / 4.6);
  const fx = [0.375, 0.625, 0.125, 0.875];
  final f = fx[seat % 4];
  // the window and the board take the top; the two rows share the rest
  final top = h * .05 + math.min(h * .26, w * .42);
  final frontDesk = h - u * 0.5;
  final backDesk = (top + (h - top) * .55).clamp(
    frontDesk - u * 2.4,
    frontDesk - u * 1.05,
  );
  if (seat < 4) return (x: w * f, desk: frontDesk, s: u * 1.7);
  return (x: w / 2 + (f - .5) * w * 0.78, desk: backDesk, s: u * 1.35);
}

const _spr = 1.55;

class RoomPainter extends CustomPainter {
  final RoomModel m;
  RoomPainter(this.m) : super(repaint: m);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (m.shakeT > 0) {
      final p = m.shakePow * math.min(1, m.shakeT) * 7;
      canvas.translate(math.sin(m.t * 61) * p, math.cos(m.t * 47) * p * .6);
    }
    _room(canvas, size);
    final list = m.chars.values.toList()
      ..sort((a, b) => (b.seat >= 4 ? 1 : 0).compareTo(a.seat >= 4 ? 1 : 0));
    for (final row in [true, false]) {
      for (final c in list.where((c) => (c.seat >= 4) == row)) {
        _char(canvas, size, c);
      }
      for (final c in list.where((c) => (c.seat >= 4) == row)) {
        _desk(canvas, size, c.seat, front: false);
      }
      for (final c in list.where((c) => (c.seat >= 4) == row)) {
        _hand(canvas, size, c);
      }
    }
    _papers(canvas, size);
    for (final c in list) {
      _labels(canvas, size, c);
    }
    canvas.restore();
  }

  void _room(Canvas g, Size size) {
    final w = size.width, h = size.height, day = m.day;
    final floorY = rmSeat(4, size).desk - rmSeat(4, size).s * .12;
    final wallTop = Color.lerp(
      const Color(0xFF2B2440),
      const Color(0xFFF6E7D3),
      day,
    )!;
    final wallBot = Color.lerp(
      const Color(0xFF3A3050),
      const Color(0xFFEBD3B8),
      day,
    )!;
    g.drawRect(
      Rect.fromLTWH(-20, -20, w + 40, floorY + 20),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, floorY), [
          wallTop,
          wallBot,
        ]),
    );
    // floor boards
    final fl = Rect.fromLTWH(-20, floorY, w + 40, h - floorY + 20);
    g.drawRect(
      fl,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, floorY), Offset(0, h), [
          Color.lerp(const Color(0xFF3B2A2A), const Color(0xFFC99A6B), day)!,
          Color.lerp(const Color(0xFF2A1E22), const Color(0xFFA77A4F), day)!,
        ]),
    );
    final line = Paint()
      ..color = Colors.black.withValues(alpha: .08)
      ..strokeWidth = 1.2;
    for (var i = -6; i <= 6; i++) {
      g.drawLine(
        Offset(w / 2 + i * w * .05, floorY),
        Offset(w / 2 + i * w * .22, h),
        line,
      );
    }
    g.drawLine(
      Offset(-20, floorY),
      Offset(w + 20, floorY),
      Paint()
        ..color = Colors.black.withValues(alpha: .12)
        ..strokeWidth = 3,
    );
    // the window with the sky of this hour
    final win = Rect.fromLTWH(
      w * .06,
      h * .05,
      w * .36,
      math.min(h * .26, w * .42),
    );
    final sky = day > .6
        ? [const Color(0xFF8FD0FF), const Color(0xFFDDF2FF)]
        : day > .25
        ? [const Color(0xFFFF9A6B), const Color(0xFFFFD9A0)]
        : [const Color(0xFF0E1433), const Color(0xFF2A2F5E)];
    final wr = RRect.fromRectAndRadius(win, const Radius.circular(10));
    g.drawRRect(
      wr.inflate(7),
      Paint()
        ..color = Color.lerp(
          const Color(0xFF4A3B3A),
          const Color(0xFFFFFFFF),
          day * .8,
        )!,
    );
    g.save();
    g.clipRRect(wr);
    g.drawRect(
      win,
      Paint()
        ..shader = ui.Gradient.linear(win.topCenter, win.bottomCenter, sky),
    );
    if (day > .25) {
      g.drawCircle(
        win.topLeft + Offset(win.width * .75, win.height * .3),
        win.width * .11,
        Paint()
          ..color = day > .6
              ? const Color(0xFFFFF3B0)
              : const Color(0xFFFFC46B),
      );
      for (final (cx, cy, r) in [
        (.25, .55, .1),
        (.36, .5, .12),
        (.48, .56, .09),
      ]) {
        g.drawCircle(
          win.topLeft +
              Offset(
                win.width * (cx + math.sin(m.t * .05) * .05),
                win.height * cy,
              ),
          win.width * r,
          Paint()..color = Colors.white.withValues(alpha: .85),
        );
      }
    } else {
      g.drawCircle(
        win.topLeft + Offset(win.width * .72, win.height * .3),
        win.width * .1,
        Paint()..color = const Color(0xFFFFF6D5),
      );
      g.drawCircle(
        win.topLeft + Offset(win.width * .77, win.height * .26),
        win.width * .09,
        Paint()..color = const Color(0xFF1A2045),
      );
      for (var i = 0; i < 14; i++) {
        final tw = .5 + .5 * math.sin(m.t * 2 + i * 7);
        g.drawCircle(
          win.topLeft +
              Offset(
                win.width * ((i * 37 % 100) / 100),
                win.height * ((i * 53 % 90) / 100),
              ),
          1.3,
          Paint()..color = Colors.white.withValues(alpha: .4 + .6 * tw),
        );
      }
    }
    g.restore();
    final bar = Paint()
      ..color = Color.lerp(
        const Color(0xFF4A3B3A),
        const Color(0xFFFFFFFF),
        day * .8,
      )!
      ..strokeWidth = 5;
    g.drawLine(win.topCenter, win.bottomCenter, bar);
    g.drawLine(win.centerLeft, win.centerRight, bar);
    // the board with the timer
    final b = Rect.fromLTWH(
      w * .5,
      h * .05,
      w * .44,
      math.min(h * .26, w * .42),
    );
    final br = RRect.fromRectAndRadius(b, const Radius.circular(12));
    g.drawRRect(br.inflate(6), Paint()..color = const Color(0xFF8A5A3B));
    final bc = m.clkKind == 'f'
        ? const Color(0xFF2D4F3E)
        : m.clkKind == 'b'
        ? const Color(0xFF3C3A5E)
        : const Color(0xFF2F4A3A);
    g.drawRRect(br, Paint()..color = bc);
    if (m.clkKind.isNotEmpty) {
      g.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            b.left + 8,
            b.bottom - 12,
            (b.width - 16) * m.clkFrac,
            4,
          ),
          const Radius.circular(2),
        ),
        Paint()
          ..color = m.clkKind == 'f'
              ? const Color(0xFFFFB86B)
              : const Color(0xFF9AD7FF),
      );
    }
    void txt(
      String s,
      double y,
      double fs,
      Color c, {
      FontWeight fw = FontWeight.w700,
    }) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: c,
            fontSize: fs,
            fontWeight: fw,
            fontFamily: 'monospace',
            height: 1,
          ),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: b.width - 12);
      tp.paint(
        g,
        Offset(
          b.center.dx - tp.width / 2,
          b.top + b.height * y - tp.height / 2,
        ),
      );
    }

    txt(m.clkLabel, .2, b.height * .11, Colors.white70);
    final tp = TextPainter(
      text: TextSpan(
        text: m.clkTime,
        style: TextStyle(
          color: Colors.white,
          fontSize: b.height * .3,
          fontWeight: FontWeight.w900,
          height: 1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      g,
      Offset(
        b.center.dx - tp.width / 2,
        b.top + b.height * .52 - tp.height / 2,
      ),
    );
    txt(m.clkSub, .82, b.height * .1, Colors.white60, fw: FontWeight.w500);
    // a shelf of books and a plant on the empty wall (phones are tall)
    final back = rmSeat(4, size);
    final gapTop = b.bottom + 14, gapBot = back.desk - back.s * .84;
    if (gapBot - gapTop > 70) {
      final sy = gapTop + (gapBot - gapTop) * .5;
      final shelf = Rect.fromLTWH(w * .08, sy, w * .42, 8);
      const books = [
        Color(0xFFE0539F), Color(0xFF5A8FE0), Color(0xFFF2C94C), //
        Color(0xFF2E9577), Color(0xFF9D7DDD), Color(0xFFD9573B),
      ];
      var x = shelf.left + 6;
      for (var i = 0; i < 9 && x < shelf.right - 14; i++) {
        final bw = 11.0 + (i * 7 % 6), bh = 30.0 + (i * 13 % 14);
        final r = Rect.fromLTWH(x, sy - bh, bw, bh);
        g.save();
        if (i == 6) {
          g.translate(r.left, r.bottom);
          g.rotate(-.35);
          g.translate(-r.left, -r.bottom);
        }
        g.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(2)),
          Paint()
            ..color = Color.lerp(
              const Color(0xFF2A2440),
              books[i % books.length],
              .35 + day * .65,
            )!,
        );
        g.drawLine(
          r.topCenter + const Offset(0, 6),
          r.topCenter + const Offset(0, 10),
          Paint()
            ..color = Colors.white.withValues(alpha: .5)
            ..strokeWidth = bw * .6,
        );
        g.restore();
        x += bw + 2 + (i == 5 ? 12 : 0);
      }
      g.drawRRect(
        RRect.fromRectAndRadius(shelf, const Radius.circular(3)),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF4A3530),
            const Color(0xFF9C6B45),
            day,
          )!,
      );
      // the plant
      final px = w * .78, py = sy + 8;
      final leaf = Paint()
        ..color = Color.lerp(
          const Color(0xFF1F3B2E),
          const Color(0xFF4FA36C),
          .3 + day * .7,
        )!;
      for (var i = 0; i < 7; i++) {
        final a = -math.pi / 2 + (i - 3) * .38 + math.sin(m.t * .8 + i) * .03;
        g.save();
        g.translate(px, py - 30);
        g.rotate(a + math.pi / 2);
        g.drawOval(
          Rect.fromCenter(center: const Offset(0, -24), width: 16, height: 48),
          leaf,
        );
        g.restore();
      }
      final pot = Path()
        ..moveTo(px - 22, py - 34)
        ..lineTo(px + 22, py - 34)
        ..lineTo(px + 16, py)
        ..lineTo(px - 16, py)
        ..close();
      g.drawPath(
        pot,
        Paint()
          ..color = Color.lerp(
            const Color(0xFF5A3A33),
            const Color(0xFFD9825B),
            day,
          )!,
      );
      g.drawRect(
        Rect.fromLTWH(w * .6, py, w * .34, 6),
        Paint()
          ..color = Color.lerp(
            const Color(0xFF4A3530),
            const Color(0xFF9C6B45),
            day,
          )!,
      );
    }
    // a lamp's warm light at night
    if (day < .7) {
      g.drawCircle(
        Offset(w * .5, h * .02),
        w * .5,
        Paint()
          ..shader = ui.Gradient.radial(Offset(w * .5, h * .02), w * .5, [
            const Color(0xFFFFD08A).withValues(alpha: (1 - day) * .25),
            const Color(0x00FFD08A),
          ]),
      );
    }
  }

  ColorFilter? get _tint {
    final t = 0.7 + 0.3 * math.min(1, m.day * 1.4);
    if (t >= .999) return null;
    return ColorFilter.mode(
      Color.fromRGBO(
        (255 * t).round(),
        (255 * t * (0.97 + m.day * .03)).round(),
        (255 * t * (0.93 + m.day * .07)).round(),
        1,
      ),
      BlendMode.modulate,
    );
  }

  void _img(Canvas g, ui.Image im, Rect dst, {double a = 1}) {
    final p = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = _tint;
    if (a < 1) p.color = Colors.white.withValues(alpha: a.clamp(0, 1));
    g.drawImageRect(
      im,
      Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
      dst,
      p,
    );
  }

  /// The bust's 512 box on the screen.
  ({Rect box, double s, double x, double desk}) _box(Size size, RmChar c) {
    final p = rmSeat(c.seat, size);
    final top = p.desk - p.s * 0.84 - c.bob / _spr * p.s;
    return (
      box: Rect.fromLTWH(p.x - p.s / 2, top, p.s, p.s),
      s: p.s,
      x: p.x,
      desk: p.desk,
    );
  }

  void _char(Canvas g, Size size, RmChar c) {
    final b = _box(size, c), s = b.s, u = s / 512, d = c.def;
    final sp = c.spawn < 1
        ? 1 - math.pow(1 - c.spawn, 3) + math.sin(c.spawn * math.pi) * 0.15
        : 1.0;
    final tt = m.t + c.t0;
    g.save();
    g.translate(b.x, b.desk);
    g.scale(sp.toDouble());
    g.translate(-b.x, -b.desk);
    if (c.mood == 'angry') g.translate(math.sin(tt * 38) * 0.008 / _spr * s, 0);
    final box = b.box;
    // hair behind, swaying a little
    g.save();
    final pivot = box.topLeft + Offset(256 * u, 300 * u);
    g.translate(pivot.dx + math.sin(tt * 1.1) * 0.006 / _spr * s, pivot.dy);
    g.rotate(
      math.sin(tt * 1.4) * 0.012 +
          (c.mood == 'angry' ? math.sin(tt * 30) * 0.03 : 0),
    );
    g.translate(-pivot.dx, -pivot.dy);
    _img(g, AnimeArt.layer(d, 'back'), box);
    g.restore();
    // body, breathing
    g.save();
    final breath = 1 + math.sin(tt * 2.1) * 0.006;
    g.translate(0, box.bottom - math.sin(tt * 2.1) * 0.004 / _spr * s);
    g.scale(1, breath);
    g.translate(0, -box.bottom);
    _img(g, AnimeArt.layer(d, 'body'), box);
    g.restore();
    // head and fringe turn around the neck
    g.save();
    final neck = box.topLeft + Offset(256 * u, 345 * u);
    g.translate(neck.dx + c.hx / _spr * s, neck.dy - c.hy / _spr * s);
    g.rotate(-c.hr);
    g.scale(1, c.hs);
    g.translate(-neck.dx, -neck.dy);
    _img(g, AnimeArt.layer(d, 'head:${c.expr}'), box);
    _img(g, AnimeArt.layer(d, 'front'), box);
    // effects that sit by the head
    void fx(String k, double x, double y, double size, {double a = 1}) {
      final p = neck + Offset(x / _spr * s, -y / _spr * s), z = size / _spr * s;
      _img(
        g,
        AnimeArt.fx(k),
        Rect.fromCenter(center: p, width: z, height: z),
        a: a,
      );
    }

    if (c.mood == 'angry') {
      fx('vein', 0.3, 0.24, 0.2 + (math.sin(tt * 12)).abs() * 0.05);
    }
    if (c.mood == 'angry' && c.pokes >= 4) {
      final k = (tt * 0.8) % 1;
      fx('steam', -0.36, 0.35 + k * 0.2, 0.24, a: 1 - k);
    }
    if (c.mood == 'scared') {
      fx('sweat', 0.38, 0.35 + math.sin(tt * 8) * 0.02, 0.14);
    }
    if (c.state == 'sleep' && c.mood.isEmpty) {
      fx('zzz', 0.4, 0.5 + math.sin(tt * 1.5) * 0.04, 0.28);
    }
    g.restore();
    // a hand on the cheek
    if (c.cheek || c.cheekR.abs() > .01) {
      g.save();
      final cp = box.topLeft + Offset(312 * u, 520 * u);
      g.translate(cp.dx, cp.dy);
      g.rotate(-c.cheekR);
      g.translate(-cp.dx, -cp.dy);
      if (c.cheek) _img(g, AnimeArt.layer(d, 'cheek'), box);
      g.restore();
    }
    // hearts floating up
    if (c.mood == 'cute') {
      for (var i = 0; i < 4; i++) {
        final k = (tt * 0.9 + i * 0.25) % 1;
        final z =
            (0.1 + 0.12 * math.sin(math.min(1, k * 3) * math.pi / 2)) /
            _spr *
            s;
        final p = Offset(
          b.x + math.sin(k * 6 + i * 2) * 0.35 / _spr * s,
          box.center.dy - (0.58 + k * 0.7) / _spr * s,
        );
        _img(
          g,
          AnimeArt.fx('heart'),
          Rect.fromCenter(center: p, width: z, height: z),
          a: 1 - math.pow(k, 3).toDouble(),
        );
      }
    }
    g.restore();
  }

  void _desk(Canvas g, Size size, int seat, {required bool front}) {
    final p = rmSeat(seat, size), s = p.s, x = p.x, y = p.desk;
    final hw = s * .4, th = s * .05;
    final dark = Color.lerp(
      const Color(0xFF3A2620),
      const Color(0xFF9C6B45),
      m.day,
    )!;
    final light = Color.lerp(
      const Color(0xFF5A3D2E),
      const Color(0xFFC89463),
      m.day,
    )!;
    final topR = Path()
      ..moveTo(x - hw * .92, y)
      ..lineTo(x + hw * .92, y)
      ..lineTo(x + hw, y + th)
      ..lineTo(x - hw, y + th)
      ..close();
    g.drawPath(topR, Paint()..color = light);
    final legH = seat < 4 ? size.height - y : s * .36;
    g.drawRect(
      Rect.fromLTWH(x - hw, y + th, hw * 2, legH),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, y + th),
          Offset(0, y + th + legH),
          [dark, Color.lerp(dark, Colors.black, .25)!],
        ),
    );
    g.drawLine(
      Offset(x - hw, y + th),
      Offset(x + hw, y + th),
      Paint()
        ..color = Colors.black.withValues(alpha: .18)
        ..strokeWidth = 2,
    );
    // a notebook and a pencil cup on the desk
    final nb = Path()
      ..moveTo(x - hw * .55, y + th * .15)
      ..lineTo(x - hw * .05, y + th * .15)
      ..lineTo(x, y + th * .95)
      ..lineTo(x - hw * .62, y + th * .95)
      ..close();
    g.drawPath(nb, Paint()..color = const Color(0xFFFDFBF5));
    g.drawRect(
      Rect.fromLTWH(x + hw * .55, y - th * 1.6, hw * .16, th * 1.7),
      Paint()..color = const Color(0xFF7FA7E8),
    );
    // the lamp's glow at night
    if (m.day < .6) {
      g.drawCircle(
        Offset(x, y),
        hw * .9,
        Paint()
          ..shader = ui.Gradient.radial(Offset(x, y), hw * .9, [
            const Color(0xFFFFD08A).withValues(alpha: (1 - m.day) * .35),
            const Color(0x00FFD08A),
          ]),
      );
    }
  }

  void _hand(Canvas g, Size size, RmChar c) {
    if (!c.write) return;
    final b = _box(size, c), tt = m.t + c.t0, s = b.s;
    final w = s * .62;
    final cx =
        b.x +
        s * .06 +
        (math.sin(tt * 9) * 0.012 + math.sin(tt * 2.3) * 0.02) / _spr * s;
    final cy = b.desk - s * .02 - (math.sin(tt * 9)).abs() * 0.004 / _spr * s;
    g.save();
    g.translate(cx, cy);
    g.rotate(-math.sin(tt * 9) * 0.04);
    _img(
      g,
      AnimeArt.layer(c.def, 'write'),
      Rect.fromLTWH(-w * .5, -w * .7, w, w),
    );
    g.restore();
  }

  void _papers(Canvas g, Size size) {
    for (final p in m.papers) {
      final seat = rmSeat(p.seat, size), u = seat.s / _spr;
      final pos = Offset(seat.x + (p.dx + p.x) * u, seat.desk - p.y * u);
      g.save();
      g.translate(pos.dx, pos.dy);
      g.rotate(p.rot);
      g.scale(1, math.cos(p.rot * .7).abs() * .8 + .2);
      final a = p.life < 1 ? p.life : 1.0;
      g.drawRect(
        Rect.fromCenter(center: Offset.zero, width: .28 * u, height: .2 * u),
        Paint()
          ..color = (p.yellow ? const Color(0xFFFFF4C7) : Colors.white)
              .withValues(alpha: a.clamp(0, 1)),
      );
      g.drawRect(
        Rect.fromCenter(center: Offset.zero, width: .28 * u, height: .2 * u),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.black.withValues(alpha: .12 * a.clamp(0, 1)),
      );
      g.restore();
    }
  }

  void _labels(Canvas g, Size size, RmChar c) {
    final b = _box(size, c), ms = m.t * 1000;
    final headTop = b.box.top + b.s * .02;
    if (c.me || c.yt || c.tagUntil > ms) {
      final first = c.name.split(' ').first;
      final tag =
          '${c.state == 'sleep'
              ? 'نايم · '
              : c.state == 'rest'
              ? 'استراحة · '
              : ''}$first${c.yt ? ' · فيديو' : ''}';
      _pill(
        g,
        Offset(b.x, headTop),
        tag,
        bg: c.me ? AppColors.green : Colors.black.withValues(alpha: .55),
        fs: 11,
      );
    }
    if (c.bubble.isNotEmpty && c.bubbleUntil > ms) {
      final a = ((c.bubbleUntil - ms) / 300).clamp(0.0, 1.0);
      _pill(
        g,
        Offset(b.x, headTop - 24),
        c.bubble,
        bg: Colors.white.withValues(alpha: a),
        fg: AppColors.text.withValues(alpha: a),
        fs: 13,
        max: size.width * .46,
        tail: true,
      );
    }
  }

  void _pill(
    Canvas g,
    Offset bottom,
    String s, {
    required Color bg,
    Color fg = Colors.white,
    double fs = 12,
    double? max,
    bool tail = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: fg,
          fontSize: fs,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: max ?? 140);
    final r = Rect.fromCenter(
      center: bottom - Offset(0, tp.height / 2 + 5),
      width: tp.width + 16,
      height: tp.height + 8,
    );
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(12));
    g.drawRRect(
      rr.shift(const Offset(0, 1.5)),
      Paint()..color = Colors.black.withValues(alpha: bg.a * .15),
    );
    g.drawRRect(rr, Paint()..color = bg);
    if (tail) {
      g.drawPath(
        Path()
          ..moveTo(r.center.dx - 6, r.bottom - 1)
          ..lineTo(r.center.dx, r.bottom + 7)
          ..lineTo(r.center.dx + 6, r.bottom - 1)
          ..close(),
        Paint()..color = bg,
      );
    }
    tp.paint(g, Offset(r.center.dx - tp.width / 2, r.top + 4));
  }

  @override
  bool shouldRepaint(RoomPainter o) => o.m != m;
}

/// Which character is under the finger (front row first).
String? rmHit(RoomModel m, Size size, Offset p) {
  final l = m.chars.values.toList()
    ..sort((a, b) => (a.seat >= 4 ? 1 : 0).compareTo(b.seat >= 4 ? 1 : 0));
  for (final c in l) {
    final s = rmSeat(c.seat, size);
    final r = Rect.fromLTRB(
      s.x - s.s * .3,
      s.desk - s.s * .8,
      s.x + s.s * .3,
      s.desk + s.s * .05,
    );
    if (r.contains(p)) return c.uid;
  }
  return null;
}

class RoomScene extends StatefulWidget {
  final String rid;
  final bool created;
  const RoomScene({super.key, required this.rid, this.created = false});
  @override
  State<RoomScene> createState() => _RoomSceneState();
}

class _RoomSceneState extends State<RoomScene>
    with SingleTickerProviderStateMixin {
  final model = RoomModel();
  final me = RmMe.instance;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Map? meta;
  Map members = {};
  final chat = <Map>[];
  final seen = <String>{};
  final invited = <String>{};
  int secs = 0, unread = 0, seat = 0;
  String st = 's', name = 'طالب', myChar = 'lulu';
  bool joined = false,
      idle = false,
      visible = true,
      advancing = false,
      gone = false;
  bool popSelf = false, writing = false;
  double lastTouch = 0;
  Map? prevPm;
  double sentAt = 0, pokeAt = 0;
  Timer? _beat, _tick, _fast, _slow, _day;
  late final AppLifecycleListener _life;
  final msg = TextEditingController();
  final msgFocus = FocusNode();

  String get rid => widget.rid;
  String get uid => Auth.instance.uid ?? '';
  int get now => Points.instance.now();
  double get _wall => DateTime.now().millisecondsSinceEpoch.toDouble();

  @override
  void initState() {
    super.initState();
    myChar = me.c;
    lastTouch = _wall;
    OneTimer.watch(this, 'rooms', () => StudyClock.roomStudying, () {
      _halted = true;
      StudyClock.roomStudying = false;
    });
    model.day = rmDaylight(DateTime.now());
    _ticker = createTicker((e) {
      final dt = ((e - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
      _last = e;
      model.step(dt);
    })..start();
    _life = AppLifecycleListener(
      onStateChange: (s) {
        visible = s == AppLifecycleState.resumed;
        if (visible) _beatNow();
        _studyFlag();
      },
    );
    _enter();
  }

  @override
  void dispose() {
    _leave();
    _ticker.dispose();
    _life.dispose();
    msg.dispose();
    msgFocus.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> _enter() async {
    final a = Auth.instance;
    await Points.instance.syncClock();
    try {
      final r = await Future.wait([
        a.getAs('rmRooms/$rid/members'),
        a.getAs('users/$uid'),
        a.getAs('rmRooms/$rid/meta'),
      ]);
      if (!mounted) return;
      if (r[2] is! Map) {
        _toast(context, 'الغرفة انسدت');
        await _remember(rid, '', drop: true);
        if (mounted) Navigator.of(context).pop();
        return;
      }
      meta = r[2] as Map;
      final cur = r[0] is Map ? r[0] as Map : {};
      final u = r[1] is Map ? r[1] as Map : {};
      final fn = '${u['fullName'] ?? ''}'.trim();
      name = (fn.isEmpty ? 'طالب' : fn).characters.take(40).toString();
      final t = now;
      final present = cur.entries
          .where(
            (e) =>
                e.key != uid &&
                e.value is Map &&
                t - _n((e.value as Map)['at']) < rmGone,
          )
          .toList();
      if (present.length >= rmMax) {
        _toast(context, 'الغرفة مليانة ($rmMax طلاب)');
        Navigator.of(context).pop();
        return;
      }
      seat = rmFreeSeat(present.map((e) => (e.value as Map)['s'] as num?));
      final ok = await a.putAs('rmRooms/$rid/members/$uid', {
        'n': name,
        'c': myChar,
        's': seat,
        'st': 's',
        'at': {'.sv': 'timestamp'},
        'm': 0,
        'j': DateTime.now().millisecondsSinceEpoch,
      });
      if (!mounted) return;
      if (!ok) {
        _toast(context, 'ما كدرت أدخل الغرفة');
        Navigator.of(context).pop();
        return;
      }
      joined = true;
      members = {
        ...cur,
        uid: {
          'n': name,
          'c': myChar,
          's': seat,
          'st': 's',
          'at': t,
          'm': 0,
          'j': t,
        },
      };
      _members();
      _studyFlag();
      setState(() {});
      _beat = Timer.periodic(_heart, (_) => _beatNow());
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _tickNow());
      _fast = Timer.periodic(
        const Duration(milliseconds: 1500),
        (_) => _pollFast(),
      );
      _slow = Timer.periodic(const Duration(seconds: 3), (_) => _pollSlow());
      _day = Timer.periodic(
        const Duration(minutes: 1),
        (_) => model.day = rmDaylight(DateTime.now()),
      );
      _pollSlow();
      _toast(
        context,
        widget.created ? 'انفتحت الغرفة. دز الرمز لأصدقائك' : 'دخلت الغرفة',
      );
      Future.delayed(const Duration(milliseconds: 3500), () {
        if (mounted) {
          _toast(context, 'اضغط على شخصية تعصّب، وكبسة طويلة تدلّلها');
        }
      });
      if (widget.created) {
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) _invite();
        });
      }
    } catch (e) {
      if (!mounted) return;
      _toast(context, 'ما كدرت أدخل الغرفة، ${_err(e)}');
      Navigator.of(context).pop();
    }
  }

  void _leave() {
    for (final t in [_beat, _tick, _fast, _slow, _day]) {
      t?.cancel();
    }
    StudyClock.roomStudying = false;
    OneTimer.forget(this);
    unawaited(earn.leave());
    if (joined && !gone) Auth.instance.putAs('rmRooms/$rid/members/$uid', null);
    me.save(push: true);
  }

  /// The panel ended my studying in this visit.
  bool _halted = false;

  void _studyFlag() => StudyClock.roomStudying = OneTimer.counts(
    'rooms',
    joined && st == 's' && !idle && visible && !_halted,
    StudyClock.roomStudying,
  );

  Map<String, dynamic> _rec() => {
    'c': myChar,
    'st': st == 'r' || st == 'z' ? st : 's',
    'at': {'.sv': 'timestamp'},
    'm': secs ~/ 60,
  };

  void _beatNow() {
    if (joined && !gone) {
      Auth.instance.patchAs('rmRooms/$rid/members/$uid', _rec());
    }
  }

  void _state(String s, {bool auto = false}) {
    if (!auto) {
      lastTouch = _wall;
      idle = false;
    }
    st = s;
    final m = members[uid];
    if (m is Map) members[uid] = {...m, 'st': s};
    _beatNow();
    _studyFlag();
    _members();
    if (mounted) setState(() {});
  }

  void _touch() {
    lastTouch = _wall;
    if (idle) {
      idle = false;
      _state('s', auto: true);
    }
  }

  // ---------- reading the room ----------

  Future<void> _pollFast() async {
    final a = Auth.instance;
    try {
      final r = await Future.wait([
        a.getAs('rmRooms/$rid/members'),
        a.getAs(
          'rmRooms/$rid/ev',
          query: {'orderBy': '"\$key"', 'limitToLast': '15'},
        ),
      ]);
      if (!mounted || gone) return;
      if (r[0] is Map) {
        members = r[0] as Map;
        if (members[uid] == null && joined) {
          // the connection dropped for long: sit down again
          _beatNow();
          Auth.instance.putAs('rmRooms/$rid/members/$uid', {
            'n': name,
            's': seat,
            'j': DateTime.now().millisecondsSinceEpoch,
            ..._rec(),
          });
        }
        _members();
      }
      if (r[1] is Map) {
        for (final e in (r[1] as Map).entries) {
          _event('${e.key}', e.value);
        }
      }
    } catch (_) {}
  }

  Future<void> _pollSlow() async {
    final a = Auth.instance;
    try {
      final r = await Future.wait([
        a.getAs('rmRooms/$rid/meta'),
        a.getAs(
          'rmRooms/$rid/chat',
          query: {'orderBy': '"\$key"', 'limitToLast': '40'},
        ),
      ]);
      if (!mounted || gone) return;
      if (r[0] is! Map) {
        gone = true;
        _toast(context, 'الغرفة انسدت');
        await _remember(rid, '', drop: true);
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
      final prev = meta;
      meta = r[0] as Map;
      final pa = prev?['pm'] is Map
          ? '${prev!['pm']['k']}${prev['pm']['e']}'
          : '';
      final pb = meta!['pm'] is Map
          ? '${meta!['pm']['k']}${meta!['pm']['e']}'
          : '';
      if (pa != pb) _phase(meta!['pm'] is Map ? meta!['pm'] as Map : null);
      if (r[1] is Map) {
        final l = (r[1] as Map).entries.toList()
          ..sort((x, y) => '${x.key}'.compareTo('${y.key}'));
        for (final e in l) {
          _chatIn('${e.key}', e.value);
        }
      }
      setState(() {});
    } catch (_) {}
  }

  /// Everybody in the room, as the painter wants them.
  void _members() {
    final t = now, list = <Map>[];
    members.forEach((k, v) {
      if (v is! Map || v['c'] is! String) return;
      if (k != uid && t - _n(v['at']) > rmGone) return;
      list.add({
        'uid': k,
        'name': '${v['n'] ?? 'طالب'}',
        'char': v['c'],
        'state':
            const {'s': 'study', 'r': 'rest', 'z': 'sleep'}[v['st']] ?? 'study',
        'seat': v['s'] is num ? (v['s'] as num).toInt() : -1,
        'j': _n(v['j']),
        'me': k == uid,
        'yt': v['y'] == true,
      });
    });
    list.sort((a, b) => _n(a['j']).compareTo(_n(b['j'])));
    model.setMembers(list);
    if (mounted) setState(() {});
  }

  void _event(String key, Object? v) {
    if (seen.contains(key) || v is! Map) return;
    seen.add(key);
    if (now - _n(v['at']) > 12000) return;
    if (v['u'] == uid) return;
    if (v['t'] == 'shake') {
      model.shake(1);
      HapticFeedback.mediumImpact();
      return;
    }
    final target = v['t'] == 'poke' || v['t'] == 'pet' ? v['to'] : v['u'];
    if (target is String && model.chars.containsKey(target)) {
      model.react(target, '${v['t']}');
    }
  }

  void _chatIn(String key, Object? v) {
    if (seen.contains('c$key') || v is! Map) return;
    seen.add('c$key');
    chat.add({...v, 'k': key});
    if (chat.length > 60) chat.removeAt(0);
    final fresh = now - _n(v['at']) < 15000;
    if (fresh && v['u'] != uid) unread++;
    if (!fresh) return;
    final txt = '${v['m'] ?? ''}';
    model.say('${v['u']}', txt.characters.take(60).toString(), 3200);
    final pos = rmPos.any(txt.contains), neg = rmNeg.any(txt.contains);
    var hit = false;
    members.forEach((k, mm) {
      if (mm is! Map || k == v['u']) return;
      final ch = charById('${mm['c']}');
      final first = '${mm['n'] ?? ''}'.split(' ').first;
      if (txt.contains(ch.n) || (first.length > 2 && txt.contains(first))) {
        hit = true;
        if (neg) {
          model.react(k, 'poke', 'ليش تكلي هيج؟');
          model.react(k, 'poke');
        } else if (pos) {
          model.react(k, 'pet');
        } else {
          model.react(k, 'hi');
        }
      }
    });
    if (!hit && pos && !neg) model.react('${v['u']}', 'cheer');
  }

  // ---------- the clock: minutes studied, the focus timer, sleeping when idle ----------

  void _tickNow() {
    if (!joined || gone) return;
    final w = _wall;
    if (!idle && st == 's' && w - lastTouch > rmIdle) {
      idle = true;
      _state('z', auto: true);
      _toast(context, 'نمت الشخصية... المس الشاشة وصحّيها');
    }
    // not beside another timer (one_timer.dart)
    _studyFlag();
    if (StudyClock.roomStudying) {
      secs++;
      if (secs % 60 == 0) _minute();
    }
    final pm = meta?['pm'] is Map ? meta!['pm'] as Map : null, n = now;
    if (pm != null && pm['e'] is num) {
      final left = (pm['e'] as num).toInt() - n, f = pm['k'] == 'f';
      model
        ..clkTime = rmClock(left)
        ..clkLabel = f ? 'تركيز جماعي' : 'استراحة'
        ..clkSub = f ? 'ركزوا سوا' : 'ارتاحوا شوية'
        ..clkKind = f ? 'f' : 'b'
        ..clkFrac = (1 - left / ((f ? rmFocus : rmBreak) * 60000)).clamp(0, 1);
      if (left <= -1500 && meta!['host'] == uid && !advancing) _advance(pm);
    } else {
      model
        ..clkTime = rmClock(secs * 1000)
        ..clkLabel = 'وقت دراستك'
        ..clkSub = st == 's'
            ? 'دا تدرس'
            : st == 'r'
            ? 'استراحة'
            : 'نايم'
        ..clkKind = ''
        ..clkFrac = 0;
    }
    setState(() {});
  }

  /// Points and minutes, like غرفتي (room_earn.dart).
  final earn = RoomEarn();

  void _minute() {
    if (Auth.instance.signedIn) unawaited(earn.minute());
    final before = me.min;
    me.min++;
    me.save(push: true);
    final opened = animeChars
        .where((c) => c.unlock > before && c.unlock <= me.min)
        .toList();
    if (opened.isNotEmpty) {
      _toast(
        context,
        'انفتحت شخصية جديدة: ${opened.map((c) => c.n).join('، ')}!',
      );
      model.react(uid, 'cheer', 'مبروك! شخصية جديدة');
      HapticFeedback.heavyImpact();
    }
  }

  Future<void> _advance(Map pm) async {
    advancing = true;
    final p = pm['k'] == 'f' ? {'k': 'b', 'e': now + rmBreak * 60000} : null;
    await Auth.instance.patchAs('rmRooms/$rid/meta', {'pm': p});
    advancing = false;
  }

  void _phase(Map? pm) {
    if (pm != null && pm['k'] == 'f') {
      _state('s', auto: true);
      _toast(context, 'بدأ التركيز الجماعي $rmFocus دقيقة');
      model.react(uid, 'hi', 'يلا نركز!');
    } else if (pm != null && pm['k'] == 'b') {
      _state('r', auto: true);
      _toast(context, 'استراحة $rmBreak دقائق، ارتاحوا');
      model.react(uid, 'cheer', 'عاشت ايدكم!');
    } else if (st == 'r' && prevPm != null && prevPm!['k'] == 'b') {
      _state('s', auto: true);
    }
    prevPm = pm;
  }

  Future<void> _pm(bool on) async {
    if (meta?['host'] != uid) return;
    Navigator.of(context).pop();
    final ok = await Auth.instance.patchAs('rmRooms/$rid/meta', {
      'pm': on ? {'k': 'f', 'e': now + rmFocus * 60000} : null,
    });
    if (!ok && mounted) _toast(context, 'ما اشتغل المؤقت');
    _pollSlow();
  }

  // ---------- reactions ----------

  void _emit(String t, [String? to]) {
    final id = rmNewId();
    seen.add(id);
    final a = Auth.instance;
    a.putAs('rmRooms/$rid/ev/$id', {'u': uid, 't': t, 'at': now, 'to': ?to});
    Future.delayed(
      const Duration(seconds: 30),
      () => a.putAs('rmRooms/$rid/ev/$id', null),
    );
  }

  void _poke(String who) {
    final n = _wall;
    if (n - pokeAt < 450) return;
    pokeAt = n;
    lastTouch = n;
    model.react(who, 'poke');
    _emit('poke', who);
  }

  void _pet(String who) {
    lastTouch = _wall;
    model.react(who, 'pet');
    _emit('pet', who);
    HapticFeedback.lightImpact();
  }

  void _shake() {
    lastTouch = _wall;
    model.shake(1);
    _emit('shake');
    HapticFeedback.heavyImpact();
  }

  void _cheer() {
    model.react(uid, 'cheer');
    _emit('cheer');
  }

  void _toggle() => _state(st == 's' ? 'r' : 's');

  Future<void> _send() async {
    final m = filterBadWords(msg.text.trim()).clean.trim();
    if (m.isEmpty) return;
    final n = _wall;
    if (n - sentAt < 900) return;
    sentAt = n;
    lastTouch = n;
    msg.clear();
    setState(() => writing = false);
    final ok = await Auth.instance.putAs('rmRooms/$rid/chat/${rmNewId()}', {
      'u': uid,
      'm': m.characters.take(140).toString(),
      'at': now,
    });
    if (!ok && mounted) _toast(context, 'ما انرسلت');
    _pollSlow();
  }

  // ---------- sheets ----------

  Future<T?> _sheet<T>(Widget Function(BuildContext, StateSetter) b) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.bg,
        showDragHandle: true,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(c).viewInsets.bottom,
            ),
            child: SafeArea(child: b(c, set)),
          ),
        ),
      );

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
    ),
  );

  void _timerSheet() {
    final host = meta?['host'] == uid, pm = meta?['pm'];
    _sheet(
      (c, _) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title('التركيز الجماعي'),
            Text(
              pm is Map
                  ? (pm['k'] == 'f'
                        ? 'الغرفة بتركيز الحين.'
                        : 'الغرفة باستراحة.')
                  : 'ابدأ جلسة $rmFocus دقيقة تركيز و$rmBreak استراحة ويا كل اللي بالغرفة.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            if (!host)
              const Text(
                'صاحب الغرفة هو اللي يشغل المؤقت.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              )
            else if (pm is Map)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                onPressed: () => _pm(false),
                icon: const AkIcon(Icons.stop),
                label: const Text('أوقف المؤقت'),
              )
            else
              FilledButton.icon(
                onPressed: () => _pm(true),
                icon: const AkIcon(Icons.play_arrow),
                label: Text('ابدأ تركيز $rmFocus دقيقة'),
              ),
          ],
        ),
      ),
    );
  }

  void _chars() {
    _sheet(
      (c, set) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          children: [
            _title('اختار شخصيتك'),
            CharGrid(
              current: myChar,
              onPick: (d) {
                if (!me.open(d)) {
                  _toast(
                    context,
                    'تفتح بعد ${d.unlock - me.min} دقيقة دراسة بالغرفة',
                  );
                  return;
                }
                me.c = d.id;
                myChar = d.id;
                me.save(push: true);
                final m = members[uid];
                if (m is Map) members[uid] = {...m, 'c': d.id};
                _beatNow();
                _members();
                Navigator.of(c).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _chatLog() {
    unread = 0;
    setState(() {});
    final input = TextEditingController();
    _sheet((c, set) {
      return SizedBox(
        height: MediaQuery.of(c).size.height * .6,
        child: Column(
          children: [
            _title('دردشة الغرفة'),
            Expanded(
              child: chat.isEmpty
                  ? const Center(
                      child: Text(
                        'ماكو رسائل بعد. سلّم على أصدقائك!',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : ListView(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final x in chat.reversed)
                          Align(
                            alignment: x['u'] == uid
                                ? AlignmentDirectional.centerStart
                                : AlignmentDirectional.centerEnd,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              constraints: const BoxConstraints(maxWidth: 300),
                              decoration: BoxDecoration(
                                color: x['u'] == uid
                                    ? AppColors.greenLight
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    x['u'] == uid
                                        ? 'أنت'
                                        : '${(members[x['u']] is Map ? members[x['u']]['n'] : null) ?? 'طالب'}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text('${x['m'] ?? ''}'),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      maxLength: 140,
                      decoration: const InputDecoration(
                        hintText: 'اكتب رسالة... جرب تكتب اسم شخصية وكلمة حلوة',
                        counterText: '',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) {
                        msg.text = input.text;
                        input.clear();
                        _send().then((_) => set(() {}));
                      },
                    ),
                  ),
                  IconButton.filled(
                    onPressed: () {
                      msg.text = input.text;
                      input.clear();
                      _send().then((_) => set(() {}));
                    },
                    icon: const AkIcon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }).then((_) => input.dispose());
  }

  Future<void> _share() async {
    final t = '${meta?['title'] ?? 'غرفة دراسة'}';
    final url = '$appSiteUrl?rm=$rid';
    final text =
        'ادرس وياي بغرفة "$t" بتطبيق أكـادمي السادس. رمز الغرفة: $rid\n$url';
    try {
      final r = await SharePlus.instance.share(ShareParams(text: text));
      if (r.status != ShareResultStatus.unavailable) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _toast(context, 'انسخ الرمز والرابط');
  }

  Future<void> _invite() async {
    final a = Auth.instance;
    List<Map> fr = [];
    try {
      final v = await a.getAs('friends/$uid');
      fr = [
        if (v is Map)
          for (final e in v.entries)
            {if (e.value is Map) ...e.value as Map, 'uid': e.key},
      ];
    } catch (_) {}
    if (!mounted) return;
    _sheet(
      (c, set) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title('ادعُ أصدقاءك'),
            if (fr.isEmpty)
              const Text(
                'ما عندك أصدقاء بالتطبيق بعد. ضيفهم من صفحة الأصدقاء، أو دزلهم الرمز.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              )
            else
              for (final f in fr)
                ListTile(
                  title: Text(
                    '${f['name'] ?? 'طالب'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: members[f['uid']] != null
                      ? const Text(
                          'بالغرفة',
                          style: TextStyle(color: AppColors.green),
                        )
                      : FilledButton(
                          onPressed: invited.contains(f['uid'])
                              ? null
                              : () async {
                                  final ok = await a.putAs(
                                    'rmInvites/${f['uid']}/$rid',
                                    {
                                      'from': uid,
                                      'fn': name,
                                      't': '${meta?['title'] ?? ''}'.characters
                                          .take(40)
                                          .toString(),
                                      'at': now,
                                    },
                                  );
                                  if (ok) {
                                    invited.add('${f['uid']}');
                                    set(() {});
                                  } else if (mounted) {
                                    _toast(context, 'ما انرسلت الدعوة');
                                  }
                                },
                          child: Text(
                            invited.contains(f['uid']) ? 'انرسلت' : 'ادعه',
                          ),
                        ),
                ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _share,
              icon: const AkIcon(Icons.share),
              label: const Text('دز الرمز والرابط'),
            ),
          ],
        ),
      ),
    );
  }

  void _menu() {
    final host = meta?['host'] == uid;
    setState(() => popSelf = false);
    Widget item(IconData i, String t, VoidCallback f, {Color? color}) =>
        ListTile(
          leading: AkIcon(i, color: color),
          title: Text(
            t,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          onTap: () {
            Navigator.of(context).pop();
            f();
          },
        );
    _sheet(
      (c, _) => SingleChildScrollView(
        child: Column(
          children: [
            _title('${meta?['title'] ?? ''}'),
            item(Icons.chat_bubble_outline, 'اكتب رسالة', _write),
            item(
              Icons.forum_outlined,
              'سجل الدردشة${unread > 0 ? ' ($unread)' : ''}',
              _chatLog,
            ),
            item(
              st == 'r' ? Icons.menu_book : Icons.coffee_outlined,
              st == 'r' ? 'ارجع ادرس' : 'استراحة',
              _toggle,
            ),
            item(Icons.auto_awesome, 'غيّر شخصيتي', _chars),
            item(Icons.vibration, 'هزّة للغرفة', _shake),
            item(Icons.celebration_outlined, 'شجّع الكل', _cheer),
            item(Icons.person_add_alt, 'ادعُ أصدقاء', _invite),
            item(Icons.share, 'دز رمز الغرفة', _share),
            if (host)
              item(
                Icons.delete_outline,
                'سدّ الغرفة للكل',
                _end,
                color: AppColors.red,
              ),
            item(
              Icons.logout,
              'اطلع من الغرفة',
              () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _end() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تسد الغرفة؟'),
        content: const Text('كل الطلاب يطلعون منها وتنمسح.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('لا، رجوع'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إي، سدها'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    gone = true;
    await _remember(rid, '', drop: true);
    await Auth.instance.putAs('rmRooms/$rid', null);
    if (mounted) Navigator.of(context).pop();
  }

  void _write() {
    setState(() {
      popSelf = false;
      writing = true;
    });
    Future.delayed(
      const Duration(milliseconds: 50),
      () => msgFocus.requestFocus(),
    );
  }

  // ---------- the screen ----------

  @override
  Widget build(BuildContext context) {
    final count = model.chars.length;
    return Scaffold(
      backgroundColor: const Color(0xFF1E1A2B),
      body: Listener(
        onPointerDown: (_) => _touch(),
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, box) {
                  final size = Size(box.maxWidth, box.maxHeight);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      final who = rmHit(model, size, d.localPosition);
                      if (who == null) {
                        setState(() => popSelf = false);
                      } else if (who == uid) {
                        setState(() => popSelf = !popSelf);
                      } else {
                        setState(() => popSelf = false);
                        _poke(who);
                      }
                    },
                    onLongPressStart: (d) {
                      final who = rmHit(model, size, d.localPosition);
                      if (who != null) _pet(who);
                    },
                    child: CustomPaint(painter: RoomPainter(model), size: size),
                  );
                },
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                    child: Row(
                      children: [
                        _ib(
                          Icons.arrow_forward,
                          'خروج',
                          () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: _glass,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${meta?['title'] ?? '...'}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: _share,
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.link,
                                        color: Colors.white70,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        rid,
                                        textDirection: TextDirection.ltr,
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const AkIcon(
                                  Icons.groups,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '$count',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Badge(
                          isLabelVisible: unread > 0,
                          smallSize: 9,
                          child: _ib(Icons.more_horiz, 'القائمة', _menu),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: _timerSheet,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: _glass.copyWith(
                        color: model.clkKind == 'f'
                            ? const Color(0xCCE0712C)
                            : model.clkKind == 'b'
                            ? const Color(0xCC4B6CD0)
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AkIcon(
                            Icons.timer_outlined,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            model.clkTime,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            model.clkLabel,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (popSelf) _selfPop(),
                  if (writing) _writeBar(),
                  if (!joined)
                    const Padding(
                      padding: EdgeInsets.all(30),
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration get _glass => BoxDecoration(
    color: Colors.black.withValues(alpha: .38),
    borderRadius: BorderRadius.circular(20),
  );

  Widget _ib(IconData i, String tip, VoidCallback f) => Material(
    color: Colors.black.withValues(alpha: .38),
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tip,
      onPressed: f,
      icon: AkIcon(i, color: Colors.white),
    ),
  );

  Widget _selfPop() {
    Widget b(IconData i, String t, VoidCallback f) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          setState(() => popSelf = false);
          f();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              AkIcon(i, color: AppColors.green),
              const SizedBox(height: 2),
              Text(
                t,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black26)],
      ),
      child: Row(
        children: [
          b(Icons.chat_bubble_outline, 'اكتب', _write),
          b(
            st == 'r' ? Icons.menu_book : Icons.coffee_outlined,
            st == 'r' ? 'ادرس' : 'استراحة',
            _toggle,
          ),
          b(Icons.auto_awesome, 'شخصيتي', _chars),
          b(Icons.vibration, 'هزّة', _shake),
        ],
      ),
    );
  }

  Widget _writeBar() => Container(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black26)],
    ),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: msg,
            focusNode: msgFocus,
            maxLength: 140,
            textInputAction: TextInputAction.send,
            decoration: const InputDecoration(
              hintText: 'اكتب رسالة...',
              counterText: '',
              border: InputBorder.none,
            ),
            onSubmitted: (_) => _send(),
          ),
        ),
        IconButton(
          onPressed: () => setState(() => writing = false),
          icon: const AkIcon(Icons.close),
        ),
        IconButton.filled(onPressed: _send, icon: const AkIcon(Icons.send)),
      ],
    ),
  );
}
