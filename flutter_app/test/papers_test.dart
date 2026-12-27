import 'dart:convert';
import 'dart:io';

import 'package:academy_app/data/exam_paper.dart';
import 'package:academy_app/screens/gems_page.dart';
import 'package:academy_app/screens/papers_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _paper(String id, int parts) => {
  'id': id,
  'k': 'gen',
  'sub': 'الفيزياء',
  't': 'امتحان الفصل الأول',
  'ch': 'المتسعات',
  'dur': 120,
  'tot': 100,
  'at': 5,
  'secs': [
    for (var s = 0; s < 3; s++)
      {
        'n': 'السؤال ${s + 1}',
        'head': 'أجب عن فرعين فقط',
        'marks': 20,
        'parts': [
          for (var p = 0; p < parts; p++)
            {
              'l': 'أ ب ج د ه و ز ح ط ي'.split(' ')[p % 10],
              'q': 'ما المقصود بالمتسعة؟ وضح بالرسم كيف تشحن المتسعة ذات الصفيحتين المتوازيتين وما العوامل التي تعتمد عليها سعتها.',
              'm': p.isEven ? 10 : 2,
            },
        ],
      },
  ],
};

void main() {
  final sample = {
    'a': _paper('a', 2),
    'b': _paper('b', 10),
    'p1': {
      'id': 'p1',
      'k': 'past',
      'sub': 'الفيزياء',
      't': 'وزاري 2023',
      'yr': 2023,
      'rd': 'الدور الأول',
      'dur': 180,
      'size': 2097152,
      'n': 2,
      'at': 1,
    },
    'p2': {
      'id': 'p2',
      'k': 'past',
      'sub': 'الفيزياء',
      'yr': 2024,
      'rd': 'الدور الثاني',
      'at': 2,
    },
    'x': {'id': 'x', 'k': 'other'},
    'y': {'k': 'gen'},
  };

  test('papers are read and split into A4 pages', () {
    final l = ExamPaper.parseAll(sample);
    expect(l.map((x) => x.id), ['a', 'b', 'p2', 'p1']);
    expect(PaperLayout(l[1]).count, greaterThan(PaperLayout(l[0]).count));
    expect(arDigits(2024), '2024');
    expect(l[0].fileName, 'امتحان-المتسعات');
    expect(examClock(3725), '1:02:05');
    expect(examClock(65), '01:05');
  });

  test('the PDF is put together like the website', () {
    final pdf = makePdf([
      (2, 3, Uint8List.fromList([1, 2, 3])),
    ]);
    final s = latin1.decode(pdf);
    expect(s.startsWith('%PDF-1.4\n'), true);
    expect(s, contains('/Count 1'));
    expect(s, contains('/Width 2 /Height 3'));
    expect(s.trimRight().endsWith('%%EOF'), true);
    // every xref offset points at its object
    final xr = RegExp(r'xref\n0 (\d+)\n').firstMatch(s)!;
    final offs = RegExp(r'(\d{10}) 00000 n')
        .allMatches(s)
        .map((m) => int.parse(m[1]!))
        .toList();
    expect(offs.length, int.parse(xr[1]!) - 1);
    for (var i = 0; i < offs.length; i++) {
      expect(s.substring(offs[i]).startsWith('${i + 1} 0 obj'), true);
    }
  });

  testWidgets('the list, the tabs and one paper', (t) async {
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: PapersPage(sample: sample)));
    await t.pump();
    expect(find.text('4 امتحان'), findsOneWidget);
    await t.tap(find.text('الفيزياء'));
    await t.pumpAndSettle();
    expect(find.text('امتحانات الملازم (2)'), findsOneWidget);
    await t.tap(find.text('أسئلة وزارية (2)'));
    await t.pumpAndSettle();
    expect(find.text('2024 - الدور الثاني'), findsOneWidget);
    await t.tap(find.text('2023'));
    await t.pumpAndSettle();
    expect(find.text('2024 - الدور الثاني'), findsNothing);
    expect(find.textContaining('2 MB'), findsOneWidget);
    await t.tap(find.textContaining('امتحانات الملازم'));
    await t.pumpAndSettle();
    await t.tap(find.text('امتحان الفصل الأول').first);
    await t.pumpAndSettle();
    expect(find.text('امتحن نفسي'), findsOneWidget);
    await t.ensureVisible(find.text('امتحن نفسي'));
    await t.pumpAndSettle();
    await t.tap(find.text('امتحن نفسي'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('انتهيت'), findsOneWidget);
    await t.tap(find.text('انتهيت'));
    await t.pump();
    expect(find.textContaining('خلصت بـ'), findsOneWidget);
    ExamSitting.instance.stop();
  });

  testWidgets('Premium: status and price', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PremiumPage(
          sample: (
            {'gems': 1500, 'fullName': 'علي'},
            null,
            {'price': 500, 'days': 30, 'mult': 3},
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('ادرس أكثر، وخلي حسابك يلمع'), findsOneWidget);
    expect(find.text('اشترك هسه'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.text('30 يوم'), findsOneWidget);
    expect(find.text('نقاط مضاعفة ×3'), findsOneWidget);
    expect(find.text('+75 نقطة'), findsOneWidget);
    final until = DateTime.now().millisecondsSinceEpoch + 5 * 86400000;
    await t.pumpWidget(
      MaterialApp(
        home: PremiumPage(
          key: const ValueKey(2),
          sample: ({'gems': 0}, {'at': 1, 'until': until}, {'price': 500}),
        ),
      ),
    );
    await t.pump();
    expect(find.textContaining('مشترك. باقي 5 يوم'), findsOneWidget);
    expect(find.text('جدّد الاشتراك'), findsOneWidget);
    await t.pumpWidget(
      MaterialApp(
        home: PremiumPage(
          key: const ValueKey(3),
          sample: ({'gems': 0}, {'at': 1}, {'price': 500}),
        ),
      ),
    );
    await t.pump();
    expect(find.text('مشترك دائماً (من الإدارة)'), findsOneWidget);
    expect(find.text('اشتراكك دائم'), findsOneWidget);
  });

  testWidgets('a real paper picture (for a look)', (t) async {
    final dir = Platform.environment['PAPER_OUT'];
    if (dir == null) return;
    final f = FontLoader('Tajawal');
    for (final w in ['Regular', 'Bold']) {
      f.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Tajawal-$w.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await f.load();
    await t.runAsync(() async {
      final l = PaperLayout(ExamPaper(_paper('b', 10)));
      final logo = await paperLogo();
      for (var i = 0; i < l.count; i++) {
        File('$dir/paper$i.png').writeAsBytesSync(await l.png(i, logo));
      }
      File('$dir/paper.pdf').writeAsBytesSync(await l.pdf(logo));
    });
  });
}
