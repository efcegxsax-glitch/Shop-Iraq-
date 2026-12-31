import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../widgets/screen_on.dart';
import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/points.dart';
import '../data/rtdb.dart';
import '../data/yr_voice.dart';
import '../widgets/common.dart';
import 'account_pages.dart';
import '../widgets/vip.dart';
import 'student_profile.dart';
import 'chat_pages.dart' show filterBadWords, liteImg, MyProfile;
import 'teachers_page.dart' show Channel, parseChannels;
import '../widgets/gold_seal.dart';

/// غرفة يوتيوب جماعية (js/ytroom.js): a student opens a room, invites
/// friends, and the host picks what plays; everyone's player follows the
/// host's pick, but each one pauses, rewinds and changes speed on their own.
/// Everyone sees how far the others got, who finished, and "ما فهمت هنا"
/// marks at a moment of the video. Notes and questions stay with the room, a
/// shared review list, quick replies, and points for real watching.
///
/// ytRooms/{rid}/meta {host, title, at, cur, cap?, pv?, pin?} · queue/{k}
/// {v, t, by, at} · members/{uid} {n, a, j} · kicked/{uid} · prog/{uid}
/// {k, t, d, p, at} · done/{uid}/{k} · react/{uid} {r, at} · chat/{id} ·
/// notes/{id} · todo/{id}; ytInvites/{uid}/{rid}; ytRoomPw/{rid} (the sha256
/// of "rid:password"); ytRoomJoin/{rid}/{uid} (the proof while joining).
///
/// The voice line inside the room (WebRTC, the same mesh as the website's)
/// lives in data/yr_voice.dart.

const yrMaxMembers = 12, yrDoneAt = .95;
const yrEvery = 300,
    yrPer = 10,
    yrDonePts = 15,
    yrGroupPts = 10,
    yrDayCap = 250,
    yrCheckMin = 240,
    yrCheckMax = 420,
    yrFreeze = 20 * 60000;
const yrSpeeds = [1.0, 1.25, 1.5, 2.0];

const yrReacts = {
  'ok': (Icons.thumb_up_alt_outlined, 'فهمت', Color(0xFF16A34A)),
  'imp': (Icons.star_rounded, 'مهم', Color(0xFFF59E0B)),
  'hard': (Icons.help_outline, 'صعب', Color(0xFFE11D48)),
};
const yrNoteKinds = {
  'q': (Icons.back_hand_outlined, 'ما فهمت هنا', Color(0xFFF59E0B)),
  'hard': (Icons.help_outline, 'صعب', Color(0xFFE11D48)),
  'imp': (Icons.star_rounded, 'مهم', Color(0xFFF59E0B)),
  'ok': (Icons.thumb_up_alt_outlined, 'فهمت', Color(0xFF16A34A)),
  'note': (Icons.edit_note, 'ملاحظة', Color(0xFF2563EB)),
  'ask': (Icons.contact_support_outlined, 'سؤال', Color(0xFF7C3AED)),
  'ans': (Icons.chat_bubble_outline, 'جواب', Color(0xFF0D9488)),
};
const yrFeatDef = {'ask': 1, 'todo': 1, 'voice': 1, 'quick': 1};
const yrFeatInfo = {
  'ask': (
    Icons.contact_support_outlined,
    'أسئلة على لحظة',
    'اسأل صديقك عند دقيقة وهو يجاوبك عندها',
  ),
  'todo': (Icons.checklist, 'قائمة المراجعة', 'قائمة مشتركة تؤشرون عليها'),
  'voice': (Icons.mic_none, 'الصوت', 'تحكون سوا وانتو تشوفون'),
  'quick': (Icons.bolt, 'ردود سريعة', 'أزرار جاهزة بالدردشة'),
};
const yrModes = {
  'quiet': ('هادئ', {'ask': 0, 'todo': 0, 'voice': 0, 'quick': 0}),
  'study': ('دراسة', {'ask': 1, 'todo': 1, 'voice': 0, 'quick': 0}),
  'talk': ('سوالف', {'ask': 0, 'todo': 0, 'voice': 1, 'quick': 1}),
  'all': ('الكل', {'ask': 1, 'todo': 1, 'voice': 1, 'quick': 1}),
};
const yrQuick = [
  ('ممتاز', false),
  ('تمام', false),
  ('وقّف شوية', true),
  ('أعيد؟', true),
  ('اشرحلي', true),
  ('ما سمعت', false),
];

final _rnd = math.Random();
final _vid = RegExp(r'^[A-Za-z0-9_-]{11}$');
num _n(Object? v) => v is num ? v : 0;
String _s(Object? v, [String d = '']) => v == null ? d : '$v';
String _cut(String s, int n) => s.characters.take(n).toString();

/// The website's extractYoutubeId().
String? ytVideoId(String input) {
  final v = input.trim();
  if (_vid.hasMatch(v)) return v;
  final m = RegExp(
    r'(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/embed/|youtube\.com/shorts/)([a-zA-Z0-9_-]{11})',
  ).firstMatch(v);
  return m?.group(1);
}

/// m:ss
String yrClock(num s) {
  final x = s < 0 ? 0 : s.floor();
  return '${x ~/ 60}:${(x % 60).toString().padLeft(2, '0')}';
}

/// The hash a password room keeps: sha256 of "rid:password", in hex.
String yrPwHash(String rid, String pw) =>
    sha256.convert(utf8.encode('$rid:$pw')).toString();

/// Like the website's newId(): the time in base 36 (last 5) + 5 random.
String yrNewId([math.Random? r]) {
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  const a = '0123456789abcdefghijklmnopqrstuvwxyz';
  final g = r ?? _rnd;
  return t.substring(math.max(0, t.length - 5)) +
      List.generate(5, (_) => a[g.nextInt(36)]).join();
}

/// A room link (…?yr=id) or a bare id.
String? yrCodeOf(String v) {
  final m =
      RegExp(r'[?&]yr=([a-z0-9]{6,20})', caseSensitive: false).firstMatch(v) ??
      RegExp(r'^([a-z0-9]{6,20})$', caseSensitive: false).firstMatch(v.trim());
  return m?.group(1)?.toLowerCase();
}

/// PT1H2M3S → seconds.
int isoDuration(String s) {
  final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?').firstMatch(s);
  if (m == null) return 0;
  int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  return g(1) * 3600 + g(2) * 60 + g(3);
}

String yrToday([DateTime? d]) {
  final x = d ?? DateTime.now();
  return '${x.year}-${x.month}-${x.day}';
}

String yrThumb(String v) => 'https://i.ytimg.com/vi/$v/mqdefault.jpg';

/// Where a member is on a video: (state, label, percent).
(String, String, int) yrStatus(Map? p, bool done, String key, int now) {
  if (done) return ('done', 'خلص', 100);
  if (p == null || p['k'] != key) {
    return (
      'off',
      p != null && now - _n(p['at']) < 60000 ? 'بفيديو ثاني' : 'مو متصل',
      0,
    );
  }
  final d = _n(p['d']);
  final pct = d > 0 ? math.min(99, (_n(p['t']) / d * 100).round()) : 0;
  if (now - _n(p['at']) > 60000) return ('off', 'مو متصل', pct);
  return _n(p['p']) != 0 ? ('play', 'يشاهد', pct) : ('pause', 'واكف', pct);
}

/// The day's watching points, kept on the phone (isp_yrp_{uid}).
class YrLedger {
  String day;
  num earned, pend;
  int fails, frozen;
  Map<String, num> vids;
  Map<String, int> done, grp;
  YrLedger(this.day, {this.frozen = 0})
    : earned = 0,
      pend = 0,
      fails = 0,
      vids = {},
      done = {},
      grp = {};

  static YrLedger parse(String? raw, String day, int now) {
    Map? j;
    try {
      j = raw == null ? null : jsonDecode(raw) as Map?;
    } catch (_) {}
    final fz = j != null && _n(j['frozen']) > now ? _n(j['frozen']).toInt() : 0;
    if (j == null || j['day'] != day) return YrLedger(day, frozen: fz);
    Map<String, T> m<T>(Object? v, T Function(Object?) f) => {
      if (v is Map)
        for (final e in v.entries) '${e.key}': f(e.value),
    };
    return YrLedger(day, frozen: _n(j['frozen']).toInt())
      ..earned = _n(j['earned'])
      ..pend = _n(j['pend'])
      ..fails = _n(j['fails']).toInt()
      ..vids = m(j['vids'], _n)
      ..done = m(j['done'], (v) => _n(v).toInt())
      ..grp = m(j['grp'], (v) => _n(v).toInt());
  }

  Map toJson() => {
    'day': day,
    'earned': earned,
    'vids': vids,
    'fails': fails,
    'frozen': frozen,
    'done': done,
    'grp': grp,
    'pend': pend,
  };
}

/// Why points are (or aren't) counting this second; '' = counting.
String yrEarnWhy({
  required bool signedIn,
  required YrLedger l,
  required int now,
  required bool playing,
  bool hidden = false,
  bool mute = false,
  bool check = false,
  num seen = 0,
  num dur = 0,
  bool jumped = false,
}) {
  if (!signedIn) return 'سجّل دخولك حتى تنحسب نقاط';
  if (l.earned >= yrDayCap) return 'وصلت حد نقاط اليوم ($yrDayCap)';
  if (l.frozen > now) {
    final d = DateTime.fromMillisecondsSinceEpoch(l.frozen);
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return 'ما جاوبت التحقق، النقاط ترجع الساعة $h:${d.minute.toString().padLeft(2, '0')}';
  }
  if (l.fails >= 2) return 'النقاط واكفة اليوم لأن ما جاوبت التحقق مرتين';
  if (!playing) return 'شغّل الفيديو حتى تنحسب نقاط';
  if (hidden) return 'رجع للتطبيق حتى تنحسب نقاط';
  if (mute) return 'افتح الصوت حتى تنحسب نقاط';
  if (check) return 'جاوب التحقق';
  if (dur > 0 && seen >= dur) return 'هذا الفيديو خلصت نقاطه اليوم';
  if (jumped) return 'قدّمت الفيديو، النقاط تنحسب على المشاهدة بس';
  return '';
}

void _toast(BuildContext context, String s) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(s)));

bool _denied(Object e) =>
    '$e'.contains('denied') || '$e'.contains('ermission') || '$e' == 'false';

Future<List<Map>> _recent() async {
  final p = await SharedPreferences.getInstance();
  try {
    return [
      for (final x in jsonDecode(p.getString('isp_yr_recent') ?? '[]') as List)
        if (x is Map && x['rid'] != null) x,
    ].take(6).toList();
  } catch (_) {
    return [];
  }
}

Future<void> _remember(String rid, String t, {bool drop = false}) async {
  final l = (await _recent())..removeWhere((x) => x['rid'] == rid);
  if (!drop) l.insert(0, {'rid': rid, 't': _cut(t.isEmpty ? 'غرفة' : t, 40)});
  final p = await SharedPreferences.getInstance();
  await p.setString('isp_yr_recent', jsonEncode(l.take(6).toList()));
}

Future<bool> _premRooms() async {
  try {
    final c = await Rtdb.instance.cached('premCfg');
    final f = c is Map ? c['f'] : null;
    return !(f is Map && f['rooms'] == false);
  } catch (_) {
    return true;
  }
}

Future<Map<String, Object?>> _meEntry() async {
  final u = await MyProfile.get();
  final n = _s(u['fullName']).trim();
  return {
    'n': _cut(n.isEmpty ? 'طالب' : n, 40),
    'a': liteImg(_s(u['avatar'])),
    'j': Points.instance.now(),
  };
}

void _declineInvite(String rid) {
  final a = Auth.instance;
  if (a.signedIn) a.putAs('ytInvites/${a.uid}/$rid', null);
}

Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String text,
  required String ok,
  String hint = '',
}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            obscureText: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(hintText: hint),
            onSubmitted: (v) => Navigator.pop(d, v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: Text(ok),
        ),
      ],
    ),
  );
}

Future<bool> _confirm(BuildContext context, String text, String ok) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('لا'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(ok),
          ),
        ],
      ),
    ) ==
    true;

/// Joins a room (checks: closed, kicked, full, password) and opens it.
/// [proof] is the password hash an invite carried.
Future<void> yrJoin(
  BuildContext context,
  String rid, {
  String proof = '',
}) async {
  final a = Auth.instance;
  if (!a.signedIn) return _toast(context, 'سجّل دخولك أول');
  final nav = Navigator.of(context);
  try {
    final r = await Future.wait([
      a.getAs('ytRooms/$rid/meta'),
      a.getAs('ytRooms/$rid/members/${a.uid}'),
      a.getAs('ytRooms/$rid/kicked/${a.uid}'),
      a.getAs('ytRooms/$rid/members', query: {'shallow': 'true'}),
    ]);
    if (!context.mounted) return;
    final meta = r[0];
    if (meta is! Map) {
      _toast(context, 'هاي الغرفة انسدت');
      await _remember(rid, '', drop: true);
      _declineInvite(rid);
      return;
    }
    if (r[2] != null) {
      _declineInvite(rid);
      return _toast(context, 'ما تكدر تدخل هاي الغرفة');
    }
    if (r[1] == null) {
      final cap = math.max(
        yrMaxMembers,
        math.min(40, _n(meta['cap']) > 0 ? _n(meta['cap']).toInt() : 12),
      );
      if ((r[3] is Map ? (r[3] as Map).length : 0) >= cap) {
        return _toast(context, 'الغرفة مليانة ($cap طلاب)');
      }
      final entry = await _meEntry();
      if (meta['pv'] == true) {
        var k = RegExp(r'^[a-f0-9]{64}$').hasMatch(proof) ? proof : '';
        if (k.isEmpty) {
          if (!context.mounted) return;
          final pw = await _askText(
            context,
            title: 'غرفة بكلمة سر',
            text: 'اكتب كلمة سر الغرفة حتى تدخل.',
            ok: 'ادخل',
            hint: 'كلمة السر',
          );
          if (pw == null || pw.trim().isEmpty) return;
          k = yrPwHash(rid, pw.trim());
        }
        final ok = await a.patchAs('', {
          'ytRooms/$rid/members/${a.uid}': entry,
          'ytRoomJoin/$rid/${a.uid}': k,
        });
        if (!ok) {
          if (context.mounted) _toast(context, 'كلمة السر غلط');
          return;
        }
        a.putAs('ytRoomJoin/$rid/${a.uid}', null);
      } else if (!await a.putAs('ytRooms/$rid/members/${a.uid}', entry)) {
        if (context.mounted) _toast(context, 'ما كدرت أدخل، حاول مرة ثانية');
        return;
      }
    }
    _declineInvite(rid);
    await _remember(rid, _s(meta['title']));
    nav.push(MaterialPageRoute(builder: (_) => YtRoomPage(rid: rid)));
  } catch (e) {
    if (context.mounted) {
      _toast(
        context,
        _denied(e)
            ? 'قاعدة البيانات رفضت الطلب'
            : 'ما كدرت أدخل الغرفة، تأكد من النت',
      );
    }
  }
}

// ===== home: new room, invites, recent rooms =====

class YtRoomsPage extends StatefulWidget {
  /// A video to start a room with ("watch with a friend").
  final String? video, videoTitle;
  const YtRoomsPage({super.key, this.video, this.videoTitle});
  @override
  State<YtRoomsPage> createState() => _YtRoomsPageState();
}

class _YtRoomsPageState extends State<YtRoomsPage> {
  final title = TextEditingController(),
      first = TextEditingController(),
      pw = TextEditingController(),
      code = TextEditingController();
  List<Map> invites = [], recent = [];
  int cap = 12;
  bool prem = true, busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.video != null) {
      first.text = 'https://youtu.be/${widget.video}';
      title.text = _cut(widget.videoTitle ?? '', 40);
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in [title, first, pw, code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    recent = await _recent();
    prem = await _premRooms();
    if (mounted) setState(() {});
    final a = Auth.instance;
    if (!a.signedIn) return;
    try {
      final v = await a.getAs('ytInvites/${a.uid}');
      invites = [
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map) {...e.value as Map, 'rid': e.key},
      ]..sort((x, y) => _n(y['at']).compareTo(_n(x['at'])));
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _create() async {
    final a = Auth.instance;
    if (!a.signedIn) return _toast(context, 'سجّل دخولك أول حتى تسوي غرفة');
    if (busy) return;
    final t = _cut(filterBadWords(title.text.trim()).clean, 40);
    final name = t.isEmpty ? 'غرفة دراسة' : t;
    final raw = first.text.trim(), v = ytVideoId(raw);
    if (raw.isNotEmpty && v == null) {
      return _toast(
        context,
        'الرابط مو رابط فيديو يوتيوب، انسخه من زر المشاركة بيوتيوب',
      );
    }
    final p = pw.text.trim();
    if (prem && p.isNotEmpty && p.length < 6) {
      return _toast(context, 'كلمة السر 6 خانات أو أكثر');
    }
    setState(() => busy = true);
    final rid = yrNewId(), now = Points.instance.now();
    final meta = <String, Object?>{'host': a.uid, 'title': name, 'at': now};
    var pwh = '';
    if (prem) {
      if (cap > 12) meta['cap'] = cap;
      if (p.isNotEmpty) {
        meta['pv'] = true;
        pwh = yrPwHash(rid, p);
        meta['cap'] ??= 12;
      }
    }
    final room = <String, Object?>{
      'meta': meta,
      'members': {a.uid!: await _meEntry()},
    };
    if (v != null) {
      final k = 'q${now.toRadixString(36)}';
      room['queue'] = {
        k: {'v': v, 't': '', 'by': a.uid, 'at': now},
      };
      meta['cur'] = k;
    }
    final ok =
        await (pwh.isNotEmpty
                ? a.patchAs('', {'ytRooms/$rid': room, 'ytRoomPw/$rid': pwh})
                : a.putAs('ytRooms/$rid', room))
            .timeout(const Duration(seconds: 12), onTimeout: () => false);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return _toast(context, 'ما انسوت الغرفة، حاول مرة ثانية');
    await _remember(rid, name);
    if (!mounted) return;
    title.clear();
    first.clear();
    pw.clear();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => YtRoomPage(rid: rid, invite: true)),
    );
    _load();
  }

  Future<void> _forget(String rid) async {
    final a = Auth.instance;
    if (!a.signedIn) return;
    bool host = false, gone = false;
    try {
      final m = await a.getAs('ytRooms/$rid/meta');
      gone = m is! Map;
      host = m is Map && m['host'] == a.uid;
    } catch (_) {
      if (mounted) _toast(context, 'تأكد من النت وحاول');
      return;
    }
    if (!mounted) return;
    if (!gone &&
        !await _confirm(
          context,
          host
              ? 'تحذف الغرفة؟ تنحذف عند كل الطلاب بفيديوهاتها وملاحظاتها.'
              : 'تطلع من الغرفة وتشيلها من قائمتك؟',
          host ? 'احذف' : 'اطلع',
        )) {
      return;
    }
    var ok = true;
    if (host) {
      ok = await a.putAs('ytRooms/$rid', null);
    } else if (!gone) {
      ok = await a.patchAs('ytRooms/$rid', {
        'members/${a.uid}': null,
        'prog/${a.uid}': null,
      });
    }
    if (!mounted) return;
    if (!ok) return _toast(context, 'ما انحذفت، حاول مرة ثانية');
    await _remember(rid, '', drop: true);
    _declineInvite(rid);
    if (mounted) _toast(context, host ? 'انحذفت الغرفة' : 'طلعت من الغرفة');
    _load();
  }

  Future<void> _open(String rid, {String proof = ''}) async {
    await yrJoin(context, rid, proof: proof);
    _load();
  }

  Widget _h(IconData i, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.copper,
            borderRadius: BorderRadius.circular(9),
          ),
          child: AkIcon(i, size: 16, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Text(
          t,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5),
        ),
      ],
    ),
  );

  InputDecoration _dec(String h) => InputDecoration(
    hintText: h,
    isDense: true,
    filled: true,
    fillColor: AppColors.chip,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 30),
          children: [
            // a cinema: the screen, a row of marquee lights and the seats
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0E3522), AppColors.greenDark],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(30),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'رجوع',
                            color: Colors.white,
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          const Expanded(
                            child: Text(
                              'غرفة يوتيوب جماعية',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0x88E9C987),
                            width: 1.5,
                          ),
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: .14),
                              Colors.white.withValues(alpha: .03),
                            ],
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < 9; i++)
                                  Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: i.isEven
                                          ? const Color(0xFFE9C987)
                                          : const Color(0x66E9C987),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: 64,
                              height: 46,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE53935),
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x88E53935),
                                    blurRadius: 22,
                                  ),
                                ],
                              ),
                              child: const AkIcon(
                                Icons.live_tv_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'ادرسوا سوا من يوتيوب',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'سوّي غرفة، ادعُ أصدقاءك، وشغّل الشرح. كل واحد يوكف ويرجع بكيفه، وتشوفون منو خلص الفيديو.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                height: 1.6,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // the seats
                    Padding(
                      padding: const EdgeInsets.fromLTRB(30, 14, 30, 18),
                      child: Column(
                        children: [
                          for (final n in const [9, 11])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var i = 0; i < n; i++)
                                    Container(
                                      width: 18,
                                      height: 11,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: (i * 7 + n) % 5 == 0
                                            ? const Color(0xFFE9C987)
                                            : Colors.white.withValues(
                                                alpha: .14,
                                              ),
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(6),
                                              bottom: Radius.circular(2),
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!Auth.instance.signedIn) ...[
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LoginPage(),
                            ),
                          ),
                          icon: const Icon(Icons.login),
                          label: const Text('سجّل دخولك حتى تسوي غرفة'),
                        ),
                      ],
                      if (invites.isNotEmpty) ...[
                        _h(Icons.mail_outline, 'دعوات إلك'),
                        for (final x in invites)
                          Card(
                            child: ListTile(
                              title: Text(
                                _s(x['t'], 'غرفة دراسة'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text('${_s(x['fn'], 'صديقك')} دعاك'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FilledButton(
                                    onPressed: () =>
                                        _open('${x['rid']}', proof: _s(x['k'])),
                                    child: const Text('ادخل'),
                                  ),
                                  IconButton(
                                    tooltip: 'رفض',
                                    onPressed: () {
                                      _declineInvite('${x['rid']}');
                                      setState(() => invites.remove(x));
                                    },
                                    icon: const AkIcon(Icons.close),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      _h(Icons.add_circle_outline, 'غرفة جديدة'),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: cardDecoration(radius: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: title,
                              maxLength: 40,
                              decoration: _dec(
                                'اسم الغرفة، مثلاً: فيزياء الفصل الثالث',
                              ).copyWith(counterText: ''),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: first,
                              textDirection: TextDirection.ltr,
                              decoration: _dec(
                                'رابط أول فيديو من يوتيوب (اختياري)',
                              ),
                            ),
                            if (prem) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const Text('عدد المقاعد'),
                                  const Spacer(),
                                  DropdownButton<int>(
                                    value: cap,
                                    items: [
                                      for (final n in [12, 20, 30, 40])
                                        DropdownMenuItem(
                                          value: n,
                                          child: Text('$n'),
                                        ),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => cap = v ?? 12),
                                  ),
                                ],
                              ),
                              const Text(
                                'كلمة سر للغرفة (اختياري، 6 خانات أو أكثر)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              TextField(
                                controller: pw,
                                maxLength: 30,
                                textDirection: TextDirection.ltr,
                                decoration: _dec('بدون كلمة سر = غرفة مفتوحة')
                                    .copyWith(counterText: ''),
                              ),
                            ],
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.green,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: busy ? null : _create,
                              icon: busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.auto_awesome),
                              label: Text(
                                busy ? 'دا تنسوي الغرفة...' : 'سوّي الغرفة',
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (recent.isNotEmpty) ...[
                        _h(Icons.history, 'غرفك'),
                        for (final r in recent)
                          Card(
                            elevation: 0,
                            color: AppColors.card,
                            margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: const BorderSide(color: AppColors.border),
                            ),
                            child: ListTile(
                              leading: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AppColors.green,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const AkIcon(
                                  Icons.live_tv_rounded,
                                  color: Color(0xFFE9C987),
                                ),
                              ),
                              title: Text(_s(r['t'], 'غرفة')),
                              onTap: () => _open('${r['rid']}'),
                              trailing: IconButton(
                                tooltip: 'احذف الغرفة',
                                onPressed: () => _forget('${r['rid']}'),
                                icon: const AkIcon(Icons.delete_outline),
                              ),
                            ),
                          ),
                      ],
                      _h(Icons.link, 'عندك رابط غرفة؟'),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: code,
                              textDirection: TextDirection.ltr,
                              decoration: _dec('الصق الرابط أو رمز الغرفة'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () {
                              final c = yrCodeOf(code.text);
                              if (c == null) {
                                return _toast(context, 'الرابط مو صحيح');
                              }
                              _open(c);
                            },
                            child: const Text('ادخل'),
                          ),
                        ],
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
}

// ===== inside a room =====

class YtRoomPage extends StatefulWidget {
  final String rid;
  final bool invite;
  const YtRoomPage({super.key, required this.rid, this.invite = false});
  @override
  State<YtRoomPage> createState() => _YtRoomPageState();
}

class _Float {
  final int id;
  final Widget w;
  _Float(this.id, this.w);
}

class _YtRoomPageState extends State<YtRoomPage>
    with KeepScreenOn<YtRoomPage>, WidgetsBindingObserver {
  late final ctl = YoutubePlayerController(
    params: const YoutubePlayerParams(
      showFullscreenButton: true,
      strictRelatedVideos: true,
      interfaceLanguage: 'ar',
    ),
  );
  String get rid => widget.rid;
  String get uid => Auth.instance.uid ?? '';
  Map? meta;
  Map<String, Map> queue = {}, members = {}, prog = {}, done = {};
  List<Map> chat = [], notes = [], todo = [];
  bool chatLoaded = false, notesLoaded = false, gone = false, ready = false;
  String tab = 'people', key = '', nf = 'all';
  Map? adhoc;
  bool solo = false;
  int unread = 0, qUnread = 0;
  Map<String, int> feat = Map.of(yrFeatDef);
  // the player as of the last tick
  double t = 0, d = 0, rate = 1;
  int st = -2, lastState = -2, lastSend = 0, lastReact = 0, qAt = 0;
  bool mute = false, hidden = false, jumped = false;
  double? lastPos;
  int lastTickAt = 0;
  String doneBusy = '';
  final legit = <String>{};
  // points
  YrLedger? L;
  String earnWhy = '';
  double sinceCheck = 0, nextCheck = 0;
  ({int want, List<int> opts, int until})? check;
  Timer? _checkTimer, _tick, _fast, _slow;
  int ledgerSaved = 0;
  // reactions/messages floating over the player
  final floats = <_Float>[];
  int _fid = 0;
  final reactSeen = <String, num>{};
  late final int opened = Points.instance.now();
  final invited = <String>{};
  // the box on the notes tab: the moment is taken when typing starts
  ({int s, String key})? noteAt;
  final noteC = TextEditingController(),
      msgC = TextEditingController(),
      todoC = TextEditingController(),
      qC = TextEditingController(),
      tpQ = TextEditingController();
  final ansC = <String, TextEditingController>{};
  final chatScroll = ScrollController();
  // search and the teachers' videos
  ({String q, bool loading, String err, List<Map> items})? res;
  List<Channel>? chans;
  ({
    String id,
    List<Map> list,
    String next,
    bool busy,
    bool fail,
    bool end,
    int pages,
  })?
  tp;
  StreamSubscription? _sub;
  bool _busyTick = false;

  bool get host => meta?['host'] == uid;
  String get cur => _s(meta?['cur']);
  Map? get item =>
      queue[key] ?? (adhoc != null && adhoc!['k'] == key ? adhoc : null);
  int get now => Points.instance.now();
  late final yv = YrVoice(
    rid,
    now: () => now,
    onToast: (s) {
      if (mounted) _toast(context, s);
    },
  )..addListener(_voiceChanged);

  void _voiceChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = ctl.stream.listen((v) {
      final s = v.playerState.code;
      if (v.hasError) {
        final e = v.error;
        if (mounted) {
          _toast(
            context,
            e == YoutubeError.notEmbeddable ||
                    e == YoutubeError.sameAsNotEmbeddable ||
                    e == YoutubeError.sameAsNotEmbeddable2
                ? 'صاحب هذا الفيديو مانع تشغيله خارج يوتيوب، جرّبوا فيديو ثاني'
                : 'ما اشتغل الفيديو، تأكد من الرابط',
          );
        }
      }
      if (s != st) {
        st = s;
        _send(stateChange: true);
      }
    });
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _send(force: true);
    for (final x in [_tick, _fast, _slow, _checkTimer]) {
      x?.cancel();
    }
    _saveLedger();
    _sub?.cancel();
    ctl.close();
    for (final c in [noteC, msgC, todoC, qC, tpQ, ...ansC.values]) {
      c.dispose();
    }
    chatScroll.dispose();
    yv.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    hidden = !appOnScreen(s);
  }

  Future<void> _start() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString('isp:yr:feat') ?? 'null');
      if (v is Map) {
        feat = {
          for (final k in yrFeatDef.keys) k: _n(v[k] ?? yrFeatDef[k]).toInt(),
        };
      }
    } catch (_) {}
    L = YrLedger.parse(p.getString('isp_yrp_$uid'), yrToday(), now);
    await _pollFast();
    await _pollSlow();
    if (!mounted || gone) return;
    setState(() => ready = true);
    _fast = Timer.periodic(
      const Duration(milliseconds: 2500),
      (_) => _pollFast(),
    );
    _slow = Timer.periodic(const Duration(seconds: 5), (_) => _pollSlow());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    if (widget.invite) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) _invite();
      });
    }
  }

  Map<String, Map> _map(Object? v) => {
    if (v is Map)
      for (final e in v.entries)
        if (e.value is Map) '${e.key}': e.value as Map,
  };
  List<Map> _list(Object? v) => [
    if (v is Map)
      for (final e in v.entries)
        if (e.value is Map) {...e.value as Map, 'id': '${e.key}'},
  ]..sort((a, b) => _n(a['at']).compareTo(_n(b['at'])));

  void _closed(String why) {
    if (gone) return;
    gone = true;
    unawaited(yv.leave());
    _remember(rid, '', drop: true);
    if (!mounted) return;
    _toast(context, why);
    Navigator.of(context).maybePop();
  }

  Future<void> _pollFast() async {
    if (gone) return;
    final a = Auth.instance;
    try {
      final r = await Future.wait([
        a.getAs('ytRooms/$rid/meta'),
        a.getAs('ytRooms/$rid/members'),
        a.getAs('ytRooms/$rid/prog'),
        a.getAs('ytRooms/$rid/react'),
      ]);
      if (!mounted || gone) return;
      if (r[0] is! Map) return _closed('المضيف سد الغرفة');
      final prevCur = cur;
      meta = r[0] as Map;
      members = _map(r[1]);
      if (!members.containsKey(uid)) return _closed('طلعت من الغرفة');
      prog = _map(r[2]);
      final rc = _map(r[3]);
      for (final e in rc.entries) {
        final x = e.value;
        if (e.key == uid ||
            !yrReacts.containsKey(x['r']) ||
            _n(x['at']) < opened ||
            reactSeen[e.key] == x['at']) {
          continue;
        }
        reactSeen[e.key] = _n(x['at']);
        _floatReact('${x['r']}', _s(members[e.key]?['n']));
      }
      if (cur != prevCur && !solo) _follow();
      setState(() {});
    } catch (_) {}
  }

  Future<void> _pollSlow() async {
    if (gone) return;
    final a = Auth.instance;
    try {
      final r = await Future.wait([
        a.getAs('ytRooms/$rid/queue'),
        a.getAs('ytRooms/$rid/done'),
        a.getAs(
          'ytRooms/$rid/chat',
          query: {'orderBy': '"\$key"', 'limitToLast': '60'},
        ),
        a.getAs('ytRooms/$rid/notes'),
        a.getAs('ytRooms/$rid/todo'),
        a.getAs('ytRooms/$rid/voice'),
      ]);
      if (!mounted || gone) return;
      queue = _map(r[0]);
      done = _map(r[1]);
      final list = _list(r[2]);
      final seen = chatLoaded ? chat.map((c) => c['id']).toSet() : null;
      chat = list;
      if (seen != null) {
        final fresh = list
            .where((c) => !seen.contains(c['id']) && !_hiddenMsg(c))
            .toList();
        if (fresh.isNotEmpty && tab != 'chat') unread += fresh.length;
        if (fresh.isNotEmpty && tab == 'chat') _scrollChat();
      }
      chatLoaded = true;
      final had = notesLoaded ? notes.map((n) => n['id']).toSet() : null;
      notes = _list(r[3]);
      notesLoaded = true;
      if (had != null) _askNotify(had);
      todo = _list(r[4]);
      yv.presence(r[5]);
      if (key.isEmpty) _follow();
      _groupBonus();
      setState(() {});
    } catch (_) {}
  }

  void _scrollChat() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (chatScroll.hasClients) {
      chatScroll.jumpTo(chatScroll.position.maxScrollExtent);
    }
  });

  // ---------- the player ----------

  /// Plays the room's current video (or my own pick in solo mode).
  void _follow([String? k0]) {
    final k = k0 ?? cur;
    if (k.isEmpty) return;
    final it = queue[k] ?? (adhoc != null && adhoc!['k'] == k ? adhoc : null);
    if (it == null) return;
    if (key == k) return;
    _send(force: true);
    key = k;
    lastState = -2;
    lastPos = null;
    final mine = prog[uid];
    final start = mine != null && mine['k'] == k && done[uid]?[k] != true
        ? math.max(0, _n(mine['t']) - 3).toDouble()
        : 0.0;
    ctl.loadVideoById(videoId: '${it['v']}', startSeconds: start);
    if (rate != 1) ctl.setPlaybackRate(rate);
    setState(() {});
  }

  Future<bool> _read() async {
    if (key.isEmpty) return false;
    try {
      final r = await Future.wait([
        ctl.currentTime,
        ctl.duration,
        ctl.isMuted.then(
          (m) async => m
              ? 1.0
              : (await ctl.volume) == 0
              ? 1.0
              : 0.0,
        ),
      ]);
      t = r[0];
      d = r[1];
      mute = r[2] == 1;
      st = ctl.value.playerState.code;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onTick() async {
    if (_busyTick || gone) return;
    _busyTick = true;
    try {
      if (!await _read()) return;
      _earnTick();
      final it = queue[key];
      if (it != null && _s(it['t']).isEmpty && host) {
        try {
          final title = (await ctl.videoData).title;
          if (title.isNotEmpty) {
            it['t'] = title;
            Auth.instance.putAs('ytRooms/$rid/queue/$key/t', _cut(title, 100));
          }
        } catch (_) {}
      }
      if (d > 0 && (t / d >= yrDoneAt || st == 0)) _markDone();
      _send();
      if (mounted) setState(() {});
    } finally {
      _busyTick = false;
    }
  }

  /// My position, every 5 seconds and whenever I play/pause.
  void _send({bool force = false, bool stateChange = false}) {
    if (key.isEmpty || uid.isEmpty || gone) return;
    final n = now, playing = st == 1 ? 1 : 0;
    if (!force &&
        !(stateChange && playing != lastState) &&
        n - lastSend < 5000) {
      return;
    }
    lastSend = n;
    lastState = playing;
    Auth.instance.putAs('ytRooms/$rid/prog/$uid', {
      'k': key,
      't': t.round(),
      'd': d.round(),
      'p': playing,
      'at': n,
    });
  }

  void _markDone() {
    final k = key;
    if (k.isEmpty ||
        k.startsWith('x') ||
        done[uid]?[k] == true ||
        doneBusy == k) {
      return;
    }
    doneBusy = k;
    final l = L!, it = queue[k], tag = '$rid/$k';
    final seen = it != null ? (l.vids['${it['v']}'] ?? 0) : 0;
    final earned = d >= 120 && seen >= d * .7 && l.done[tag] == null;
    if (earned) {
      l.done[tag] = 1;
      legit.add(k);
      _pay(yrDonePts, 'خلصت الفيديو');
    } else {
      _toast(
        context,
        d >= 120 && l.done[tag] == null
            ? 'خلصت الفيديو. مكافأة الإكمال تحتاج تشوف أغلبه فعلاً'
            : 'خلصت الفيديو',
      );
    }
    (done[uid] ??= {})[k] = true;
    Auth.instance.putAs('ytRooms/$rid/done/$uid/$k', true);
    Future.delayed(const Duration(milliseconds: 1500), _groupBonus);
  }

  // ---------- points and the checks against cheating ----------

  void _saveLedger() {
    final l = L;
    if (l == null || uid.isEmpty) return;
    SharedPreferences.getInstance().then(
      (p) => p.setString('isp_yrp_$uid', jsonEncode(l.toJson())),
    );
  }

  YrLedger _ledger() {
    final day = yrToday();
    if (L == null || L!.day != day) {
      L = YrLedger(day, frozen: L != null && L!.frozen > now ? L!.frozen : 0);
    }
    return L!;
  }

  void _earnTick() {
    final l = _ledger(), n = now;
    final dt = lastTickAt > 0 ? (n - lastTickAt) / 1000 : 1;
    jumped = lastPos != null && st == 1 && t - lastPos! > rate * dt + 2;
    lastPos = t;
    lastTickAt = n;
    final it = item;
    earnWhy = yrEarnWhy(
      signedIn: Auth.instance.signedIn,
      l: l,
      now: n,
      playing: st == 1,
      hidden: hidden,
      mute: mute,
      check: check != null,
      seen: it != null ? (l.vids['${it['v']}'] ?? 0) : 0,
      dur: it != null ? d : 0,
      jumped: jumped,
    );
    if (earnWhy.isNotEmpty) return;
    final sec = math.min(rate, 2.0);
    if (it != null) l.vids['${it['v']}'] = (l.vids['${it['v']}'] ?? 0) + sec;
    l.pend += sec;
    sinceCheck += 1;
    if (nextCheck == 0) {
      nextCheck = yrCheckMin + _rnd.nextDouble() * (yrCheckMax - yrCheckMin);
    }
    if (sinceCheck >= nextCheck) _check();
    if (l.pend >= yrEvery) {
      l.pend -= yrEvery;
      Points.instance.credit(yrEvery ~/ 60).then((cm) {
        if (cm > 0) _pay((yrPer * cm * 60 / yrEvery).round(), 'مشاهدة 5 دقايق');
      });
    }
    if (n - ledgerSaved > 5000) {
      ledgerSaved = n;
      _saveLedger();
    }
  }

  void _pay(int n0, String why) {
    final l = _ledger();
    final n = math.min(n0, yrDayCap - l.earned).toInt();
    if (n <= 0) return;
    l.earned += n;
    _saveLedger();
    Points.instance.add(n).then((r) {
      if (r == null || !mounted) return;
      Points.instance.logActivity(points: n);
      _toast(context, '$why (+$n نقطة)');
      _addFloat(
        Text(
          '+$n',
          style: const TextStyle(
            color: Color(0xFFFFD54F),
            fontSize: 26,
            fontWeight: FontWeight.w900,
            shadows: [Shadow(blurRadius: 8)],
          ),
        ),
        2200,
      );
    });
  }

  /// "Tap the number": shown over the video, 30 seconds to answer.
  void _check() {
    if (check != null) return;
    final want = 1 + _rnd.nextInt(9);
    final opts = [want];
    while (opts.length < 4) {
      final n = 1 + _rnd.nextInt(9);
      if (!opts.contains(n)) opts.add(n);
    }
    opts.shuffle(_rnd);
    setState(() => check = (want: want, opts: opts, until: now + 30000));
    _checkTimer = Timer(const Duration(seconds: 30), () => _answer(-1));
  }

  void _answer(int n) {
    final c = check;
    if (c == null) return;
    _checkTimer?.cancel();
    final l = _ledger();
    setState(() => check = null);
    sinceCheck = 0;
    nextCheck = yrCheckMin + _rnd.nextDouble() * (yrCheckMax - yrCheckMin);
    if (n == c.want) return _toast(context, 'تمام، كمّل');
    l.pend = 0;
    l.fails++;
    l.frozen = now + yrFreeze;
    _saveLedger();
    if (mounted) {
      _toast(
        context,
        l.fails >= 2
            ? 'ما جاوبت التحقق مرتين، النقاط واكفة لباجر'
            : 'ما جاوبت التحقق، النقاط واكفة 20 دقيقة',
      );
    }
  }

  /// The whole room finished the group video: a bonus to each one who
  /// really watched it.
  void _groupBonus() {
    final c = cur;
    if (c.isEmpty || solo || L == null) return;
    final mids = members.keys.toList();
    if (mids.length < 2 || !mids.every((u) => done[u]?[c] == true)) return;
    final l = _ledger(), tag = '$rid/$c';
    if (l.grp[tag] != null || !(l.done[tag] != null || legit.contains(c))) {
      return;
    }
    l.grp[tag] = 1;
    _pay(yrGroupPts, 'كلكم خلصتوا الفيديو، مكافأة الجماعة');
  }

  // ---------- controls ----------

  void _addFloat(Widget w, int ms) {
    final f = _Float(++_fid, w);
    setState(() => floats.add(f));
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted) setState(() => floats.remove(f));
    });
  }

  void _floatReact(String r, String name) {
    final x = yrReacts[r];
    if (x == null) return;
    _addFloat(
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: x.$3,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(x.$1, color: Colors.white, size: 18),
            const SizedBox(width: 4),
            Text(
              '$name ${x.$2}',
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
      2600,
    );
  }

  void _speed() {
    final i = yrSpeeds.indexOf(rate);
    rate = yrSpeeds[(i + 1) % yrSpeeds.length];
    ctl.setPlaybackRate(rate);
    setState(() {});
    _toast(context, 'السرعة ${_rateText(rate)}x (إلك بس)');
  }

  String _rateText(double r) => r == r.roundToDouble() ? '${r.toInt()}' : '$r';

  void _react(String r) {
    if (!yrReacts.containsKey(r) || uid.isEmpty) return;
    final n = now;
    if (n - lastReact < 1500) return;
    lastReact = n;
    _floatReact(r, 'أنت');
    Auth.instance.putAs('ytRooms/$rid/react/$uid', {'r': r, 'at': n});
    _saveNote(r);
  }

  Future<void> _seek(num sec, [String? k]) async {
    if (k != null && k != key) {
      solo = k != cur;
      _follow(k);
      await Future.delayed(const Duration(milliseconds: 1500));
    }
    await ctl.seekTo(
      seconds: math.max(0, sec).toDouble(),
      allowSeekAhead: true,
    );
    await ctl.playVideo();
  }

  /// Jump to where the host is now.
  void _catchUp() {
    final hp = prog[meta?['host']];
    if (hp == null || _s(hp['k']).isEmpty) return;
    final at =
        _n(hp['t']) + (_n(hp['p']) != 0 ? (now - _n(hp['at'])) / 1000 : 0);
    if (hp['k'] != key) {
      _seek(at + 1.5, '${hp['k']}');
    } else {
      _seek(at);
    }
    _toast(context, 'لحكت المضيف');
  }

  Future<String> _myName() async {
    final u = await MyProfile.get();
    final n = _s(u['fullName']).trim();
    return _cut(n.isEmpty ? 'طالب' : n, 40);
  }

  Future<void> _post(String m, [Map<String, Object?> extra = const {}]) async {
    if (uid.isEmpty) return;
    final ok = await Auth.instance.putAs('ytRooms/$rid/chat/${yrNewId()}', {
      'u': uid,
      'n': await _myName(),
      'm': m,
      'at': now,
      ...extra,
    });
    if (!ok && mounted) _toast(context, 'ما انرسلت');
    _pollSlow();
  }

  void _mark() {
    if (key.isEmpty || st == -2) return _toast(context, 'شغّل الفيديو أول');
    final at = now;
    _post('ما فهمت هنا', {'k': key, 's': t.round(), 'at': at});
    _saveNote('q', at: at);
    _toast(context, 'وصلت علامتك للكل عند ${yrClock(t)}');
  }

  /// notes/{id} = {u, n, k, v?, s, c, x?, p?, at}
  Future<Map?> _saveNote(
    String c, {
    String x = '',
    int? at,
    num? sec,
    String? p,
    Map? q,
  }) async {
    if (uid.isEmpty || !yrNoteKinds.containsKey(c)) return null;
    if (q == null && key.isEmpty) return null;
    final it = item;
    final rec = <String, Object?>{
      'u': uid,
      'n': await _myName(),
      'k': q != null ? q['k'] : _cut(key, 20),
      's': q != null ? q['s'] : math.max(0, (sec ?? t).round()),
      'c': c,
      'at': at ?? now,
    };
    final v = q != null ? _s(q['v']) : _s(it?['v']);
    if (_vid.hasMatch(v)) rec['v'] = v;
    if (x.isNotEmpty) rec['x'] = _cut(x, 300);
    if (p != null) rec['p'] = p;
    final ok = await Auth.instance.putAs(
      'ytRooms/$rid/notes/${yrNewId()}',
      rec,
    );
    if (!ok && mounted) _toast(context, 'ما انحفظت العلامة، حاول مرة ثانية');
    _pollSlow();
    return ok ? rec : null;
  }

  void _noteFocus() {
    if (noteAt == null && key.isNotEmpty) {
      setState(() => noteAt = (s: t.round(), key: key));
    }
  }

  Future<void> _noteSave([String kind = 'note']) async {
    final x = _cut(filterBadWords(noteC.text.trim()).clean, 300);
    if (x.isEmpty) return;
    if (key.isEmpty) {
      return _toast(context, 'شغّل الفيديو أول حتى تنحفظ الملاحظة عند وقتها');
    }
    final keep = noteAt != null && noteAt!.key == key ? noteAt!.s : null;
    final rec = await _saveNote(
      kind == 'ask' ? 'ask' : 'note',
      x: x,
      sec: keep,
    );
    if (rec == null || !mounted) return;
    noteC.clear();
    setState(() => noteAt = null);
    _toast(
      context,
      kind == 'ask'
          ? 'وصل سؤالك للغرفة عند ${yrClock(rec['s'] as num)}'
          : 'انحفظت الملاحظة عند ${yrClock(rec['s'] as num)}',
    );
  }

  /// Every saved mark and note, with the old chat marks included once.
  List<Map> _marks() {
    final have = notes.map((n) => '${n['u']}:${n['at']}').toSet();
    final old = [
      for (final c in chat)
        if (c['s'] != null &&
            _s(c['k']).isNotEmpty &&
            !have.contains('${c['u']}:${c['at']}'))
          {
            'id': 'c${c['id']}',
            'u': c['u'],
            'n': c['n'],
            'k': c['k'],
            's': c['s'],
            'c': 'q',
            'at': c['at'],
            'legacy': true,
          },
    ];
    return [...notes, ...old]
        .where((m) => feat['ask'] == 1 || (m['c'] != 'ask' && m['c'] != 'ans'))
        .toList();
  }

  void _noteGo(Map n) {
    final k = _s(n['k']);
    if (k.isNotEmpty && (queue.containsKey(k) || k == key)) {
      _seek(_n(n['s']), k);
      return;
    }
    final v = _s(n['v']);
    if (v.isNotEmpty) {
      _soloVideo(v, '');
      Future.delayed(const Duration(seconds: 2), () => _seek(_n(n['s'])));
      return;
    }
    _toast(context, 'هذا الفيديو انشال من الغرفة');
  }

  Future<void> _del(String path) async {
    if (!await Auth.instance.putAs('ytRooms/$rid/$path', null) && mounted) {
      _toast(context, 'ما انحذفت');
    }
    _pollSlow();
  }

  void _askNotify(Set had) {
    if (feat['ask'] != 1) return;
    var n = 0;
    for (final m in notes) {
      if (had.contains(m['id']) || m['u'] == uid) continue;
      if (m['c'] == 'ask') {
        n++;
        _toast(
          context,
          '${_s(m['n'], 'صديقك')} سأل عند ${yrClock(_n(m['s']))}${_s(m['x']).isNotEmpty ? ': ${_cut(_s(m['x']), 40)}' : ''}',
        );
      } else if (m['c'] == 'ans') {
        final q = notes.where((k) => k['id'] == m['p']).firstOrNull;
        if (q != null && q['u'] == uid) {
          n++;
          _toast(context, '${_s(m['n'], 'صديقك')} جاوب على سؤالك');
        }
      }
    }
    if (n > 0) {
      if (tab != 'notes') qUnread += n;
      HapticFeedback.mediumImpact();
    }
  }

  Future<void> _answerAsk(Map q) async {
    final c = ansC[q['id']];
    if (c == null) return;
    final x = _cut(filterBadWords(c.text.trim()).clean, 300);
    if (x.isEmpty) return;
    c.clear();
    await _saveNote('ans', x: x, p: '${q['id']}', q: q);
  }

  // todo/{id} = {x, u, n, at, d?, dn?}
  Future<void> _todoAdd() async {
    final x = _cut(filterBadWords(todoC.text.trim()).clean, 100);
    if (x.isEmpty || uid.isEmpty) return;
    todoC.clear();
    final ok = await Auth.instance.putAs('ytRooms/$rid/todo/${yrNewId()}', {
      'x': x,
      'u': uid,
      'n': await _myName(),
      'at': now,
    });
    if (!ok && mounted) _toast(context, 'ما انضافت');
    _pollSlow();
  }

  Future<void> _todoTick(Map i) async {
    final ok = await Auth.instance.patchAs(
      'ytRooms/$rid/todo/${i['id']}',
      i['d'] == true
          ? {'d': false, 'dn': null}
          : {'d': true, 'dn': await _myName()},
    );
    if (!ok && mounted) _toast(context, 'ما صار');
    _pollSlow();
  }

  void _quick(int i) {
    final q = yrQuick[i];
    final n = now;
    if (n - qAt < 1200) return;
    qAt = n;
    _post(q.$1, {
      'q': 1,
      if (q.$2 && key.isNotEmpty) ...{'qk': key, 'qs': t.round()},
    });
  }

  bool _hiddenMsg(Map c) => c['q'] != null && feat['quick'] != 1;

  Future<void> _featSave(Map<String, int> f) async {
    feat = Map.of(f);
    final p = await SharedPreferences.getInstance();
    await p.setString('isp:yr:feat', jsonEncode(feat));
    if (tab == 'todo' && feat['todo'] != 1) tab = 'people';
    if (feat['voice'] != 1) unawaited(yv.leave());
    if (mounted) setState(() {});
  }

  // ---------- the list: search, teachers, queue ----------

  Future<void> _find() async {
    final q = qC.text.trim();
    if (q.isEmpty) return;
    final v = ytVideoId(q);
    if (v != null) {
      qC.clear();
      _addVideo(v, '', host && cur.isEmpty);
      return;
    }
    _search(q);
  }

  Future<void> _search(String q) async {
    final norm = q.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    final p = await SharedPreferences.getInstance();
    Map cache = {};
    try {
      cache = jsonDecode(p.getString('isp_yts') ?? '{}') as Map;
    } catch (_) {}
    final c = cache[norm];
    if (c is Map && now - _n(c['at']) < 86400000) {
      setState(
        () => res = (
          q: q,
          loading: false,
          err: '',
          items: [for (final x in c['items'] as List) x as Map],
        ),
      );
      return;
    }
    setState(() => res = (q: q, loading: true, err: '', items: const []));
    var key = Auth.apiKey;
    try {
      final cfg = await Rtdb.instance.cached('siteConfig');
      if (cfg is Map && _s(cfg['ytKey']).isNotEmpty) key = _s(cfg['ytKey']);
    } catch (_) {}
    const base = 'https://www.googleapis.com/youtube/v3/';
    try {
      final r = await http.get(
        Uri.parse(
          '${base}search?part=snippet&type=video&videoEmbeddable=true&safeSearch=strict&maxResults=12&relevanceLanguage=ar&regionCode=IQ&q=${Uri.encodeQueryComponent(q)}&key=${Uri.encodeQueryComponent(key)}',
        ),
      );
      final j = jsonDecode(r.body) as Map;
      if (j['error'] != null) throw j['error'] as Object;
      final items = <Map>[
        for (final x in (j['items'] as List? ?? const []))
          if (x is Map && x['id'] is Map && x['id']['videoId'] != null)
            {
              'v': x['id']['videoId'],
              't': _cut(_unescape(_s(x['snippet']?['title'])), 100),
              'c': _cut(_unescape(_s(x['snippet']?['channelTitle'])), 40),
            },
      ];
      if (items.isNotEmpty) {
        try {
          final dr = await http.get(
            Uri.parse(
              '${base}videos?part=contentDetails&id=${items.map((x) => x['v']).join(',')}&key=${Uri.encodeQueryComponent(key)}',
            ),
          );
          final dj = jsonDecode(dr.body) as Map;
          final len = {
            for (final x in (dj['items'] as List? ?? const []))
              if (x is Map)
                '${x['id']}': isoDuration(_s(x['contentDetails']?['duration'])),
          };
          for (final x in items) {
            final l = len['${x['v']}'] ?? 0;
            if (l > 0) x['d'] = l;
          }
        } catch (_) {}
      }
      cache[norm] = {'at': now, 'items': items};
      final ks = cache.keys.toList()
        ..sort((a, b) => _n(cache[b]['at']).compareTo(_n(cache[a]['at'])));
      await p.setString(
        'isp_yts',
        jsonEncode({for (final k in ks.take(30)) k: cache[k]}),
      );
      if (mounted) {
        setState(() => res = (q: q, loading: false, err: '', items: items));
      }
    } catch (e) {
      final why = e is Map
          ? '${(e['errors'] as List?)?.firstOrNull?['reason'] ?? e['status'] ?? e['message']}'
          : '$e';
      final msg =
          RegExp(
            r'quota|dailyLimit|rateLimit',
            caseSensitive: false,
          ).hasMatch(why)
          ? 'خلص حد البحث لليوم. الصق رابط الفيديو بداله'
          : RegExp(
              r'accessNotConfigured|SERVICE_DISABLED|BLOCKED|forbidden|PERMISSION|keyInvalid|API_KEY',
              caseSensitive: false,
            ).hasMatch(why)
          ? 'بحث يوتيوب بعده ما مفعّل. الصق رابط الفيديو بداله'
          : 'ما اشتغل البحث، تأكد من النت';
      if (mounted) {
        setState(() => res = (q: q, loading: false, err: msg, items: const []));
      }
    }
  }

  static String _unescape(String s) => s
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');

  Future<void> _loadChans() async {
    if (chans != null) return;
    chans = const [];
    try {
      final p = await SharedPreferences.getInstance();
      List hide = [];
      try {
        hide = jsonDecode(p.getString('isp_tube_hide') ?? '[]') as List;
      } catch (_) {}
      chans = parseChannels(
        await Rtdb.instance.get('ytChannels'),
        youtube: true,
      ).where((c) => !hide.contains(c.id)).toList();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  void _teacher(String id) {
    if (id.isEmpty) return setState(() => tp = null);
    tp = (
      id: id,
      list: [],
      next: '',
      busy: false,
      fail: false,
      end: false,
      pages: 0,
    );
    tpQ.clear();
    SharedPreferences.getInstance().then(
      (p) => p.setString('isp:yr:teacher', id),
    );
    _tpLoad();
  }

  List<Map> _tpShown() {
    final x = tp;
    if (x == null) return [];
    final q = tpQ.text.trim();
    return q.isEmpty
        ? x.list
        : x.list.where((v) => _s(v['t']).contains(q)).toList();
  }

  Future<void> _tpLoad() async {
    final x = tp;
    if (x == null || x.busy || x.end) return;
    setState(
      () => tp = (
        id: x.id,
        list: x.list,
        next: x.next,
        busy: true,
        fail: false,
        end: x.end,
        pages: x.pages,
      ),
    );
    var list = x.list, next = x.next, fail = false, end = false;
    try {
      final j = await Auth.instance.workerCall({
        'mode': 'ytchan',
        'id': x.id,
        'cont': x.pages > 0 ? x.next : '',
      });
      final seen = list.map((v) => v['v']).toSet();
      list = [
        ...list,
        for (final v in (j['videos'] as List? ?? const []))
          if (v is Map && _vid.hasMatch(_s(v['v'])) && !seen.contains(v['v']))
            {'v': v['v'], 't': _cut(_s(v['t']), 100), 'a': _s(v['a'])},
      ];
      next = _s(j['next']);
      end = next.isEmpty;
    } catch (_) {
      fail = true;
    }
    if (!mounted || tp?.id != x.id) return;
    final pages = x.pages + 1;
    setState(
      () => tp = (
        id: x.id,
        list: list,
        next: next,
        busy: false,
        fail: fail,
        end: end,
        pages: pages,
      ),
    );
    if (tpQ.text.trim().isNotEmpty &&
        next.isNotEmpty &&
        pages < 8 &&
        !fail &&
        _tpShown().isEmpty) {
      _tpLoad();
    }
  }

  /// Any member adds a video to the list; only the host plays one for all.
  Future<void> _addVideo(String v, String title, bool playNow) async {
    if (!members.containsKey(uid)) return;
    if (queue.values.any((q) => q['v'] == v)) {
      return _toast(context, 'هذا الفيديو موجود بالقائمة');
    }
    if (playNow && !host) playNow = false;
    if (queue.length >= 30) return _toast(context, 'القائمة مليانة');
    final n = now, k = 'q${n.toRadixString(36)}';
    final ok = await Auth.instance.putAs('ytRooms/$rid/queue/$k', {
      'v': v,
      't': _cut(title, 100),
      'by': uid,
      'at': n,
    });
    if (!mounted) return;
    if (!ok) return _toast(context, 'ما انضاف');
    queue[k] = {'v': v, 't': title, 'by': uid, 'at': n};
    _toast(context, playNow ? 'انشغل للكل' : 'انضاف للقائمة');
    if (playNow) _playAll(k);
    setState(() {});
  }

  void _soloVideo(String v, String title) {
    adhoc = {'k': 'x$v', 'v': v, 't': title};
    solo = true;
    _follow('x$v');
  }

  void _suggest(String v, String title) {
    _post('اقترح هذا الفيديو', {
      'sv': v,
      'st': _cut(title.isEmpty ? 'فيديو يوتيوب' : title, 100),
    });
    _toast(context, 'وصل اقتراحك للمضيف بالدردشة');
  }

  void _pick(String k) {
    if (host) return _playAll(k);
    solo = k != cur;
    _follow(k);
    if (solo) {
      _toast(context, 'تشوفه لوحدك هسه. دوس "ارجع للكل" حتى ترجع ويا المجموعة');
    }
  }

  void _playAll(String k) {
    if (!host) return;
    meta?['cur'] = k;
    Auth.instance.putAs('ytRooms/$rid/meta/cur', k);
    solo = false;
    _follow(k);
  }

  Future<void> _pin(bool on) async {
    if (!host) return;
    if (!on) {
      await Auth.instance.putAs('ytRooms/$rid/meta/pin', null);
      return;
    }
    final it = item;
    if (it == null) return _toast(context, 'شغّل فيديو أول حتى تثبته');
    final ok = await Auth.instance.putAs('ytRooms/$rid/meta/pin', {
      'v': it['v'],
      't': _cut(_s(it['t']), 100),
    });
    if (mounted) {
      _toast(context, ok ? 'انثبت فيديو الدرس' : 'ما انثبت، حاول مرة ثانية');
    }
  }

  void _playPin() {
    final pin = meta?['pin'];
    if (pin is! Map || _s(pin['v']).isEmpty) return;
    final k = queue.entries
        .where((e) => e.value['v'] == pin['v'])
        .firstOrNull
        ?.key;
    if (k != null) {
      _pick(k);
    } else if (host) {
      _addVideo('${pin['v']}', _s(pin['t']), true);
    } else {
      _soloVideo('${pin['v']}', _s(pin['t']));
    }
  }

  void _next() {
    final keys = queue.keys.toList()..sort();
    final i = keys.indexOf(cur);
    if (i + 1 < keys.length) _playAll(keys[i + 1]);
  }

  Future<void> _remove(String k) async {
    final q = queue[k];
    if (q == null || !(host || (q['by'] == uid && k != cur))) return;
    if (!await _confirm(context, 'تشيل هذا الفيديو من القائمة؟', 'شيل')) return;
    await Auth.instance.putAs('ytRooms/$rid/queue/$k', null);
    if (cur == k && host) {
      await Auth.instance.putAs('ytRooms/$rid/meta/cur', null);
    }
    _pollSlow();
  }

  Future<void> _kick(String u) async {
    final m = members[u];
    if (m == null || !host || u == uid) return;
    if (!await _confirm(context, 'تطلّع ${m['n']} من الغرفة؟', 'طلّعه')) return;
    final ok = await Auth.instance.patchAs('ytRooms/$rid', {
      'kicked/$u': true,
      'members/$u': null,
      'prog/$u': null,
    });
    if (!ok && mounted) _toast(context, 'ما صار');
    _pollFast();
  }

  // ---------- menu, invite, leave ----------

  void _sheet(Widget Function(BuildContext, StateSetter) b) =>
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(c).size.height * .8,
            ),
            child: b(c, set),
          ),
        ),
      );

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
    ),
  );

  void _menu() {
    _sheet(
      (c, set) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        children: [
          _title(_s(meta?['title'], 'الغرفة')),
          ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: const Text('ادعُ أصدقاء'),
            onTap: () {
              Navigator.pop(c);
              _invite();
            },
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('انسخ رابط الغرفة'),
            onTap: () {
              Navigator.pop(c);
              _share();
            },
          ),
          ListTile(
            leading: const AkIcon(Icons.tune),
            title: const Text('ميزات الغرفة (تشغيل وإطفاء)'),
            onTap: () {
              Navigator.pop(c);
              _featMenu();
            },
          ),
          FutureBuilder<bool>(
            future: _premRooms(),
            builder: (_, s) => host && s.data == true
                ? ListTile(
                    leading: const Icon(Icons.push_pin_outlined),
                    title: const Text('ثبّت الفيديو الحالي كفيديو الدرس'),
                    onTap: () {
                      Navigator.pop(c);
                      _pin(true);
                    },
                  )
                : const SizedBox(),
          ),
          ListTile(
            leading: Icon(
              host ? Icons.power_settings_new : Icons.logout,
              color: AppColors.red,
            ),
            title: Text(
              host ? 'سد الغرفة للكل' : 'اطلع من الغرفة',
              style: const TextStyle(color: AppColors.red),
            ),
            onTap: () {
              Navigator.pop(c);
              host ? _end() : _leave();
            },
          ),
        ],
      ),
    );
  }

  void _featMenu() {
    _sheet((c, set) {
      final curMode = yrModes.entries
          .where(
            (m) => yrFeatDef.keys.every(
              (k) => (m.value.$2[k] ?? 0) == (feat[k] ?? 0),
            ),
          )
          .firstOrNull
          ?.key;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        children: [
          _title('ميزات الغرفة'),
          const Text(
            'اختار مود حسب مزاجك، أو شغّل وأطفي كل ميزة لحالها. هذا يخصك أنت بس، وما يتغير عند صديقك.',
            style: TextStyle(color: AppColors.muted, height: 1.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final m in yrModes.entries)
                ChoiceChip(
                  label: Text(m.value.$1),
                  selected: m.key == curMode,
                  onSelected: (_) async {
                    await _featSave(m.value.$2);
                    set(() {});
                  },
                ),
            ],
          ),
          for (final e in yrFeatInfo.entries)
            SwitchListTile(
              secondary: Icon(e.value.$1),
              title: Text(e.value.$2),
              subtitle: Text(e.value.$3),
              value: feat[e.key] == 1,
              onChanged: (on) async {
                await _featSave({...feat, e.key: on ? 1 : 0});
                set(() {});
              },
            ),
        ],
      );
    });
  }

  Future<void> _share() async {
    final link = '$appSiteUrl?yr=$rid';
    final text =
        'تعال ندرس سوا بغرفة يوتيوب بتطبيق أكـادمي السادس. رمز الغرفة: $rid\n$link';
    try {
      final r = await SharePlus.instance.share(ShareParams(text: text));
      if (r.status != ShareResultStatus.unavailable) return;
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _toast(context, 'انسخ الرابط');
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
      (c, set) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
        children: [
          _title('ادعُ أصدقاءك'),
          if (fr.isEmpty)
            const Text(
              'ما عندك أصدقاء بالتطبيق بعد. ضيفهم من صفحة الأصدقاء، أو دزلهم الرابط.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          for (final f in fr)
            ListTile(
              leading: StudentAvatar(
                uid: _s(f['uid']),
                avatar: _s(f['avatar']),
                name: _s(f['name']),
                size: 38,
              ),
              title: ModName(
                uid: _s(f['uid']),
                name: _s(f['name'], 'طالب'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: members.containsKey(f['uid'])
                  ? const Text(
                      'بالغرفة',
                      style: TextStyle(color: AppColors.green),
                    )
                  : FilledButton(
                      onPressed: invited.contains(f['uid'])
                          ? null
                          : () async {
                              if (await _sendInvite(f)) {
                                invited.add('${f['uid']}');
                                set(() {});
                              } else if (mounted) {
                                _toast(context, 'ما انرسلت الدعوة');
                              }
                            },
                      child: Text(
                        invited.contains(f['uid']) ? 'انرسلت' : 'ادعُ',
                      ),
                    ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _share,
            icon: const AkIcon(Icons.share),
            label: const Text('دز رابط الغرفة'),
          ),
        ],
      ),
    );
  }

  Future<bool> _sendInvite(Map f) async {
    final a = Auth.instance, to = '${f['uid']}';
    var k = '';
    if (meta?['pv'] == true) {
      try {
        k = _s(await a.getAs('ytRoomPw/$rid'));
      } catch (_) {}
    }
    final name = await _myName();
    final title = _cut(_s(meta?['title']), 40);
    final ok = await a.putAs('ytInvites/$to/$rid', {
      'from': uid,
      'fn': name,
      't': title,
      'at': now,
      if (k.isNotEmpty) 'k': k,
    });
    if (!ok) return false;
    // also a message in the friends' chat (type "room"), then the push
    final me = await MyProfile.get();
    final id = now, chatId = ([uid, to]..sort()).join('_');
    final rt = _cut(_s(meta?['title'], 'غرفة دراسة'), 60);
    final fn = _cut(_s(f['name']), 40);
    final sent = await a.patchAs('', {
      'privateChats/$chatId/messages/$id': {
        'id': id,
        'from': uid,
        'to': to,
        'createdAt': id,
        'type': 'room',
        'text': 'دعاك لغرفة دراسة: $rt',
        'rid': rid,
        'rt': rt,
      },
      'userChats/$uid/$to/otherUid': to,
      if (fn.isNotEmpty) 'userChats/$uid/$to/otherName': fn,
      'userChats/$uid/$to/lastMessage': 'دعوة لغرفة: $rt',
      'userChats/$uid/$to/lastAt': id,
      'userChats/$uid/$to/unread': false,
      'userChats/$to/$uid/otherUid': uid,
      'userChats/$to/$uid/otherName': name,
      'userChats/$to/$uid/otherAvatar': liteImg(_s(me['avatar'])),
      'userChats/$to/$uid/lastMessage': 'دعوة لغرفة: $rt',
      'userChats/$to/$uid/lastAt': id,
      'userChats/$to/$uid/unread': true,
    });
    if (sent) a.notifyPush('msg', to, id);
    return true;
  }

  Future<void> _leave() async {
    gone = true;
    await _remember(rid, '', drop: true);
    await Auth.instance.patchAs('ytRooms/$rid', {
      'members/$uid': null,
      'prog/$uid': null,
    });
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _end() async {
    if (!await _confirm(context, 'تسد الغرفة؟ كل الطلاب يطلعون منها.', 'سد')) {
      return;
    }
    gone = true;
    await _remember(rid, '', drop: true);
    await Auth.instance.putAs('ytRooms/$rid', null);
    if (mounted) Navigator.of(context).maybePop();
  }

  // ---------- drawing ----------

  List<String> get _mids {
    final h = meta?['host'];
    return members.keys.toList()..sort(
      (a, b) => a == h
          ? -1
          : b == h
          ? 1
          : _n(members[a]!['j']).compareTo(_n(members[b]!['j'])),
    );
  }

  Widget _av(String u, {double size = 34, String state = ''}) {
    final m = members[u] ?? const {};
    const ring = {
      'done': AppColors.green,
      'play': Color(0xFF2563EB),
      'pause': Color(0xFFF59E0B),
    };
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ring[state] ?? AppColors.border,
      ),
      child: StudentAvatar(
        uid: u,
        avatar: _s(m['a']),
        name: _s(m['n']),
        size: size,
      ),
    );
  }

  Widget _bar(num pct, {Color color = AppColors.green}) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: LinearProgressIndicator(
      value: (pct / 100).clamp(0, 1).toDouble(),
      minHeight: 5,
      backgroundColor: AppColors.border,
      color: color,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mids = _mids;
    final keys = queue.keys.toList()..sort();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FullText(_s(meta?['title'], 'غرفة يوتيوب')),
            if (ready)
              Text(
                '${mids.length} طلاب${keys.isNotEmpty ? ' . ${keys.length} فيديو' : ''}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'ادعُ',
            onPressed: _invite,
            icon: const Icon(Icons.person_add_alt),
          ),
          IconButton(
            tooltip: 'القائمة',
            onPressed: meta == null ? null : _menu,
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                _stage(),
                _marksBar(),
                _controls(),
                _earnStrip(),
                _now(mids, keys),
                _voiceStrip(),
                _tabs(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: switch (tab) {
                    'list' => _listTab(mids, keys),
                    'notes' => _notesTab(keys),
                    'todo' => _todoTab(),
                    'chat' => _chatTab(),
                    _ => _peopleTab(mids, keys),
                  },
                ),
              ],
            ),
    );
  }

  Widget _stage() => Stack(
    children: [
      YoutubePlayer(controller: ctl, aspectRatio: 16 / 9),
      if (key.isEmpty)
        Positioned.fill(
          child: Container(
            color: const Color(0xFF111111),
            alignment: Alignment.center,
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.movie_creation_outlined,
                  color: Colors.white54,
                  size: 40,
                ),
                SizedBox(height: 6),
                Text(
                  'بعد ما انشغل فيديو',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      Positioned(
        top: 10,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Column(
            children: [
              for (final f in floats)
                Padding(
                  key: ValueKey(f.id),
                  padding: const EdgeInsets.only(bottom: 4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 400),
                    builder: (_, v, w) => Opacity(
                      opacity: v,
                      child: Transform.translate(
                        offset: Offset(0, 12 * (1 - v)),
                        child: w,
                      ),
                    ),
                    child: f.w,
                  ),
                ),
            ],
          ),
        ),
      ),
      if (check != null) Positioned.fill(child: _checkBox(check!)),
    ],
  );

  Widget _checkBox(({int want, List<int> opts, int until}) c) => Container(
    color: Colors.black54,
    alignment: Alignment.center,
    child: Container(
      width: 280,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'تأكيد إنك تشاهد',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              text: 'دوس على الرقم ',
              children: [
                TextSpan(
                  text: '${c.want}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final n in c.opts)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 40),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () => _answer(n),
                  child: Text('$n', style: const TextStyle(fontSize: 18)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: Duration(milliseconds: math.max(0, c.until - now)),
            builder: (_, v, _) => _bar(v * 100, color: AppColors.copper),
          ),
        ],
      ),
    ),
  );

  /// Everyone's marks on the timeline of the video I'm watching.
  Widget _marksBar() {
    if (d <= 0) return const SizedBox(height: 4);
    final ms = _marks()
        .where((m) => m['k'] == key && m['s'] != null && m['c'] != 'ans')
        .toList();
    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (_, c) => Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 6,
              child: Container(height: 2, color: AppColors.border),
            ),
            Positioned(
              left: 0,
              top: 6,
              child: Container(
                height: 2,
                width: c.maxWidth * (t / d).clamp(0, 1),
                color: AppColors.red,
              ),
            ),
            for (final m in ms)
              Positioned(
                left: (c.maxWidth * math.min(1, _n(m['s']) / d) - 5).clamp(
                  0,
                  c.maxWidth - 10,
                ),
                top: 2,
                child: Tooltip(
                  message: '${m['n']} ${yrClock(_n(m['s']))}',
                  child: GestureDetector(
                    onTap: () => _seek(_n(m['s'])),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (yrNoteKinds[m['c']] ?? yrNoteKinds['note']!).$3,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _controls() => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final e in yrReacts.entries)
          ActionChip(
            avatar: Icon(e.value.$1, size: 17, color: e.value.$3),
            label: Text(e.value.$2),
            onPressed: () => _react(e.key),
          ),
        ActionChip(
          avatar: const Icon(Icons.speed, size: 17),
          label: Text('${_rateText(rate)}x'),
          onPressed: _speed,
        ),
        ActionChip(
          avatar: const Icon(
            Icons.back_hand_outlined,
            size: 17,
            color: Color(0xFFF59E0B),
          ),
          label: const Text('ما فهمت هنا'),
          onPressed: _mark,
        ),
        ActionChip(
          avatar: const AkIcon(
            Icons.edit_note,
            size: 17,
            color: Color(0xFF2563EB),
          ),
          label: const Text('ملاحظة'),
          onPressed: () {
            _noteFocus();
            setState(() => tab = 'notes');
            qUnread = 0;
          },
        ),
      ],
    ),
  );

  Widget _earnStrip() {
    final l = L;
    if (l == null) return const SizedBox();
    final off = earnWhy.isNotEmpty || key.isEmpty;
    final left = math.max(1, ((yrEvery - l.pend) / 60).ceil());
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: off ? AppColors.chip : const Color(0xFFFFF7E0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: off ? AppColors.border : const Color(0xFFF5C451),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.monetization_on_outlined,
            color: off ? AppColors.muted : const Color(0xFFD97706),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  key.isEmpty
                      ? 'شغّل الفيديو حتى تنحسب نقاط'
                      : earnWhy.isNotEmpty
                      ? earnWhy
                      : 'تنحسب نقاط . باقي $left د للـ +$yrPer',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                _bar(l.pend / yrEvery * 100, color: const Color(0xFFD97706)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GoldPoints(
            child: Text.rich(
              TextSpan(
                text: '+${l.earned.round()}',
                style: const TextStyle(fontWeight: FontWeight.w900),
                children: const [
                  TextSpan(
                    text: ' /$yrDayCap اليوم',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
              textDirection: TextDirection.ltr,
            ),
          ),
        ],
      ),
    );
  }

  Widget _now(List<String> mids, List<String> keys) {
    final it = item;
    final pin = meta?['pin'];
    final hp = prog[meta?['host']];
    final behind =
        !host && hp != null && hp['k'] == key && (_n(hp['t']) - t).abs() > 20;
    final doneN = cur.isEmpty
        ? 0
        : mids.where((u) => done[u]?[cur] == true).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pin is Map && _s(pin['v']).isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.push_pin,
                    size: 16,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'فيديو الدرس: ${_s(pin['t'], 'فيديو يوتيوب')}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  TextButton(onPressed: _playPin, child: const Text('شغّله')),
                  if (host)
                    IconButton(
                      tooltip: 'إلغاء التثبيت',
                      onPressed: () => _pin(false),
                      icon: const AkIcon(Icons.close, size: 18),
                    ),
                ],
              ),
            ),
          if (it != null) ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _s(it['t']).isEmpty ? 'فيديو يوتيوب' : _s(it['t']),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        solo
                            ? 'تشوفه لوحدك'
                            : '$doneN من ${mids.length} خلصوا هذا الفيديو',
                        style: TextStyle(
                          fontSize: 12,
                          color: solo ? AppColors.copper : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final u in mids.take(6))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 2),
                    child: _av(
                      u,
                      size: 24,
                      state: yrStatus(
                        prog[u],
                        done[u]?[key] == true,
                        key,
                        now,
                      ).$1,
                    ),
                  ),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                if (solo)
                  TextButton.icon(
                    onPressed: () {
                      solo = false;
                      key = '';
                      _follow();
                    },
                    icon: const AkIcon(Icons.groups),
                    label: const Text('ارجع للكل'),
                  ),
                if (behind)
                  TextButton.icon(
                    onPressed: _catchUp,
                    icon: const Icon(Icons.fast_forward),
                    label: const Text('الحق المضيف'),
                  ),
                if (host &&
                    cur.isNotEmpty &&
                    doneN == mids.length &&
                    keys.indexOf(cur) < keys.length - 1)
                  FilledButton.icon(
                    onPressed: _next,
                    icon: const Icon(Icons.skip_next),
                    label: const Text('كلكم خلصتوا، شغّل الجاي'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _voiceStrip() {
    if (feat['voice'] != 1) return const SizedBox();
    final peers = yv.peers;
    String name(String u) => _s(members[u]?['n'] ?? peers[u]?['n'], 'طالب');
    if (!yv.joined) {
      final names = [for (final u in peers.keys) name(u)];
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: yv.busy ? null : () async => yv.join(await _myName()),
              icon: const AkIcon(Icons.mic_none, size: 18),
              label: Text(yv.busy ? 'ثواني...' : 'انضم للصوت'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${names.isEmpty ? 'ما كو احد بالصوت' : 'بالصوت: ${names.join('، ')}'}\nاستعمل سماعة حتى ما يصير صدى',
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          ],
        ),
      );
    }
    Color tone(String st) => switch (st) {
      'me' || 'connected' => const Color(0xFF16A34A),
      'failed' || 'disconnected' => const Color(0xFFDC2626),
      _ => const Color(0xFFD97706),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final u in peers.keys)
                  Container(
                    key: ValueKey('yv-$u'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tone(yv.stateOf(u)).withValues(alpha: .1),
                      border: Border.all(
                        color: tone(yv.stateOf(u)).withValues(alpha: .5),
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AkIcon(
                          peers[u]?['m'] == true ? Icons.mic_off : Icons.mic,
                          size: 14,
                          color: tone(yv.stateOf(u)),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${name(u)}${u == uid ? ' (أنت)' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: yv.muted ? 'افتح المايك' : 'كتم',
            onPressed: yv.toggleMute,
            icon: AkIcon(yv.muted ? Icons.mic_off : Icons.mic),
            color: yv.muted ? const Color(0xFFDC2626) : null,
          ),
          IconButton.filledTonal(
            tooltip: 'اطلع من الصوت',
            onPressed: yv.leave,
            icon: const Icon(Icons.logout),
            color: const Color(0xFFDC2626),
          ),
        ],
      ),
    );
  }

  Widget _tabs() {
    final tabs = [
      ('people', Icons.groups_outlined, 'الطلاب', 0),
      ('list', Icons.video_library_outlined, 'الفيديوهات', 0),
      ('notes', Icons.edit_note, 'ملاحظاتنا', qUnread),
      if (feat['todo'] == 1) ('todo', Icons.checklist, 'المراجعة', 0),
      ('chat', Icons.chat_bubble_outline, 'الدردشة', unread),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      decoration: cardDecoration(radius: 14),
      child: Row(
        children: [
          for (final x in tabs)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() {
                    tab = x.$1;
                    if (tab == 'chat') unread = 0;
                    if (tab == 'notes') qUnread = 0;
                  });
                  if (tab == 'chat') _scrollChat();
                  if (tab == 'list') _loadChans();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: tab == x.$1
                        ? AppColors.red.withValues(alpha: .1)
                        : null,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Badge(
                        isLabelVisible: x.$4 > 0,
                        label: Text('${x.$4}'),
                        child: Icon(
                          x.$2,
                          size: 20,
                          color: tab == x.$1 ? AppColors.red : AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        x.$3,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: tab == x.$1 ? AppColors.red : AppColors.muted,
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

  Widget _muted(String s) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
    child: Text(
      s,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.muted, height: 1.6),
    ),
  );

  Widget _peopleTab(List<String> mids, List<String> keys) {
    final k = key.isNotEmpty ? key : cur;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final u in mids)
          Builder(
            builder: (_) {
              final m = members[u]!, p = prog[u];
              var (s, label, pct) = yrStatus(p, done[u]?[k] == true, k, now);
              if (u == uid && d > 0 && s != 'done' && k == key) {
                pct = math.min(99, (t / d * 100).round());
              }
              final nDone = keys.where((x) => done[u]?[x] == true).length;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: cardDecoration(radius: 14)
                    .copyWith(color: u == uid ? const Color(0xFFFFF5F5) : null),
                child: Row(
                  children: [
                    _av(u, size: 38, state: s),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: ModName(
                                  uid: u,
                                  name: '${m['n']}${u == uid ? ' (أنت)' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (u == meta?['host'])
                                Container(
                                  margin: const EdgeInsetsDirectional.only(
                                    start: 6,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.copper,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'المضيف',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              const Spacer(),
                              Text(
                                '$label${p != null && p['k'] == k && s != 'done' ? ' . ${yrClock(u == uid && k == key ? t : _n(p['t']))}' : ''}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          _bar(pct),
                          const SizedBox(height: 3),
                          Text(
                            'خلص $nDone من ${keys.length} فيديو',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (host && u != uid)
                      IconButton(
                        tooltip: 'طلّعه',
                        onPressed: () => _kick(u),
                        icon: const Icon(Icons.person_remove_outlined),
                      ),
                  ],
                ),
              );
            },
          ),
        OutlinedButton.icon(
          onPressed: _invite,
          icon: const Icon(Icons.person_add_alt),
          label: const Text('ادعُ أصدقاء للغرفة'),
        ),
      ],
    );
  }

  Widget _videoThumb(String v, {double w = 112, Widget? badge}) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(
      width: w,
      height: w * 9 / 16,
      child: Stack(
        fit: StackFit.expand,
        children: [
          NetImage(
            yrThumb(v),
            fallbackWidget: Container(color: Colors.black12),
          ),
          if (badge != null) Positioned(bottom: 3, left: 3, child: badge),
        ],
      ),
    ),
  );

  Widget _tag(String s) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: Colors.black87,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(s, style: const TextStyle(color: Colors.white, fontSize: 10.5)),
  );

  Widget _result(Map x) {
    final v = '${x['v']}', title = _s(x['t']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _videoThumb(
            v,
            badge: _n(x['d']) > 0 ? _tag(yrClock(_n(x['d']))) : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? 'فيديو يوتيوب' : title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (_s(x['c']).isNotEmpty)
                  Text(
                    _s(x['c']),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                Wrap(
                  spacing: 4,
                  children: host
                      ? [
                          TextButton.icon(
                            onPressed: () => _addVideo(v, title, true),
                            icon: const AkIcon(Icons.play_arrow, size: 18),
                            label: const Text('شغّل للكل'),
                          ),
                          TextButton.icon(
                            onPressed: () => _addVideo(v, title, false),
                            icon: const AkIcon(Icons.add, size: 18),
                            label: const Text('للقائمة'),
                          ),
                        ]
                      : [
                          TextButton.icon(
                            onPressed: () => _addVideo(v, title, false),
                            icon: const AkIcon(Icons.add, size: 18),
                            label: const Text('للقائمة'),
                          ),
                          TextButton.icon(
                            onPressed: () => _soloVideo(v, title),
                            icon: const AkIcon(Icons.play_arrow, size: 18),
                            label: const Text('شوفه لوحدك'),
                          ),
                          TextButton.icon(
                            onPressed: () => _suggest(v, title),
                            icon: const Icon(Icons.lightbulb_outline, size: 18),
                            label: const Text('اقترحه'),
                          ),
                        ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionH(IconData i, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
    child: Row(
      children: [
        AkIcon(i, size: 18, color: AppColors.red),
        const SizedBox(width: 6),
        Expanded(
          child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    ),
  );

  Widget _listTab(List<String> mids, List<String> keys) {
    if (chans == null) _loadChans();
    final r = res, ch = chans ?? const <Channel>[], x = tp;
    final curT = x == null ? null : ch.where((c) => c.id == x.id).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: qC,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _find(),
                decoration: InputDecoration(
                  hintText: 'دوّر بيوتيوب أو الصق رابط',
                  prefixIcon: const AkIcon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            FilledButton(onPressed: _find, child: const Text('دوّر')),
          ],
        ),
        if (r != null) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'نتائج: ${r.q}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  res = null;
                  qC.clear();
                }),
                icon: const AkIcon(Icons.close, size: 18),
                label: const Text('سد'),
              ),
            ],
          ),
          if (r.loading)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (r.err.isNotEmpty)
            _muted(r.err)
          else if (r.items.isEmpty)
            _muted('ما لكيت فيديوهات، جرّب كلمات ثانية')
          else
            for (final i in r.items) _result(i),
        ],
        if (ch.isNotEmpty) ...[
          _sectionH(Icons.school_outlined, 'فيديوهات المدرسين (بدون رابط)'),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in ch)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      avatar: Avatar(src: c.avatar, name: c.name, size: 22),
                      label: Text(c.name),
                      selected: x?.id == c.id,
                      onSelected: (_) => _teacher(x?.id == c.id ? '' : c.id),
                    ),
                  ),
              ],
            ),
          ),
          if (x != null && curT != null) ...[
            const SizedBox(height: 8),
            TextField(
              controller: tpQ,
              onChanged: (_) {
                setState(() {});
                if (tpQ.text.trim().isNotEmpty &&
                    x.next.isNotEmpty &&
                    !x.busy &&
                    _tpShown().isEmpty) {
                  _tpLoad();
                }
              },
              decoration: InputDecoration(
                hintText: 'دوّر بفيديوهات ${curT.name}',
                prefixIcon: const AkIcon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final v in _tpShown().take(40))
              _result({'v': v['v'], 't': v['t'], 'c': v['a']}),
            if (!x.busy && _tpShown().isEmpty)
              _muted(
                x.fail
                    ? 'ما كدرت أجيب فيديوهات المدرس، تأكد من النت'
                    : 'ما لكيت فيديو بهذا الاسم',
              ),
            if (x.busy)
              const Padding(
                padding: EdgeInsets.all(10),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (x.next.isNotEmpty || x.fail)
              OutlinedButton(
                onPressed: _tpLoad,
                child: const Text('فيديوهات أقدم'),
              ),
          ],
        ],
        _sectionH(
          Icons.playlist_play,
          host
              ? 'قائمة الغرفة'
              : 'قائمة الغرفة (تضيف فيديوهات، والمضيف يختار شنو ينشغل للكل)',
        ),
        if (keys.isEmpty)
          _muted(
            'القائمة فارغة. دوّر على شرح أو الصق رابط وضيفه، وكل الفيديوهات تبقى بنفس الغرفة.',
          )
        else
          for (final (i, k) in keys.indexed)
            Builder(
              builder: (_) {
                final q = queue[k]!;
                final dn = mids.where((u) => done[u]?[k] == true).length;
                return InkWell(
                  onTap: () => _pick(k),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: cardDecoration(radius: 12).copyWith(
                      border: Border.all(
                        color: k == cur
                            ? AppColors.red
                            : k == key
                            ? AppColors.copper
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        _videoThumb(
                          '${q['v']}',
                          w: 96,
                          badge: _tag('${i + 1}'),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _s(q['t']).isEmpty
                                    ? 'فيديو يوتيوب'
                                    : _s(q['t']),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                '${k == cur ? 'شغال للكل . ' : ''}خلصوه $dn من ${mids.length}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: k == cur
                                      ? AppColors.red
                                      : AppColors.muted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              _bar(mids.isEmpty ? 0 : dn / mids.length * 100),
                            ],
                          ),
                        ),
                        if (host || (q['by'] == uid && k != cur))
                          IconButton(
                            tooltip: 'شيل',
                            onPressed: () => _remove(k),
                            icon: const AkIcon(Icons.delete_outline),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
      ],
    );
  }

  String _ago(num at) {
    final m = (now - at) ~/ 60000;
    return m < 1
        ? 'هسه'
        : m < 60
        ? 'قبل $m دقيقة'
        : m < 1440
        ? 'قبل ${m ~/ 60} ساعة'
        : 'قبل ${m ~/ 1440} يوم';
  }

  Widget _sendBox(
    TextEditingController c,
    String hint,
    VoidCallback go, {
    int max = 300,
    List<Widget> extra = const [],
    VoidCallback? onTap,
  }) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: c,
          maxLength: max,
          onTap: onTap,
          onSubmitted: (_) => go(),
          decoration: InputDecoration(
            hintText: hint,
            counterText: '',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ),
      IconButton.filled(onPressed: go, icon: const AkIcon(Icons.send)),
      ...extra,
    ],
  );

  Widget _notesTab(List<String> keys) {
    final marks = _marks();
    final ids = marks.map((m) => m['id']).toSet();
    final ansBy = <String, List<Map>>{};
    for (final m in marks) {
      if (m['c'] == 'ans' && ids.contains(m['p'])) {
        (ansBy['${m['p']}'] ??= []).add(m);
      }
    }
    final all = marks
        .where(
          (m) =>
              (nf == 'all' || m['c'] == nf) &&
              !(m['c'] == 'ans' && ids.contains(m['p'])),
        )
        .toList();
    final byKey = <String, List<Map>>{};
    for (final m in all) {
      (byKey[_s(m['k'])] ??= []).add(m);
    }
    final order = [
      ...keys.where(byKey.containsKey),
      ...byKey.keys.where((k) => !keys.contains(k)),
    ];
    String title(String k) {
      final q = queue[k] ?? (adhoc != null && adhoc!['k'] == k ? adhoc : null);
      return q != null && _s(q['t']).isNotEmpty
          ? _s(q['t'])
          : q != null
          ? 'فيديو يوتيوب'
          : 'فيديو انشال من الغرفة';
    }

    final chips = [
      ('all', 'الكل'),
      ('note', 'ملاحظات'),
      if (feat['ask'] == 1) ('ask', 'أسئلة'),
      ('q', 'ما فهمت'),
      ('hard', 'صعب'),
      ('imp', 'مهم'),
      ('ok', 'فهمت'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          noteAt != null
              ? 'الملاحظة تنحفظ عند ${yrClock(noteAt!.s)}'
              : 'اكتب ملاحظة، تنحفظ عند الدقيقة اللي دا تشوفها',
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 6),
        _sendBox(
          noteC,
          'اكتب ملاحظة عن هذي اللحظة...',
          _noteSave,
          onTap: _noteFocus,
          extra: [
            if (feat['ask'] == 1)
              IconButton(
                tooltip: 'اسأل',
                onPressed: () => _noteSave('ask'),
                icon: const Icon(
                  Icons.contact_support_outlined,
                  color: Color(0xFF7C3AED),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final c in chips)
              ChoiceChip(
                label: Text(c.$2),
                selected: nf == c.$1,
                onSelected: (_) => setState(() => nf = c.$1),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (order.isEmpty)
          _muted(
            'ما كو علامات بعد. دوس "صعب" أو "مهم" أو "ما فهمت هنا" وانت تشوف، أو اكتب ملاحظة. تنحفظ بوقتها، وتجي لها بدوسة.',
          ),
        for (final k in order) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title(k),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
                Text(
                  '${byKey[k]!.length}',
                  style: const TextStyle(color: AppColors.muted),
                ),
              ],
            ),
          ),
          for (final m
              in byKey[k]!..sort((a, b) => _n(a['s']).compareTo(_n(b['s']))))
            _noteRow(m, ansBy['${m['id']}'] ?? const []),
        ],
      ],
    );
  }

  Widget _noteRow(Map m, List<Map> answers) {
    final kd = yrNoteKinds[m['c']] ?? yrNoteKinds['note']!;
    final mine = m['u'] == uid;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: cardDecoration(radius: 12).copyWith(
        border: BorderDirectional(start: BorderSide(color: kd.$3, width: 4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => _noteGo(m),
            child: Column(
              children: [
                Icon(kd.$1, color: kd.$3, size: 20),
                Text(
                  yrClock(_n(m['s'])),
                  style: TextStyle(fontWeight: FontWeight.w900, color: kd.$3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: kd.$2,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                    children: [
                      TextSpan(
                        text: '  ${_s(m['n'])}${mine ? ' (أنت)' : ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w400,
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_s(m['x']).isNotEmpty) Text(_s(m['x'])),
                Text(
                  _ago(_n(m['at'])),
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.muted,
                  ),
                ),
                if (m['c'] == 'ask') ...[
                  for (final a
                      in answers
                        ..sort((x, y) => _n(x['at']).compareTo(_n(y['at']))))
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDFA),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                text:
                                    '${_s(a['n'])}${a['u'] == uid ? ' (أنت)' : ''}: ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                                children: [
                                  TextSpan(
                                    text: _s(a['x']),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (a['u'] == uid || host)
                            InkWell(
                              onTap: () => _del('notes/${a['id']}'),
                              child: const AkIcon(
                                Icons.delete_outline,
                                size: 18,
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  _sendBox(
                    ansC.putIfAbsent('${m['id']}', TextEditingController.new),
                    'جاوب...',
                    () => _answerAsk(m),
                  ),
                ],
              ],
            ),
          ),
          if ((mine || host) && m['legacy'] != true)
            IconButton(
              tooltip: 'احذف',
              onPressed: () => _del('notes/${m['id']}'),
              icon: const AkIcon(Icons.delete_outline, size: 20),
            ),
        ],
      ),
    );
  }

  Widget _todoTab() {
    final list = [...todo]
      ..sort((a, b) {
        final x = (a['d'] == true ? 1 : 0) - (b['d'] == true ? 1 : 0);
        return x != 0 ? x : _n(a['at']).compareTo(_n(b['at']));
      });
    final dn = list.where((i) => i['d'] == true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'مراجعتنا',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            Text(
              '$dn من ${list.length}',
              style: const TextStyle(color: AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _bar(list.isEmpty ? 0 : dn / list.length * 100),
        const SizedBox(height: 8),
        _sendBox(todoC, 'ضيف شي تراجعونه...', _todoAdd, max: 100),
        const SizedBox(height: 8),
        if (list.isEmpty)
          _muted(
            'القائمة فارغة. اكتبوا شنو تريدون تراجعونه قبل الامتحان، وأي واحد يؤشر لما يخلص.',
          ),
        for (final i in list)
          Card(
            child: ListTile(
              leading: Checkbox(
                value: i['d'] == true,
                onChanged: (_) => _todoTick(i),
              ),
              title: Text(
                _s(i['x']),
                style: TextStyle(
                  decoration: i['d'] == true
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              subtitle: Text(
                '${_s(i['n'])}${i['d'] == true && _s(i['dn']).isNotEmpty ? ' . خلصه ${i['dn']}' : ''}',
              ),
              trailing: i['u'] == uid || host
                  ? IconButton(
                      tooltip: 'احذف',
                      onPressed: () => _del('todo/${i['id']}'),
                      icon: const AkIcon(Icons.delete_outline),
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  Widget _chatTab() {
    final list = chat.where((c) => !_hiddenMsg(c)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 340,
          decoration: cardDecoration(radius: 14),
          child: list.isEmpty
              ? _muted(
                  'اكتبوا هنا، أو دوسوا "ما فهمت هنا" بنص الفيديو حتى تطلع علامة بالدقيقة.',
                )
              : ListView(
                  controller: chatScroll,
                  padding: const EdgeInsets.all(8),
                  children: [for (final c in list) _msg(c)],
                ),
        ),
        if (feat['quick'] == 1) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (i, q) in yrQuick.indexed)
                ActionChip(label: Text(q.$1), onPressed: () => _quick(i)),
            ],
          ),
        ],
        const SizedBox(height: 6),
        _sendBox(msgC, 'اكتب رسالة...', () {
          final m = _cut(filterBadWords(msgC.text.trim()).clean, 200);
          if (m.isEmpty) return;
          msgC.clear();
          _post(m).then((_) => _scrollChat());
        }, max: 200),
      ],
    );
  }

  Widget _msg(Map c) {
    final mine = c['u'] == uid;
    final q = queue[c['k']];
    final sv = _s(c['sv']);
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: c['s'] != null
              ? const Color(0xFFFFF7E0)
              : mine
              ? AppColors.red.withValues(alpha: .1)
              : AppColors.chip,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Text(
                _s(c['n']),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            Text(_s(c['m'])),
            if (sv.isNotEmpty && _vid.hasMatch(sv)) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  _videoThumb(sv, w: 80),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _s(c['st'], 'فيديو يوتيوب'),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              Wrap(
                children: [
                  TextButton.icon(
                    onPressed: () => _addVideo(sv, _s(c['st']), false),
                    icon: const AkIcon(Icons.add, size: 16),
                    label: const Text('ضيفه للقائمة'),
                  ),
                  TextButton.icon(
                    onPressed: () => _soloVideo(sv, _s(c['st'])),
                    icon: const AkIcon(Icons.play_arrow, size: 16),
                    label: const Text('شوفه'),
                  ),
                ],
              ),
            ],
            if (c['qs'] != null && queue.containsKey(c['qk']))
              TextButton.icon(
                onPressed: () => _seek(_n(c['qs']), '${c['qk']}'),
                icon: const AkIcon(Icons.play_arrow, size: 16),
                label: Text(yrClock(_n(c['qs']))),
              ),
            if (c['s'] != null && q != null)
              TextButton.icon(
                onPressed: () => _seek(_n(c['s']), '${c['k']}'),
                icon: const AkIcon(Icons.play_arrow, size: 16),
                label: Text(
                  '${yrClock(_n(c['s']))}${c['k'] != key ? ' . ${_cut(_s(q['t'], 'فيديو'), 24)}' : ''}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
