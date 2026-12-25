import 'package:academy_app/screens/change_password_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget page(List<String> w) => MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: ChangePasswordPage(ways: w),
    ),
  );

  testWidgets('checks before asking Firebase', (t) async {
    await t.pumpWidget(page(['password']));
    await t.tap(find.byKey(const Key('pw-go')));
    await t.pump();
    expect(find.text('اكتب كلمة السر الحالية'), findsOneWidget);
    await t.enterText(find.byKey(const Key('pw-old')), 'oldpass');
    await t.enterText(find.byKey(const Key('pw-new')), '123');
    await t.tap(find.byKey(const Key('pw-go')));
    await t.pump();
    expect(find.textContaining('6 أحرف'), findsWidgets);
    await t.enterText(find.byKey(const Key('pw-new')), 'newpass1');
    await t.enterText(find.byKey(const Key('pw-again')), 'newpass2');
    await t.tap(find.byKey(const Key('pw-go')));
    await t.pump();
    expect(find.text('كلمة السر الجديدة مو نفسها بالمرتين'), findsOneWidget);
  });

  testWidgets('a Google account has no password', (t) async {
    await t.pumpWidget(page(['google.com']));
    expect(find.byKey(const Key('pw-none')), findsOneWidget);
    expect(find.byKey(const Key('pw-old')), findsNothing);
  });
}
