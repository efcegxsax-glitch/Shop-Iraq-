import 'dart:convert';

import 'package:academy_app/data/dreams.dart';
import 'package:academy_app/data/rtdb.dart';
import 'package:academy_app/screens/dreams_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _sample() => {
  for (var i = 0; i < 9; i++)
    'd$i': {
      'id': 'd$i',
      't': 'حلم رقم $i أصير طبيب',
      'c': i.isEven ? 'study' : 'nope',
      'g': i == 0 ? 'بغداد' : 'مكان مو موجود',
      'n': i == 1 ? 'علي' : '',
      'o': 'u$i',
      'at': 1000 + i,
      'amen': i,
    },
  'bad1': {'id': 'bad id!', 't': 'x'},
  'bad2': {'id': 'ok', 't': '   '},
  'bad3': 'nope',
};

Future<void> _run(WidgetTester t, int frames) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('dreams are read like the website', () {
    final l = Dream.parseAll(_sample());
    expect(l.length, 9);
    expect(l.first.id, 'd8');
    final d0 = l.firstWhere((d) => d.id == 'd0');
    expect(d0.by, 'طالب من بغداد');
    expect(l.firstWhere((d) => d.id == 'd1').by, 'علي');
    expect(l.firstWhere((d) => d.id == 'd1').catLabel, 'حلم آخر');
    final pool = dreamPool(l);
    expect(pool.take(6).map((d) => d.id), ['d8', 'd7', 'd6', 'd5', 'd4', 'd3']);
    expect(pool.length, 9);
  });

  testWidgets('the sky runs its scenes and opens a dream', (t) async {
    SharedPreferences.setMockInitialValues({
      'rtdb:${Rtdb.baseUrl}/dreams.json': jsonEncode(_sample()),
    });
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: DreamsPage()));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('9 حلم من طلاب العراق'), findsOneWidget);
    for (final m in ['فقاعات', 'فوانيس', 'نجوم']) {
      await t.tap(find.text(m));
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    // stars stay still: open one
    await t.tap(find.textContaining('حلم رقم').first);
    await _run(t, 8);
    expect(find.textContaining('آمين'), findsWidgets);
    final btn = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('آمين '),
    );
    final before = int.parse((t.widget<Text>(btn).data!).split(' ').last);
    await t.tap(btn);
    await _run(t, 8);
    expect(find.text('آمين ${before + 1}'), findsOneWidget);
    // a second time on the same phone is refused
    await t.tap(find.text('آمين ${before + 1}'));
    await _run(t, 8);
    expect(find.text('آمين ${before + 1}'), findsOneWidget);
    // signed out: writing asks to sign in
    await t.pumpWidget(const SizedBox());
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new dreams header fits at $w', (t) async {
      SharedPreferences.setMockInitialValues({
        'rtdb:${Rtdb.baseUrl}/dreams.json': jsonEncode(_sample()),
      });
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: DreamsPage(),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('سما الأحلام'), findsOneWidget);
      expect(find.text('أحلامي'), findsOneWidget);
      expect(find.text('أطلق حلمك'), findsOneWidget);
      await t.tap(find.text('نجوم'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
