import 'dart:convert';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/window_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a lost response never credits the same work twice', () async {
    SharedPreferences.setMockInitialValues({
      'auth_uid': 'student',
      'auth_refresh': 'fixture',
    });
    final patches = <Map<String, dynamic>>[];
    final visited = <String>[];
    final ledger = <String, dynamic>{'users/student/points': 31};
    final mock = MockClient((request) async {
      final path = request.url.path;
      visited.add(path);
      if (request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'id_token': 'fixture',
            'refresh_token': 'fixture',
            'expires_in': '3600',
          }),
          200,
        );
      }
      if (request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        patches.add(body);
        ledger.addAll(body);
        // The server saved the point before the connection failed.
        if (patches.length == 1) throw http.ClientException('offline');
        return http.Response('{}', 200);
      }
      if (path.endsWith('.json')) {
        final key = path.substring(1, path.length - 5);
        // No rate-limit delay in the fixture.
        return http.Response(
          jsonEncode(key.endsWith('/pAt') ? 0 : ledger[key]),
          200,
        );
      }
      return http.Response('null', 200);
    });
    await http.runWithClient(() async {
      await Auth.instance.restore();
      var time = 0;
      final c = WindowClock(owner: 'student', now: () => time);
      addTearDown(c.dispose);
      await c.load();
      c.start();
      time = WindowClock.block;
      c.tick();
      await c.settled;
      expect(c.needsSync, isFalse);
      expect(patches, hasLength(1));
      final first = patches.single;
      expect(first['users/student/points'], 32);
      expect(first['leaderboard/student/points'], 32);
      // the 24-hour window of ordinary points starts at the server's time
      expect(first['users/student/pn'], 1);
      expect(first['users/student/pw'], {'.sv': 'timestamp'});
      final receipt = first.keys.singleWhere(
        (key) => key.startsWith('users/student/windowSync/'),
      );
      expect(first[receipt], 1);
      expect(visited.where((p) => p == '/$receipt.json'), hasLength(2));
      // Premium doubles the window's points too, so it is asked
      expect(visited.any((p) => p.contains('premium')), isTrue);
      final date = first.keys.singleWhere((key) => key.endsWith('/date'));
      final day = 'userActivity/student/${first[date]}';
      expect(first['$day/minutes'], {
        '.sv': {'increment': 20},
      });
      expect(first['$day/points'], {
        '.sv': {'increment': 1},
      });
      time += 4 * 60000;
      c.finish();
      await c.settled;
      expect(patches, hasLength(2));
      expect(patches.last[receipt], 2);
      expect(patches.last.containsKey('users/student/points'), isFalse);
      expect(patches.last['$day/studySessions'], {
        '.sv': {'increment': 1},
      });
      expect(patches.last['$day/minutes'], {
        '.sv': {'increment': 4},
      });
      expect(c.history.single.points, 1);
    }, () => mock);
  });
}
