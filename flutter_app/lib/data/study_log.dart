import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/ak_icon.dart';
import 'auth.dart';
import 'points.dart';

// جلساتي: one line per study session, from every timer, in the student's
// account (studyLog/{uid}/{id}, see tools/rules.py):
//   k  the timer (studyKinds below)
//   s  when it began, e when it ended (ms)
//   m  the minutes that counted, p the points it gave
// Timers that count bit by bit (Points.logActivity with a kind) add up here
// on the phone (isp_slog_open) and write the line when the session ends,
// or once it has been still for [quiet] (left halfway, the app closed...).

/// The subjects a student can study under (the line's sub).
const studySubjects = [
  'الرياضيات', 'الفيزياء', 'الكيمياء', 'الأحياء', 'العربي', 'الإنكليزي',
  'الإسلامية', 'الاجتماعيات', 'الحاسوب', 'الفرنسي', 'العلوم', 'غيرها', //
];

/// The timers, by the key a line keeps.
const studyKinds = <String, (String, AkArt)>{
  'room': ('غرفتي', AkArt.myRoom),
  'glow': ('ضوّي العراق', AkArt.lightUp),
  'shan': ('شناشيل', AkArt.shanasheel),
  'window': ('شباك العاصفة', AkArt.stormWindow),
  'lights': ('بغداد تنوّر بدراستك', AkArt.city),
  'baghdad': ('مطر بغداد', AkArt.baghdadRain),
  'harvest': ('ساعة الحصاد', AkArt.harvest),
  'compass': ('بوصلة الدراسة', AkArt.compass),
  'flight': ('الرحلة الجوية', AkArt.flight),
  'train': ('قطار الدراسة', AkArt.train),
  'timer': ('المؤقت', AkArt.timer),
  'focus': ('وضع التركيز', AkArt.focus),
  'garden': ('شجرتي', AkArt.seedling),
  'forest': ('غابة العراق', AkArt.forest),
  'govwar': ('حرب المحافظات', AkArt.teams),
  'gather': ('تجمع دراسي', AkArt.gathering),
  'rooms': ('غرفتنا', AkArt.rooms),
  'youtube': ('يوتيوب دراسة', AkArt.video),
};

class StudyLine {
  final String id, kind;
  final int start, end, minutes, points;

  /// The subject picked for it ('' when none).
  final String sub;
  const StudyLine({
    this.sub = '',
    required this.id,
    required this.kind,
    required this.start,
    required this.end,
    required this.minutes,
    required this.points,
  });

  String get name => studyKinds[kind]?.$1 ?? 'جلسة دراسة';
  AkArt get art => studyKinds[kind]?.$2 ?? AkArt.timer;

  static StudyLine? fromJson(String id, Object? v) {
    if (v is! Map) return null;
    int n(String k) => v[k] is num ? (v[k] as num).toInt() : 0;
    final k = v['k'];
    if (k is! String || n('m') <= 0 || n('e') <= 0) return null;
    return StudyLine(
      id: id,
      kind: k,
      start: n('s'),
      end: n('e'),
      minutes: n('m'),
      points: n('p'),
      sub: v['sub'] is String ? v['sub'] as String : '',
    );
  }

  Map<String, int> get _nums => {
    's': start,
    'e': end,
    'm': minutes,
    'p': points,
  };
  Map<String, Object> toJson() => {
    'k': kind,
    ..._nums,
    if (sub.isNotEmpty) 'sub': sub,
  };
}

class StudyLog {
  StudyLog._();
  static final instance = StudyLog._();

  static const _key = 'isp_slog_open';

  /// A session still for this long is over (it is written as it stands).
  static const quiet = Duration(hours: 2);

  /// The longest line the rules take.
  static const maxMinutes = 720;

  @visibleForTesting
  int Function() now = () => Points.instance.now();

  /// For tests: the lines go here instead of the account.
  @visibleForTesting
  Future<bool> Function(String path, Map<String, Object> v)? debugPut;

  @visibleForTesting
  String? Function() uid = () =>
      Auth.instance.signedIn ? Auth.instance.uid : null;

  Future<void> _queue = Future.value();

  /// For tests: a queue left waiting by an earlier test's clock.
  @visibleForTesting
  void debugResetQueue() => _queue = Future.value();

  static const _kSub = 'isp_subject';

  /// The subject the next sessions are studied under ('' none).
  String subject = '';
  final subjectChanged = ValueNotifier<String>('');

  Future<void> loadSubject() async {
    try {
      subject = (await SharedPreferences.getInstance()).getString(_kSub) ?? '';
      subjectChanged.value = subject;
    } catch (_) {}
  }

  /// A new subject: the sessions still open are closed under the old one,
  /// so the minutes from now go to the new one.
  Future<void> setSubject(String sub) => _run(() async {
    if (sub == subject) return;
    final open = await _open();
    for (final e in open.entries) {
      await _write(e.key, e.value);
    }
    await _keep({});
    subject = sub;
    subjectChanged.value = sub;
    await (await SharedPreferences.getInstance()).setString(_kSub, sub);
  });

  /// Minutes and points of [kind], counted now (or up to [at], when they
  /// ended with the app closed); [end] closes the session.
  Future<void> track(
    String kind, {
    int minutes = 0,
    int points = 0,
    bool end = false,
    int? at,
  }) => _run(() async {
    final me = uid();
    if (me == null || !studyKinds.containsKey(kind)) return;
    if (minutes <= 0 && points <= 0 && !end) return;
    final t = math.min(at ?? now(), now());
    final open = await _open();
    final cur = open[kind];
    if (cur != null && (cur.u != me || t - cur.at > quiet.inMilliseconds)) {
      await _write(kind, cur);
      open.remove(kind);
    }
    final m = math.max(0, minutes);
    final o = open[kind] ?? _Open(me, t - m * 60000, 0, 0, t, subject);
    o.m += m;
    o.p += math.max(0, points);
    o.at = math.max(o.at, t);
    if (end) {
      await _write(kind, o);
      open.remove(kind);
    } else {
      open[kind] = o;
    }
    await _keep(open);
  });

  /// A whole session at once (the study timer's focus rounds).
  Future<void> line(
    String kind, {
    required int start,
    required int end,
    required int minutes,
    int points = 0,
  }) => _run(() async {
    final me = uid();
    if (me == null) return;
    await _write(kind, _Open(me, start, minutes, points, end, subject));
  });

  /// Writes the sessions left open for [quiet] or more (on opening جلساتي).
  Future<void> settle() => _run(() async {
    final t = now();
    final open = await _open();
    final done = [
      for (final e in open.entries)
        if (t - e.value.at > quiet.inMilliseconds) e.key,
    ];
    if (done.isEmpty) return;
    for (final k in done) {
      await _write(k, open.remove(k)!);
    }
    await _keep(open);
  });

  /// The student's lines, newest first (the last [limit]).
  Future<List<StudyLine>> mine({int limit = 300}) async {
    await settle();
    final me = uid();
    if (me == null) return [];
    final v = await Auth.instance.getAs(
      'studyLog/$me',
      query: {'orderBy': '"\$key"', 'limitToLast': '$limit'},
    );
    final out = <StudyLine>[
      if (v is Map)
        for (final e in v.entries) ?StudyLine.fromJson('${e.key}', e.value),
    ];
    out.sort((a, b) => b.end.compareTo(a.end));
    return out;
  }

  /// The sessions still adding up on this phone, as lines (not saved yet).
  Future<List<StudyLine>> openNow() async {
    final me = uid();
    return [
      for (final e in (await _open()).entries)
        if (e.value.u == me && e.value.m > 0)
          StudyLine(
            id: 'open-${e.key}',
            kind: e.key,
            start: e.value.s,
            end: e.value.at,
            minutes: e.value.m,
            points: e.value.p,
            sub: e.value.sub,
          ),
    ];
  }

  Future<void> _write(String kind, _Open o) async {
    final me = uid();
    var m = o.m;
    if (me == null || o.u != me || m < 1) return;
    if (m > maxMinutes) m = maxMinutes;
    final e = o.at;
    // the rules: at least m minutes between s and e, at most a day
    final s = math.max(math.min(o.s, e - m * 60000), e - 86400000);
    final line = StudyLine(
      id: _id(e),
      kind: kind,
      start: s,
      end: e,
      minutes: m,
      points: o.p.clamp(0, 10000),
      sub: o.sub.length > 40 ? o.sub.substring(0, 40) : o.sub,
    );
    final path = 'studyLog/$me/${line.id}';
    try {
      if (debugPut != null) {
        await debugPut!(path, line.toJson());
      } else {
        await Auth.instance.putAs(path, line.toJson());
      }
    } catch (_) {}
  }

  final _rand = math.Random();

  /// Sorts by time: the end in base 36, then 4 random letters.
  String _id(int e) {
    const abc = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final tail = [for (var i = 0; i < 4; i++) abc[_rand.nextInt(abc.length)]];
    return e.toRadixString(36).padLeft(9, '0') + tail.join();
  }

  Future<Map<String, _Open>> _open() async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString(_key) ?? '{}');
      if (v is Map) {
        return {
          for (final e in v.entries) '${e.key}': ?_Open.fromJson(e.value),
        };
      }
    } catch (_) {}
    return {};
  }

  Future<void> _keep(Map<String, _Open> open) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode({for (final e in open.entries) e.key: e.value.toJson()}),
    );
  }

  Future<void> _run(Future<void> Function() f) {
    final r = _queue.then((_) => f());
    _queue = r.catchError((_) {});
    return r;
  }
}

/// A session still counting, kept on the phone.
class _Open {
  final String u;
  int s, m, p, at;
  final String sub;
  _Open(this.u, this.s, this.m, this.p, this.at, [this.sub = '']);

  static _Open? fromJson(Object? v) {
    if (v is! Map || v['u'] is! String) return null;
    int n(String k) => v[k] is num ? (v[k] as num).toInt() : 0;
    return _Open(
      v['u'] as String,
      n('s'),
      n('m'),
      n('p'),
      n('at'),
      v['sub'] is String ? v['sub'] as String : '',
    );
  }

  Map<String, Object> toJson() => {
    'u': u,
    's': s,
    'm': m,
    'p': p,
    'at': at,
    if (sub.isNotEmpty) 'sub': sub,
  };
}
