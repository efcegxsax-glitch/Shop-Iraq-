import 'dart:convert';

import 'package:academy_app/screens/edit_profile_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a photo becomes a square jpeg of the asked size', () {
    final src = im.Image(width: 300, height: 120);
    im.fill(src, color: im.ColorRgb8(20, 120, 60));
    final out = squareJpeg(im.encodePng(src), 96, 55)!;
    expect(out.startsWith('data:image/jpeg;base64,'), isTrue);
    final back = im.decodeJpg(base64Decode(out.split(',')[1]))!;
    expect(back.width, 96);
    expect(back.height, 96);
    expect(out.length, lessThan(9000));
  });

  const user = {
    'fullName': 'سجاد مؤيد عبد',
    'studentNumber': '46451',
    'phone': '07701234567',
    'email': 'student@example.com',
    'governorate': 'البصرة',
    'grade': 'scientific',
  };

  for (final (w, h) in [(320.0, 568.0), (390.0, 844.0)]) {
    testWidgets('edit my info on a ${w.toInt()} phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w * 3, h * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      Map<String, dynamic>? sent, sentLb;
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: EditProfilePage(
              user: user,
              sampleSave: (m, lb) async {
                sent = m;
                sentLb = lb;
                return true;
              },
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('تعديل معلوماتي'), findsOneWidget);
      expect(find.text('غيّر شي حتى تحفظه'), findsOneWidget);
      // nothing changed: no save
      await _toEnd(t);
      await t.tap(find.text('حفظ التعديلات'));
      await t.pump();
      expect(sent, isNull);
      // a one-word name is refused
      await t.enterText(find.byType(TextField), 'سجاد');
      await _toEnd(t);
      await t.tap(find.text('حفظ التعديلات'));
      await t.pump();
      expect(find.text('اكتب اسمك الثلاثي'), findsOneWidget);
      expect(sent, isNull);
      // new name and the other branch
      await t.enterText(find.byType(TextField), '  سجاد   مؤيد علي ');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('سادس علمي'));
      await t.pumpAndSettle();
      await t.tap(find.text('سادس علمي'));
      await t.pumpAndSettle();
      expect(find.text('اختر مرحلتك الدراسية'), findsOneWidget);
      expect(find.text('سادس ابتدائي'), findsOneWidget);
      await t.tap(find.text('ثالث متوسط'));
      await t.pumpAndSettle();
      expect(find.text('ثالث متوسط'), findsOneWidget);
      await _toEnd(t);
      await t.tap(find.text('حفظ التعديلات'));
      await t.pumpAndSettle();
      expect(sent!.keys.any((k) => k.endsWith('/fullName')), isTrue);
      expect(
        sent!.entries.firstWhere((e) => e.key.endsWith('/fullName')).value,
        'سجاد مؤيد علي',
      );
      expect(
        sent!.entries.firstWhere((e) => e.key.endsWith('/grade')).value,
        'g3m',
      );
      expect(sent!.keys.any((k) => k.endsWith('/avatar')), isFalse);
      expect(sentLb, {'name': 'سجاد مؤيد علي', 'grade': 'g3m'});
      expect(t.takeException(), isNull);
    });
  }
}

Future<void> _toEnd(WidgetTester t) async {
  // the name field keeps itself on screen while it has the focus
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  final pos = t.state<ScrollableState>(find.byType(Scrollable).first).position;
  pos.jumpTo(pos.maxScrollExtent);
  await t.pumpAndSettle();
}
