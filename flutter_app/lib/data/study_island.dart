import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth.dart';
import 'study_log.dart';

const islandLevels = <({String name, int minutes})>[
  (name: 'مخيّم البداية', minutes: 0),
  (name: 'كوخ الشاطئ', minutes: 30),
  (name: 'بيت القرميد', minutes: 90),
  (name: 'شرفة المطالعة', minutes: 180),
  (name: 'جزيرة المنارة', minutes: 300),
  (name: 'حديقة الغروب', minutes: 600),
];
const islandGoods = <String, String>{
  'palm': 'نخلة مثمرة',
  'bench': 'مقعد خشبي',
  'cherry': 'شجرة الكرز',
  'desk': 'طاولة دراسة',
  'shade': 'مظلّة الشاطئ',
  'lights': 'فوانيس الحديقة',
};

enum IslandSky { day, night, rain }

IslandSky islandTime(DateTime now) {
  final hour = now.toUtc().add(const Duration(hours: 3)).hour;
  return hour >= 6 && hour < 18 ? IslandSky.day : IslandSky.night;
}

String islandTimeText(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  final hours = h == 1
      ? 'ساعة'
      : h == 2
      ? 'ساعتين'
      : h > 10
      ? '$h ساعة'
      : '$h ساعات';
  final mins = m == 1
      ? 'دقيقة'
      : m == 2
      ? 'دقيقتين'
      : m >= 3 && m <= 10
      ? '$m دقائق'
      : '$m دقيقة';
  if (h == 0) {
    return mins;
  }
  return m == 0 ? hours : '$hours و$mins';
}

class IslandView {
  final int minutes, level, points;
  final bool shared;
  final Set<String> owned, placed;
  final Map<String, int> prices;
  const IslandView({
    this.minutes = 0,
    this.level = 0,
    this.points = 0,
    this.shared = false,
    this.owned = const {},
    this.placed = const {},
    this.prices = const {},
  });
  factory IslandView.fromJson(Map m, {bool visitor = false}) {
    int n(Object? v) => v is int && v >= 0 ? v : 0;
    Set<String> goods(Object? items) => items is List
        ? items.whereType<String>().where(islandGoods.containsKey).toSet()
        : {};
    final prices = m['prices'];
    return IslandView(
      level: n(m['level']).clamp(0, islandLevels.length - 1),
      placed: goods(m['placed']),
      owned: visitor ? {} : goods(m['owned']),
      points: visitor ? 0 : n(m['points']),
      shared: !visitor && m['shared'] == true,
      prices: {
        if (!visitor && prices is Map)
          for (final k in islandGoods.keys)
            if (n(prices[k]) > 0) k: n(prices[k]),
      },
      minutes: visitor ? 0 : n(m['minutes']),
    );
  }
  bool get complete => level >= islandLevels.length - 1;
  int get target => islandLevels[complete ? level : level + 1].minutes;
  bool get ready => !complete && minutes >= target;
}

class IslandIssue implements Exception {
  final String message;
  const IslandIssue(this.message);
}

typedef IslandFriend = ({String id, String name});

abstract class IslandService {
  Future<IslandView> act(String action, [Map<String, Object> args = const {}]);
  Future<List<IslandFriend>> friends();
}

/// Only the authenticated callable can construct a stage, debit the wallet,
/// or return the public projection of a consenting friend's island.
class IslandCloud implements IslandService {
  final String owner;
  IslandCloud(this.owner);
  static final _endpoint = Uri.parse(
    'https://us-central1-iraqi-student-platform-9918d.cloudfunctions.net/studyIsland',
  );
  void _check() {
    if (owner.isEmpty || owner != Auth.instance.uid) {
      throw const IslandIssue('سجّل دخولك من جديد');
    }
  }

  @override
  Future<IslandView> act(
    String action, [
    Map<String, Object> args = const {},
  ]) async {
    _check();
    if (action == 'load') {
      await StudyLog.instance.settle();
      _check();
    }
    final token = await Auth.instance.token();
    _check();
    if (token == null) {
      throw const IslandIssue('تأكد من الاتصال وحاول مرة ثانية');
    }
    final r = await http
        .post(
          _endpoint,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'data': {...args, 'action': action},
          }),
        )
        .timeout(const Duration(seconds: 32));
    _check();
    if (r.statusCode == 403) {
      throw const IslandIssue('الجزيرة مو مفتوحة للزيارة هسه');
    }
    if (r.statusCode == 404) {
      throw const IslandIssue('خدمة الجزيرة بعد ما تفعّلت');
    }
    final payload = jsonDecode(utf8.decode(r.bodyBytes));
    if (payload is Map && r.statusCode == 200 && payload['result'] is Map) {
      return IslandView.fromJson(
        payload['result'] as Map,
        visitor: action == 'visit',
      );
    }
    if (payload is Map &&
        payload['error'] is Map &&
        payload['error']['message'] == 'balance') {
      throw const IslandIssue('رصيدك ما يكفي');
    }
    throw const IslandIssue('ما تم الطلب، حدّث الجزيرة وجرّب من جديد');
  }

  @override
  Future<List<IslandFriend>> friends() async {
    _check();
    final data = await Future.wait([
      Auth.instance.getAs('friends/$owner'),
      Auth.instance.getAs('blockedUsers/$owner'),
    ]);
    _check();
    final rows = data.first, blocked = data.last;
    if (rows is! Map) {
      return [];
    }
    final result = <IslandFriend>[];
    for (final e in rows.entries) {
      if (e.value is! Map ||
          e.key == owner ||
          (blocked is Map && blocked.containsKey(e.key))) {
        continue;
      }
      final name = '${e.value['name'] ?? ''}'.trim();
      result.add((id: '${e.key}', name: name.isEmpty ? 'صديق' : name));
    }
    return result..sort((a, b) => a.name.compareTo(b.name));
  }
}
