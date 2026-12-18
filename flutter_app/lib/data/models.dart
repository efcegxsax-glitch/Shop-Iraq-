/// Data models, matching what the website stores in Firebase.
library;

int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String _str(dynamic v) => v == null ? '' : '$v';
bool _bool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

/// News categories, same ids and order as the website.
const newsCategories = <(String, String)>[
  ('all', 'الكل'),
  ('exams', 'الامتحانات'),
  ('results', 'النتائج'),
  ('admission', 'القبول'),
  ('grants', 'المنح'),
  ('schools', 'المدارس'),
  ('decisions', 'القرارات'),
  ('weather', 'الأنواء الجوية'),
  ('environment', 'البيئة'),
  ('other', 'أخرى'),
];

String categoryLabel(String id) => newsCategories
    .firstWhere((c) => c.$1 == id, orElse: () => ('other', 'أخرى'))
    .$2;

class News {
  final String id;
  final String title;
  final String excerpt;
  final String category;
  final String image;
  final String source;
  final String link;
  final int publishedAt;
  final bool isUrgent;
  final bool isPinned;

  const News({
    required this.id,
    required this.title,
    required this.excerpt,
    required this.category,
    required this.image,
    required this.source,
    required this.link,
    required this.publishedAt,
    required this.isUrgent,
    required this.isPinned,
  });

  factory News.fromJson(String key, Map m) => News(
    id: key,
    title: _str(m['title']).trim(),
    excerpt: _str(m['excerpt']).trim(),
    category: _str(m['category']).isEmpty ? 'other' : _str(m['category']),
    image: _str(m['image']),
    source: _str(m['source']).isEmpty ? 'أكـادمي السادس' : _str(m['source']),
    link: _str(m['link']),
    publishedAt: _int(m['publishedAt']) != 0
        ? _int(m['publishedAt'])
        : _int(m['id']) != 0
        ? _int(m['id'])
        : _int(key),
    isUrgent: _bool(m['isUrgent']),
    isPinned: _bool(m['isPinned']),
  );

  DateTime get date => DateTime.fromMillisecondsSinceEpoch(publishedAt);
}

class PromoBanner {
  final String id;
  final String image;
  final String title;
  final String link;
  const PromoBanner(this.id, this.image, this.title, this.link);

  factory PromoBanner.fromJson(String key, Map m) => PromoBanner(
    key,
    _str(m['image']),
    _str(m['title']),
    _str(m['link'] ?? m['url']),
  );
}

class TickerItem {
  final String text;
  final int order;
  const TickerItem(this.text, this.order);
}

class Holiday {
  final String id;
  final String title;
  final String type;
  final String governorate;
  final DateTime start;
  final DateTime end; // inclusive, end of day

  const Holiday(
    this.id,
    this.title,
    this.type,
    this.governorate,
    this.start,
    this.end,
  );

  static Holiday? fromJson(String key, Map m) {
    final s = DateTime.tryParse(_str(m['startDate']));
    final e = DateTime.tryParse(_str(m['endDate'])) ?? s;
    if (s == null || e == null) return null;
    return Holiday(
      key,
      _str(m['title']).isEmpty ? 'عطلة' : _str(m['title']),
      _str(m['type']),
      normalizeGov(_str(m['governorate'])),
      DateTime(s.year, s.month, s.day),
      DateTime(e.year, e.month, e.day, 23, 59, 59),
    );
  }
}

class ExamItem {
  final String subject;
  final DateTime date;
  const ExamItem(this.subject, this.date);
}

class Announcement {
  final bool enabled;
  final String text;
  final String tone;
  const Announcement(this.enabled, this.text, this.tone);
}

// ---------------------------------------------------------------------------
// Governorates and "school or holiday?" — same rules as the website.
// ---------------------------------------------------------------------------

const iraqGovernorates = [
  'بغداد', 'البصرة', 'نينوى', 'أربيل', 'السليمانية', 'دهوك', 'حلبجة', 'كركوك',
  'الأنبار', 'صلاح الدين', 'ديالى', 'بابل', 'كربلاء', 'النجف', 'واسط',
  'القادسية', 'ذي قار', 'ميسان', 'المثنى', //
];

const _govAliases = {
  'الموصل': 'نينوى',
  'الديوانية': 'القادسية',
  'الناصرية': 'ذي قار',
  'العمارة': 'ميسان',
  'السماوة': 'المثنى',
  'الكوت': 'واسط',
  'الرمادي': 'الأنبار',
  'الحلة': 'بابل',
  'بعقوبة': 'ديالى',
  'تكريت': 'صلاح الدين',
};

String normalizeGov(String g) {
  final v = g.trim();
  return _govAliases[v] ?? v;
}

/// on = school day, off = holiday, pending = waiting for a decision
class DayStatus {
  final String s;
  final String reason;
  final String kind; // admin | holiday | weekend | summer | default
  const DayStatus(this.s, this.reason, this.kind);

  bool get isOff => s == 'off';
  bool get isPending => s == 'pending';
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Same order as the website: the admin's announcement for that day
/// (governorate first, then "all"), the holidays calendar, the weekend
/// (Friday, Saturday), the summer break, otherwise a school day.
DayStatus dayStatusFor(
  DateTime date,
  String gov,
  Map dayStatus,
  List<Holiday> holidays,
) {
  final day = dayStatus[dateKey(date)];
  if (day is Map) {
    final ex = (gov.isNotEmpty ? day[gov] : null) ?? day['all'];
    if (ex is Map && const ['off', 'pending', 'on'].contains(ex['s'])) {
      return DayStatus('${ex['s']}', _str(ex['reason']), 'admin');
    }
  }
  final mid = DateTime(date.year, date.month, date.day, 12);
  for (final h in holidays) {
    if (!mid.isBefore(h.start) &&
        !mid.isAfter(h.end) &&
        (h.governorate.isEmpty || h.governorate == gov)) {
      return DayStatus('off', h.title, 'holiday');
    }
  }
  if (date.weekday == DateTime.friday || date.weekday == DateTime.saturday) {
    return const DayStatus('off', 'عطلة نهاية الأسبوع', 'weekend');
  }
  if (date.month == 7 ||
      date.month == 8 ||
      (date.month == 9 && date.day < 15)) {
    return const DayStatus('off', 'العطلة الصيفية', 'summer');
  }
  return const DayStatus('on', '', 'default');
}

// ---------------------------------------------------------------------------
// Arabic formatting
// ---------------------------------------------------------------------------

const arabicDays = {
  DateTime.saturday: 'السبت',
  DateTime.sunday: 'الأحد',
  DateTime.monday: 'الاثنين',
  DateTime.tuesday: 'الثلاثاء',
  DateTime.wednesday: 'الأربعاء',
  DateTime.thursday: 'الخميس',
  DateTime.friday: 'الجمعة',
};

/// Iraqi month names
const iraqiMonths = [
  'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب',
  'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول', //
];

/// Numbers are shown in English digits everywhere (the name is kept so
/// every caller stays the same); Arabic-Indic digits that come in from the
/// data are turned into English ones too.
String arabicDigits(Object v) =>
    '$v'.replaceAllMapped(RegExp('[\u0660-\u0669\u06F0-\u06F9]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return '${c >= 0x6F0 ? c - 0x6F0 : c - 0x660}';
    });

/// 54794150 -> 54,794,150
String arabicNumber(num v) {
  final s = v.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}$b';
}

String timeAgo(DateTime t) {
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) {
    return 'قبل ${_plural(diff.inMinutes, 'دقيقة', 'دقيقتين', 'دقائق')}';
  }
  if (diff.inHours < 24) {
    return 'قبل ${_plural(diff.inHours, 'ساعة', 'ساعتين', 'ساعات')}';
  }
  if (diff.inDays < 30) {
    return 'قبل ${_plural(diff.inDays, 'يوم', 'يومين', 'أيام')}';
  }
  return '${arabicDigits(t.day)} ${iraqiMonths[t.month - 1]} ${arabicDigits(t.year)}';
}

String _plural(int n, String one, String two, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  if (n <= 10) return '${arabicDigits(n)} $many';
  return '${arabicDigits(n)} $one';
}

// ----- reactions on news (same five as the website) -----
const reactTypes = ['like', 'love', 'laugh', 'sad', 'angry'];
const reactLabel = {
  'like': 'إعجاب',
  'love': 'حب',
  'laugh': 'ضحك',
  'sad': 'حزن',
  'angry': 'غضب',
};
const reactEmoji = {
  'like': '👍',
  'love': '❤️',
  'laugh': '😂',
  'sad': '😢',
  'angry': '😡',
};

// ----- notifications (the bell) -----
const notifTypeLabel = {
  'urgent': 'عاجل',
  'announcement': 'إعلان رسمي',
  'circular': 'تعميم',
  'update': 'تحديث',
  'reminder': 'تذكير',
  'holiday': 'الدوام والعطل',
  'weather': 'الأنواء الجوية',
  'general': 'أخبار عامة',
};

class AppNotification {
  final int id;
  final String title;
  final String description;
  final String type;
  final String src;
  final List<String> govs;
  final int publishAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.src,
    required this.govs,
    required this.publishAt,
  });

  String get key => '$id';
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(id);

  static AppNotification? fromJson(Map m) {
    final id = _int(m['id']);
    final title = _str(m['title']).trim();
    if (id == 0 || title.isEmpty) return null;
    final g = m['govs'];
    return AppNotification(
      id: id,
      title: title,
      description: _str(m['description']).trim(),
      type: _str(m['type']).isEmpty ? 'announcement' : _str(m['type']),
      src: _str(m['src']),
      govs: g is List ? [for (final x in g) normalizeGov('$x')] : const [],
      publishAt: _int(m['publishAt']),
    );
  }
}
