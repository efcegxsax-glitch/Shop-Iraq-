import 'dart:math' as math;

// Stable ids are shared with the public honors projection. A zero timestamp
// means that the unlock is known, but its original date isn't available.
enum HonorKind {
  study('إنجازات الدراسة'),
  rank('دروع الرتب'),
  points('شارات النقاط');

  const HonorKind(this.title);
  final String title;
}

enum Honor {
  session(HonorKind.study, 0, 'أول جلسة', 'إكمال أول جلسة مذاكرة'),
  week(HonorKind.study, 1, 'أسبوع متواصل', 'الدراسة 7 أيام ورا بعض'),
  hours(HonorKind.study, 2, '100 ساعة', 'إكمال 100 ساعة مذاكرة'),
  duel(HonorKind.study, 3, 'بطل التحدّي', 'الفوز بأول تحدّي دراسي'),
  first(HonorKind.study, 4, 'الأول أسبوعياً', 'المركز الأول بترتيب الأسبوع'),
  month(HonorKind.study, 5, 'شهر متواصل', 'الدراسة 30 يوم ورا بعض'),
  bronze(HonorKind.rank, 0, 'مبتدئ', 'درع برونزي بنجمة وحدة'),
  silver(HonorKind.rank, 1, 'مجتهد', 'إطار فضّي بلمعة ناعمة', 500),
  gold(HonorKind.rank, 2, 'متفوق', 'ثلاث نجوم ذهبية تتلألأ', 1200),
  elite(HonorKind.rank, 3, 'نخبة أكاديمي', 'تاج كريستال وهالة بنفسجية', 4500),
  ambassador(
    HonorKind.rank,
    4,
    'سفير أكاديمي',
    'أجنحة ذهبية وتاج مرصّع بالزمرد',
    10000,
  ),
  p1k(HonorKind.points, 0, 'شارة الألف', 'زمرد', 1000),
  p10k(HonorKind.points, 1, 'شارة العشرة آلاف', 'كريستال أزرق', 10000),
  p50k(HonorKind.points, 2, 'شارة الخمسين ألف', 'جمشت بنفسجي', 50000),
  p100k(HonorKind.points, 3, 'شارة المئة ألف', 'ياقوت أحمر', 100000),
  p500k(HonorKind.points, 4, 'شارة نصف المليون', 'أجنحة الشمس', 500000),
  million(
    HonorKind.points,
    5,
    'شارة المليون',
    'أقوى شارة نقاط بأكادمي',
    1000000,
  );

  const Honor(
    this.kind,
    this.art,
    this.title,
    this.description, [
    this.minimum = 0,
  ]);
  final HonorKind kind;
  final int art, minimum;
  final String title, description;
  String asset({bool small = false}) {
    final key = switch (kind) {
      HonorKind.rank => 'rank',
      HonorKind.points => small ? 'small' : 'points',
      HonorKind.study => 'medal',
    };
    return 'assets/honors/$key$art.webp';
  }

  static Iterable<Honor> group(HonorKind k) => values.where((h) => h.kind == k);
  static Honor rankOf(int n) =>
      group(HonorKind.rank).lastWhere((h) => h.minimum <= math.max(n, 0));
  static Honor? badgeOf(int n) =>
      group(HonorKind.points).where((h) => h.minimum <= n).lastOrNull;
}

int honorNumber(Object? n) => n is num && n.isFinite && n >= 0 ? n.toInt() : 0;
bool validStudent(String? id) =>
    id != null && RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id);

class HonorBook {
  final int earned;
  final Map<Honor, int> dates;
  final List<Honor> pins;
  final int? minutes, friends;
  HonorBook._(this.earned, this.dates, this.pins, this.minutes, this.friends);

  factory HonorBook({
    int earned = 0,
    Map<Honor, int> awards = const {},
    Iterable<Honor> pins = const [],
    int? minutes,
    int? friends,
  }) {
    final n = math.max(earned, 0);
    final items = <Honor, int>{
      for (final h in Honor.values)
        if (h.kind == HonorKind.study ? awards.containsKey(h) : n >= h.minimum)
          h: honorNumber(awards[h]),
    };
    return HonorBook._(
      n,
      Map.unmodifiable(items),
      List.unmodifiable(pins.where(items.containsKey).toSet().take(3)),
      minutes,
      friends,
    );
  }

  factory HonorBook.fromJson(Map data) {
    final awards = data['awards'], pins = data['pins'];
    int? count(String key) => data[key] is num ? honorNumber(data[key]) : null;
    return HonorBook(
      earned: honorNumber(data['earned']),
      awards: {
        if (awards is Map)
          for (final h in Honor.values)
            if (awards[h.name] is num && awards[h.name] >= 0)
              h: honorNumber(awards[h.name]),
      },
      pins: pins is List
          ? [
              for (final id in pins)
                for (final h in Honor.values)
                  if (h.name == id) h,
            ]
          : const [],
      minutes: count('minutes'),
      friends: count('friends'),
    );
  }
  Map<String, Object> toJson() => {
    'earned': earned,
    'awards': {for (final e in dates.entries) e.key.name: e.value},
    'pins': [for (final h in pins) h.name],
    'minutes': ?minutes,
    'friends': ?friends,
  };
  Honor get rank => Honor.rankOf(earned);
  Honor? get badge => Honor.badgeOf(earned);
  Honor? get nextRank =>
      Honor.group(HonorKind.rank).where((h) => h.minimum > earned).firstOrNull;
  Honor? get nextBadge =>
      Honor.group(HonorKind.points)
          .where((h) => h.minimum > earned)
          .firstOrNull;
  List<Honor> get history => dates.keys.toList()
    ..sort((a, b) {
      final diff = dates[b]!.compareTo(dates[a]!);
      return diff != 0 ? diff : b.index.compareTo(a.index);
    });
  List<Honor> get featured => pins.isNotEmpty ? pins : history.take(3).toList();
  // The first trusted snapshot may correct a local estimate. Announce only
  // newly acquired items, even if the estimate was higher than the snapshot.
  Honor? newestUnlockSince(HonorBook previous) {
    bool fresh(Honor h) => !previous.dates.containsKey(h);
    if (fresh(rank)) return rank;
    final mark = badge;
    if (mark != null && fresh(mark)) return mark;
    return history.where(fresh).firstOrNull;
  }

  HonorBook withPins(Iterable<Honor> items) => HonorBook(
    earned: earned,
    awards: dates,
    pins: items,
    minutes: minutes,
    friends: friends,
  );
  HonorBook advance({
    int? total,
    int? at,
    Map<Honor, int> study = const {},
    int? studyMinutes,
    int? friendCount,
  }) {
    final n = math.max(earned, total ?? 0);
    return HonorBook(
      earned: n,
      awards: {
        for (final h in Honor.values)
          if (h.kind != HonorKind.study && h.minimum <= n) h: at ?? 0,
        ...study,
        ...dates,
      },
      pins: pins,
      minutes: studyMinutes ?? minutes,
      friends: friendCount ?? friends,
    );
  }

  // Only a confirmed positive balance change earns credit. A purchase can
  // establish an earlier balance but can never remove a previously earned item.
  HonorBook afterChange(int before, int after, int at) {
    final prior = before > earned ? advance(total: before) : this;
    if (after <= before) return prior;
    return prior.advance(total: prior.earned + after - before, at: at);
  }

  HonorBook withStudy(Map activity, {bool weeklyWinner = false}) {
    final facts = <Honor, int>{if (weeklyWinner) Honor.first: 0};
    final days =
        activity.keys
            .whereType<String>()
            .where((k) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(k))
            .toList()
          ..sort();
    var total = 0, streak = 0;
    DateTime? previous;
    for (final key in days) {
      final d = DateTime.tryParse('${key}T00:00:00Z');
      final row = activity[key];
      if (d == null ||
          d.toIso8601String().substring(0, 10) != key ||
          row is! Map) {
        continue;
      }
      final mins = honorNumber(row['minutes']);
      final ends = honorNumber(row['studySessions']);
      if (mins == 0 && ends == 0) continue;
      total += mins;
      streak = previous != null && d.difference(previous).inDays == 1
          ? streak + 1
          : 1;
      previous = d;
      final at = d.millisecondsSinceEpoch;
      if (ends > 0) facts.putIfAbsent(Honor.session, () => at);
      if (total >= 6000) facts.putIfAbsent(Honor.hours, () => at);
      if (streak >= 7) facts.putIfAbsent(Honor.week, () => at);
      if (streak >= 30) facts.putIfAbsent(Honor.month, () => at);
    }
    return advance(study: facts, studyMinutes: math.max(minutes ?? 0, total));
  }
}
