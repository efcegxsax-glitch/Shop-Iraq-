import 'dart:convert';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/window_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Premium doubles the window points too', () async {
    SharedPreferences.setMockInitialValues({
      'auth_uid': 'student',
      'auth_refresh': 'fixture',
    });
    final patches = <Map<String, dynamic>>[];
    final ledger = <String, dynamic>{
      'users/student/points': 31,
      'premium/student': {'at': 1, 'until': 9e15},
      'premCfg': {'price': 300, 'mult': 2},
    };
    final mock = MockClient((request) async {
      final path = request.url.path;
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
        return http.Response('{}', 200);
      }
      if (path.endsWith('.json')) {
        final key = path.substring(1, path.length - 5);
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
      final first = patches.single;
      // one block is 1 point, 2 with Premium
      expect(first['users/student/points'], 33);
      expect(first['users/student/pn'], 2);
      // the day's study record keeps the plain count
      final date = first.keys.singleWhere((key) => key.endsWith('/date'));
      expect(first['userActivity/student/${first[date]}/points'], {
        '.sv': {'increment': 1},
      });
    }, () => mock);
  });
}
