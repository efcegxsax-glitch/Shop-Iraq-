import 'package:shared_preferences/shared_preferences.dart';
import 'package:academy_app/data/auth.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:academy_app/data/duel_bank.dart';
import 'package:academy_app/data/note_geom.dart';
import 'package:academy_app/data/notes_store.dart';
import 'package:academy_app/screens/duel_page.dart';
import 'package:academy_app/screens/moodmap_page.dart';
import 'package:academy_app/screens/rewards_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('rewards: numbers, pictures, the list and the waiting days', () {
    expect(rwFmt(0), '0');
    expect(rwFmt(999), '999');
    expect(rwFmt(1000), '1,000');
    expect(rwFmt(1234567), '1,234,567');
    expect(rwFmt(-5), '0');
    expect(rwImg('https://x.com/a.png'), 'https://x.com/a.png');
    expect(rwImg('http://x.com/a.png'), '');
    expect(rwImg('https://x.com/a b'), '');
    expect(rwImg('data:image/png;base64,AAAA'), 'data:image/png;base64,AAAA');
    expect(rwImg('javascript:alert(1)'), '');
    final l = rwItems({
      'a': {'n': 'قلم', 'c': 500, 'o': 2},
      'b': {'n': 'دفتر', 'c': 300, 'o': 1},
      'c': {'n': 'مخفي', 'c': 1, 'h': true},
      'd': {'c': 10},
      'e': {'n': 'كتاب', 'c': 100, 'o': 2},
    });
    expect([for (final x in l) x['id']], ['b', 'e', 'a']);
    const day = 86400000;
    expect(rwWait({'gap': 7}, null, 0), 0);
    expect(rwWait({'gap': 0}, 5, 10), 0);
    expect(rwWait({'gap': 7}, 0 + 1, 1 + 2 * day), 5);
    expect(rwWait({'gap': 7}, 1, 1 + 8 * day), 0);
  });

  test('student map: the projection and the counts', () {
    final geo = IraqGeo.parse(
      File('assets/geo/iraq_geo.json').readAsStringSync(),
    );
    expect(geo.g.length, 19);
    expect(geo.px(0, 0), Offset(0, mmH));
    final ne = geo.px(geo.sx * 100, geo.sy * 100);
    expect(ne.dx, closeTo(geo.w, 1e-6));
    expect(ne.dy, closeTo(0, 1e-6));
    expect(
      geo.w,
      (mmH * geo.sx * math.cos(33.3 * math.pi / 180) / geo.sy).roundToDouble(),
    );
    const now = 100 * 86400000;
    final s = mmStats(
      {
        'u1': {'g': 'بغداد', 't': now - 1000, 'm': 'happy', 'd': '2026-12-15'},
        'u2': {
          'g': 'بغداد',
          't': now - 10 * 60000,
          'm': 'sad',
          'd': '2026-12-14',
        },
        'u3': {'g': 'البصرة', 't': now - 31 * 86400000},
        'u4': {'g': 'المريخ', 't': now},
        'u5': 'x',
      },
      ['بغداد', 'البصرة'],
      now,
      '2026-12-15',
    );
    expect(s.total, 2);
    expect(s.online, 1);
    expect(s.stats['بغداد']!.n, 2);
    expect(s.stats['بغداد']!.now, 1);
    expect(s.stats['بغداد']!.moods, {'happy': 1});
    expect(s.stats['البصرة']!.n, 0);
  });

  test('duel: questions, points, the timeline and the rewards', () {
    expect(duelSubjects.length, 8);
    for (final s in duelSubjects) {
      expect(s.$4.length, greaterThanOrEqualTo(dlQn));
      for (final q in s.$4) {
        expect(q.length, 5);
      }
    }
    final r = math.Random(4);
    for (final subj in ['mix', 'phys', 'eng']) {
      final qs = dlBuildQs(subj, r);
      expect(qs.length, dlQn);
      expect({for (final q in qs) q.q}.length, dlQn);
      for (final q in qs) {
        expect(q.o.length, 4);
        final src = duelSubjects
            .expand((s) => s.$4)
            .firstWhere((x) => x[0] == q.q);
        expect(q.o[q.c], src[1]);
        expect(q.q.length <= 300, isTrue);
        if (subj != 'mix') expect(q.s, dlSubjName(subj));
      }
      // what goes to duelRooms/{rid}/qs and comes back
      final back = DlQ.from(jsonDecode(jsonEncode(qs.first.toJson())));
      expect(back!.c, qs.first.c);
    }
    expect(dlSubjName('mix'), 'منوّع');
    expect(dlSubjName('chem'), 'الكيمياء');
    expect(dlPts(null, 0), 0);
    expect(dlPts((i: 1, t: 0), 0), 0);
    expect(dlPts((i: 0, t: 0), 0), 200);
    expect(dlPts((i: 0, t: 6000), 0), 150);
    expect(dlPts((i: 0, t: 12000), 0), 100);
    expect(RegExp(r'^[a-z0-9]{6}$').hasMatch(dlNewRid(r)), isTrue);

    final qs = dlBuildQs('math', r);
    final ans = <String, Map<int, DlAns>>{'a': {}, 'b': {}};
    final c = DlClock(1000, qs, (u, k) => ans[u]![k], 'a', 'b');
    expect(c.phaseAt(0).ph, 'intro');
    expect(c.phaseAt(1000 + 500).ph, 'q');
    expect(c.phaseAt(1000 + 500).left, dlQms - 500);
    // nobody answers: question, then the reveal
    expect(c.phaseAt(1000 + dlQms + 10).ph, 'rev');
    expect(c.phaseAt(1000 + dlQms + dlRev + 10).k, 1);
    // both answer the first quickly: the reveal starts at the slower one
    ans['a']![0] = (i: qs[0].c, t: 2000);
    ans['b']![0] = (i: (qs[0].c + 1) % 4, t: 3000);
    expect(c.bothAns(0), 3000);
    expect(c.phaseAt(1000 + 3100).ph, 'rev');
    expect(c.phaseAt(1000 + 3000 + 2200 + 10).k, 1);
    expect(c.score('a', 0), dlPts(ans['a']![0], qs[0].c));
    expect(c.score('b', 0), 0);
    expect(c.doneCount(1000 + 5200 + 1), 1);
    expect(c.phaseAt(1000 + 5200 + 6 * (dlQms + dlRev) + 1).ph, 'end');

    expect(dlReward('bot', 'win', 0), 3);
    expect(dlReward('bot', 'lose', 0), 0);
    expect(dlReward('bot', 'win', 14), 1);
    expect(dlReward('bot', 'win', 15), 0);
    expect(dlReward('room', 'win', 0), 10);
    expect(dlReward('room', 'draw', 0), 5);
    expect(dlReward('room', 'lose', 0), 2);
    expect(dlReward('room', 'win', 55), 5);
    expect(dlReward('room', 'win', 60), 0);
  });

  test('notes: recognising shapes like notegeom.js', () {
    // a straight line, a little shaky, close to horizontal
    final line = [
      for (var i = 0; i <= 20; i++)
        <double>[i * 10.0, 100 + (i.isEven ? 1 : -1) * 1.5 + i * .3],
    ];
    final l = ngRecognize(line)!;
    expect(l.k, 'line');
    expect(l.p[0][1], l.p[1][1]);
    // a circle
    final circle = [
      for (var i = 0; i <= 40; i++)
        <double>[
          100 + 50 * math.cos(i / 40 * 2 * math.pi),
          100 + 50 * math.sin(i / 40 * 2 * math.pi),
        ],
    ];
    final c = ngRecognize(circle)!;
    expect(c.k, 'ellipse');
    expect(c.cl, isTrue);
    expect(ngBBox(c.p).w, closeTo(100, 2));
    // a rectangle drawn by hand
    final rect = <List<double>>[];
    void side(double x1, double y1, double x2, double y2) {
      for (var i = 0; i < 10; i++) {
        rect.add([x1 + (x2 - x1) * i / 10, y1 + (y2 - y1) * i / 10]);
      }
    }

    side(0, 0, 200, 2);
    side(200, 2, 199, 120);
    side(199, 120, 1, 119);
    side(1, 119, 0, 3);
    rect.add([0, 1]);
    final rr = ngRecognize(rect)!;
    expect(rr.k, 'rect');
    expect(rr.p.length, 4);
    // a scribble is left alone
    expect(
      ngRecognize([
        [0, 0],
        [1, 1],
        [2, 0],
      ]),
      isNull,
    );
    expect(ngDistToSeg([5, 5], [0, 0], [10, 0]), 5);
    expect(
      ngRdp([
        [0, 0],
        [5, .1],
        [10, 0],
      ], 1).length,
      2,
    );
  });

  test('notes: mind map layout puts children on both sides', () {
    final pos = ngMindLayout([
      (id: 'r', p: '', w: 110, h: 52),
      (id: 'a', p: 'r', w: 80, h: 39),
      (id: 'b', p: 'r', w: 80, h: 39),
      (id: 'c', p: 'a', w: 80, h: 39),
    ], 'r');
    expect(pos['r'], [0, 0]);
    expect(pos['a']![0], greaterThan(0));
    expect(pos['b']![0], lessThan(0));
    expect(pos['c']![0], greaterThan(pos['a']![0]));
    expect(pos['a']![0], 55 + 70 + 40);
  });

  test('notes: packing for the cloud and the PDF', () {
    final n = {
      'id': 'abc',
      'title': 'فيزياء',
      'ts': 5,
      'th': 'data:image/jpeg;base64,xx',
      'pages': [
        {
          'id': 'p1',
          'bg': 'grid',
          'col': '#ffffff',
          'objs': [
            {
              't': 's',
              'k': 'pen',
              'c': '#111827',
              'w': 2.8,
              'p': [
                [1, 2, .5],
                [3, 4],
              ],
            },
            {'t': 't', 'x': 3, 'y': 4, 's': 'مرحبا', 'c': '#000000', 'sz': 26},
          ],
          'v': null,
        },
      ],
    };
    final d = ntPack(n);
    expect(d.startsWith('z:'), isTrue);
    final back = ntUnpack(d)!;
    expect(back.containsKey('th'), isFalse);
    expect(back['title'], 'فيزياء');
    final objs = (back['pages'] as List).first['objs'] as List;
    expect(objs.first['p'], [
      [1.0, 2.0, .5],
      [3.0, 4.0, .5],
    ]);
    expect(objs[1]['x'], 3.0);
    // the website's plain fallback still opens
    expect(ntUnpack('j:${jsonEncode(n)}')!['id'], 'abc');
    expect(ntUnpack('z:@@@'), isNull);
    // an empty notebook gets one page
    expect((ntNormNote({'id': 'x'})!['pages'] as List).length, 1);
    expect(ntUid().length, lessThanOrEqualTo(24));

    final pdf = ntBuildPdf([
      (w: 10, h: 20, jpg: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9])),
    ]);
    final text = latin1.decode(pdf);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text.endsWith('%%EOF'), isTrue);
    expect(text.contains('/Count 1'), isTrue);
    expect(text.contains('/MediaBox [0 0 595 1190]'), isTrue);
    // the xref offsets point at the objects
    final xr = int.parse(
      RegExp(r'startxref\n(\d+)').firstMatch(text)!.group(1)!,
    );
    expect(text.substring(xr).startsWith('xref'), isTrue);
    final offs = RegExp(r'(\d{10}) 00000 n')
        .allMatches(text)
        .map((m) => int.parse(m.group(1)!))
        .toList();
    for (var i = 0; i < offs.length; i++) {
      expect(text.substring(offs[i]).startsWith('${i + 1} 0 obj'), isTrue);
    }
  });

  for (final w in [320.0, 390.0]) {
    for (final signed in [true, false]) {
      testWidgets('rewards new design at $w (signed $signed)', (t) async {
        SharedPreferences.setMockInitialValues({});
        t.view.physicalSize = Size(w * 3, 844 * 3);
        t.view.devicePixelRatio = 3;
        addTearDown(t.view.reset);
        Auth.instance.uid = signed ? 'test-uid' : null;
        addTearDown(() => Auth.instance.uid = null);
        await t.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: RewardsPage(
                seed: {
                  'points': 1200,
                  'items': {
                    'a': {
                      'n': 'دفتر ملاحظات فخم جداً للطلاب',
                      'c': 500,
                      'd': 'وصف',
                    },
                    'b': {'n': 'سماعات', 'c': 3000},
                    'c': {'n': 'كوب', 'c': 800, 'left': 0},
                  },
                  'orders': [
                    {
                      'id': 'o1',
                      'it': 'a',
                      'c': 500,
                      'st': 'sent',
                      'msg': 'باجر توصل',
                    },
                    {'id': 'o2', 'it': 'b', 'c': 3000, 'st': 'rejected'},
                  ],
                },
              ),
            ),
          ),
        );
        await t.pump();
        expect(t.takeException(), isNull);
        expect(find.text('طريق الجوائز'), findsOneWidget);
        if (signed) {
          expect(find.textContaining('الجائزة الجاية: سماعات'), findsOneWidget);
          expect(find.text('اطلبها'), findsOneWidget);
          expect(find.text('خلصت الكمية'), findsOneWidget);
          expect(find.text('باقيلك 1,800 نقطة'), findsOneWidget);
          await t.tap(find.text('جاهزة إلك').last);
          await t.pump();
          expect(find.text('سماعات'), findsNothing);
          expect(t.takeException(), isNull);
          await t.tap(find.text('كل الجوائز'));
          await t.pump();
        } else {
          expect(find.text('سجل دخول وابدي تجمع'), findsOneWidget);
          expect(find.text('سجل دخول حتى تطلب'), findsNWidgets(3));
        }
        await t.drag(find.byType(Scrollable).first, const Offset(0, -1500));
        await t.pump();
        expect(t.takeException(), isNull);
        if (signed) {
          expect(find.text('ملاحظة من الإدارة: باجر توصل'), findsOneWidget);
        }
      });
    }
  }
}
