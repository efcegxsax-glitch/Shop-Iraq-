import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth.dart';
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

  /// siteConfig/examCountdown: {g6, g3m, g6p} -> 'YYYY-MM-DD'.
  Map examCountdown = {};

  /// siteConfig/app: the latest version and where to get it.
  String latestVersion = '', updateUrl = '';

  /// siteConfig/features: a part the panel switched off is false.
  Map features = {};

  bool loading = true;
  bool offline = false;
  String governorate = '';

  final Set<String> bookmarks = {};

  // notifications (the bell), same node as the website; read and deleted
  // ones are remembered on this phone, as on the website
  List<AppNotification> _allNotifs = [];
  final Set<String> readNotifs = {};
  final Set<String> deletedNotifs = {};
  Set<String> newsGone = {};

  // reactions on news: public counters + my own choice (when signed in)
  Map<String, Map<String, int>> reactCounts = {};
  Map<String, String> myReacts = {};
  String? _reactsUid;
  bool _firstNotifs = false;
  Timer? _timer;

  static const _newsQuery = {'orderBy': '"\$key"', 'limitToLast': '80'};
  static const _last60 = {'orderBy': '"\$key"', 'limitToLast': '60'};

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    governorate = prefs.getString('isp_day_gov') ?? '';
    bookmarks.addAll(prefs.getStringList('bookmarks') ?? const []);
    // first run: what's already there counts as seen, only new ones light the bell
    _firstNotifs = !prefs.containsKey('notif_read');
    readNotifs.addAll(prefs.getStringList('notif_read') ?? const []);
    deletedNotifs.addAll(prefs.getStringList('notif_deleted') ?? const []);
    Auth.instance.addListener(_loadMyReacts);

    // cached copy first, so the screen isn't empty while loading
    await _apply(
      news: await _db.cached('news', query: _newsQuery),
      carousel: await _db.cached('carousel'),
      ticker: await _db.cached('ticker'),
      holidays: await _db.cached('holidays'),
      exams: await _db.cached('examSchedule'),
      dayStatus: await _db.cached('dayStatus'),
      siteConfig: await _db.cached('siteConfig'),
      notifs: await _db.cached('notifications', query: _last60),
      gone: await _db.cached('newsGone'),
      reacts: await _db.cached('newsReactCounts', query: _last60),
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
      _db.get('notifications', query: _last60),
      _db.get('newsGone'),
      _db.get('newsReactCounts', query: _last60),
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
      notifs: r[7],
      gone: r[8],
      reacts: r[9],
    );
    _loadMyReacts();
  }

  Future<void> _apply({
    dynamic news,
    dynamic carousel,
    dynamic ticker,
    dynamic holidays,
    dynamic exams,
    dynamic dayStatus,
    dynamic siteConfig,
    dynamic notifs,
    dynamic gone,
    dynamic reacts,
  }) async {
    if (gone is Map) {
      newsGone = {
        for (final e in gone.entries)
          if (e.value == true) '${e.key}',
      };
    }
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
    if (newsGone.isNotEmpty) {
      this.news = this.news.where((n) => !newsGone.contains(n.id)).toList();
    }
    if (notifs is Map) {
      _allNotifs =
          [
              for (final v in notifs.values)
                if (v is Map) AppNotification.fromJson(v),
            ].whereType<AppNotification>().toList()
            ..sort((a, b) => b.id.compareTo(a.id));
      if (_firstNotifs) {
        _firstNotifs = false;
        await markNotifsRead(_allNotifs);
      }
    }
    if (reacts is Map) {
      reactCounts = {
        for (final e in reacts.entries)
          if (e.value is Map)
            '${e.key}': {
              for (final c in (e.value as Map).entries)
                if (c.value is num && reactTypes.contains(c.key))
                  '${c.key}': (c.value as num).toInt(),
            },
      };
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
      features = siteConfig['features'] is Map
          ? siteConfig['features'] as Map
          : {};
      final m = siteConfig['maintenance'];
      maintenance = m is Map && m['enabled'] == true;
      final cd = siteConfig['examCountdown'];
      examCountdown = cd is Map ? cd : {};
      final ap = siteConfig['app'];
      latestVersion = ap is Map ? '${ap['v'] ?? ''}' : '';
      updateUrl = ap is Map ? '${ap['url'] ?? ''}' : '';
    }
    notifyListeners();
  }

  Future<void> _loadMyReacts() async {
    final a = Auth.instance;
    if (!a.signedIn) {
      if (_reactsUid != null) {
        _reactsUid = null;
        myReacts = {};
        notifyListeners();
      }
      return;
    }
    try {
      final v = await a.getAs('userNewsReact/${a.uid}');
      _reactsUid = a.uid;
      myReacts = {
        if (v is Map)
          for (final e in v.entries)
            if (e.value is String) '${e.key}': e.value as String,
      };
      notifyListeners();
    } catch (_) {}
  }

  /// Same write as the website: my choice and the public counter move
  /// together (the rules check both); retried when someone else changed the
  /// counter in between. Returns false when it didn't go through.
  Future<bool> react(String newsId, String type) async {
    final a = Auth.instance;
    if (!a.signedIn) return false;
    final prev = myReacts[newsId];
    final next = prev == type ? null : type;
    final before = Map<String, int>.from(reactCounts[newsId] ?? {});
    // show it straight away
    final c = Map<String, int>.from(before);
    if (prev != null) c[prev] = max(0, (c[prev] ?? 0) - 1);
    if (next != null) c[next] = (c[next] ?? 0) + 1;
    reactCounts[newsId] = c;
    if (next != null) {
      myReacts[newsId] = next;
    } else {
      myReacts.remove(newsId);
    }
    notifyListeners();
    var base = before;
    for (var k = 0; k < 3; k++) {
      final up = <String, dynamic>{'userNewsReact/${a.uid}/$newsId': next};
      if (prev != null) {
        up['newsReactCounts/$newsId/$prev'] = max(0, (base[prev] ?? 0) - 1);
      }
      if (next != null) {
        up['newsReactCounts/$newsId/$next'] = (base[next] ?? 0) + 1;
      }
      if (await a.patchAs('', up)) return true;
      // someone else changed the counter in between: read it again and retry
      try {
        final v = await a.getAs('newsReactCounts/$newsId');
        base = {
          if (v is Map)
            for (final e in v.entries)
              if (e.value is num) '${e.key}': (e.value as num).toInt(),
        };
      } catch (_) {
        break;
      }
    }
    reactCounts[newsId] = before;
    if (prev != null) {
      myReacts[newsId] = prev;
    } else {
      myReacts.remove(newsId);
    }
    notifyListeners();
    return false;
  }

  // ----- notifications -----

  /// What the bell shows: not deleted here, not for other governorates,
  /// not scheduled for later.
  List<AppNotification> get notifications {
    final now = DateTime.now().millisecondsSinceEpoch;
    final g = normalizeGov(governorate);
    return _allNotifs
        .where(
          (n) =>
              !deletedNotifs.contains(n.key) &&
              n.publishAt <= now &&
              (n.govs.isEmpty || g.isEmpty || n.govs.contains(g)),
        )
        .toList();
  }

  bool isNotifRead(AppNotification n) => readNotifs.contains(n.key);

  int get unreadNotifs => notifications.where((n) => !isNotifRead(n)).length;

  Future<void> markNotifsRead(Iterable<AppNotification> list) async {
    readNotifs.addAll(list.map((n) => n.key));
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    // keep the list short
    final keep = readNotifs.toList()..sort();
    await prefs.setStringList(
      'notif_read',
      keep.length > 300 ? keep.sublist(keep.length - 300) : keep,
    );
  }

  Future<void> deleteNotifs(Iterable<AppNotification> list) async {
    deletedNotifs.addAll(list.map((n) => n.key));
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final keep = deletedNotifs.toList()..sort();
    await prefs.setStringList(
      'notif_deleted',
      keep.length > 300 ? keep.sublist(keep.length - 300) : keep,
    );
  }

  News? newsById(String id) {
    for (final n in news) {
      if (n.id == id) return n;
    }
    return null;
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
