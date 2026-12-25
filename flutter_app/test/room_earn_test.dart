import 'package:academy_app/data/room_earn.dart';
import 'package:academy_app/data/study_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// غرفتنا pays like غرفتي: a point every 10 minutes, at most 40 a day.
void main() {
  RoomEarn make(List<int> paid, List<List<int>> logged) => RoomEarn()
    ..pay = ((n) async => paid.add(n))
    ..log = ((p, m, s) async => logged.add([p, m, s]))
    ..today = () => '2027-03-10';

  test(
    'a point and 10 minutes every 10 minutes, the rest on leaving',
    () async {
      SharedPreferences.setMockInitialValues({});
      final paid = <int>[], logged = <List<int>>[];
      final e = make(paid, logged);
      for (var i = 0; i < 25; i++) {
        await e.minute();
      }
      expect(paid, [1, 1]);
      expect(logged, [
        [1, 10, 0],
        [1, 10, 0],
      ]);
      await e.leave();
      expect(logged.last, [0, 5, 1]);
      await e.leave();
      expect(logged, hasLength(3), reason: 'nothing more to close');
    },
  );

  test('at most 40 points a day, the minutes still count', () async {
    SharedPreferences.setMockInitialValues({'isp_rooms_day': '2027-03-10:39'});
    final paid = <int>[], logged = <List<int>>[];
    final e = make(paid, logged);
    for (var i = 0; i < 30; i++) {
      await e.minute();
    }
    expect(paid, [1]);
    expect(logged.map((l) => l[1]), [10, 10, 10]);
    expect(logged.map((l) => l[0]), [1, 0, 0]);
    // a new day starts again
    SharedPreferences.setMockInitialValues({'isp_rooms_day': '2027-03-09:40'});
    final p2 = <int>[];
    final e2 = make(p2, []);
    for (var i = 0; i < 10; i++) {
      await e2.minute();
    }
    expect(p2, [1]);
  });

  test('a session that never studied writes nothing', () async {
    final logged = <List<int>>[];
    await make([], logged).leave();
    expect(logged, isEmpty);
  });

  test('غرفتنا is a timer in جلساتي', () {
    expect(studyKinds['rooms']!.$1, 'غرفتنا');
  });
}
