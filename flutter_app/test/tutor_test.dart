import 'package:academy_app/screens/tutor_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('server events are read in order, even split across chunks', () {
    final got = <Map>[];
    var buf = readEvents('data: {"t":"مرح', got.add);
    expect(got, isEmpty);
    buf = readEvents(
      '$buf'
      'با"}\n\ndata: {"t":" بيك"}\n\n: ping\n\ndata: {"done":true,"stop":"end_turn"}\n\n',
      got.add,
    );
    expect(buf, '');
    expect(got.map((e) => e['t'] ?? e['stop']).toList(), [
      'مرحبا',
      ' بيك',
      'end_turn',
    ]);
  });

  test('broken events are skipped', () {
    final got = <Map>[];
    readEvents('data: {oops\n\ndata: {"t":"x"}\n\n', got.add);
    expect(got.single['t'], 'x');
  });

  test('error messages match the website', () {
    expect(tutorError(401, ''), contains('انتهت جلستك'));
    expect(tutorError(429, ''), contains('على كيفك'));
    expect(tutorError(null, 'busy'), contains('مشغول'));
    expect(tutorError(500, ''), contains('(500)'));
  });

  testWidgets('light markdown', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownText('## العنوان\nنص **مهم** هنا\n- أول\n1. واحد'),
        ),
      ),
    );
    expect(find.textContaining('العنوان'), findsOneWidget);
    expect(find.textContaining('مهم', findRichText: true), findsOneWidget);
    expect(find.text('•'), findsOneWidget);
    expect(find.text('1.'), findsOneWidget);
  });
}
