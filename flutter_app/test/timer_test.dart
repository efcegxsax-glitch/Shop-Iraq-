import 'dart:convert';

import 'package:academy_app/screens/timer_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Map> _saved() async {
  final p = await SharedPreferences.getInstance();
  return jsonDecode(p.getString('isp:tm:flutter:v1')!);
}

void main() {
  testWidgets('focus that ended while closed counts and moves to break', (
    t,
  ) async {
    final past = DateTime.now().millisecondsSinceEpoch - 5 * 60000;
    SharedPreferences.setMockInitialValues({
      'isp:tm:flutter:v1': jsonEncode({
        'mode': 'focus',
        'cfg': {
          'f': 25,
          's': 5,
          'l': 15,
          'r': 4,
          'auto': true,
          'sound': false,
          'vib': false,
        },
        'runs': {
          'focus': {
            'ph': 'f',
            'round': 4,
            'running': true,
            'total': 1500000,
            'left': 0,
            'end': past,
          },
        },
      }),
    });
    await t.pumpWidget(const MaterialApp(home: TimerPage()));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('راحة طويلة'), findsOneWidget);
    final o = await _saved();
    expect(o['runs']['focus']['running'], false); // late: no auto start
    expect(o['stats']['n'], 1);
    expect(o['stats']['m'], 25);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('skip and long break resets the round', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(const MaterialApp(home: TimerPage()));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('25:00'), findsOneWidget);
    await t.tap(find.byTooltip('تخطي'));
    await t.pump();
    expect(find.text('راحة قصيرة'), findsOneWidget);
    expect(find.text('05:00'), findsOneWidget);
    var o = await _saved();
    expect(o['stats']['n'], 0); // skipping doesn't count
    await t.tap(find.byTooltip('تخطي'));
    await t.pump();
    o = await _saved();
    expect(o['runs']['focus']['ph'], 'f');
    expect(o['runs']['focus']['round'], 2);
    await t.pumpWidget(const SizedBox());
  });

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('the new look fits a ${w.toInt()} phone, every mode', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: TimerPage(),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('نوع المؤقت'), findsOneWidget);
      // start and watch the ring move
      await t.tap(find.byIcon(Icons.play_arrow_rounded));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      for (final m in ['عد تنازلي', 'ساعة توقيت', 'تركيز']) {
        await t.tap(find.text(m));
        await t.pump(const Duration(milliseconds: 300));
        await t.drag(find.byType(ListView).first, const Offset(0, -400));
        await t.pump(const Duration(milliseconds: 300));
        await t.drag(find.byType(ListView).first, const Offset(0, 400));
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a round over 90 minutes says what counts', (t) async {
    SharedPreferences.setMockInitialValues({
      'isp:tm:flutter:v1': jsonEncode({
        'mode': 'focus',
        'preset': 'cus',
        'cfg': {'f': 120, 's': 5, 'l': 15, 'r': 4},
        'runs': {},
      }),
    });
    t.view.physicalSize = const Size(960, 3600);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TimerPage(),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('أول 90 دقيقة من كل جولة'), findsOneWidget);
    await t.tap(find.text('ساعة توقيت'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('أول 90 دقيقة منها'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
