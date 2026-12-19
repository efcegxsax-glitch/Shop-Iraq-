import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/screens/ideas_page.dart';

void main() {
  final list = <Map<String, dynamic>>[
    {
      'id': 'a',
      't': 'وضع ليلي لصفحة الملازم',
      'c': 'look',
      'st': 'new',
      'v': 5,
      'at': 100,
      'n': 'علي',
    },
    {
      'id': 'b',
      't': 'مسابقات اسبوعية بالنقاط',
      'c': 'play',
      'st': 'doing',
      'v': 9,
      'at': 300,
      'n': 'زهراء',
    },
    {
      'id': 'c',
      't': 'ملازم السادس كاملة',
      'c': 'study',
      'st': 'done',
      'v': 20,
      'at': 50,
      'n': 'حسن',
      'r': 'انضافت',
    },
    {'id': 'd', 't': 'شي ما ينفع', 'c': 'other', 'st': 'no', 'v': 1, 'at': 400},
  ];

  test('tabs sort and filter like the website', () {
    expect(ideasForTab(list, 'top', '').map((x) => x['id']), ['b', 'a']);
    expect(ideasForTab(list, 'new', '').map((x) => x['id']), [
      'd',
      'b',
      'a',
      'c',
    ]);
    expect(ideasForTab(list, 'done', '').map((x) => x['id']), ['c']);
    expect(ideasForTab(list, 'top', 'look').map((x) => x['id']), ['a']);
  });

  test('similar ideas', () {
    expect(similarIdeas('وضع ليلي', list).map((x) => x['id']), ['a']);
    expect(similarIdeas('شي', list), isEmpty);
  });

  test('time ago', () {
    expect(ago(0, 20000), 'هسه');
    expect(ago(0, 5 * 60000), 'قبل 5 دقيقة');
    expect(ago(0, 3 * 3600000), 'قبل 3 ساعة');
  });

  test('screenshots become a small JPEG, as the rules want', () {
    final big = im.Image(width: 2400, height: 1600);
    for (var y = 0; y < 1600; y += 1) {
      for (var x = 0; x < 2400; x += 1) {
        big.setPixelRgb(x, y, (x * 7 + y) % 256, (y * 13) % 256, (x ^ y) % 256);
      }
    }
    final out = shrinkToJpeg(im.encodePng(big))!;
    expect(out.startsWith('data:image/jpeg;base64,'), isTrue);
    expect(out.length, lessThanOrEqualTo(110000));
  });

  testWidgets('ideas page', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: IdeasPage(sample: list),
        ),
      ),
    );
    await t.pump();
    expect(find.text('مسابقات اسبوعية بالنقاط'), findsOneWidget);
    expect(find.text('الأولى'), findsOneWidget);
    final chip = find.widgetWithText(InkWell, 'انضافت').first;
    await t.ensureVisible(chip);
    await t.pumpAndSettle();
    await t.tap(chip);
    await t.pump();
    expect(find.text('ملازم السادس كاملة'), findsOneWidget);
    expect(find.text('رد الإدارة'), findsOneWidget);
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new ideas design fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: IdeasPage(sample: list),
          ),
        ),
      );
      await t.pump();
      expect(find.text('صندوق الأفكار'), findsOneWidget);
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.drag(find.byType(ListView).first, const Offset(0, 2000));
      await t.pump();
      await t.tap(find.text('شكاوي ومشاكل'));
      await t.pump();
      expect(find.text('الشكاوي والمشاكل'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
