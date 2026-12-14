import 'dart:convert';

import 'package:http/http.dart' as http;

/// The same database the web app uses. The public parts (news, ticker, announcement) are read over its REST API.
const dbUrl = 'https://iraqi-student-platform-9918d-default-rtdb.firebaseio.com';

class News {
  final int id;
  final String title;
  final String excerpt;
  final String content;
  final String category;
  final String? image;
  final String source;
  final bool urgent;
  final bool pinned;
  const News({
    required this.id,
    required this.title,
    required this.excerpt,
    required this.content,
    required this.category,
    required this.image,
    required this.source,
    required this.urgent,
    required this.pinned,
  });

  factory News.fromJson(String key, Map<String, dynamic> j) => News(
        id: int.tryParse('${j['id'] ?? key}') ?? 0,
        title: '${j['title'] ?? ''}',
        excerpt: '${j['excerpt'] ?? ''}',
        content: '${j['content'] ?? j['excerpt'] ?? ''}',
        category: '${j['category'] ?? 'other'}',
        image: _safeImage(j['image']),
        source: '${j['source'] ?? 'وزارة التربية العراقية'}',
        urgent: j['isUrgent'] == true,
        pinned: j['isPinned'] == true,
      );

  /// A news without its own picture gets the same default pictures as the web app.
  String get fallbackAsset {
    if (urgent) return 'assets/news/urgent.jpg';
    final t = '$title $excerpt';
    if (RegExp(r'(مجلس\s*النواب|البرلمان|برلمان|النيابي[ةه])').hasMatch(t)) return 'assets/news/parliament.jpg';
    return 'assets/news/ministry.jpg';
  }
}

String? _safeImage(dynamic v) {
  final s = '${v ?? ''}';
  if (!s.startsWith('https://')) return null;
  if (s.contains('photo-1562774053-701939374585')) return null;
  return s;
}

class Announcement {
  final String text;
  final String tone;
  const Announcement(this.text, this.tone);
}

const categories = [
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

String categoryName(String id) => categories.firstWhere((c) => c.$1 == id, orElse: () => ('', '')).$2;

class Api {
  final http.Client _c = http.Client();

  Future<dynamic> _get(String path, [String query = '']) async {
    final r = await _c.get(Uri.parse('$dbUrl/$path.json$query')).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /// The newest news first (the web app keys them by their time).
  Future<List<News>> news({int limit = 30}) async {
    final d = await _get('news', '?orderBy="\$key"&limitToLast=$limit');
    if (d is! Map) return [];
    final list = <News>[];
    d.forEach((k, v) {
      if (v is Map) list.add(News.fromJson('$k', Map<String, dynamic>.from(v)));
    });
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.id.compareTo(a.id);
    });
    return list;
  }

  Future<List<String>> ticker() async {
    final d = await _get('ticker');
    if (d is! Map) return [];
    final items = d.values.whereType<Map>().where((t) => t['active'] != false && '${t['text'] ?? ''}'.trim().isNotEmpty).toList()
      ..sort((a, b) => ((b['id'] ?? 0) as num).compareTo((a['id'] ?? 0) as num));
    return [for (final t in items) '${t['text']}'];
  }

  Future<Announcement?> announcement() async {
    final d = await _get('siteConfig/announcement');
    if (d is! Map || d['enabled'] != true) return null;
    final t = '${d['text'] ?? ''}'.trim();
    return t.isEmpty ? null : Announcement(t, '${d['tone'] ?? 'info'}');
  }
}

/// The same short Arabic times as the web app, with the right words for one and two.
String timeAgo(int ts) {
  if (ts <= 0) return '';
  final diff = DateTime.now().millisecondsSinceEpoch - ts;
  if (diff < 60000) return 'الآن';
  if (diff < 3600000) return 'قبل ${diff ~/ 60000} د';
  if (diff < 86400000) return 'قبل ${diff ~/ 3600000} س';
  final d = diff ~/ 86400000;
  if (d == 1) return 'قبل يوم';
  if (d == 2) return 'قبل يومين';
  if (d <= 10) return 'قبل $d أيام';
  return 'قبل $d يوم';
}

String newsCount(int n) {
  if (n == 1) return 'خبر واحد';
  if (n == 2) return 'خبرين';
  if (n >= 3 && n <= 10) return '$n أخبار';
  return '$n خبر';
}
