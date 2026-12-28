import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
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
  final r = FontLoader('Marhey');
  for (final w in ['Regular', 'Bold']) {
    r.addFont(
      Future.value(
        ByteData.sublistView(
          File('assets/fonts/Marhey-$w.ttf').readAsBytesSync(),
        ),
      ),
    );
  }
  await r.load();
  await (FontLoader('BoardSymbols')..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/BoardSymbols.ttf').readAsBytesSync(),
          ),
        ),
      ))
      .load();
}

final sample = {
  'id': 'abc12345xyz',
  'title': 'حمض الإيثانويك',
  'left': 4,
  'limit': 5,
  'steps': [
    {
      'v': '0123456789abcdef0123456789abcdef',
      'say': 'خلينا نحل السؤال سوه. المطلوب نسمي المركب ونوضح مجموعته الفعالة.',
      'items': [
        {'k': 'title', 't': 'سمِّ المركب ووضح مجموعته الفعالة'},
        {'k': 'eq', 't': 'CH3COOH', 'c': 'ink'},
      ],
    },
    {
      'v': '0123456789abcdef0123456789abcdef',
      'say': 'نرسم الصيغة: كاربون بيه ثلث هيدروجينات، وجنبه كاربون بيه أوكسجين بآصرة مزدوجة ومجموعة هيدروكسيل.',
      'items': [
        {
          'k': 'grid',
          'grid': ['  H O', '  | ‖', 'H-C-C-O-H', '  |', '  H'],
        },
      ],
    },
    {
      'v': '0123456789abcdef0123456789abcdef',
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
      'v': '0123456789abcdef0123456789abcdef',
      'say': 'عدنا كاربونتين يعني إيثان، فالاسم حمض الإيثانويك.',
      'items': [
        {'k': 'text', 't': 'عدد ذرات الكاربون = 2 ← إيثان'},
        {'k': 'box', 't': 'الاسم: حمض الإيثانويك'},
      ],
    },
    {
      'v': '0123456789abcdef0123456789abcdef',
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
        {
          'k': 'flow',
          'parts': ['حمض كاربوكسيلي', '+ كحول', 'إستر + ماء'],
        },
        {'k': 'tip', 't': 'الإستر ما بيه OH-'},
      ],
    },
  ],
};

String say(WidgetTester t) {
  final w = find.byKey(const Key('board-say')).evaluate();
  if (w.isEmpty) return '';
  return (w.first.widget as Text).textSpan!.toPlainText();
}

/// A stand-in for Gemini's voice: each step's clip comes when the test says.
class FakeVoice implements BoardVoice {
  final gate = <int, Completer<BoardClip>>{};
  final played = <double>[];
  final fail = <int, String>{};
  bool on = false;

  @override
  Future<BoardClip> load(String id, int k, BoardStep st) {
    expect(st.sig, hasLength(32));
    if (fail[k] != null) return Future.error(BoardVoiceErr(fail[k]!));
    return (gate[k] ??= Completer()).future;
  }

  void give(int k, double sec) => (gate[k] ??= Completer()).complete(
    BoardClip(Uint8List(44 + (sec * 48000).round()), sec),
  );

  @override
  Future<void> play(BoardClip c, double speed) async {
    played.add(c.sec);
    on = true;
  }

  @override
  Future<void> stop() async => on = false;
  @override
  Future<void> setSpeed(double s) async {}
  @override
  bool get playing => on;
  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  test('a board from the server, and what it leaves out', () {
    final b = Board.parse(sample)!;
    expect(b.steps.length, 5);
    expect(b.left, 4);
    expect(b.steps[2].items.first.arrow, isTrue);
    expect(b.steps[0].items[1].color, bInk);
    expect(b.steps[3].items[1].color, bInk);
    expect(b.steps[4].items[1].parts, [
      "حمض كاربوكسيلي",
      "+ كحول",
      "إستر + ماء",
    ]);
    expect(b.steps[4].items[2].color, bRed);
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
    expect(find.byKey(const Key('board-step-4')), findsOneWidget);
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
    await shot('board-mid');
    await t.tap(find.byKey(const Key('board-step-2')));
    await t.pump(const Duration(milliseconds: 100));
    expect(say(t), contains('مجموعة الكاربوكسيل'));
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
    expect(say(t), startsWith('خلينا'));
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

  test('the voice: PCM made a WAV, and what the server sent read back', () {
    final pcm = Uint8List(48000);
    final w = wavFromPcm([pcm.sublist(0, 20000), pcm.sublist(20000)], 24000);
    expect(w.length, 44 + 48000);
    expect(ascii.decode(w.sublist(0, 4)), 'RIFF');
    expect(ascii.decode(w.sublist(8, 12)), 'WAVE');
    final h = ByteData.sublistView(w);
    expect(h.getUint32(24, Endian.little), 24000);
    expect(h.getUint32(40, Endian.little), 48000);
    final c = boardClipFrom({
      'a': [base64Encode(pcm), base64Encode(pcm)],
      'rate': 24000,
    })!;
    expect(c.sec, 2);
    expect(boardClipFrom({'a': <String>[], 'rate': 24000}), isNull);
    expect(
      boardClipFrom({
        'a': ['!!'],
        'rate': 24000,
      }),
      isNull,
    );
    expect(Board.parse(sample)!.id, 'abc12345xyz');
    expect(Board.parse({...sample, 'id': '../x'})!.id, isNull);
    expect(Board.parse(sample)!.steps.first.sig, hasLength(32));
    expect(
      Board.parse({
        'steps': [
          {
            'say': 's',
            'v': 'nothex',
            'items': [
              {'k': 'text', 't': 'x'},
            ],
          },
        ],
      })!.steps.first.sig,
      isNull,
    );
  });

  testWidgets('the pen waits for each step\'s voice, and for it to finish', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final v = FakeVoice()..fail[3] = 'limit';
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: BoardPage(board: Board.parse(sample), voiceApi: v),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // no voice yet: the board waits
    expect(find.byKey(const Key('board-wait')), findsOneWidget);
    expect(v.played, isEmpty);
    v.give(0, 3);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(v.played, [3]);
    expect(say(t), startsWith('خلينا'));
    // the voice still reading long after the writing is done: the step waits
    for (var i = 0; i < 150; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(say(t), startsWith('خلينا'));
    v.on = false;
    v.give(1, 2);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(say(t), startsWith('نرسم'));
    expect(v.played, [3, 2]);
    // the day's call minutes run out at step 4: the board goes on, silent
    v.give(2, 2);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('خلصت دقايق الصوت'), findsOneWidget);
    v.on = false;
    for (var i = 0; i < 900; i++) {
      await t.pump(const Duration(milliseconds: 100));
      v.on = false;
      if (find.byKey(const Key('board-ask')).evaluate().isNotEmpty) break;
    }
    expect(find.byKey(const Key('board-ask')), findsOneWidget);
    expect(v.played, [3, 2, 2]);
    expect(t.takeException(), isNull);
  });
}
