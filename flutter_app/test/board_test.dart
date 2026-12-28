import 'dart:io';
import 'dart:ui' as ui;

import 'package:academy_app/data/board.dart';
import 'package:academy_app/screens/board_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// SHOTS=dir writes pictures of the board (for looking at, not compared).
final shots = Platform.environment['SHOTS'];

Future<void> _fonts() async {
  final f = FontLoader('Tajawal');
  for (final w in ['Regular', 'Medium', 'Bold', 'ExtraBold']) {
    f.addFont(
      Future.value(
        ByteData.sublistView(
          File('assets/fonts/Tajawal-$w.ttf').readAsBytesSync(),
        ),
      ),
    );
  }
  await f.load();
  final r = FontLoader('Ruqaa')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File('assets/fonts/ArefRuqaa-Bold.ttf').readAsBytesSync(),
        ),
      ),
    );
  await r.load();
}

final sample = {
  'title': 'حمض الإيثانويك',
  'left': 4,
  'limit': 5,
  'steps': [
    {
      'say': 'خلينا نحل السؤال سوه. المطلوب نسمي المركب ونوضح مجموعته الفعالة.',
      'items': [
        {'k': 'title', 't': 'سمِّ المركب ووضح مجموعته الفعالة'},
        {'k': 'eq', 't': 'CH3COOH', 'c': 'ink'},
      ],
    },
    {
      'say': 'نرسم الصيغة: كاربون بيه ثلث هيدروجينات، وجنبه كاربون بيه أوكسجين بآصرة مزدوجة ومجموعة هيدروكسيل.',
      'items': [
        {
          'k': 'grid',
          'grid': ['  H O', '  | ‖', 'H-C-C-O-H', '  |', '  H'],
        },
      ],
    },
    {
      'say': 'هذا الجزء اسمه مجموعة الكاربوكسيل، وهي اللي تخلي المركب حامض.',
      'items': [
        {
          'k': 'text',
          't': 'مجموعة الكاربوكسيل COOH',
          'c': 'red',
          'arrow': true,
          'circle': true,
        },
      ],
    },
    {
      'say': 'عدنا كاربونتين يعني إيثان، فالاسم حمض الإيثانويك.',
      'items': [
        {'k': 'text', 't': 'عدد ذرات الكاربون = 2 ← إيثان'},
        {'k': 'box', 't': 'الاسم: حمض الإيثانويك'},
      ],
    },
    {
      'say': 'وهاي مقارنة سريعة بين الحامض والإستر.',
      'items': [
        {
          'k': 'table',
          'rows': [
            ['النوع', 'الصيغة العامة'],
            ['حامض كاربوكسيلي', 'R-COOH'],
            ['إستر', "R-COO-R'"],
          ],
        },
        {'k': 'tip', 't': 'حامض + كحول ← إستر + ماء'},
      ],
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  test('a board from the server, and what it leaves out', () {
    final b = Board.parse(sample)!;
    expect(b.steps.length, 5);
    expect(b.left, 4);
    expect(b.steps[2].items.first.arrow, isTrue);
    expect(b.steps[0].items[1].color, bInk);
    expect(b.steps[3].items[1].color, bGreen);
    expect(Board.parse({'steps': []}), isNull);
    expect(Board.parse('x'), isNull);
    final bad = Board.parse({
      'steps': [
        {
          'say': 'x',
          'items': [
            {'k': 'video', 't': 'no'},
            {'k': 'text'},
            {'k': 'table', 'rows': []},
            {'k': 'text', 't': 'ok'},
          ],
        },
      ],
    })!;
    expect(bad.title, 'شرح على السبورة');
    expect(bad.steps.single.items.single.t, 'ok');
  });

  test('grid tokens: atoms, two-letter atoms and bonds', () {
    final g = gridTokens(['  H', 'H-C-Cl', '  ‖']);
    expect(g.map((x) => x.$3), ['H', 'H', '-', 'C', '-', 'Cl', '‖']);
    expect(g[5], (1, 4, 'Cl'));
    expect(gridCols(['ab', 'abcd']), 4);
  });

  test('error words', () {
    expect(boardErrorText(429, 'limit', 5), contains('(5)'));
    expect(boardErrorText(403, 'off', null), contains('موقوفة'));
    expect(boardErrorText(500, '', null), contains('جرب'));
  });

  testWidgets('layout: top to bottom, steps one after another', (t) async {
    final l = layoutBoard(Board.parse(sample)!, 360);
    for (var i = 1; i < l.items.length; i++) {
      expect(l.items[i].rect.top, greaterThan(l.items[i - 1].rect.top));
      expect(l.items[i].start, greaterThanOrEqualTo(l.items[i - 1].start));
      expect(l.items[i].rect.left, greaterThanOrEqualTo(0));
      expect(l.items[i].rect.right, lessThanOrEqualTo(360));
    }
    for (var i = 1; i < l.stepStart.length; i++) {
      expect(l.stepStart[i], l.stepEnd[i - 1]);
    }
    expect(l.items[3].arrowFrom, isNotNull);
    expect(l.items[2].arrowFrom, isNull);
    expect(l.stepAt(0), 0);
    expect(l.stepAt(l.total), 4);
  });

  testWidgets('the board plays to the end, steps back and forth', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Tajawal'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: BoardPage(
              board: Board.parse(sample),
              subject: 'الكيمياء',
              voice: false,
            ),
          ),
        ),
      ),
    );
    Future<void> shot(String n) async {
      if (shots == null) return;
      await t.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/$n.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
    }

    await t.pump();
    expect(find.text('1/5'), findsOneWidget);
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
    await shot('board-mid');
    await t.tap(find.byKey(const Key('board-next')));
    await t.pump(const Duration(milliseconds: 100));
    final s = find.textContaining('/5').evaluate().first.widget as Text;
    expect(s.data, isNot('1/5'));
    await t.tap(find.byKey(const Key('board-play')));
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.byKey(const Key('board-play')));
    for (var i = 0; i < 900; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (find.byKey(const Key('board-ask')).evaluate().isNotEmpty) break;
    }
    expect(find.byKey(const Key('board-ask')), findsOneWidget);
    expect(find.textContaining('باقيلك اليوم 4'), findsOneWidget);
    expect(t.takeException(), isNull);
    await shot('board-end');
    // the whole board scrolled back to the top for a look
    await t.drag(find.byKey(const Key('board-canvas')), const Offset(0, 900));
    await t.pump(const Duration(milliseconds: 300));
    await shot('board-top');
    // again from the start
    await t.tap(find.byKey(const Key('board-again')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('board-play')), findsOneWidget);
    expect(find.text('1/5'), findsOneWidget);
  });

  testWidgets('a small phone fits', (t) async {
    t.view.physicalSize = const Size(320, 600) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: BoardPage(board: Board.parse(sample), voice: false),
        ),
      ),
    );
    for (var i = 0; i < 900; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (find.byKey(const Key('board-ask')).evaluate().isNotEmpty) break;
    }
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('board-ask')), findsOneWidget);
  });
}
