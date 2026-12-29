import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../widgets/ak_icon.dart';
import '../data/auth.dart';
import '../data/points.dart';
import '../widgets/common.dart';
import 'teachers_page.dart' show Channel;
import 'ytroom_page.dart';
import '../widgets/gold_seal.dart';

/// تيوب المدرسين (js/ytube.js): a teacher's video inside the app with
/// nothing around it to pull attention away. Watching earns points with
/// the same rules and daily limit as the study rooms (the ledger
/// isp_yrp_{uid} is shared with them). On the phone: the history
/// (isp_tube_hist), "didn't understand here"/"important" marks per video
/// (isp_tube_marks) and the hidden teachers (isp_tube_hide), the website's
/// own keys and shapes.

final _rnd = math.Random();

String tubeClock(num s) {
  final x = math.max(0, s.floor());
  return '${x ~/ 60}:${(x % 60).toString().padLeft(2, '0')}';
}

String tubeViews(num n) => n >= 1e6
    ? '${(n / 1e6).toStringAsFixed(1)} مليون مشاهدة'
    : n >= 1000
    ? '${(n / 1000).round()} ألف مشاهدة'
    : '${n.round()} مشاهدة';

class TubeStore {
  static const kHist = 'isp_tube_hist',
      kMark = 'isp_tube_marks',
      kHide = 'isp_tube_hide';

  static Future<T> _load<T>(String k, T d) async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString(k) ?? 'null');
      return v is T ? v : d;
    } catch (_) {
      return d;
    }
  }

  static Future<void> _save(String k, Object v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(k, jsonEncode(v));
  }

  /// Newest first, at most 20: {v, t, c, p (seconds), d (seconds), at}.
  static Future<List<Map>> hist() async => [
    for (final h in await _load<List>(kHist, []))
      if (h is Map && h['v'] is String) h,
  ];

  static Future<void> histPut(String v, Map patch) async {
    final l = await hist();
    var h = l.where((x) => x['v'] == v).firstOrNull;
    if (h == null) {
      h = {'v': v};
    } else {
      l.remove(h);
    }
    h = {...h, ...patch, 'at': DateTime.now().millisecondsSinceEpoch};
    l.insert(0, h);
    await _save(kHist, l.take(20).toList());
  }

  static Future<void> histClear() => _save(kHist, []);

  static Future<Set<String>> hidden() async => {
    for (final x in await _load<List>(kHide, [])) '$x',
  };

  static Future<void> setHidden(Set<String> s) => _save(kHide, s.toList());

  /// The marks of one video, by time: {k: 'q' | 'i', s, at}.
  static Future<List<Map>> marks(String v) async {
    final all = await _load<Map>(kMark, {});
    return [
      for (final m in (all[v] as List? ?? const []))
        if (m is Map && m['s'] is num) m,
    ]..sort((a, b) => (a['s'] as num).compareTo(b['s'] as num));
  }

  static Future<void> setMarks(String v, List<Map> l) async {
    final all = await _load<Map>(kMark, {});
    all[v] = l.length > 60 ? l.sublist(l.length - 60) : l;
    await _save(kMark, all);
  }
}

/// Where to start a video again: where it was left, unless almost done.
int tubeResume(Map? h) {
  if (h == null) return 0;
  final p = (h['p'] as num?) ?? 0, d = (h['d'] as num?) ?? 0;
  return d > 0 && p > 0 && p < d * .95 ? p.floor() : 0;
}

class TubePlayerPage extends StatefulWidget {
  final String v, title;
  final Channel? channel;
  final num views;

  /// More videos of the same teacher, to play next.
  final List<Map> next;
  const TubePlayerPage({
    super.key,
    required this.v,
    required this.title,
    this.channel,
    this.views = 0,
    this.next = const [],
  });
  @override
  State<TubePlayerPage> createState() => _TubePlayerPageState();
}

class _TubePlayerPageState extends State<TubePlayerPage>
    with WidgetsBindingObserver {
  final ctl = YoutubePlayerController(
    params: const YoutubePlayerParams(
      showFullscreenButton: true,
      strictRelatedVideos: true,
      interfaceLanguage: 'ar',
    ),
  );
  String get uid => Auth.instance.uid ?? '';
  int get now => Points.instance.now();
  StreamSubscription? _sub;
  Timer? _tick, _checkTimer;
  YrLedger? L;
  double t = 0, d = 0, rate = 1, sinceCheck = 0, nextCheck = 0;
  double? lastPos;
  int st = -2, lastTickAt = 0, savedAt = 0, ledgerSaved = 0;
  bool mute = false, hidden = false, jumped = false, donePaid = false;
  bool _busy = false, showMarks = false;
  String why = '';
  List<Map> marks = [];
  ({int want, List<int> opts})? check;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = ctl.stream.listen((v) {
      if (v.hasError && mounted) {
        final e = v.error;
        _toast(
          e == YoutubeError.notEmbeddable ||
                  e == YoutubeError.sameAsNotEmbeddable ||
                  e == YoutubeError.sameAsNotEmbeddable2
              ? 'صاحب الفيديو مانع تشغيله خارج يوتيوب'
              : 'ما كدرت أشغّل الفيديو',
        );
      }
      final s = v.playerState.code;
      if (s != st) {
        st = s;
        if (s == 0) _ended();
      }
    });
    _start();
  }

  Future<void> _start() async {
    final p = await SharedPreferences.getInstance();
    L = YrLedger.parse(p.getString('isp_yrp_$uid'), yrToday(), now);
    final h = (await TubeStore.hist())
        .where((x) => x['v'] == widget.v)
        .firstOrNull;
    final start = tubeResume(h);
    await TubeStore.histPut(widget.v, {
      't': widget.title,
      'c': widget.channel?.id ?? h?['c'] ?? '',
    });
    marks = await TubeStore.marks(widget.v);
    ctl.loadVideoById(videoId: widget.v, startSeconds: start.toDouble());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _checkTimer?.cancel();
    if (d > 0) TubeStore.histPut(widget.v, {'p': t, 'd': d});
    _saveLedger();
    _sub?.cancel();
    ctl.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    hidden = !appOnScreen(s);
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s)));
  }

  YrLedger _ledger() {
    final day = yrToday();
    if (L == null || L!.day != day) {
      L = YrLedger(day, frozen: L != null && L!.frozen > now ? L!.frozen : 0);
    }
    return L!;
  }

  void _saveLedger() {
    final l = L;
    if (l == null || uid.isEmpty) return;
    SharedPreferences.getInstance().then(
      (p) => p.setString('isp_yrp_$uid', jsonEncode(l.toJson())),
    );
  }

  Future<void> _onTick() async {
    if (_busy) return;
    _busy = true;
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
        ctl.playbackRate,
      ]);
      t = r[0];
      if (r[1] > 0) d = r[1];
      mute = r[2] == 1;
      rate = r[3] > 0 ? r[3] : 1;
      st = ctl.value.playerState.code;
    } catch (_) {
      _busy = false;
      return;
    }
    final l = _ledger(), n = now;
    final dt = lastTickAt > 0 ? (n - lastTickAt) / 1000 : 1;
    jumped = lastPos != null && st == 1 && t - lastPos! > rate * dt + 2;
    lastPos = t;
    lastTickAt = n;
    if (n - savedAt > 5000 && d > 0) {
      savedAt = n;
      TubeStore.histPut(widget.v, {'p': t, 'd': d});
    }
    why = yrEarnWhy(
      signedIn: Auth.instance.signedIn,
      l: l,
      now: n,
      playing: st == 1,
      hidden: hidden,
      mute: mute,
      check: check != null,
      seen: l.vids[widget.v] ?? 0,
      dur: d,
      jumped: jumped,
    );
    if (why.isEmpty) {
      final sec = math.min(rate, 2.0);
      l.vids[widget.v] = (l.vids[widget.v] ?? 0) + sec;
      l.pend += sec;
      sinceCheck += 1;
      if (nextCheck == 0) {
        nextCheck = yrCheckMin + _rnd.nextDouble() * (yrCheckMax - yrCheckMin);
      }
      if (sinceCheck >= nextCheck) _check();
      if (l.pend >= yrEvery) {
        l.pend -= yrEvery;
        Points.instance.credit(yrEvery ~/ 60).then((cm) {
          if (cm > 0) {
            _pay((yrPer * cm * 60 / yrEvery).round(), 'مشاهدة 5 دقايق');
          }
        });
      }
      if (n - ledgerSaved > 5000) {
        ledgerSaved = n;
        _saveLedger();
      }
    }
    _busy = false;
    if (mounted) setState(() {});
  }

  void _ended() {
    if (donePaid || d <= 0) return;
    donePaid = true;
    TubeStore.histPut(widget.v, {'p': 0, 'd': d});
    final l = _ledger(), tag = 't/${widget.v}';
    final ok = yrEarnWhy(
      signedIn: Auth.instance.signedIn,
      l: l,
      now: now,
      playing: true,
    );
    if ((l.vids[widget.v] ?? 0) >= d * .6 &&
        l.done[tag] == null &&
        ok.isEmpty) {
      l.done[tag] = 1;
      _pay(yrDonePts, 'خلصت الفيديو');
    }
  }

  void _pay(int n0, String why) {
    final l = _ledger();
    final n = math.min(n0, yrDayCap - l.earned).toInt();
    if (n <= 0) return;
    l.earned += n;
    _saveLedger();
    Points.instance.add(n).then((r) {
      if (r == null) return;
      Points.instance.logActivity(points: n);
      _toast('$why (+$n نقطة)');
    });
  }

  void _check() {
    if (check != null) return;
    final want = 1 + _rnd.nextInt(9);
    final opts = [want];
    while (opts.length < 4) {
      final n = 1 + _rnd.nextInt(9);
      if (!opts.contains(n)) opts.add(n);
    }
    opts.shuffle(_rnd);
    setState(() => check = (want: want, opts: opts));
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
    if (n == c.want) return _toast('تمام، كمّل');
    l.pend = 0;
    l.fails++;
    l.frozen = now + yrFreeze;
    _saveLedger();
    _toast(
      l.fails >= 2
          ? 'ما جاوبت التحقق مرتين، النقاط واكفة لباجر'
          : 'ما جاوبت التحقق، النقاط واكفة 20 دقيقة',
    );
  }

  Future<void> _mark(String k) async {
    if (d <= 0) return _toast('شغّل الفيديو أول');
    final s = t.floor();
    final l = await TubeStore.marks(widget.v);
    if (!l.any((m) => m['k'] == k && ((m['s'] as num) - s).abs() < 4)) {
      l.add({'k': k, 's': s, 'at': DateTime.now().millisecondsSinceEpoch});
    }
    await TubeStore.setMarks(widget.v, l);
    marks = await TubeStore.marks(widget.v);
    _toast(
      '${k == 'i' ? 'علّمت مهم عند ' : 'علّمت ما فهمت عند '}${tubeClock(s)}',
    );
    if (mounted) setState(() {});
  }

  Future<void> _markDel(Map m) async {
    marks.remove(m);
    await TubeStore.setMarks(widget.v, marks);
    setState(() {});
  }

  void _withFriend() {
    if (!Auth.instance.signedIn) return _toast('سجّل دخولك أول');
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => YtRoomsPage(video: widget.v, videoTitle: widget.title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.channel;
    final l = L;
    final pct = l == null ? 0.0 : (l.pend / yrEvery).clamp(0.0, 1.0);
    final left = l == null ? 5 : math.max(1, ((yrEvery - l.pend) / 60).ceil());
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        toolbarHeight: 44,
        title: FullText(
          widget.title,
          maxLines: 1,
          style: const TextStyle(fontSize: 15),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Stack(
            children: [
              YoutubePlayer(controller: ctl, aspectRatio: 16 / 9),
              if (check != null)
                Positioned.fill(
                  child: Container(
                    color: Colors.black87,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'تأكيد إنك تشاهد',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          'دوس على الرقم ${check!.want}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final n in check!.opts)
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: FilledButton(
                                  onPressed: () => _answer(n),
                                  child: Text('$n'),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Text(
              widget.title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                height: 1.45,
              ),
            ),
          ),
          if (c != null || widget.views > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  if (c != null)
                    Text(
                      c.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.green,
                      ),
                    ),
                  const Spacer(),
                  if (widget.views > 0)
                    Text(
                      tubeViews(widget.views),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.back_hand_outlined, size: 18),
                  label: const Text('ما فهمت هنا'),
                  onPressed: () => _mark('q'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.star_outline, size: 18),
                  label: const Text('مهم'),
                  onPressed: () => _mark('i'),
                ),
                FilterChip(
                  avatar: const AkIcon(Icons.bookmark_outline, size: 18),
                  label: Text(
                    marks.isEmpty ? 'علاماتي' : 'علاماتي ${marks.length}',
                  ),
                  selected: showMarks,
                  onSelected: (v) => setState(() => showMarks = v),
                ),
                ActionChip(
                  avatar: const Icon(Icons.group_outlined, size: 18),
                  label: const Text('ويا صديق'),
                  onPressed: _withFriend,
                ),
              ],
            ),
          ),
          if (showMarks)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: marks.isEmpty
                  ? const Text(
                      'ما عندك علامات. اضغط "ما فهمت هنا" أو "مهم" وكت ما تحتاج، ويرجعلك الوقت نفسه.',
                      style: TextStyle(color: AppColors.muted),
                    )
                  : Column(
                      children: [
                        for (final m in marks)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              m['k'] == 'i'
                                  ? Icons.star
                                  : Icons.back_hand_outlined,
                              color: m['k'] == 'i'
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFFEF4444),
                            ),
                            title: Text(
                              '${tubeClock(m['s'] as num)}  ${m['k'] == 'i' ? 'مهم' : 'ما فهمت'}',
                            ),
                            onTap: () {
                              ctl.seekTo(
                                seconds: (m['s'] as num).toDouble(),
                                allowSeekAhead: true,
                              );
                              ctl.playVideo();
                            },
                            trailing: IconButton(
                              tooltip: 'حذف',
                              icon: const AkIcon(Icons.close, size: 18),
                              onPressed: () => _markDel(m),
                            ),
                          ),
                      ],
                    ),
            ),
          Container(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: why.isEmpty
                  ? const Color(0xFFFFF8E1)
                  : const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.monetization_on_outlined,
                  color: why.isEmpty
                      ? const Color(0xFFF59E0B)
                      : AppColors.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        why.isNotEmpty
                            ? why
                            : 'تنحسب نقاط . باقي $left د للـ +$yrPer',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 5,
                          color: const Color(0xFFF59E0B),
                          backgroundColor: Colors.black12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                GoldPoints(
                  child: Text(
                    '+${l?.earned.round() ?? 0}/$yrDayCap',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          if (widget.next.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Text(
                'المزيد من نفس الأستاذ',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            for (final x in widget.next)
              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 112,
                    height: 63,
                    child: NetImage(
                      'https://i.ytimg.com/vi/${x['v']}/mqdefault.jpg',
                    ),
                  ),
                ),
                title: Text(
                  '${x['t'] ?? ''}',
                  style: const TextStyle(fontSize: 13.5),
                ),
                onTap: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => TubePlayerPage(
                      v: '${x['v']}',
                      title: '${x['t'] ?? 'فيديو'}',
                      channel: widget.channel,
                      views: (x['w'] as num?) ?? 0,
                      next: [
                        for (final y in widget.next)
                          if (y['v'] != x['v']) y,
                      ],
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
