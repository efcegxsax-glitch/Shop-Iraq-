import 'package:shared_preferences/shared_preferences.dart';

import 'my_room.dart' show roomBlock, roomDayCap;
import 'points.dart';

// غرفتنا pays like غرفتي: a point for every [roomBlock] minutes studied in a
// room (the character awake, the app on screen), at most [roomDayCap] a
// day, and the minutes go to the leaderboard, the day and جلساتي ('rooms').
// The room counts a minute only while the student studies (room_page.dart
// _minute), so a sleeping character or a closed app earns nothing.

class RoomEarn {
  /// Where the points and the minutes go (tests replace them).
  Future<void> Function(int points) pay = (n) => Points.instance.add(n);
  Future<void> Function(int points, int minutes, int sessions) log =
      (p, m, s) => Points.instance.logActivity(
        kind: 'rooms',
        points: p,
        minutes: m,
        studySessions: s,
      );

  static const _kDay = 'isp_rooms_day';

  /// Minutes this visit not logged yet, and in all.
  int _open = 0, studied = 0;

  /// For tests: the day.
  String Function() today = () => dayKey(DateTime.now());

  /// One more minute studied in the room.
  Future<void> minute() async {
    _open++;
    studied++;
    if (_open < roomBlock) return;
    _open = 0;
    final got = await _take(1);
    if (got > 0) await pay(got);
    await log(got, roomBlock, 0);
  }

  /// Leaving the room: the minutes left, and the session ends.
  Future<void> leave() async {
    if (studied == 0) return;
    final rest = _open;
    _open = 0;
    studied = 0;
    await log(0, rest, 1);
  }

  /// Up to [n] points from what is left of today's cap.
  Future<int> _take(int n) async {
    final p = await SharedPreferences.getInstance();
    final d = today();
    final raw = p.getString(_kDay) ?? '';
    var got = raw.startsWith('$d:')
        ? int.tryParse(raw.substring(d.length + 1)) ?? 0
        : 0;
    final pay = (roomDayCap - got).clamp(0, n);
    got += pay;
    await p.setString(_kDay, '$d:$got');
    return pay;
  }
}
