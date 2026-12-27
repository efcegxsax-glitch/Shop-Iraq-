import 'dart:convert';

import 'package:academy_app/data/auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// An account whose record has no name (made outside the sign-up pages, or
// lost and rebuilt bare): signing in asks for the details before anything
// is written, and completing them keeps the record's points and number.
void main() {
  late Map<String, Object?> db;
  late List<(String, String, Object?)> writes;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = {};
    writes = [];
    Auth.instance.clientForTest = MockClient((r) async {
      final u = r.url.toString();
      if (u.contains('signInWithPassword')) {
        return http.Response(
          jsonEncode({
            'localId': 'BAREuidBAREuidBAREuid12',
            'idToken': 'tok',
            'refreshToken': 'ref',
            'expiresIn': '3600',
          }),
          200,
        );
      }
      if (u.contains('accounts:lookup')) {
        return http.Response(
          jsonEncode({
            'users': [
              {'emailVerified': true},
            ],
          }),
          200,
        );
      }
      if (r.url.path.endsWith('.json')) {
        final path = r.url.path.substring(1, r.url.path.length - 5);
        if (r.method == 'GET') {
          return http.Response.bytes(utf8.encode(jsonEncode(db[path])), 200);
        }
        writes.add((r.method, path, jsonDecode(r.body)));
        return http.Response('{}', 200);
      }
      return http.Response('null', 200);
    });
  });
  tearDown(() async {
    Auth.instance.clientForTest = http.Client();
    Auth.instance.pendingProfile = null;
    await Auth.instance.signOut();
  });

  test('a bare record: not signed in yet, the details are asked', () async {
    db['users/BAREuidBAREuidBAREuid12'] = {
      'points': 360,
      'grade': 'scientific',
    };
    final r = await Auth.instance.signIn('ghost@mail.com', 'secret1');
    expect(r, Auth.needProfile);
    expect(Auth.instance.signedIn, false);
    final p = Auth.instance.pendingProfile!;
    expect(p.uid, 'BAREuidBAREuidBAREuid12');
    expect(p.email, 'ghost@mail.com');
    expect(
      writes.where((w) => w.$2.startsWith('users/')).map((w) => w.$2),
      isEmpty,
    );
  });

  test('completing it keeps the points and writes the name', () async {
    db['users/BAREuidBAREuidBAREuid12'] = {
      'points': 360,
      'grade': 'scientific',
    };
    await Auth.instance.signIn('ghost@mail.com', 'secret1');
    final e = await Auth.instance.finishSocial(
      Auth.instance.pendingProfile!,
      fullName: 'علي حسن',
      governorate: 'بغداد',
      phone: '07801234567',
    );
    expect(e, isNull);
    expect(Auth.instance.signedIn, true);
    final w = writes.firstWhere((w) => w.$2 == 'users/BAREuidBAREuidBAREuid12');
    final m = w.$3 as Map;
    expect(w.$1, 'PATCH');
    expect(m['fullName'], 'علي حسن');
    expect(m.containsKey('points'), false);
    expect(m.containsKey('balance'), false);
    expect((m['studentNumber'] as String).length, 5);
  });

  test('a banned bare account is refused, nothing written', () async {
    db['users/BAREuidBAREuidBAREuid12'] = {'points': 360};
    db['bannedUsers/BAREuidBAREuidBAREuid12'] = {'at': 1, 'reason': ''};
    final r = await Auth.instance.signIn('ghost@mail.com', 'secret1');
    expect(r, 'هذا الحساب محظور من المنصة');
    expect(Auth.instance.signedIn, false);
    expect(writes, isEmpty);
  });

  test('a named record signs in as before', () async {
    db['users/BAREuidBAREuidBAREuid12'] = {'fullName': 'سارة', 'points': 10};
    db['users/BAREuidBAREuidBAREuid12/fullName'] = 'سارة';
    expect(await Auth.instance.signIn('s@mail.com', 'secret1'), isNull);
    expect(Auth.instance.signedIn, true);
    expect(Auth.instance.pendingProfile, isNull);
  });

  test('a new record still starts at zero', () async {
    await Auth.instance.signIn('n@mail.com', 'secret1');
    await Auth.instance.finishSocial(
      Auth.instance.pendingProfile!,
      fullName: 'جديد',
      governorate: 'بغداد',
      phone: '07801234568',
    );
    final m =
        writes.firstWhere((w) => w.$2 == 'users/BAREuidBAREuidBAREuid12').$3
            as Map;
    expect(m['points'], 0);
    expect(m['loginStreak'], 0);
  });
}
