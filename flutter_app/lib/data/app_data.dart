import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'rtdb.dart';

/// Everything the screens show, loaded from the same Firebase database as
/// the website. Shows the cached copy straight away, then the live one, and
/// refreshes every minute while the app is open.
class AppData extends ChangeNotifier {
  AppData._();
  static final instance = AppData._();

  final _db = Rtdb.instance;

  List<News> news = [];
  List<PromoBanner> banners = [];
  List<TickerItem> ticker = [];
  List<Holiday> holidays = [];
  List<ExamItem> exams = [];
  Map dayStatusMap = {};
  Announcement announcement = const Announcement(false, '', 'info');
  bool maintenance = false;

  bool loading = true;
  bool offline = false;
  String governorate = '';

  final Set<String> bookmarks = {};
  Timer? _timer;

  static const _newsQuery = {'orderBy': '"\$key"', 'limitToLast': '80'};

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    governorate = prefs.getString('isp_day_gov') ?? '';
    bookmarks.addAll(prefs.getStringList('bookmarks') ?? const []);

    // cached copy first, so the screen isn't empty while loading
    await _apply(
      news: await _db.cached('news', query: _newsQuery),
      carousel: await _db.cached('carousel'),
      ticker: await _db.cached('ticker'),
      holidays: await _db.cached('holidays'),
      exams: await _db.cached('examSchedule'),
      dayStatus: await _db.cached('dayStatus'),
      siteConfig: await _db.cached('siteConfig'),
    );
    await refresh();
    _timer ??= Timer.periodic(const Duration(seconds: 60), (_) => refresh());
  }

  Future<void> refresh() async {
    final r = await Future.wait([
      _db.get('news', query: _newsQuery),
      _db.get('carousel'),
      _db.get('ticker'),
      _db.get('holidays'),
      _db.get('examSchedule'),
      _db.get('dayStatus'),
      _db.get('siteConfig'),
    ]);
    offline = r.every((e) => e == null);
    loading = false;
    await _apply(
      news: r[0],
      carousel: r[1],
      ticker: r[2],
      holidays: r[3],
      exams: r[4],
      dayStatus: r[5],
      siteConfig: r[6],
    );
  }

  Future<void> _apply({
    dynamic news,
    dynamic carousel,
    dynamic ticker,
    dynamic holidays,
    dynamic exams,
    dynamic dayStatus,
    dynamic siteConfig,
  }) async {
    if (news is Map) {
      final list = <News>[];
      news.forEach((k, v) {
        if (v is Map) {
          final n = News.fromJson('$k', v);
          if (n.title.isNotEmpty) list.add(n);
        }
      });
      list.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      this.news = list;
    }
    if (carousel is Map) {
      banners =
          [
              for (final e in carousel.entries)
                if (e.value is Map)
                  PromoBanner.fromJson('${e.key}', e.value as Map),
            ]
            ..removeWhere((b) => b.image.isEmpty)
            ..sort((a, b) => a.id.compareTo(b.id));
    } else if (carousel == null && !loading) {
      banners = [];
    }
    if (ticker is Map) {
      final list = <TickerItem>[];
      ticker.forEach((k, v) {
        if (v is Map &&
            v['active'] != false &&
            '${v['text'] ?? ''}'.trim().isNotEmpty) {
          list.add(
            TickerItem(
              '${v['text']}'.trim(),
              (v['order'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      });
      list.sort((a, b) => a.order.compareTo(b.order));
      this.ticker = list;
    }
    if (holidays is Map) {
      this.holidays =
          [
            for (final e in holidays.entries)
              if (e.value is Map) Holiday.fromJson('${e.key}', e.value as Map),
          ].whereType<Holiday>().toList()..sort(
            (a, b) => a.start.compareTo(b.start),
          );
    }
    if (exams is Map) {
      final list = <ExamItem>[];
      exams.forEach((k, v) {
        if (v is Map) {
          final d = DateTime.tryParse('${v['date'] ?? ''}');
          if (d != null) list.add(ExamItem('${v['subject'] ?? ''}', d));
        }
      });
      list.sort((a, b) => a.date.compareTo(b.date));
      this.exams = list;
    } else if (exams == null && !loading) {
      this.exams = [];
    }
    if (dayStatus is Map) dayStatusMap = dayStatus;
    if (siteConfig is Map) {
      final a = siteConfig['announcement'];
      if (a is Map) {
        announcement = Announcement(
          a['enabled'] == true,
          '${a['text'] ?? ''}'.trim(),
          '${a['tone'] ?? 'info'}',
        );
      }
      final m = siteConfig['maintenance'];
      maintenance = m is Map && m['enabled'] == true;
    }
    notifyListeners();
  }

  // ----- helpers for the screens -----

  List<News> newsIn(String category) => category == 'all'
      ? news
      : news.where((n) => n.category == category).toList();

  /// Top stories for the big slider: pinned, then urgent, then the newest.
  List<News> get topStories {
    final pinned = news.where((n) => n.isPinned);
    final urgent = news.where((n) => n.isUrgent && !n.isPinned);
    final rest = news.where((n) => !n.isPinned && !n.isUrgent);
    return [...pinned, ...urgent, ...rest].take(3).toList();
  }

  /// The red "urgent" bar: the admin's announcement, else an urgent story
  /// from the last two days, else the ticker text.
  ({String text, News? news})? get urgentLine {
    if (announcement.enabled && announcement.text.isNotEmpty) {
      return (text: announcement.text, news: null);
    }
    final cutoff = DateTime.now().subtract(const Duration(days: 2));
    for (final n in news) {
      if (n.isUrgent && n.date.isAfter(cutoff)) return (text: n.title, news: n);
    }
    if (ticker.isNotEmpty) return (text: ticker.first.text, news: null);
    return null;
  }

  DayStatus statusOf(DateTime d) =>
      dayStatusFor(d, governorate, dayStatusMap, holidays);

  List<Holiday> get upcomingHolidays {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    return holidays.where((h) => !h.end.isBefore(start)).toList();
  }

  List<ExamItem> get upcomingExams {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    return exams.where((e) => !e.date.isBefore(start)).toList();
  }

  Future<void> setGovernorate(String g) async {
    governorate = g;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('isp_day_gov', g);
    notifyListeners();
  }

  bool isBookmarked(String id) => bookmarks.contains(id);

  Future<void> toggleBookmark(String id) async {
    if (!bookmarks.remove(id)) bookmarks.add(id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('bookmarks', bookmarks.toList());
  }
}
