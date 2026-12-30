import 'dart:convert';
import 'dart:math' as math;

import 'package:academy_app/data/auth.dart';
import 'package:academy_app/data/duel_bank.dart';
import 'package:academy_app/data/qbank.dart';
import 'package:academy_app/data/usage.dart';
import 'package:academy_app/screens/duel_page.dart';
import 'package:academy_app/screens/section_pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bank = QBank.instance;
  List<List<String>> phys() =>
      duelSubjects.firstWhere((s) => s.$1 == 'phys').$4;
  tearDown(() => bank.dataForTest = const {});

  test('the id of a built-in question is the panel\'s id', () {
    // computed by qbHash in admin.html
    expect(QBank.idOf('وحدة قياس السعة الكهربائية؟'), 'bu59jhn');
    final ids = {
      for (final s in duelSubjects)
        for (final q in s.$4) '${s.$1}/${QBank.idOf(q[0])}',
    };
    expect(ids.length, duelSubjects.expand((s) => s.$4).length);
  });

  test('added, changed, hidden and broken questions', () {
    final n = phys().length, a = phys()[0], b = phys()[1];
    bank.dataForTest = {
      'phys': {
        'q1': {
          'q': 'سؤال جديد؟',
          'o': ['صح', '1', '2', '3'],
          'at': 1,
        },
        'q2': {
          'q': 'مخفي؟',
          'o': ['صح', '1', '2', '3'],
          'off': true,
        },
        'q3': {
          'q': 'ناقص؟',
          'o': ['صح', '1'],
        },
        'q4': 'junk',
        QBank.idOf(a[0]): {
          'q': a[0],
          'o': ['المعدّل', 'x', 'y', 'z'],
        },
        QBank.idOf(b[0]): {'off': true},
      },
      'chem': 'junk',
    };
    final l = bank.of('phys');
    expect(l.length, n); // +1 added, -1 hidden
    expect(l.any((q) => q[0] == 'سؤال جديد؟' && q[1] == 'صح'), isTrue);
    expect(l.firstWhere((q) => q[0] == a[0])[1], 'المعدّل');
    expect(l.any((q) => q[0] == b[0] || q[0] == 'مخفي؟'), isFalse);
    expect(bank.of('chem').length, greaterThan(7));
    expect(bank.of('nope'), isEmpty);
  });

  test('a match is always 7 questions, even with nearly all hidden', () {
    bank.dataForTest = {
      'phys': {
        for (final q in phys().skip(3)) QBank.idOf(q[0]): {'off': true},
      },
    };
    final qs = dlBuildQs('phys', math.Random(1));
    expect(qs.length, dlQn);
    expect(qs.where((q) => q.s == dlSubjName('phys')).length, 3);
    expect({for (final q in qs) q.q}.length, dlQn);
  });

  test('the bank and the usage numbers over the network', () async {
    SharedPreferences.setMockInitialValues({
      'auth_uid': 'u1',
      'auth_refresh': 'r',
    });
    final calls = <(String, String, dynamic)>[];
    var status = 200;
    Auth.instance.clientForTest = MockClient((r) async {
      if (r.url.host == 'securetoken.googleapis.com') {
        return http.Response(
          jsonEncode({
            'id_token': 'T',
            'refresh_token': 'r',
            'expires_in': '3600',
            'user_id': 'u1',
          }),
          200,
        );
      }
      calls.add((
        r.method,
        Uri.decodeComponent(r.url.path),
        r.body.isEmpty ? null : jsonDecode(r.body),
      ));
      if (r.url.path.endsWith('qbank.json')) {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'phys': {
                'q1': {
                  'q': 'من اللوحة؟',
                  'o': ['صح', '1', '2', '3'],
                },
              },
            }),
          ),
          200,
        );
      }
      return http.Response('{}', status);
    });
    await Auth.instance.restore();
    await bank.refresh();
    expect(bank.of('phys').any((q) => q[0] == 'من اللوحة؟'), isTrue);
    final p = await SharedPreferences.getInstance();
    expect(p.getString('isp:qbank:v1'), contains('من اللوحة؟'));
    calls.clear();
    await bank.refresh();
    expect(calls, isEmpty); // not again within 10 minutes

    Usage.on = true;
    addTearDown(() => Usage.on = false);
    final u = Usage.instance;
    // refused (or offline): tried again the next time
    status = 401;
    await u.section('المؤقت');
    status = 200;
    await Future.wait([u.section('المؤقت'), u.section('المؤقت')]);
    await u.section('المؤقت');
    await u.section('الملازم');
    expect(calls.length, 3);
    expect(calls.last.$1, 'PATCH');
    expect(
      calls.last.$2,
      matches(RegExp(r'^/stats/sec/\d{4}-\d\d-\d\d\.json$')),
    );
    expect(calls.last.$3, {
      'الملازم': {
        '.sv': {'increment': 1},
      },
    });

    calls.clear();
    await u.ping();
    await u.ping();
    expect(calls.length, 3); // the phone twice, the day once
    expect(calls[0].$2, matches(RegExp(r'^/devices/[a-z0-9]{8,32}\.json$')));
    expect((calls[0].$3 as Map).keys.toSet(), {
      'gov',
      'last',
      'installed',
      'push',
      'app',
      'member',
    });
    expect(calls[1].$2, startsWith('/stats/daily/'));
    expect(calls[2].$2, calls[0].$2);
  });

  test('every section name can be a key of the counter', () {
    for (final s in moreSections) {
      for (final i in s.$3) {
        expect(i.title.length, lessThanOrEqualTo(40));
        expect(RegExp(r'[.#$\[\]/]').hasMatch(i.title), isFalse);
      }
    }
  });
}
