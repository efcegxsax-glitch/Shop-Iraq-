import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'live.dart';
import 'reel_src/reel_src.dart';

/// A full-screen video the admin panel published (siteConfig/reels/{id}),
/// shown like a reel on the pages it names, as many times as it says.
class Reel {
  final String id;

  /// The video and its still picture (the blurred edges come from it).
  final String video;
  final String poster;
  final int w, h;

  /// Its length in seconds, as the panel measured it (some recorded files
  /// do not say their own length).
  final int secs;

  /// Where it shows: tab ids (home, news, holidays, top, more),
  /// `grp:<group of sections>` or `sec:<section title>`.
  final List<String> at;

  /// How many times a student sees it: [times] in all, or a day if [daily].
  final int times;
  final bool daily;

  /// Seconds after the page opens: 0, 3, or -1 for a random wait.
  final int wait;

  /// Seconds before it can be skipped: 0, 5, or -1 for never.
  final int skip;
  final bool sound;
  final bool loginOnly;
  final int from, to, made;
  final String text, button, go;

  const Reel({
    required this.id,
    required this.video,
    this.poster = '',
    this.w = 9,
    this.h = 16,
    this.secs = 0,
    this.at = const ['home'],
    this.times = 1,
    this.daily = false,
    this.wait = 0,
    this.skip = 5,
    this.sound = true,
    this.loginOnly = false,
    this.from = 0,
    this.to = 0,
    this.made = 0,
    this.text = '',
    this.button = '',
    this.go = '',
  });

  bool get tall => h > w;

  static int _i(Object? v, int d) => v is num ? v.toInt() : d;
  static String _s(Object? v) => v is String ? v.trim() : '';

  /// null for one that is switched off or has no video.
  static Reel? parse(String id, Object? m) {
    if (m is! Map || m['on'] != true) return null;
    final v = _s(m['v']);
    if (!v.startsWith('https://')) return null;
    final at = m['at'];
    final p = _s(m['p']);
    return Reel(
      id: id,
      video: v,
      poster: p.startsWith('https://') ? p : '',
      w: max(1, _i(m['w'], 9)),
      h: max(1, _i(m['h'], 16)),
      secs: max(0, _i(m['d'], 0)),
      at: [
        if (at is List)
          for (final a in at)
            if (a is String && a.isNotEmpty) a,
        if (at is Map)
          for (final a in at.values)
            if (a is String && a.isNotEmpty) a,
      ],
      times: _i(m['n'], 1).clamp(1, 1000),
      daily: m['per'] == 'day',
      wait: _i(m['when'], 0),
      skip: _i(m['skip'], 5),
      sound: m['snd'] != false,
      loginOnly: m['login'] == true,
      from: _i(m['from'], 0),
      to: _i(m['to'], 0),
      made: _i(m['t'], 0),
      text: _s(m['txt']),
      button: _s(m['btn']),
      go: _s(m['go']),
    );
  }

  /// All the live ones in siteConfig/reels, newest first.
  static List<Reel> list(Object? node) {
    final out = <Reel>[
      if (node is Map)
        for (final e in node.entries) ?Reel.parse('${e.key}', e.value),
    ];
    out.sort((a, b) => b.made.compareTo(a.made));
    return out;
  }

  bool fits(String place, String? group) =>
      at.contains(place) || (group != null && at.contains('grp:$group'));

  bool inTime(int now) => (from == 0 || now >= from) && (to == 0 || now <= to);
}

/// What a phone remembers of the reels it showed: {id: [all, day, count]}.
class ReelSeen {
  final Map<String, (int, String, int)> _m;
  ReelSeen([Map<String, (int, String, int)>? m]) : _m = m ?? {};

  static String dayOf(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  static ReelSeen parse(String? raw) {
    final m = <String, (int, String, int)>{};
    try {
      final j = raw == null ? null : jsonDecode(raw);
      if (j is Map) {
        for (final e in j.entries) {
          final v = e.value;
          if (v is List &&
              v.length == 3 &&
              v[0] is num &&
              v[1] is String &&
              v[2] is num) {
            m['${e.key}'] = (
              (v[0] as num).toInt(),
              v[1] as String,
              (v[2] as num).toInt(),
            );
          }
        }
      }
    } catch (_) {}
    return ReelSeen(m);
  }

  String save() => jsonEncode({
    for (final e in _m.entries) e.key: [e.value.$1, e.value.$2, e.value.$3],
  });

  int all(String id) => _m[id]?.$1 ?? 0;
  int today(String id, DateTime now) {
    final v = _m[id];
    return v != null && v.$2 == dayOf(now) ? v.$3 : 0;
  }

  void add(String id, DateTime now) {
    final d = dayOf(now);
    _m[id] = (all(id) + 1, d, today(id, now) + 1);
  }

  /// Forgets reels that are gone from the panel.
  void keepOnly(Set<String> ids) => _m.removeWhere((k, _) => !ids.contains(k));

  bool left(Reel r, DateTime now) =>
      (r.daily ? today(r.id, now) : all(r.id)) < r.times;
}

/// The reel to show at [place] now: in its dates, for this kind of student,
/// with showings left and its files ready. Newest first.
Reel? reelPick(
  List<Reel> reels, {
  required String place,
  String? group,
  required DateTime now,
  required bool signedIn,
  required ReelSeen seen,
  required bool Function(Reel) ready,
}) {
  for (final r in reels) {
    if (!r.fits(place, group)) continue;
    if (!r.inTime(now.millisecondsSinceEpoch)) continue;
    if (r.loginOnly && !signedIn) continue;
    if (!seen.left(r, now)) continue;
    if (!ready(r)) continue;
    return r;
  }
  return null;
}

/// Keeps the panel's reels live, fetches their files in the background, and
/// says which one to show where the student is now.
class ReelHub extends ChangeNotifier {
  ReelHub._();
  static final instance = ReelHub._();

  LiveNode? _node;
  List<Reel> reels = const [];
  ReelSeen _seen = ReelSeen();
  bool _seenLoaded = false;

  /// Local sources (file path or blob) of fetched videos and posters.
  final _video = <String, String>{};
  final _poster = <String, String>{};
  final _busy = <String>{};

  String _tab = 'home';
  final _stack = <(String, String?)>[];
  Timer? _wait;

  /// The reel showing now, with its local video source.
  (Reel, String, String?)? showing;

  /// Opens a section (set by the app): `sec:<title>` or a tab id.
  void Function(String target)? opener;

  String get place => _stack.isEmpty ? _tab : _stack.last.$1;
  String? get _group => _stack.isEmpty ? null : _stack.last.$2;

  void start() {
    if (_node != null) return;
    _node = LiveNode('siteConfig/reels', anyone: true)..addListener(_changed);
    SharedPreferences.getInstance().then((p) {
      _seen = ReelSeen.parse(p.getString('reel_seen'));
      _seenLoaded = true;
      _try();
    });
  }

  void _changed() {
    reels = Reel.list(_node?.value);
    final ids = {for (final r in reels) r.id};
    if (_seenLoaded) _seen.keepOnly(ids);
    reelPrune(ids);
    _fetchAll();
    _try();
  }

  void _fetchAll() {
    final now = DateTime.now();
    for (final r in reels) {
      if (_video.containsKey(r.id) || _busy.contains(r.id)) continue;
      // only what can still show (do not spend a student's data on the rest)
      if (_seenLoaded && !_seen.left(r, now)) continue;
      if (r.to != 0 && now.millisecondsSinceEpoch > r.to) continue;
      _busy.add(r.id);
      final ext = r.video.contains('.webm') ? 'webm' : 'mp4';
      () async {
        if (r.poster.isNotEmpty) {
          final p = await reelFetch(r.poster, '${r.id}_p.jpg');
          if (p != null) _poster[r.id] = p;
        }
        final v = await reelFetch(r.video, '${r.id}_v.$ext', direct: true);
        _busy.remove(r.id);
        if (v != null) {
          _video[r.id] = v;
          _try();
        }
      }();
    }
  }

  /// The bottom bar switched to [tab].
  void tab(String tab) {
    _tab = tab;
    if (_stack.isEmpty) _schedule();
  }

  /// A section opened; [leave] when it closes.
  void enter(String title, String? group) {
    _stack.add(('sec:$title', group));
    _schedule();
  }

  void leave(String title) {
    final i = _stack.lastIndexWhere((e) => e.$1 == 'sec:$title');
    if (i >= 0) _stack.removeRange(i, _stack.length);
    _wait?.cancel();
  }

  final _rand = Random();
  Reel? _due() => _seenLoaded
      ? reelPick(
          reels,
          place: place,
          group: _group,
          now: DateTime.now(),
          signedIn: Auth.instance.signedIn,
          seen: _seen,
          ready: (r) => _video.containsKey(r.id),
        )
      : null;

  void _schedule() {
    _wait?.cancel();
    final r = _due();
    if (r == null || showing != null) return;
    final at = place;
    final s = r.wait < 0 ? 2 + _rand.nextInt(10) : r.wait;
    _wait = Timer(Duration(milliseconds: s * 1000 + 700), () {
      if (place == at) _show();
    });
  }

  /// A file came in, or the panel changed: show now if one is due here.
  void _try() {
    if (showing != null || (_wait?.isActive ?? false)) return;
    _schedule();
  }

  Future<void> _show() async {
    final r = _due();
    if (r == null || showing != null) return;
    final now = DateTime.now();
    _seen.add(r.id, now);
    final p = await SharedPreferences.getInstance();
    await p.setString('reel_seen', _seen.save());
    showing = (r, _video[r.id]!, _poster[r.id]);
    notifyListeners();
    _report(r.id, false);
  }

  /// The reel closed: [done] when it played to the end.
  void closed({required bool done}) {
    final s = showing;
    showing = null;
    notifyListeners();
    if (s != null && done) _report(s.$1.id, true);
  }

  /// Counts the view for the panel: reelViews/{id}/{uid} {n, d, t}.
  Future<void> _report(String id, bool done) async {
    final a = Auth.instance;
    final uid = a.uid;
    if (uid == null) return;
    try {
      await a.patchAs('reelViews/$id/$uid', {
        'n': _seen.all(id).clamp(1, 1000),
        if (done) 'd': true,
        't': {'.sv': 'timestamp'},
      });
    } catch (_) {}
  }

  /// The reel's button.
  void open(String target) => opener?.call(target);

  @visibleForTesting
  void debugSet({List<Reel>? reels, Map<String, String>? video}) {
    if (reels != null) this.reels = reels;
    if (video != null) _video.addAll(video);
    _seenLoaded = true;
  }
}
