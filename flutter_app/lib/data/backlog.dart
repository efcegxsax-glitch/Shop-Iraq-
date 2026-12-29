import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
import 'models.dart' show iraqiMonths, arabicDays;

// تراكماتي: the lessons a student fell behind on, and a plan that spreads
// them over the days left. Everything is kept on the phone, per account
// (isp_backlog_<uid>), like دفتر الغلطات; nothing is written to the database.
//
// {items: [{id, s, t, lv: 0 easy|1 medium|2 hard, at,
//           ls: [{t, d: done ms|0, r: reviewed ms|0}]}],
//  end: day ms|0, mins: minutes a day, seen: {day, ids}}

const blLevels = ['سهل', 'متوسط', 'صعب'];

/// Minutes a lesson takes, by how hard it is; a review takes [blReview].
const blLessonMins = [30, 40, 45];
const blReview = 15;

/// Days after a lesson is done that its short review comes back.
const blReviewAfter = 2;

const blMinsChoices = [30, 60, 90, 120, 180, 240];

int blDay(DateTime d) =>
    DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
DateTime blDate(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
int _days(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// "10 كانون الثاني"
String blDateText(DateTime d) => '${d.day} ${iraqiMonths[d.month - 1]}';
String blWeekday(DateTime d) => arabicDays[d.weekday] ?? '';
bool blRest(DateTime d) => d.weekday == DateTime.friday;

/// A subject's icon and colour on the backlog's cards.
(IconData, Color, Color) blSubjectLook(String s) => switch (s) {
  'الفيزياء' => (Icons.bolt_rounded, Color(0xFF3F6FD8), Color(0xFFE6EDFB)),
  'الكيمياء' => (Icons.science_rounded, Color(0xFF8A55C9), Color(0xFFF0E8FA)),
  'الرياضيات' => (
    Icons.functions_rounded,
    Color(0xFF1C5B3A),
    Color(0xFFE3EEE5),
  ),
  'الأحياء' => (Icons.eco_rounded, Color(0xFFB4622D), Color(0xFFF7E6D8)),
  'العربي' => (Icons.menu_book_rounded, Color(0xFF9A6B12), Color(0xFFF8EED6)),
  'الإنكليزي' => (
    Icons.translate_rounded,
    Color(0xFFC2416B),
    Color(0xFFFBE5EC),
  ),
  'الإسلامية' => (
    Icons.brightness_3_rounded,
    Color(0xFF1F7A72),
    Color(0xFFDFF1EF),
  ),
  'الحاسوب' => (Icons.computer_rounded, Color(0xFF4A5568), Color(0xFFE9ECF1)),
  _ => (Icons.auto_stories_rounded, Color(0xFF1C5B3A), Color(0xFFE3EEE5)),
};

class BlLesson {
  String t;
  int d, r;
  BlLesson(this.t, {this.d = 0, this.r = 0});
  bool get done => d > 0;
  Map<String, dynamic> toJson() => {'t': t, 'd': d, 'r': r};
  static BlLesson from(Object? x) {
    if (x is! Map) return BlLesson('');
    int n(Object? v) => v is num ? v.toInt() : 0;
    return BlLesson('${x['t'] ?? ''}', d: n(x['d']), r: n(x['r']));
  }
}

class BlItem {
  final String id;
  String s, t;
  int lv, at;
  List<BlLesson> ls;
  BlItem({
    required this.id,
    required this.s,
    required this.t,
    required this.lv,
    required this.ls,
    this.at = 0,
  });
  int get doneN => ls.where((l) => l.done).length;
  bool get finished => ls.isNotEmpty && doneN == ls.length;
  int get mins => blLessonMins[lv.clamp(0, 2)];
  String lessonName(int i) {
    final t = ls[i].t.trim();
    return t.isEmpty ? 'الدرس ${i + 1}' : t;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    's': s,
    't': t,
    'lv': lv,
    'at': at,
    'ls': [for (final l in ls) l.toJson()],
  };
  static BlItem? from(Object? x) {
    if (x is! Map || x['id'] == null) return null;
    final ls = x['ls'] is List
        ? [for (final l in x['ls'] as List) BlLesson.from(l)]
        : <BlLesson>[];
    if (ls.isEmpty) return null;
    return BlItem(
      id: '${x['id']}',
      s: '${x['s'] ?? ''}',
      t: '${x['t'] ?? ''}',
      lv: x['lv'] is num ? (x['lv'] as num).toInt().clamp(0, 2) : 1,
      at: x['at'] is num ? (x['at'] as num).toInt() : 0,
      ls: ls,
    );
  }
}

/// One thing to do on a day of the plan.
class BlTask {
  final BlItem item;
  final int lesson;
  final bool review;
  final bool done;
  const BlTask(
    this.item,
    this.lesson, {
    this.review = false,
    this.done = false,
  });
  int get mins => review ? blReview : item.mins;
  String get name => review
      ? 'مراجعة: ${item.lessonName(lesson)}'
      : '${item.t}: ${item.lessonName(lesson)}';
}

class BlDay {
  final DateTime day;
  final List<BlTask> tasks;
  BlDay(this.day, this.tasks);
  bool get rest => blRest(day);
  int get mins => tasks.fold(0, (n, t) => n + t.mins);
}

class BlPlan {
  final List<BlDay> days;

  /// The day the last lesson is planned on (null: nothing left).
  final DateTime? finish;

  /// The lessons that do not fit before the end date.
  final int over;

  /// Study days between [finish] and the end date.
  final int spare;
  const BlPlan(this.days, this.finish, this.over, this.spare);
  BlDay? get today => days.isEmpty ? null : days.first;
}

/// Spreads the lessons not done yet from [now] on: the hard ones first, the
/// subjects mixed so two lessons of one subject do not follow each other,
/// Friday kept for rest, and a short review [blReviewAfter] days after each
/// lesson. Today keeps what was already done today, ticked.
BlPlan blPlan(
  List<BlItem> items, {
  required DateTime now,
  required int mins,
  int end = 0,
  int horizon = 120,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final todayMs = blDay(today);
  final endDay = end > 0 ? blDate(end) : null;
  // the queue of lessons left, hard first, subjects mixed
  final groups = <List<(BlItem, int)>>[];
  final sorted = [...items]
    ..sort((a, b) {
      final c = b.lv.compareTo(a.lv);
      return c != 0 ? c : a.at.compareTo(b.at);
    });
  for (final it in sorted) {
    final left = [
      for (var i = 0; i < it.ls.length; i++)
        if (!it.ls[i].done) (it, i),
    ];
    if (left.isNotEmpty) groups.add(left);
  }
  final queue = <(BlItem, int)>[];
  String last = '';
  while (groups.isNotEmpty) {
    var gi = groups.indexWhere((g) => g.first.$1.s != last);
    if (gi < 0) gi = 0;
    final g = groups[gi];
    final x = g.removeAt(0);
    queue.add(x);
    last = x.$1.s;
    if (g.isEmpty) groups.removeAt(gi);
  }
  // reviews: lessons done but not reviewed come back on their day; lessons
  // planned now get theirs [blReviewAfter] days after the day they are on
  final reviews = <int, List<BlTask>>{};
  final doneToday = <BlTask>[];
  for (final it in items) {
    for (var i = 0; i < it.ls.length; i++) {
      final l = it.ls[i];
      if (l.done && blDay(blDate(l.d)) == todayMs) {
        doneToday.add(BlTask(it, i, done: true));
      }
      if (l.r > 0 && blDay(blDate(l.r)) == todayMs) {
        doneToday.add(BlTask(it, i, review: true, done: true));
      }
      if (l.done && l.r == 0) {
        var due = _plus(blDate(blDay(blDate(l.d))), blReviewAfter);
        if (due.isBefore(today)) due = today;
        reviews
            .putIfAbsent(blDay(due), () => [])
            .add(BlTask(it, i, review: true));
      }
    }
  }
  final days = <BlDay>[];
  DateTime? finish;
  var q = 0;
  for (
    var n = 0;
    n < horizon && (q < queue.length || reviews.isNotEmpty);
    n++
  ) {
    final day = _plus(today, n);
    final key = blDay(day);
    final tasks = <BlTask>[if (n == 0) ...doneToday];
    var budget = mins - tasks.fold<int>(0, (s, t) => s + t.mins);
    if (!blRest(day)) {
      for (final r in reviews.remove(key) ?? <BlTask>[]) {
        tasks.add(r);
        budget -= r.mins;
      }
      var planned = 0;
      while (q < queue.length) {
        final (it, i) = queue[q];
        // one lesson a day at least, even when the time is short
        final fits =
            budget >= it.mins ||
            (planned == 0 && budget > 0 && !tasks.any((t) => !t.review));
        if (!fits) break;
        tasks.add(BlTask(it, i));
        budget -= it.mins;
        planned++;
        q++;
        finish = day;
        final rd = blDay(_plus(day, blReviewAfter));
        reviews.putIfAbsent(rd, () => []).add(BlTask(it, i, review: true));
      }
    } else {
      // a review due on Friday moves to Saturday
      final r = reviews.remove(key);
      if (r != null) {
        reviews.putIfAbsent(blDay(_plus(day, 1)), () => []).addAll(r);
      }
    }
    days.add(BlDay(day, tasks));
  }
  var over = 0, spare = 0;
  if (endDay != null) {
    for (final d in days) {
      if (d.day.isAfter(endDay)) {
        over += d.tasks.where((t) => !t.review && !t.done).length;
      }
    }
    over += queue.length - q;
    if (over == 0) {
      final from = finish ?? today;
      for (var i = 1; i <= _days(from, endDay); i++) {
        if (!blRest(_plus(from, i))) spare++;
      }
    }
  }
  return BlPlan(days, finish, over, spare);
}

class Backlog extends ChangeNotifier {
  Backlog._();
  static final instance = Backlog._();

  List<BlItem> items = [];
  int end = 0, mins = 120;

  /// Lessons planned on an earlier day that the student did not get to.
  bool missed = false;
  Map<String, dynamic> _seen = {};
  bool loaded = false;
  String? _uid;

  String get _key => 'isp_backlog_${Auth.instance.uid ?? 'guest'}';

  int get total => items.fold(0, (n, i) => n + i.ls.length);
  int get doneN => items.fold(0, (n, i) => n + i.doneN);
  int get left => total - doneN;

  BlPlan plan([DateTime? now]) =>
      blPlan(items, now: now ?? DateTime.now(), mins: mins, end: end);

  Future<void> load({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    _uid = Auth.instance.uid;
    items = [];
    end = 0;
    mins = 120;
    _seen = {};
    try {
      final v = jsonDecode(p.getString(_key) ?? '{}');
      if (v is Map) {
        items = [
          if (v['items'] is List)
            for (final x in v['items'] as List) ?BlItem.from(x),
        ];
        end = v['end'] is num ? (v['end'] as num).toInt() : 0;
        mins = v['mins'] is num
            ? (v['mins'] as num).toInt().clamp(15, 720)
            : 120;
        if (v['seen'] is Map) {
          _seen = Map<String, dynamic>.from(v['seen'] as Map);
        }
      }
    } catch (_) {}
    _checkMissed(now ?? DateTime.now());
    loaded = true;
    notifyListeners();
  }

  /// Loads again when the account changed since the last load.
  Future<void> ensure() async {
    if (!loaded || _uid != Auth.instance.uid) await load();
  }

  void _checkMissed(DateTime now) {
    final day = _seen['day'] is num ? (_seen['day'] as num).toInt() : 0;
    final ids = _seen['ids'] is List
        ? (_seen['ids'] as List).map((e) => '$e').toSet()
        : <String>{};
    missed = false;
    if (day > 0 && day < blDay(now) && ids.isNotEmpty) {
      for (final it in items) {
        for (var i = 0; i < it.ls.length; i++) {
          if (!it.ls[i].done && ids.contains('${it.id}/$i')) missed = true;
        }
      }
    }
  }

  /// Remembers what today's plan asked for, to notice a missed day later.
  Future<void> markSeen([DateTime? now]) async {
    final d = now ?? DateTime.now();
    final t = plan(d).today;
    final ids = [
      for (final x in t?.tasks ?? <BlTask>[])
        if (!x.review && !x.done) '${x.item.id}/${x.lesson}',
    ];
    if (_seen['day'] == blDay(d) && '${_seen['ids']}' == '$ids') return;
    _seen = {'day': blDay(d), 'ids': ids};
    await _save(notify: false);
  }

  Future<void> _save({bool notify = true}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode({
        'items': [for (final i in items) i.toJson()],
        'end': end,
        'mins': mins,
        'seen': _seen,
      }),
    );
    if (notify) notifyListeners();
  }

  Future<BlItem> add({
    required String s,
    required String t,
    required int lv,
    required List<String> lessons,
    DateTime? now,
  }) async {
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final it = BlItem(
      id: '$at${items.length}',
      s: s,
      t: t.trim(),
      lv: lv.clamp(0, 2),
      at: at,
      ls: [for (final l in lessons) BlLesson(l.trim())],
    );
    items.add(it);
    await _save();
    return it;
  }

  Future<void> update(
    BlItem it, {
    required String s,
    required String t,
    required int lv,
    required List<String> lessons,
  }) async {
    it
      ..s = s
      ..t = t.trim()
      ..lv = lv.clamp(0, 2);
    final old = it.ls;
    it.ls = [
      for (var i = 0; i < lessons.length; i++)
        BlLesson(
          lessons[i].trim(),
          d: i < old.length ? old[i].d : 0,
          r: i < old.length ? old[i].r : 0,
        ),
    ];
    await _save();
  }

  Future<void> remove(BlItem it) async {
    items.removeWhere((x) => x.id == it.id);
    await _save();
  }

  Future<void> toggle(BlItem it, int i, {DateTime? now}) async {
    final l = it.ls[i];
    if (l.done) {
      l
        ..d = 0
        ..r = 0;
    } else {
      l.d = (now ?? DateTime.now()).millisecondsSinceEpoch;
    }
    await _save();
  }

  Future<void> toggleReview(BlItem it, int i, {DateTime? now}) async {
    final l = it.ls[i];
    l.r = l.r > 0 ? 0 : (now ?? DateTime.now()).millisecondsSinceEpoch;
    await _save();
  }

  Future<void> setPlan({int? end, int? mins}) async {
    if (end != null) this.end = end;
    if (mins != null) this.mins = mins.clamp(15, 720);
    await _save();
  }

  Future<void> dismissMissed([DateTime? now]) async {
    missed = false;
    await markSeen(now);
    notifyListeners();
  }
}
