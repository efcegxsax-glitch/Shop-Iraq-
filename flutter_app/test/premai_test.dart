import 'dart:convert';

import 'package:academy_app/screens/cards_page.dart';
import 'package:academy_app/data/notes_store.dart';
import 'package:academy_app/screens/notes_page.dart';
import 'package:flutter/gestures.dart';
import 'package:academy_app/screens/papers_page.dart';
import 'package:academy_app/screens/premai_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _exam = {
  'title': 'امتحان الخلية',
  'sections': [
    {
      'n': 'س1',
      'head': 'أجب عن جميع الفروع',
      'parts': [
        {'l': 'أ', 'q': 'عرّف الخلية', 'm': 10},
        {'l': 'ب', 'q': 'عدد أجزاء الخلية', 'm': 15},
      ],
    },
    {
      'n': 'س2',
      'head': 'علل',
      'parts': [
        {'l': 'أ', 'q': 'لماذا تحتاج الخلية للطاقة', 'm': 25},
      ],
    },
  ],
};

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    pmPostOverride = null;
  });

  test('exam record: total from the parts, duration from the total', () {
    final x = pmExamFrom(_exam, {
      'subject': 'الأحياء',
      'chapter': 'الخلية',
      'total': 100,
    }, 1000);
    expect(x['tot'], 50);
    expect(x['dur'], 60);
    expect(x['t'], 'امتحان الخلية');
    expect(x['id'], 'p${1000.toRadixString(36)}');
    final empty = pmExamFrom(
      {'sections': []},
      {'subject': '', 'chapter': '', 'total': 100},
      1,
    );
    expect(empty['tot'], 100);
    expect(empty['dur'], 120);
    expect(empty['t'], 'امتحان');
  });

  test('error sentences', () {
    expect(pmErrText(const PmErr(403, ''), 'exam'), 'هذا الجزء مو متاح هسه.');
    expect(pmErrText(const PmErr(200, 'short'), 'exam'), contains('200 حرف'));
    expect(pmErrText(const PmErr(429, ''), 'x'), contains('انتظر دقيقة'));
    expect(pmErrText(const PmErr(200, 'no_captions'), 'x'), contains('ترجمة'));
    expect(pmErrText(Exception(), 'grade'), 'ما كدرت أصحح، جرب مرة ثانية.');
  });

  test('replan keeps the days gone and lists what was missed', () {
    final p = {
      'days': [
        {
          'date': '2026-12-14',
          'tasks': [
            {'s': 'الفيزياء', 't': 'المتسعات'},
            {'s': '', 't': 'مراجعة'},
          ],
        },
        {
          'date': '2026-12-15',
          'tasks': [
            {'s': 'الأحياء', 't': 'الخلية'},
          ],
        },
        {
          'date': '2026-12-16',
          'tasks': [
            {'s': 'العربي', 't': 'النحو'},
          ],
        },
      ],
      'done': {'0_0': 1, '1_0': 1},
    };
    final r = pmReplanSplit(p, '2026-12-16');
    expect(r.keep.length, 2);
    expect(r.missed, ['مراجعة']);
    expect(r.keptDone, {'0_0': 1, '1_0': 1});
  });

  testWidgets('exam from a handout: make, open, answer, mark', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(430, 900);
    addTearDown(t.view.reset);
    final sent = <Map>[];
    pmPostOverride = (b) async {
      sent.add(b);
      if (b['mode'] == 'pexam') return _exam;
      return {
        'total': 30,
        'max': 50,
        'tip': 'راجع تعريف الخلية',
        'items': [
          {'n': 'س1', 'l': 'أ', 'got': 10, 'm': 10, 'fb': 'صح'},
          {'n': 'س1', 'l': 'ب', 'got': 5, 'm': 15, 'fb': 'ناقص'},
          {'n': 'س2', 'l': 'أ', 'got': 0, 'm': 25, 'fb': 'ما جاوبت'},
        ],
      };
    };
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PmExamPage(),
        ),
      ),
    );
    await _settle(t);
    await t.tap(find.text('سوّي الامتحان'));
    await _settle(t);
    expect(find.textContaining('أكثر من 200 حرف'), findsOneWidget);
    expect(sent, isEmpty);

    await t.enterText(find.byType(TextField).at(1), 'خلية ' * 60);
    await t.tap(find.text('سوّي الامتحان'));
    await _settle(t);
    expect(sent.single['mode'], 'pexam');
    expect(sent.single['nq'], 4);
    expect(find.byType(PaperViewPage), findsOneWidget);
    final saved = jsonDecode(
      (await SharedPreferences.getInstance()).getString('isp_pexams_guest')!,
    );
    expect(saved.single['tot'], 50);

    await t.pageBack();
    await _settle(t);
    expect(find.text('امتحاناتي'), findsOneWidget);
    await t.ensureVisible(find.text('جاوب وصحّح'));
    await t.tap(find.text('جاوب وصحّح'));
    await _settle(t);
    await t.tap(find.text('صحّح لي'));
    await _settle(t);
    expect(find.text('اكتب جواب واحد على الأقل.'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'وحدة بناء الكائن');
    await t.tap(find.text('صحّح لي'));
    await _settle(t);
    expect(sent.last['mode'], 'pgrade');
    expect((sent.last['answers'] as List).length, 1);
    expect(find.text('نتيجتي'), findsWidgets);
    expect(find.text('٣٠/٥٠', findRichText: true), findsOneWidget);
    expect(find.text('٦٠%'), findsOneWidget);
    expect(find.text('راجع تعريف الخلية'), findsOneWidget);
    expect(find.text('جوابك: وحدة بناء الكائن'), findsOneWidget);
  });

  testWidgets('summary: points, questions open, cards to pick', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(430, 900);
    addTearDown(t.view.reset);
    pmPostOverride = (b) async => {
      'title': 'الخلية',
      'points': ['الخلية وحدة الحياة', 'لها غشاء'],
      'terms': [
        {'t': 'الغشاء', 'd': 'يحيط بالخلية'},
      ],
      'questions': [
        {'q': 'ما الخلية؟', 'a': 'وحدة الحياة'},
      ],
    };
    await t.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: PmSummaryPage(),
        ),
      ),
    );
    await _settle(t);
    await t.enterText(find.byType(TextField).at(1), 'https://youtu.be/abc');
    await t.tap(find.text('لخّص'));
    await _settle(t);
    expect(find.text('الخلية وحدة الحياة'), findsOneWidget);
    expect(find.text('وحدة الحياة'), findsNothing);
    await t.tap(find.text('ما الخلية؟'));
    await _settle(t);
    expect(find.text('وحدة الحياة'), findsOneWidget);
    await t.ensureVisible(find.text('حوّلها لبطاقات مراجعة'));
    await t.tap(find.text('حوّلها لبطاقات مراجعة'));
    await _settle(t);
    expect(find.byType(KdPickPage), findsOneWidget);
    expect(find.text('شنو معنى: الغشاء؟'), findsOneWidget);
    expect(find.text('أضف 2 بطاقات'), findsOneWidget);
  });

  testWidgets('a notebook page becomes a JPEG; an empty one does not', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(430, 900));
    await NtSet.load();
    NtSet.v['tool'] = 'pen';
    final n = <String, dynamic>{
      'id': ntUid(),
      'title': '',
      'ts': 1,
      'pages': [ntNewPage()],
    };
    final page = (n['pages'] as List).first as Map;
    expect(await t.runAsync(() => pmPageJpeg(page)), isNull);
    await t.pumpWidget(MaterialApp(home: NoteEditor(note: n)));
    await t.pump();
    final g = await t.startGesture(
      const Offset(120, 300),
      kind: PointerDeviceKind.touch,
    );
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(Offset(120 + i * 12.0, 300 + (i.isEven ? 3 : -3)));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await t.pump();
    final b = base64Decode(
      (await t.runAsync<String?>(() => pmPageJpeg(page)))!,
    );
    expect(b.sublist(0, 2), [0xFF, 0xD8]);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });
}
