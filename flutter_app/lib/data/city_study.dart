import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'points.dart';
import 'study_goal.dart';
import 'study_log.dart';

const cityKey = 'lights';

/// Minutes studied for one point, as the other timers pay.
const cityPointEvery = 20;
const cityTitle = 'بغداد تنوّر بدراستك';
const cityImage = 'assets/images/lights_city.webp';
const cityPrizes = [
  'خلفية ليل دجلة',
  'صوت أمواج دجلة',
  'خلفية الفجر',
  'صوت المطر على النهر',
];

class CityStep {
  final String name;
  final int minutes;
  final bool rest;
  const CityStep(this.name, this.minutes, {this.rest = false});
  List<Object> encode() => [name, minutes, rest];
  CityStep.decode(List j)
    : name = j[0] as String,
      minutes = j[1] as int,
      rest = j[2] as bool;
}

String reviewName(String subject) => switch (subject) {
  'الفيزياء' || 'الرياضيات' => 'مراجعة القوانين',
  'الكيمياء' => 'مراجعة المعادلات',
  'العربي' || 'الإنكليزي' || 'الفرنسي' => 'مراجعة القواعد',
  'الأحياء' || 'العلوم' => 'المفاهيم والرسوم',
  _ => 'مراجعة الأفكار الأساسية',
};

/// Always fits the student's available time. Hardest chapters come first.
/// Focus rounds are bounded; breaks never count toward the daily goal.
List<CityStep> rescuePlan(
  String subject,
  int available,
  List<String> chapters,
) {
  final total = available.clamp(10, 720);
  final parts = total < 35 ? 2 : max(2, (total + 5) ~/ 30);
  final gap = total < 35 ? 0 : 5;
  final net = total - (parts - 1) * gap;
  final topics = chapters
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return [
    for (int i = 0; i < parts; i++) ...[
      if (i > 0 && gap > 0) CityStep('استراحة', gap, rest: true),
      CityStep(
        i == parts - 1
            ? 'أسئلة وزارية'
            : topics.isEmpty
            ? (i == 0 ? reviewName(subject) : 'تطبيق ومراجعة الأخطاء')
            : topics.length < parts - 1
            ? topics[i % topics.length]
            : topics
                  .sublist(
                    i * topics.length ~/ (parts - 1),
                    (i + 1) * topics.length ~/ (parts - 1),
                  )
                  .join('، '),
        net ~/ parts + (i < net % parts ? 1 : 0),
      ),
    ],
  ];
}

/// Save timestamps, not ticks. Resuming late can finish the current step only.
class CityRun {
  final String subject;
  final List<CityStep> steps;
  int index = 0, spent = 0, completed = 0;
  int? anchor, started;
  CityRun(this.subject, this.steps);

  bool get done => index >= steps.length;
  CityStep get step => steps[index];
  bool get playing => anchor != null;

  /// Running now, and not a break.
  bool get studying => !done && playing && !step.rest;
  int elapsed(int now) => done
      ? 0
      : min(
          step.minutes * 60000,
          spent + (anchor == null ? 0 : max(0, now - anchor!)),
        );
  int left(int now) => done ? 0 : step.minutes * 60000 - elapsed(now);
  void start(int now) {
    if (done || playing) return;
    started ??= now;
    anchor = now;
  }

  void pause(int now) {
    spent = elapsed(now);
    anchor = null;
  }

  /// Finishes one step. The next one always needs a deliberate tap.
  /// Returns only completed focus minutes, never pause/break/idle time.
  StudyLine? close(int now, {bool end = false}) {
    if (done || (!end && left(now) > 0)) return null;
    final finish = anchor == null
        ? now
        : min(now, anchor! + step.minutes * 60000 - spent);
    final count = step.rest ? 0 : elapsed(now) ~/ 60000;
    final start = started;
    completed += count;
    index = end ? steps.length : index + 1;
    started = anchor = null;
    spent = 0;
    if (count == 0 || start == null) return null;
    final e = max(finish, start + count * 60000);
    final id =
        e.toRadixString(36).padLeft(9, '0') +
        Random().nextInt(1679616).toRadixString(36).padLeft(4, '0');
    return StudyLine(
      id: id,
      kind: cityKey,
      start: max(start, e - 86400000),
      end: e,
      minutes: count,
      points:
          completed ~/ cityPointEvery - (completed - count) ~/ cityPointEvery,
      sub: subject,
    );
  }

  Map<String, dynamic> encode() => {
    'subject': subject,
    'steps': steps.map((s) => s.encode()).toList(),
    'i': index,
    'ms': spent,
    'c': completed,
    'a': anchor,
    's': started,
  };
  CityRun.decode(Map j)
    : subject = j['subject'],
      steps = [for (final s in j['steps']) CityStep.decode(s)] {
    index = j['i'];
    spent = j['ms'];
    completed = j['c'];
    anchor = j['a'];
    started = j['s'];
    if (steps.isEmpty ||
        index < 0 ||
        index > steps.length ||
        spent < 0 ||
        steps.any((s) => s.minutes < 1 || s.minutes > 90)) {
      throw const FormatException('Invalid study interval');
    }
  }
}

/// Per-account, per-device cosmetic collection, and where a finished step's
/// minutes go to the ranking ([pay]).
/// The run and its outbox are committed in the same preference value.
/// Sync uses stable log IDs, so a retry never creates another session.
class CityBook {
  final String? owner;
  final SharedPreferences prefs;
  CityBook._(this.owner, this.prefs);
  String get key => 'isp_city_v1_${owner ?? "guest"}';
  CityRun? run;
  final List<StudyLine> recent = [];
  final Set<String> pending = {};
  final Set<String> claims = {};
  int theme = 0;
  String audio = 'night';
  bool soundOn = false;
  int otherMinutes = 0;
  String day = '';
  bool get current => Auth.instance.uid == owner;
  int get count => claims.length;
  bool get claimed => claims.contains(day);
  int get goal => prefs.getInt('isp_goal_min') ?? (owner == null ? 50 : 120);
  int get today =>
      otherMinutes +
      recent
          .where((l) => date(l.end) == day)
          .fold<int>(0, (a, b) => a + b.minutes);
  bool get ready => today >= goal && !claimed;
  String get prize => count < cityPrizes.length
      ? cityPrizes[count]
      : 'نجمة بغداد رقم ${count + 1 - cityPrizes.length}';
  String get received => count <= cityPrizes.length && count > 0
      ? cityPrizes[count - 1]
      : 'نجمة بغداد';
  static String date(int ms) => dayOf(ms).toIso8601String().split('T').first;
  static Future<CityBook> load({int? at}) async {
    final me = Auth.instance.uid;
    final b = CityBook._(me, await SharedPreferences.getInstance());
    b.day = date(at ?? DateTime.now().millisecondsSinceEpoch);
    try {
      final j = jsonDecode(b.prefs.getString(b.key) ?? '{}') as Map;
      b.claims.addAll((j['claims'] as List? ?? []).whereType<String>());
      b.theme = (j['theme'] as int?) ?? 0;
      b.audio = (j['audio'] as String?) ?? 'night';
      b.soundOn = j['soundOn'] == true;
      if (j['day'] == b.day) b.otherMinutes = j['other'] ?? 0;
      b.pending.addAll((j['pending'] as List? ?? []).whereType<String>());
      if (j['log'] is Map) {
        for (final e in (j['log'] as Map).entries) {
          final l = StudyLine.fromJson(e.key, e.value);
          if (l != null && (b.pending.contains(l.id) || date(l.end) == b.day)) {
            b.recent.add(l);
          }
        }
      }
      if (j['run'] is Map) b.run = CityRun.decode(j['run']);
    } catch (_) {}
    return b;
  }

  void roll(int now) {
    final d = date(now);
    if (d != day) {
      day = d;
      otherMinutes = 0;
      recent.removeWhere((l) => date(l.end) != day && !pending.contains(l.id));
    }
  }

  Future<void> save() async {
    if (!current) return;
    await prefs.setString(
      key,
      jsonEncode({
        'day': day,
        'other': otherMinutes,
        'theme': theme,
        'audio': audio,
        'soundOn': soundOn,
        'claims': claims.toList(),
        'pending': pending.toList(),
        'log': {for (final l in recent) l.id: l.toJson()},
        if (run != null && !run!.done) 'run': run!.encode(),
      }),
    );
  }

  Future<bool> claim(int now) async {
    roll(now);
    if (!ready || !current) return false;
    final saved = jsonDecode(prefs.getString(key) ?? '{}') as Map;
    if ((saved['claims'] as List?)?.contains(day) ?? false) return false;
    claims.add(day);
    await save();
    return true;
  }

  Future<void> finish(int now, {bool end = false}) async {
    roll(now);
    final line = run?.close(now, end: end);
    if (line != null) {
      recent.add(line);
      if (owner != null) pending.add(line.id);
    }
    // the step is closed on the phone first, so it can't be paid twice
    await save();
    if (line != null && owner != null && current) unawaited(pay(line));
  }

  /// A finished step in the account: its minutes in the ranking and the day,
  /// and its points. (Its جلساتي line goes by [sync], under its own id.)
  static Future<void> Function(StudyLine line) pay = _toAccount;
  static const toAccount = _toAccount;
  static Future<void> _toAccount(StudyLine l) async {
    if (!Auth.instance.signedIn) return;
    try {
      await Points.instance.logActivity(
        points: l.points,
        minutes: l.minutes,
        studySessions: 1,
      );
      if (l.points > 0) await Points.instance.add(l.points);
    } catch (_) {}
  }

  /// The run saved under [raw] (this account's [key]) studies now, with its
  /// page closed.
  static bool runs(Object? raw, int now) {
    try {
      if (raw is! Map || raw['run'] is! Map) return false;
      final r = CityRun.decode(raw['run'] as Map);
      return r.studying && r.left(now) > 0;
    } catch (_) {
      return false;
    }
  }

  /// Ends a session left running with its page closed: the minutes studied
  /// stay counted.
  static Future<void> endSaved(int now) async {
    final b = await load(at: now);
    if (b.run == null || b.run!.done) return;
    await b.finish(now, end: true);
    await b.sync();
    await b.save();
  }

  /// Only external confirmed sessions and outstanding local sessions are
  /// combined. Reading back an already accepted ID acknowledges a lost reply.
  void merge(Iterable<StudyLine> lines) {
    final merged = <String, StudyLine>{for (final l in recent) l.id: l};
    otherMinutes = 0;
    for (final l in lines) {
      if (l.kind == cityKey) {
        pending.remove(l.id);
        if (date(l.end) == day) merged[l.id] = l;
      } else if (date(l.end) == day) {
        otherMinutes += l.minutes;
      }
    }
    recent
      ..clear()
      ..addAll(merged.values);
  }

  Future<void> sync() async {
    if (owner == null || !current) return;
    for (final l in recent.toList()) {
      if (!current) return;
      if (pending.contains(l.id)) {
        if (await Auth.instance.putAs('studyLog/$owner/${l.id}', l.toJson())) {
          pending.remove(l.id);
        }
      }
    }
    try {
      final log = StudyLog.instance;
      final history = await log.mine();
      final open = await log.openNow();
      if (!current) return;
      merge([...history, ...open]);
    } catch (_) {}
  }
}
