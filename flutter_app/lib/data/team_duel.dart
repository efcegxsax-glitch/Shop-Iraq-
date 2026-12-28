import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth.dart';

const duelDefaults = ['الصقور', 'الأسود'];
const duelLimit = 20;
String duelTime(int m) {
  final h = m ~/ 60, rest = m % 60;
  if (h == 0) return '$m د';
  return rest == 0 ? '$h ساعة' : '$h س و$rest د';
}

class DuelPlayer {
  final String name;
  final int side, minutes;
  final bool me;
  DuelPlayer(Map m)
    : name = m['name'] as String,
      side = m['side'] as int,
      minutes = m['minutes'] as int,
      me = m['me'] == true;
}

class DuelRoom {
  final String id, phase;
  final bool host;
  final int side, end, winner, reward;
  final List<String> names;
  final List<int> counts;
  final List<DuelPlayer> players;
  DuelRoom(Map r)
    : id = r['id'] as String,
      phase = r['phase'] as String,
      host = r['host'] == true,
      side = r['side'] as int,
      names = List<String>.from(r['names'] as List),
      counts = List<int>.from(r['counts'] as List),
      end = r['end'] as int,
      winner = r['winner'] as int,
      reward = r['reward'] as int,
      players = [for (final p in r['players'] as List) DuelPlayer(p as Map)]
        ..sort((a, b) => b.minutes.compareTo(a.minutes));

  bool get waiting => phase == 'open';
  bool get done => phase == 'done';
  bool get joined => side >= 0;
  bool get canStart => host && waiting && !counts.contains(0);
  List<DuelPlayer> team(int i) => players.where((p) => p.side == i).toList();
  double mean(int i) => counts[i] == 0
      ? 0
      : team(i).fold<int>(0, (total, p) => total + p.minutes) / counts[i];
  double get greenShare {
    final green = mean(0), red = mean(1);
    return green + red == 0 ? .5 : green / (green + red);
  }
}

class DuelSnapshot {
  final DuelRoom? room;
  final List<Map> invitations;
  final int now;
  DuelSnapshot(Map s)
    : room = s['room'] == null ? null : DuelRoom(s['room'] as Map),
      invitations = List<Map>.from(s['invites'] as List? ?? const []),
      now = s['now'] as int;
}

class DuelError implements Exception {
  final String code;
  const DuelError(this.code);
  String get message => switch (code) {
    'signin' => 'سجّل دخولك حتى تشارك بالتحدّي.',
    'banned' => 'هذا الحساب موقوف حالياً.',
    'slow_down' => 'تمهّل شوي وجرّب مرة ثانية.',
    'code' => 'تأكد من رمز التحدّي.',
    'busy' => 'عندك تحدّي ثاني. افتحه من «المزيد».',
    'closed' => 'التحدّي بدأ أو انتهت الدعوة.',
    'full' => 'اكتمل العدد بهذا الفريق. اختار الفريق الثاني.',
    'host' => 'صاحب الدعوة وحده يقدر يبدأ التحدّي.',
    'names' => 'اختار اسمين مختلفين، لحد 18 حرف لكل اسم.',
    'empty' => 'لازم ينضم شخص واحد على الأقل بكل فريق.',
    'friend' => 'تعذّرت الدعوة. تأكد من الصداقة وأنه بعده ما انضم.',
    'retry' => 'تغيّرت الفرق. حدّث القائمة وجرّب مرة ثانية.',
    _ => 'ما قدرنا نتصل بخادم التحدّي. جرّب مرة ثانية.',
  };
}

typedef DuelRequest = Future<DuelSnapshot> Function(
  Map<String, dynamic> command,
);

/// Only the signed-in student's bearer token identifies them. Awards and
/// minutes are read-only on this screen, including when a response is lost.
class DuelApi {
  final _uid = Auth.instance.uid;
  final _client = http.Client();
  void close() => _client.close();
  Future<DuelSnapshot> send(Map<String, dynamic> command) async {
    final auth = Auth.instance;
    final token = await auth.token();
    if (token == null || _uid == null || _uid != auth.uid) {
      throw const DuelError('signin');
    }
    final res = await _client
        .post(
          Uri.parse(Auth.defaultWorker),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({...command, 'mode': 'teamDuel'}),
        )
        .timeout(const Duration(seconds: 22));
    if (auth.uid != _uid) throw const DuelError('signin');
    final json = jsonDecode(utf8.decode(res.bodyBytes));
    if (json is! Map || json['error'] != null || res.statusCode != 200) {
      throw DuelError(json is Map ? '${json['error']}' : 'db');
    }
    return DuelSnapshot(json);
  }
}
