import 'dart:convert';

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/honor_store.dart';
import 'package:academy_app/data/honors.dart';
import 'package:academy_app/data/student_friends.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final auth = Auth.instance;
  final data = <String, dynamic>{};
  final writes = <(String, String, dynamic)>[];
  final denied = <String>{};
  final reads = <String>[];
  final asks = <Map>[];
  var worker = 200;
  Future<void> login(String uid) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('auth_uid', uid);
    await p.setString('auth_refresh', 'test');
    await auth.restore();
    await auth.token();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    data.clear();
    writes.clear();
    denied.clear();
    reads.clear();
    asks.clear();
    worker = 200;
    auth.clientForTest = MockClient((r) async {
      if (r.url.path.endsWith('/token')) {
        return http.Response(
          jsonEncode({
            'id_token': 'demo',
            'refresh_token': 'test',
            'expires_in': '3600',
          }),
          200,
        );
      }
      if (r.method == 'POST') {
        asks.add(jsonDecode(r.body) as Map);
        return http.Response('{"ok":true}', worker);
      }
      final path = r.url.path.substring(1).replaceFirst(RegExp(r'\.json$'), '');
      if (denied.contains(path)) return http.Response('{}', 403);
      if (r.method == 'GET') {
        reads.add(path);
        return http.Response.bytes(utf8.encode(jsonEncode(data[path])), 200);
      }
      final value = jsonDecode(utf8.decode(r.bodyBytes));
      writes.add((r.method, path, value));
      if (r.method == 'PATCH') {
        data.addAll(Map<String, dynamic>.from(value));
      } else {
        data[path] = value;
      }
      return http.Response('{}', 200);
    });
    await login('me');
  });
  tearDown(() async {
    await auth.signOut();
    auth.clientForTest = http.Client();
  });

  test('request mirrors are atomic, repeat taps harmless and blocked reads fail closed', () async {
    final f = StudentFriends('me', 'student');
    data['users/me'] = {'fullName': 'نور', 'studentNumber': '41'};
    expect(await f.change(FriendState.stranger, name: 'علي'), FriendState.sent);
    expect(writes.single.$1, 'PATCH');
    expect(writes.single.$2, '');
    expect(data['friendRequests/student/me']['fromName'], 'نور');
    expect(data['sentFriendRequests/me/student']['toName'], 'علي');
    expect(await f.change(FriendState.stranger), FriendState.sent);
    expect(writes, hasLength(1));
    expect(await f.change(FriendState.sent), FriendState.stranger);
    expect(data['friendRequests/student/me'], isNull);
    expect(data['sentFriendRequests/me/student'], isNull);
    data['blockedUsers/student/me'] = {'blockedAt': 1};
    expect(await f.change(FriendState.stranger), FriendState.blocked);
    denied.add('blockedUsers/student/me');
    await expectLater(f.change(FriendState.stranger), throwsException);
    expect(writes, hasLength(2));
    await expectLater(StudentFriends('me', 'me').status(), throwsStateError);
    await expectLater(
      StudentFriends('other', 'user').status(),
      throwsStateError,
    );
  });

  test('acceptance uses the incoming record and never reads a private peer profile', () async {
    final f = StudentFriends('me', 'student');
    data['users/me'] = {'fullName': 'نور'};
    data['friendRequests/me/student'] = {
      'fromName': 'علي',
      'fromUid': 'student',
    };
    expect(await f.change(FriendState.incoming), FriendState.friends);
    expect(writes.single.$1, 'PATCH');
    expect(data['friends/me/student']['name'], 'علي');
    expect(data['friends/student/me']['name'], 'نور');
    expect(data['friendRequests/me/student'], isNull);
    expect(data['sentFriendRequests/student/me'], isNull);
    expect(reads, isNot(contains('users/student')));
    expect(await f.status(), FriendState.friends);
  });

  test('personal cache survives spending, stays scoped, and public data wins on activation', () async {
    final store = HonorStore.instance;
    data['users/me/points'] = 999;
    data['userActivity/me'] = {
      '2026-01-01': {'studySessions': 1, 'minutes': 30},
    };
    data['prizeClaims/me'] = {
      'wk': {'rank': 1},
    };
    denied.add('studentHonors/me');
    store.start();
    await Future<void>.delayed(Duration.zero);
    final initial = await store.load('me');
    expect(initial.dates, contains(Honor.first));
    expect(initial.dates, contains(Honor.session));
    expect(initial.rank, Honor.silver);
    final awards = <(String, Honor)>[];
    final sub = store.changes.listen(awards.add);
    store.updatedBalance('me', 999, 1000);
    store.updatedBalance('me', 1000, 0);
    await store.pin('me', [Honor.p1k]);
    await Future<void>.delayed(Duration.zero);
    expect(awards, [('me', Honor.p1k)]);
    expect(writes, isEmpty);
    await auth.signOut();
    expect(store.personal.value, isNull);
    expect(store.score('me').value, isNull);
    await login('other');
    await Future<void>.delayed(Duration.zero);
    expect((await store.load('other')).badge, isNull);
    await expectLater(store.pin('me', [Honor.bronze]), throwsStateError);
    await auth.signOut();
    data['users/me/points'] = 0;
    await login('me');
    await Future<void>.delayed(Duration.zero);
    expect((await store.load('me')).pins, [Honor.p1k]);
    expect(store.personal.value?.earned, 1000);
    denied.clear();
    data['honorIndex'] = {'visitor': 500000, 'me': 12000};
    data['studentHonors/me'] = {
      'v': 1,
      'earned': 12000,
      'awards': {'session': 55},
      'pins': ['session'],
    };
    await auth.signOut();
    await login('me');
    await Future<void>.delayed(Duration.zero);
    await store.load('me');
    expect(store.score('visitor').value, 500000);
    expect(store.personal.value?.rank, Honor.ambassador);
    await expectLater(store.pin('me', [Honor.million]), throwsStateError);
    await expectLater(
      store.pin('me', [Honor.gold, Honor.gold]),
      throwsStateError,
    );
    await store.pin('me', [Honor.gold, Honor.p10k]);
    expect(writes.single.$1, 'PUT');
    expect(writes.single.$2, 'studentHonors/me/pins');
    expect(writes.single.$3, ['gold', 'p10k']);
    expect(reads, isNot(contains('users/visitor')));
    await sub.cancel();
    await auth.signOut();
  });

  test('a change asks the server first, a won room is named once, and an unreachable server changes nothing', () async {
    final store = HonorStore.instance..start();
    data['studentHonors/me'] = {
      'v': 1,
      'earned': 700,
      'awards': {'bronze': 0, 'silver': 9},
    };
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(asks, [
      {'mode': 'honors'},
    ]);
    expect((await store.load('me')).earned, 700);
    asks.clear();
    store.wonDuel('me', 'abc123');
    // the duel's own points arrive before the timer: the room isn't lost
    store.updatedBalance('me', 700, 710);
    data['studentHonors/me'] = {
      'v': 1,
      'earned': 710,
      'awards': {'bronze': 0, 'silver': 9, 'duel': 5},
    };
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(asks, [
      {'mode': 'honors', 'duel': 'abc123'},
    ]);
    expect(store.personal.value?.dates[Honor.duel], 5);
    asks.clear();
    worker = 503;
    store.updatedBalance('me', 710, 0);
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(asks, [
      {'mode': 'honors'},
    ]);
    expect(store.personal.value?.earned, 710);
    // another account never sends the first one's request
    asks.clear();
    store.wonDuel('me', 'abc124');
    await login('other');
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(asks.where((a) => a['duel'] != null), isEmpty);
    expect(writes, isEmpty);
  });
}
