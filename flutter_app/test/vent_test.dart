import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:academy_app/screens/vent_page.dart';

void main() {
  final posts = <Map<String, dynamic>>[
    {'id': 'a', 'tx': 'تعبت من الدراسة', 'm': 'tired', 'at': 300},
    {'id': 'b', 'tx': 'خايف من الامتحان', 'm': 'worry', 'at': 200},
    {'id': 'c', 'tx': 'منشور مبلغ عنه', 'm': 'sad', 'at': 100},
  ];
  final count = {
    'a': {'rc': 2, 'hug': 3},
    'c': {'rep': 3},
  };

  test('feed tabs like the website', () {
    expect(ventVisible(posts, count, 'new', '', []).map((p) => p['id']), [
      'a',
      'b',
    ]);
    expect(ventVisible(posts, count, 'need', '', []).map((p) => p['id']), [
      'b',
      'a',
    ]);
    expect(ventVisible(posts, count, 'new', 'worry', []).map((p) => p['id']), [
      'b',
    ]);
    expect(ventVisible(posts, count, 'mine', '', ['c']).map((p) => p['id']), [
      'c',
    ]);
  });

  test('ready-made replies', () {
    expect(ventPreset('m2')!.$4, 'انت أقوى مما تتصور');
    expect(ventPreset('d9'), isNull);
    expect(ventPreset('x1'), isNull);
  });

  testWidgets('feed shows posts with no names', (t) async {
    await t.binding.setSurfaceSize(const Size(430, 1200));
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: VentPage(sample: posts),
        ),
      ),
    );
    await t.pump();
    expect(find.text('طالب تعبان'), findsOneWidget);
    expect(find.text('خايف من الامتحان'), findsOneWidget);
    expect(find.text('ادعمه برد'), findsNWidgets(3));
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('new vent design fits at $w', (t) async {
      t.view.physicalSize = Size(w * 3, 700 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: VentPage(sample: posts),
          ),
        ),
      );
      await t.pump();
      expect(find.text('قول اللي بقلبك'), findsOneWidget);
      await t.tap(find.byTooltip('فلترة حسب الحالة'));
      await t.pump();
      expect(find.text('الكل'), findsOneWidget);
      await t.tap(find.text('محتاجين دعم'));
      await t.pump();
      await t.tap(find.text('الأحدث'));
      await t.pump();
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}
